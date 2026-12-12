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
	var ex = colony.exploration
	var bases = colony.settlements
	for u in colony.units:
		colony.labor.idle(u)
		u.node.position = colony.position_of(Vector2i.ZERO)
	colony.technology.state.progress.fabrication = 12.0
	colony.stocks.metal = 200.0
	colony.stocks.components = 10.0
	var site = Vector2i(1, 0)
	colony.place_building(site, "expedition")
	if not ex.assemble():
		check(false, "Rover assembled")
		quit(1)
		return
	ex.state.regions.ice.surveyed = true
	ex.state.regions.ice.outpost = true
	var worker = colony.units[0]
	var migrant = colony.units[1]
	var migrant_id = migrant.id
	var record = colony.population.records[migrant_id].duplicate(true)
	var before = colony.stocks.duplicate(true)
	check(not bases.transfer("ice", migrant), "Housing required")
	check(ex.launch("ice", "supply"), "Supply expedition launched")
	check(colony.stocks.metal == before.metal - 10 and colony.stocks.food == before.food - 4 and bases.state.ice.stocks.metal == 0, "Cargo charged exactly once at launch")
	var route = colony.labor.access(site, Vector2i.ZERO)
	if route.is_empty():
		quit(1)
		return
	colony.labor.route_to(worker, "work", "Control", route.dest, site)
	colony.walk_units(20.0)
	for i in range(10):
		ex.work(worker, 1.0)
	check(bases.state.ice.stocks.metal == 8 and bases.state.ice.stocks.oxygen == 4 and ex.state.mission.is_empty(), "Supply delivered at completion")
	check(bases.build("ice", "home"), "Local home consumes delivered metal")
	check(bases.state.ice.stocks.metal == 0 and bases.capacity("ice") == 2, "Home cost and capacity")
	check(bases.transfer("ice", migrant), "Adult transferred")
	check(colony.units.size() == 4 and bases.members("ice").size() == 1 and not migrant.node.visible, "No duplication in main colony")
	check(colony.population.records[migrant_id] == record and colony.population.alive(migrant_id).region == "ice", "Identity retained")
	var local = bases.state.ice.stocks
	migrant.food = 40.0
	var food = float(colony.stocks.food)
	bases.tick()
	check(local.food == 2 and colony.stocks.food == food and local.oxygen < 4, "Regional needs use only regional stock")
	var saved = colony.save_store.snapshot()
	check(colony.save_store.validate(saved) == "", "Regional snapshot valid")
	var invalid = saved.duplicate(true)
	invalid.settlements.ice.home = 0
	check(colony.save_store.validate(invalid) != "", "Invalid housing rejected")
	check(colony.save_store.restore(saved).ok, "Regional snapshot restored")
	check(colony.units.size() == 4 and bases.members("ice").size() == 1, "Residents restored separately")
	migrant = colony.population.alive(migrant_id)
	check(bases.return_home(migrant), "Return with housing available")
	check(colony.units.size() == 5 and bases.residents.is_empty() and migrant.node.visible, "Return restores local actor")
	var legacy = colony.save_store.snapshot()
	legacy.version = 11
	legacy.erase("settlements")
	for u in legacy.people:
		u.erase("region")
	check(colony.save_store.validate(colony.save_store.upgrade_legacy(legacy)) == "", "Version 11 migration")
	print("SETTLEMENT: ", failures, " failures")
	quit(0 if failures == 0 else 1)
