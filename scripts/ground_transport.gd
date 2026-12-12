extends RefCounted
## One rover is included in each garage. Its owner must walk to the parked
## vehicle before driving. Cargo remains in the existing worker ledger.
const SPEED = 1.65
const COMPONENTS = 3
const MINING_HOURS = 4
var colony
var vehicles: Dictionary = {}
var models: Dictionary = {}
var navigation = AStarGrid2D.new()

func attach(owner):
	colony = owner

func reset():
	vehicles.clear()
	models.clear()
	navigation = AStarGrid2D.new()
	navigation.region = colony.grid.region
	navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	navigation.update()
	for x in range(-colony.RADIUS, colony.RADIUS + 1):
		for z in range(-colony.RADIUS, colony.RADIUS + 1):
			navigation.set_point_weight_scale(Vector2i(x, z), colony.landworks.ROAD_SPEED)

func set_obstacle(p: Vector2i, solid: bool):
	navigation.set_point_solid(p, solid)

func set_road(p: Vector2i, paved: bool):
	navigation.set_point_weight_scale(p, 1.0 if paved else colony.landworks.ROAD_SPEED)

func driver_vehicle(u: Dictionary) -> Dictionary:
	if u.get("robot", false):
		return {}
	for v in vehicles.values():
		if v.driver == u.id:
			return v
	return {}

func occupied(p: Vector2i) -> bool:
	for v in vehicles.values():
		if v.cell == p:
			return true
	return false

func parking(site: Vector2i) -> Vector2i:
	for off in colony.labor.DIRECTIONS:
		var p = site + off
		if colony.free_cell(p) and not occupied(p) and not colony.ecology.plants.has(p):
			return p
	return colony.labor.NONE

func add_model(site: Vector2i):
	var model = colony.make_model("space/rover.glb", 2.45, Color("dfb16c"))
	models[site] = model
	model.position = colony.position_of(vehicles[site].cell)

func add_garage(site: Vector2i):
	var p = parking(site)
	if p == colony.labor.NONE:
		return
	vehicles[site] = {"cell": p, "driver": -1, "boarded": false, "task": "", "site": colony.labor.NONE}
	add_model(site)

func exterior_target(start: Vector2i, site: Vector2i) -> Dictionary:
	if not colony.free_cell(start):
		return {}
	var best = {}
	for off in colony.labor.DIRECTIONS:
		var p = site + off
		if not colony.free_cell(p):
			continue
		var path = navigation.get_id_path(start, p)
		if path.is_empty():
			continue
		var cost = 0.0
		for i in range(1, path.size()):
			cost += navigation.get_point_weight_scale(path[i])
		if best.is_empty() or cost < best.cost:
			best = {"dest": p, "path": Array(path), "cost": cost}
	return best

func request(u: Dictionary, task: String, site: Vector2i) -> bool:
	if u.child or u.get("robot", false) or u.stage != "Adulto" or colony.environment.weather() != "clear":
		return false
	if task == "work" and (colony.buildings.get(site, {}).get("kind", "") != "mine" or colony.labor.reserved(site, "work", u.id) > 0):
		return false
	if task not in ["work", "deliver"] or (task == "deliver" and (u.cargo_kind != "metal" or u.cargo_amount <= 0.001)):
		return false
	var start = colony.cell_of(u.node.position)
	var best = {}
	var best_distance = INF
	for v in vehicles.values():
		if v.driver != -1 or exterior_target(v.cell, site).is_empty():
			continue
		var route = colony.habitat.route(start, v.cell)
		# Don't walk across the map just to retrieve a rover. The vehicle
		# stays where the previous driver parked it.
		if route.is_empty() or route.size() > 3 or route.size() >= best_distance:
			continue
		best = v
		best_distance = route.size()
	if best.is_empty():
		return false
	if not colony.labor.route_to(u, "board_rover", "Embarcar no rover", best.cell, site):
		return false
	best.driver = u.id
	best.boarded = false
	best.task = task
	best.site = site
	if colony.labor.arrived(u):
		board(u)
	return true

