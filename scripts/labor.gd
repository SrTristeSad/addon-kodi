extends RefCounted
## Hour-based job scheduler. Reservations live on colonists, so dead colonists
## cannot leave stale locks. Cargo is credited only at the command center.
const NONE = Vector2i(999, 999)
const DIRECTIONS = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const JOBS = {"farm": ["food", 4.0], "water": ["water", 5.0], "oxygen": ["oxygen", 4.5], "mine": ["metal", 3.0], "lab": ["science", 2.0], "workshop": ["components", 1.5], "clinic": ["medicine", 1.0], "school": ["education", 1.0], "guard_post": ["defense", 1.0], "expedition": ["survey", 1.0]}
const NAMES = {"food": "comida", "water": "água", "oxygen": "O2", "metal": "metal", "components": "componentes"}
var colony
var delivered = {"food": 0.0, "water": 0.0, "metal": 0.0, "components": 0.0}
var oxygen_generated = 0.0

func attach(owner: Node3D):
	colony = owner

func init_unit(u: Dictionary):
	if not u.has("path"):
		u.path = []
	u.merge({"task": "idle", "site": NONE, "destination": NONE, "work_hours": 0, "cargo_kind": "", "cargo_amount": 0.0, "cargo_node": null, "preference": "auto"}, true)

func access(site: Vector2i, start: Vector2i) -> Dictionary:
	var best = {}
	if not colony.habitat.walkable(start):
		return best
	var destinations = [site]
	if not colony.habitat.is_room(site):
		destinations.clear()
		for off in DIRECTIONS:
			destinations.append(site + off)
	for dest in destinations:
		if not colony.habitat.walkable(dest):
			continue
		var route = colony.habitat.route(start, dest)
		if not route.is_empty() and (best.is_empty() or route.size() < best.distance):
			best = {"site": site, "dest": dest, "distance": route.size()}
	return best

func reserved(site: Vector2i, task: String, except_id: int = -1) -> int:
	var count = 0
	for u in colony.units + colony.robots.actors:
		if u.id != except_id and u.health > 0 and (u.task == task or (task == "work" and u.task == "board_rover" and colony.ground_transport.driver_vehicle(u).get("task", "") == "work")) and u.site == site:
			count += 1
	return count

func best_access(kind: String, u: Dictionary, task: String = "", capacity: int = 0) -> Dictionary:
	var best = {}
	var start = colony.cell_of(u.node.position)
	for p in colony.buildings:
		if colony.buildings[p].kind != kind:
			continue
		if capacity > 0 and reserved(p, task, u.id) >= capacity:
			continue
		var candidate = access(p, start)
		if not candidate.is_empty() and (best.is_empty() or candidate.distance < best.distance):
			best = candidate
	return best

func route_to(u: Dictionary, task: String, label: String, dest: Vector2i, site: Vector2i = NONE) -> bool:
	var start = colony.cell_of(u.node.position)
	if not colony.habitat.walkable(start) or not colony.habitat.walkable(dest):
		return false
	var route = colony.habitat.route(start, dest)
	if route.is_empty():
		return false
	var had_build_cargo = u.task == "build_deliver"
	colony.ground_transport.release(u)
	u.path = Array(route)
	if u.node.position.distance_to(colony.position_of(start)) < 0.05:
		u.path.pop_front()
	u.task = task
	u.target = label
	u.destination = dest
	u.site = site
	u.work_hours = 0
	if had_build_cargo or task == "build_deliver":
		sync_cargo(u)
	return true

func arrived(u: Dictionary) -> bool:
	return u.destination != NONE and u.path.is_empty() and u.node.position.distance_to(colony.position_of(u.destination)) < 0.1

func idle(u: Dictionary):
	var had_build_cargo = u.task == "build_deliver"
	colony.ground_transport.release(u)
	u.path.clear()
	u.task = "idle"
	u.target = "Aguardando tarefa"
	u.site = NONE
	u.destination = NONE
	u.work_hours = 0
	if had_build_cargo:
		sync_cargo(u)

func need(u: Dictionary, critical: bool, allow_rest: bool = true) -> bool:
	var limit = 28.0 if critical else 56.0
	var rest_limit = 18.0 if critical else 43.0
	# Drinks and meals are collected at the central stockpile, not at machines.
	var choices = []
	if u.water < limit and colony.stocks.water >= 2:
		choices.append([u.water, "drink", "Beber"])
	if u.food < limit and colony.stocks.food >= 2:
		choices.append([u.food, "eat", "Comer"])
	choices.sort_custom(func(a, b): return a[0] < b[0])
	if not choices.is_empty():
		var target = best_access("core", u)
		if not target.is_empty() and route_to(u, choices[0][1], choices[0][2], target.dest, target.site):
			return true
	if allow_rest and u.rest < rest_limit:
		var home = best_access("home", u, "sleep", 6)
		if not home.is_empty() and route_to(u, "sleep", "Dormir", home.dest, home.site):
			return true
		# An exhausted colonist can rest outside when beds are full/unreachable.
		return route_to(u, "rest", "Descansar sem cama", colony.cell_of(u.node.position))
	return false

