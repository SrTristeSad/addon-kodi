extends RefCounted
## Robots share the labor scheduler and navigation, but not human physiology.
const METAL_COST = 12.0
const COMPONENT_COST = 4.0
const RESCUE_COST = 1.0
const REPAIR_COST = 2.0
const JOBS = ["mine", "water", "oxygen", "workshop"]
const PREFS = ["auto", "water", "oxygen", "mine", "workshop"]
const MODEL = "human/character-robot.glb"
var colony
var actors = []

func attach(owner: Node3D):
	colony = owner

func can_assemble(site: Vector2i) -> bool:
	return colony.buildings.has(site) and colony.buildings[site].kind == "robot_dock" and colony.technology.completed("fabrication") and actors.size() < colony.count_kind("robot_dock") * 2 and colony.stocks.metal >= METAL_COST and colony.stocks.components >= COMPONENT_COST and colony.power >= 3 and not colony.labor.access(site, Vector2i.ZERO).is_empty()

func assemble(site: Vector2i) -> bool:
	if not can_assemble(site):
		return false
	var access = colony.labor.access(site, Vector2i.ZERO)
	colony.stocks.metal -= METAL_COST
	colony.stocks.components -= COMPONENT_COST
	colony.next_id += 1
	var u = {"id": colony.next_id, "name": "R-%03d" % colony.next_id, "robot": true, "battery": 100.0, "health": 100.0, "child": false, "job": "mine"}
	colony.labor.init_unit(u)
	attach_model(u, colony.position_of(access.dest), 0.0)
	actors.append(u)
	choose(u)
	colony.message(u.name + " montado na estação robótica.")
	colony.refresh_ui()
	return true

func attach_model(u: Dictionary, pos: Vector3, yaw: float):
	var model = colony.make_model(MODEL, 1.5, Color("91b8bb"), true)
	model.position = pos
	model.rotation.y = yaw
	u.node = model
	u.cargo_node = null
	colony.labor.sync_cargo(u)
	colony.play_anim(model, colony.labor.animation(u))

func dock(u: Dictionary, reserve: bool = false) -> Dictionary:
	return colony.labor.best_access("robot_dock", u, "charge", 1 if reserve else 0)

func route_dock(u: Dictionary) -> bool:
	var target = dock(u, true)
	if target.is_empty():
		return false
	return colony.labor.route_to(u, "charge", "Retornar à estação", target.dest, target.site)

func choose(u: Dictionary):
	colony.labor.idle(u)
	if u.battery <= 0.001 or u.health <= 0.001:
		u.target = "Desativado / requer resgate"
		return
	var station = dock(u)
	if station.is_empty():
		u.target = "Sem estação acessível"
		return
	# Leave enough charge to reach a station even from the far side of the map.
	if u.battery <= maxf(40.0, station.distance * 3.0 + 12.0) or u.health < 65.0:
		if not route_dock(u):
			u.target = "Aguardando vaga na estação"
		return
	if u.cargo_amount > 0.001:
		if not colony.labor.deliver(u):
			u.target = "Sem rota ao estoque"
		return
	var start = colony.cell_of(u.node.position)
	var best = {}
	var score = -INF
	for p in colony.buildings:
		var kind: String = colony.buildings[p].kind
		if kind not in JOBS or colony.labor.reserved(p, "work", u.id) > 0:
			continue
		if kind == "mine" and not colony.deposits.has(colony.ore_near(p)):
			continue
		var candidate = colony.labor.access(p, start)
		if candidate.is_empty():
			continue
		# Verify a return route from the actual work location before dispatch.
		var back = colony.labor.access(station.site, candidate.dest)
		if back.is_empty() or u.battery < (candidate.distance + back.distance) * 2.0 + 16.0:
			continue
		var value = colony.labor.job_score(kind, u, candidate.distance)
		if value > score:
			best = candidate
			score = value
	if not best.is_empty():
		colony.labor.route_to(u, "work", "Operar: " + colony.BUILD[colony.buildings[best.site].kind][0], best.dest, best.site)
	elif u.battery < 90.0:
		route_dock(u)

func tick(efficiency: float):
	for u in actors:
		if u.battery <= 0.001 or u.health <= 0.001:
			colony.labor.idle(u)
			u.target = "Desativado / requer resgate"
			continue
		if u.task == "charge" and colony.labor.arrived(u):
			if colony.buildings.get(u.site, {}).get("kind", "") != "robot_dock":
				choose(u)
				continue
			u.target = "Recarregando / manutenção"
			u.battery = minf(100.0, u.battery + 24.0 * efficiency)
			if u.health < 90.0 and colony.stocks.metal >= REPAIR_COST and efficiency > 0.0:
				colony.stocks.metal -= REPAIR_COST
				u.health = minf(100.0, u.health + 25.0)
			if u.battery >= 99.99 and (u.health >= 65.0 or colony.stocks.metal < REPAIR_COST):
				choose(u)
			continue
		var consumption = 4.0 if u.task == "work" and colony.labor.arrived(u) else 0.0
		u.battery = maxf(0.0, u.battery - consumption)
		if u.battery <= 0.001:
			choose(u)
			continue
		if u.task != "charge":
			var station = dock(u)
			if station.is_empty() or u.battery <= maxf(40.0, station.distance * 3.0 + 12.0) or u.health < 65.0:
				choose(u)
				continue
		match u.task:
			"work":
				if colony.labor.arrived(u):
					if colony.buildings.get(u.site, {}).get("kind", "") not in JOBS:
						choose(u)
						continue
					if efficiency > 0:
						u.health = maxf(0.0, u.health - 0.65)
					colony.labor.work(u, efficiency * 0.85)
				elif u.path.is_empty():
					choose(u)
			"deliver":
				if colony.labor.arrived(u):
					if colony.buildings.get(u.site, {}).get("kind", "") == "core" and u.cargo_amount > 0.001:
						colony.stocks[u.cargo_kind] += u.cargo_amount
						colony.labor.delivered[u.cargo_kind] += u.cargo_amount
						u.cargo_amount = 0.0
						u.cargo_kind = ""
						colony.labor.sync_cargo(u)
					choose(u)
				elif u.path.is_empty():
					choose(u)
			"charge":
				if u.path.is_empty():
					choose(u)
			_:
				choose(u)

func find(id: int) -> Dictionary:
	for u in actors:
		if u.id == id:
			return u
	return {}

func can_rescue(u: Dictionary) -> bool:
	return not u.is_empty() and (u.battery <= 0.001 or u.health <= 0.001) and colony.stocks.components >= RESCUE_COST and not dock(u).is_empty()

func rescue(u: Dictionary) -> bool:
	if not can_rescue(u):
		return false
	colony.stocks.components -= RESCUE_COST
	u.battery = 45.0
	u.health = maxf(1.0, u.health)
	choose(u)
	colony.message(u.name + ": bateria auxiliar instalada.")
	return true

func inspect(u: Dictionary) -> String:
	return "\n%s • Robô trabalhador\n%s\nBateria: %.0f%%\nIntegridade: %.0f%%\nPrioridade: %s\nCarga: %.1f %s" % [u.name, u.target, u.battery, u.health, u.preference, u.cargo_amount, colony.labor.NAMES.get(u.cargo_kind, "")]