func board(u: Dictionary):
	var v = driver_vehicle(u)
	if v.is_empty() or not colony.labor.arrived(u):
		return
	var target = exterior_target(v.cell, v.site)
	if target.is_empty() or (v.task == "work" and (not colony.deposits.has(colony.ore_near(v.site)) or colony.labor.reserved(v.site, "work", u.id) > 0)):
		release(u)
		colony.labor.choose(u)
		return
	v.boarded = true
	u.path = target.path
	u.path.pop_front()
	u.destination = target.dest
	u.task = v.task
	u.site = v.site
	u.work_hours = 0
	u.target = "Rover: mineração" if v.task == "work" else "Rover: entregar minério"
	sync(u)

func driving(u: Dictionary) -> bool:
	var v = driver_vehicle(u)
	return not v.is_empty() and v.boarded and not u.path.is_empty()

func sync(u: Dictionary):
	var v = driver_vehicle(u)
	if v.is_empty() or not v.boarded:
		return
	v.cell = colony.cell_of(u.node.position)
	for site in vehicles:
		if vehicles[site].driver == u.id:
			var model: Node3D = models[site]
			model.position = u.node.position
			model.rotation.y = u.node.rotation.y
			# On arrival the worker dismounts alongside the vehicle. The
			# rover is an abstract single-cell vehicle, not rigid-body physics.
			if u.path.is_empty():
				model.position += Vector3(0.75, 0, 0).rotated(Vector3.UP, model.rotation.y)
				u.node.show()
			else:
				u.node.hide()
			break

func release(u: Dictionary):
	var v = driver_vehicle(u)
	if v.is_empty():
		return
	if v.boarded:
		v.cell = colony.cell_of(u.node.position)
	for site in vehicles:
		if vehicles[site].driver == u.id:
			models[site].position = colony.position_of(v.cell)
			break
	v.driver = -1
	v.boarded = false
	v.task = ""
	v.site = colony.labor.NONE
	u.node.show()

func restore(data: Dictionary):
	vehicles = data.duplicate(true)
	for site in vehicles:
		add_model(site)
	for u in colony.units:
		sync(u)

func valid_state(data: Dictionary, saved: Dictionary) -> bool:
	var owners = {}
	for site in data:
		if typeof(site) != TYPE_VECTOR2I or saved.buildings.get(site, "") != "garage":
			return false
		var v = data[site]
		if not colony.save_store.shape(v, {"cell": TYPE_VECTOR2I, "driver": TYPE_INT, "boarded": TYPE_BOOL, "task": TYPE_STRING, "site": TYPE_VECTOR2I}):
			return false
		if not colony.save_store.cell(v.cell) or saved.buildings.has(v.cell) or saved.deposits.has(v.cell) or saved.terrain.has(v.cell) or v.cell in [Vector2i(-3,-3), Vector2i(2,2)]:
			return false
		if v.driver == -1:
			if v.boarded or v.task != "" or v.site != colony.labor.NONE:
				return false
			continue
		if owners.has(v.driver) or v.task not in ["work", "deliver"] or saved.buildings.get(v.site, "") != ("mine" if v.task == "work" else "core"):
			return false
		var found = false
		for u in saved.people:
			if u.id != v.driver:
				continue
			found = u.region == "" and not u.child and u.site == v.site and u.task == (v.task if v.boarded else "board_rover")
			if v.boarded:
				found = found and colony.cell_of(u.position) == v.cell
				for p in u.path:
					if saved.buildings.has(p) or saved.deposits.has(p) or saved.terrain.has(p) or p in [Vector2i(-3,-3), Vector2i(2,2)]:
						found = false
			else:
				found = found and u.destination == v.cell
			break
		if not found:
			return false
		owners[v.driver] = true
	for u in saved.people:
		if u.task == "board_rover" and not owners.has(u.id):
			return false
	return data.size() == saved.buildings.values().count("garage")