func sync_cargo(u: Dictionary):
	if u.cargo_amount > 0.001 or u.task == "build_deliver":
		if not is_instance_valid(u.cargo_node):
			var crate = colony.make_model("alien/Pickup_Crate.gltf", 0.48, Color("b9a176"))
			crate.reparent(u.node, false)
			crate.position = Vector3(0, 0.65, 0.52)
			u.cargo_node = crate
		u.cargo_node.visible = true
	elif is_instance_valid(u.cargo_node):
		u.cargo_node.visible = false

func deliver(u: Dictionary) -> bool:
	if u.cargo_amount <= 0.001:
		return false
	if colony.ground_transport.request(u, "deliver", Vector2i.ZERO):
		return true
	var target = best_access("core", u)
	if target.is_empty():
		return false
	return route_to(u, "deliver", "Transportar " + NAMES[u.cargo_kind], target.dest, target.site)

func job_score(kind: String, u: Dictionary, distance: int) -> float:
	# A teaching job is scored per school by choose(), using its reserved seats.
	if kind == "expedition":
		return -INF # scored for the specific mission station in choose()
	if kind == "guard_post":
		return colony.defense.score(u, distance)
	if kind == "school":
		return -INF
	if kind == "clinic":
		return colony.medicine.score(u, distance) + colony.society.job_bonus(u, kind)
	if kind in ["lab", "workshop"]:
		if kind == "lab" and not colony.technology.research_available():
			return -INF
		if kind == "workshop" and not colony.technology.fabrication_available():
			return -INF
		return 34.0 + (25.0 if u.preference == kind else 0.0) - distance * 1.4 + colony.society.job_bonus(u, kind)
	var stock: String = JOBS[kind][0]
	var value = float(colony.stocks[stock])
	var population = maxf(1.0, colony.units.size())
	var goal = 38.0 + population * (8.0 if kind == "oxygen" else 5.0)
	if kind == "mine":
		goal = 100.0
	if value >= (180.0 if kind == "mine" else minf(180.0, goal * 1.55)):
		return -INF
	var score = 28.0 + (goal - value) * (1.6 if kind == "oxygen" else 1.0)
	if kind != "mine" and value < 20:
		score += 65.0
	if kind == "mine" and value < 25:
		score += 18.0
	if u.preference == kind:
		score += 25.0
	elif u.preference == "auto" and u.job == kind:
		score += 8.0
	# Cargo en route reduces redundant assignments; a reserved machine is exclusive.
	for other in colony.units + colony.robots.actors:
		if other.id != u.id and other.cargo_kind == stock:
			score -= other.cargo_amount * 1.5
	return score - distance * 1.4 + colony.society.job_bonus(u, kind)

func emergency_mine(u: Dictionary) -> bool:
	if u.child or u.get("robot", false) or colony.stocks.metal >= colony.BUILD["mine"][1]:
		return false
	var available = float(colony.stocks.metal)
	for other in colony.units + colony.robots.actors:
		if other.cargo_kind == "metal":
			available += other.cargo_amount
		if other.id != u.id and other.task == "hand_mine":
			return false
	if available >= colony.BUILD["mine"][1]:
		return false
	# Do not compete with functioning machinery for the same deposit.
	for p in colony.buildings:
		if colony.buildings[p].kind == "mine" and colony.deposits.has(colony.ore_near(p)) and not access(p, colony.cell_of(u.node.position)).is_empty():
			return false
	var best = {}
	for p in colony.deposits:
		var candidate = access(p, colony.cell_of(u.node.position))
		if not candidate.is_empty() and (best.is_empty() or candidate.distance < best.distance):
			best = candidate
	if best.is_empty():
		return false
	return route_to(u, "hand_mine", "Coletar minério manualmente", best.dest, best.site)

