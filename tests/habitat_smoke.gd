extends SceneTree
var failures = 0

func _initialize():
	call_deferred("run")

func check(condition: bool, detail: String):
	if not condition:
		failures += 1
		printerr("FAIL: " + detail)

func run():
	var colony = load("res://main.tscn").instantiate()
	root.add_child(colony)
	colony.set_process(false)
	colony.autosave_enabled = false
	colony.set_speed(0.0)
	var habitat = colony.habitat
	var worker = colony.units[0]
	for u in colony.units:
		colony.labor.idle(u)
		u.node.position = colony.position_of(Vector2i(0, -1))
	var command = Vector2i.ZERO
	var hall = Vector2i(-1, 0)
	var home = Vector2i(-2, 0)
	check(habitat.is_room(command) and habitat.walkable(command) and not colony.free_cell(command), "Human access does not open fauna navigation")
	check(not habitat.walkable(Vector2i(-3, -3)), "Landing vehicle blocks humans")
	check(not colony.can_build(Vector2i(3, -3), "corridor"), "Disconnected corridor denied")
	var metal = float(colony.stocks.metal)
	check(colony.can_build(hall, "corridor"), "Connected corridor affordable")
	colony.place_building(hall, "corridor")
	check(colony.buildings.has(hall) and is_equal_approx(colony.stocks.metal, metal - 6.0), "Corridor construction cost")
	check(habitat.is_room(hall) and habitat.walkable(hall) and not colony.free_cell(hall), "Corridor separates human and animal navigation")
	var route = habitat.route(command, home)
	check(route.size() == 3 and hall in route, "Direct path through connecting corridor")
	worker.node.position = colony.position_of(Vector2i(0, -1))
	check(not colony.environment.is_sheltered(worker), "Outside adjacency no longer grants pressure")
	worker.node.position = colony.position_of(command)
	check(colony.environment.is_sheltered(worker), "Interior grants shelter")
	var target = colony.labor.access(home, command)
	check(not target.is_empty() and target.dest == home, "Bed access is inside module")
	check(colony.labor.route_to(worker, "sleep", "Dormir", home, home), "Route to home from command")
	colony.walk_units(0.625) # exactly one 4-unit cell for an adult
	check(colony.cell_of(worker.node.position) == hall and colony.environment.is_sheltered(worker), "Walk through pressurized corridor")
	colony.walk_units(20.0)
	check(colony.labor.arrived(worker) and habitat.occupancy(home) == 1, "Reach indoor work/rest destination")
	var oxygen = float(colony.stocks.oxygen + worker.suit_air)
	colony.environment.use_air(worker)
	check(is_equal_approx(colony.stocks.oxygen + worker.suit_air, oxygen - colony.environment.BREATH), "Indoor oxygen conserves stock and tank")
	var snapshot = colony.save_store.snapshot()
	check(colony.save_store.validate(snapshot) == "", "Save includes new corridor type")
	var legacy = snapshot.duplicate(true)
	legacy.version = 3
	legacy.buildings.erase(hall)
	legacy.people[0].site = home
	legacy.people[0].destination = hall
	legacy.people[0].path = []
	legacy.people[0].position = colony.position_of(hall)
	var migrated = colony.save_store.upgrade_legacy(legacy)
	check(colony.save_store.validate(migrated) == "" and migrated.people[0].destination == home and migrated.people[0].path.back() == home, "Legacy outside destination migrates indoors")
	check(colony.save_store.restore(snapshot).ok, "Restore modular layout")
	check(colony.habitat.walkable(hall) and not colony.free_cell(hall) and colony.habitat.is_room(hall), "Both navigation grids restored")
	check(colony.habitat.route(command, home).size() == 3, "Connected route restored")
	print("HABITAT: ", failures, " failures")
	quit(0 if failures == 0 else 1)
