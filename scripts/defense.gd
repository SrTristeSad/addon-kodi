extends RefCounted
## Fictional hourly combat: no damage through sealed rooms; no attacks on grazers.
const NONE = Vector2i(999, 999)
const DETECT = 10.0
const GUARD_RANGE = 12.0
const TURRET_RANGE = 16.0
const GEAR_METAL = 3.0
const GEAR_COMPONENTS = 1.0
const SHOT_COST = 1.0
const TURRET_COMPONENTS = 3.0
var colony

func attach(owner: Node3D):
	colony = owner

func init_unit(u: Dictionary):
	u.guard_gear = false
	u.guard_xp = 0.0

func valid_unit(u: Dictionary) -> bool:
	return typeof(u.get("guard_gear")) == TYPE_BOOL and typeof(u.get("guard_xp")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(u.guard_xp)) and u.guard_xp >= 0.0 and u.guard_xp <= 60.0

func nearest_predator(pos: Vector3, radius: float) -> Dictionary:
	var best = {}
	var distance = radius
	for a in colony.fauna:
		if a.species != "predator" or a.health <= 0.0:
			continue
		var d = colony.ecology.ground_distance(pos, a.node.position)
		if d <= distance:
			best = a
			distance = d
	return best

func guard_ready(u: Dictionary) -> bool:
	return not u.child and u.health >= 50.0 and u.injury < 45.0 and u.guard_gear and u.task == "work" and colony.buildings.get(u.site, {}).get("kind", "") == "guard_post" and colony.labor.arrived(u) and colony.stocks.metal >= SHOT_COST

func score(u: Dictionary, distance: int) -> float:
	if u.get("robot", false) or u.child or u.health < 50.0 or u.injury >= 45.0:
		return -INF
	if not u.guard_gear and (colony.stocks.metal < GEAR_METAL or colony.stocks.components < GEAR_COMPONENTS):
		return -INF
	if u.preference != "guard_post" and nearest_predator(u.node.position, DETECT).is_empty():
		return -INF
	return 155.0 + u.guard_xp * 0.2 - distance * 1.4

func redirect(u: Dictionary) -> bool:
	if u.stage == "Bebê" or u.health <= 0.0:
		return false
	var threat = nearest_predator(u.node.position, DETECT)
	if threat.is_empty():
		if u.task == "evacuate":
			colony.labor.choose(u)
			return true
		return false
	if guard_ready(u) or (not u.child and u.health >= 50.0 and u.injury < 45.0 and u.guard_gear and u.task == "work" and colony.buildings.get(u.site, {}).get("kind", "") == "guard_post" and colony.stocks.metal >= SHOT_COST):
		return false
	if colony.environment.is_sheltered(u) and u.task == "work" and colony.environment.SHELTERS.has(colony.buildings.get(u.site, {}).get("kind", "")) and u.path.is_empty():
		return false
	if colony.environment.is_sheltered(u) and u.task in ["eat", "drink", "sleep", "rest", "treat", "study", "leisure", "shelter"] and u.path.is_empty():
		return false
	if u.task == "evacuate" and (not u.path.is_empty() or colony.environment.is_sheltered(u)):
		return true
	var shelter = colony.environment.shelter_access(u)
	if shelter.is_empty():
		return false
	return colony.labor.route_to(u, "evacuate", "Evacuação: predador", shelter.dest, shelter.site)

func fire_at(a: Dictionary, damage: float, source: String) -> bool:
	if a.is_empty() or not colony.fauna.has(a) or a.species != "predator" or colony.stocks.metal < SHOT_COST:
		return false
	colony.stocks.metal -= SHOT_COST
	a.health = maxf(0.0, a.health - damage)
	if a.health <= 0.0:
		colony.ecology.remove_animal(a, "defesa")
		colony.message(source + ": predador neutralizado.")
	return true

func work(u: Dictionary, efficiency: float):
	if u.child or not colony.labor.arrived(u) or efficiency <= 0.0 or u.health < 50.0 or u.injury >= 45.0:
		return
	if not u.guard_gear:
		if colony.stocks.metal < GEAR_METAL or colony.stocks.components < GEAR_COMPONENTS:
			return
		colony.stocks.metal -= GEAR_METAL
		colony.stocks.components -= GEAR_COMPONENTS
		u.guard_gear = true
		colony.message(u.name + ": equipamento de defesa recebido.")
	u.guard_xp = minf(60.0, u.guard_xp + efficiency)
	var target = nearest_predator(u.node.position, GUARD_RANGE)
	if fire_at(target, (20.0 + floorf(u.guard_xp / 12.0) * 2.0) * efficiency, u.name):
		u.target = "Defender a colônia"
	else:
		u.target = "Treinamento de guarda"

func tick_turrets(efficiency: float):
	if efficiency < 0.5:
		return
	for p in colony.buildings:
		if colony.buildings[p].kind != "turret":
			continue
		fire_at(nearest_predator(colony.position_of(p), TURRET_RANGE), 30.0 * efficiency, "Torre")

func hunt_human(a: Dictionary) -> bool:
	# Alien predators prefer their natural prey. Human encounters are opportunistic.
	if a.food >= 35.0 or not colony.ecology.nearest_seen(a, "grazer").is_empty():
		return false
	var victim = {}
	var distance = DETECT
	for u in colony.units:
		if u.health <= 0.0 or colony.environment.is_sheltered(u):
			continue
		var p = colony.cell_of(u.node.position)
		if not colony.free_cell(p):
			continue
		var d = colony.ecology.ground_distance(a.node.position, u.node.position)
		if d <= distance:
			victim = u
			distance = d
	if victim.is_empty():
		return false
	colony.ecology.stop(a, "Caçando")
	if distance <= 2.5:
		var damage = 14.0 if colony.ecology.adult(a) else 8.0
		victim.health = maxf(0.0, victim.health - damage)
		victim.injury = minf(100.0, victim.injury + damage * 1.5)
		a.state = "Atacando"
		colony.message(victim.name + ": ferido por criatura alienígena.")
		if victim.health <= 0.0:
			a.food = minf(100.0, a.food + 45.0)
		return true
	return colony.ecology.route(a, colony.cell_of(victim.node.position))

func status() -> String:
	var equipped = 0
	for u in colony.units:
		if u.guard_gear:
			equipped += 1
	return "Guardas equipados: %d | Torres: %d" % [equipped, colony.count_kind("turret")]