func hand_mine(u: Dictionary):
	if u.child or u.get("robot", false) or not arrived(u) or not colony.deposits.has(u.site):
		choose(u)
		return
	var amount = minf(2.0, colony.deposits[u.site].amount)
	colony.deposits[u.site].amount -= amount
	if colony.deposits[u.site].amount <= 0.001:
		colony.deposits[u.site].node.queue_free()
		colony.deposits.erase(u.site)
		colony.set_obstacle(u.site, false)
		colony.message("Uma jazida foi esgotada.")
	u.cargo_kind = "metal"
	u.cargo_amount += amount
	sync_cargo(u)
	colony.society.learn(u, "mine", 0.5)
	choose(u)

func choose(u: Dictionary):
	if u.get("robot", false):
		colony.robots.choose(u)
		return
	idle(u)
	if u.health <= 0 or u.stage == "Bebê":
		return
	if need(u, true):
		return
	if colony.medicine.request(u):
		return
	if u.cargo_amount > 0.001:
		if not deliver(u):
			u.target = "Sem rota ao estoque"
		return
	if need(u, false):
		return
	if u.child:
		if colony.society.request_study(u):
			return
		var home = best_access("home", u)
		var p = home.dest if not home.is_empty() else colony.nearest_free(Vector2i(colony.rng.randi_range(-3, 3), colony.rng.randi_range(-3, 3)))
		route_to(u, "play", "Brincar", p)
		return
	if emergency_mine(u):
		return
	if colony.construction.request(u):
		return
	if colony.society.request_leisure(u):
		return
	var best = {}
	var score = -INF
	var start = colony.cell_of(u.node.position)
	for p in colony.buildings:
		var kind: String = colony.buildings[p].kind
		if not JOBS.has(kind) or reserved(p, "work", u.id) > 0:
			continue
		if kind == "mine" and not colony.deposits.has(colony.ore_near(p)):
			continue
		var candidate = access(p, start)
		if candidate.is_empty():
			continue
		var s = colony.society.teacher_score(u, p, candidate.distance) if kind == "school" else job_score(kind, u, candidate.distance)
		if kind == "expedition":
			s = colony.exploration.score(u, p, candidate.distance)
		if s > score:
			score = s
			best = candidate
	if not best.is_empty():
		var kind: String = colony.buildings[best.site].kind
		if kind == "mine" and colony.ground_transport.request(u, "work", best.site):
			return
		route_to(u, "work", "Trabalhar: " + colony.BUILD[kind][0], best.dest, best.site)

func tick(u: Dictionary, efficiency: float):
	if u.task == "idle":
		choose(u)
		return
	# Urgent personal needs interrupt jobs and deliveries without deleting cargo.
	if u.task in ["work", "deliver", "play", "treat", "study", "leisure", "hand_mine", "board_rover", "build_pickup", "build_deliver", "construct"] and need(u, true):
		return
	if u.task in ["work", "deliver", "play", "study", "leisure", "hand_mine", "board_rover", "build_pickup", "build_deliver", "construct"] and colony.medicine.request(u):
		return
	if u.task in ["sleep", "rest"] and minf(u.food, u.water) < 18 and need(u, true, false):
		return
	if not arrived(u):
		if u.path.is_empty():
			choose(u)
		return
	match u.task:
		"eat":
			if colony.stocks.food >= 2:
				colony.stocks.food -= 2
				u.food = minf(100, u.food + 60)
			choose(u)
		"drink":
			if colony.stocks.water >= 2:
				colony.stocks.water -= 2
				u.water = minf(100, u.water + 65)
			choose(u)
		"sleep", "rest":
			u.rest = minf(100, u.rest + (20.0 if u.task == "sleep" else 8.0))
			if u.rest >= 88:
				choose(u)
		"deliver":
			if colony.buildings.has(u.site) and colony.buildings[u.site].kind == "core" and u.cargo_amount > 0.001:
				colony.stocks[u.cargo_kind] += u.cargo_amount
				delivered[u.cargo_kind] += u.cargo_amount
				u.cargo_amount = 0.0
				u.cargo_kind = ""
				sync_cargo(u)
			choose(u)
		"work":
			work(u, efficiency)
		"build_pickup", "build_deliver", "construct":
			colony.construction.tick(u)
		"board_rover":
			colony.ground_transport.board(u)
		"hand_mine":
			hand_mine(u)
		"play":
			choose(u)
		"study":
			if not colony.society.school_open() or not colony.society.school_age(u) or u.education >= 100.0:
				choose(u)
		"leisure":
			u.mood = minf(100.0, u.mood + 5.0)
			u.work_hours += 1
			if u.work_hours >= 2 or u.mood >= 45.0:
				choose(u)
		"treat":
			colony.medicine.wait_for_care(u)

func work(u: Dictionary, efficiency: float):
	if not colony.buildings.has(u.site) or u.child:
		choose(u)
		return
	var kind: String = colony.buildings[u.site].kind
	if not JOBS.has(kind) or reserved(u.site, "work", u.id) > 0:
		choose(u)
		return
	if kind == "expedition":
		colony.exploration.work(u, efficiency)
		u.work_hours += 1
		if u.work_hours >= 4 or colony.exploration.score(u, u.site, 0) == -INF:
			choose(u)
		return
	if kind == "guard_post":
		colony.defense.work(u, efficiency)
		u.work_hours += 1
		if u.work_hours >= 4 or colony.defense.score(u, 0) == -INF:
			choose(u)
		return
	if kind == "school":
		colony.society.teacher_work(u, efficiency)
		u.work_hours += 1
		if u.work_hours >= 4 or colony.society.teacher_score(u, u.site, 0) == -INF:
			choose(u)
		return
	if kind == "clinic":
		var before = colony.stocks.medicine
		colony.medicine.work(u, efficiency)
		if not is_equal_approx(before, colony.stocks.medicine):
			colony.society.learn(u, kind, efficiency)
		u.work_hours += 1
		if u.work_hours >= 4 or colony.medicine.score(u, 0) == -INF:
			choose(u)
		return
	var product: String = JOBS[kind][0]
	var output = float(JOBS[kind][1]) * clampf(efficiency, 0, 1) * colony.society.output_factor(u, kind)
	if kind == "lab":
		if not colony.technology.research_available():
			choose(u)
			return
		colony.technology.research(output)
		if output > 0.001:
			colony.society.learn(u, kind, efficiency)
		u.work_hours += 1
		if u.work_hours >= 4 or not colony.technology.research_available():
			choose(u)
		return
	if kind == "workshop":
		if not colony.technology.fabrication_available():
			choose(u)
			return
		output = colony.technology.fabricate(output)
		if output <= 0.001:
			choose(u)
			return
	if kind == "oxygen" and colony.technology.completed("life_support"):
		output *= 1.25
	if kind == "mine":
		var ore = colony.ore_near(u.site)
		if not colony.deposits.has(ore):
			choose(u)
			return
		output = minf(output, colony.deposits[ore].amount)
		colony.deposits[ore].amount -= output
		if colony.deposits[ore].amount <= 0.001:
			colony.deposits[ore].node.queue_free()
			colony.deposits.erase(ore)
			colony.set_obstacle(ore, false)
			colony.message("Uma jazida foi esgotada.")
	if product == "oxygen":
		# Oxygen enters the colony life-support network; no crate is required.
		var added = minf(output, maxf(0, 200.0 - colony.stocks.oxygen))
		colony.stocks.oxygen += added
		oxygen_generated += added
		if added > 0.001:
			colony.society.learn(u, kind, efficiency)
	else:
		u.cargo_kind = product
		u.cargo_amount += output
		if output > 0.001:
			colony.society.learn(u, kind, efficiency)
		sync_cargo(u)
	u.work_hours += 1
	var batch_hours = 4 if product == "oxygen" else 2
	if kind == "mine" and colony.ground_transport.driver_vehicle(u).get("boarded", false):
		batch_hours = colony.ground_transport.MINING_HOURS
	if u.work_hours >= batch_hours:
		choose(u)

func on_construction(cell: Vector2i):
	for u in colony.units + colony.robots.actors:
		if (not colony.habitat.walkable(cell) or not colony.ground_transport.driver_vehicle(u).is_empty()) and (cell == u.destination or cell in u.path):
			choose(u)

func staffed_count() -> int:
	var count = 0
	for u in colony.units + colony.robots.actors:
		if u.task == "work" and arrived(u) and u.health > 0:
			count += 1
	return count

func animation(u: Dictionary) -> String:
	if not u.path.is_empty():
		return "sprint" if u.task == "evacuate" else "walk"
	if not arrived(u):
		return "idle"
	if u.task in ["sleep", "rest", "treat", "study", "leisure"]:
		return "sit"
	if u.task == "construct":
		return "interact-right"
	if u.task in ["build_pickup", "build_deliver"]:
		return "pick-up"
	if u.task == "hand_mine":
		return "attack-melee-right"
	if u.task in ["eat", "drink", "deliver"]:
		return "pick-up"
	if u.task == "charge":
		return "crouch"
	if u.task == "work":
		match colony.buildings.get(u.site, {}).get("kind", ""):
			"mine": return "attack-melee-right"
			"farm": return "pick-up"
			"lab", "expedition": return "interact-left"
			"school": return "emote-yes"
			"guard_post": return "holding-both" if u.get("guard_gear", false) else "idle"
			"clinic": return "interact-left"
			_: return "interact-right"
	return "idle"
