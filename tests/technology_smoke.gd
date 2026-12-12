extends SceneTree
## godot --headless --path . --script tests/technology_smoke.gd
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
	var tech = colony.technology
	var labor = colony.labor
	var worker = colony.units[0]
	for u in colony.units:
		labor.idle(u)
	var legacy = colony.save_store.snapshot()
	legacy.version = 1
	legacy.erase("technology")
	legacy.stocks.erase("components")
	legacy.labor.delivered.erase("components")
	var migrated = colony.save_store.upgrade_legacy(legacy)
	check(colony.save_store.validate(migrated) == "", "Migration of version 1")
	check(not tech.unlocked("workshop") and not tech.can_build("solar_array"), "Initial locks")
	check(not tech.select_project("solar_energy"), "Research prerequisite")
	check(tech.select_project("fabrication"), "Select industry research")
	colony.simulate_hour()
	check(is_zero_approx(tech.state.progress.fabrication), "No automatic research")
	for u in colony.units:
		labor.idle(u)
	var lab_site = Vector2i(1, 3)
	colony.place_building(lab_site, "lab", true)
	var route = labor.access(lab_site, colony.cell_of(worker.node.position))
	check(not route.is_empty(), "Lab reachable")
	if route.is_empty():
		quit(1)
		return
	worker.food = 100.0
	worker.water = 100.0
	worker.rest = 100.0
	check(labor.route_to(worker, "work", "Research", route.dest, lab_site), "Research assignment")
	if not labor.arrived(worker):
		labor.tick(worker, 1.0)
		check(is_zero_approx(tech.state.progress.fabrication), "No research in transit")
	colony.walk_units(20.0)
	check(labor.arrived(worker), "Worker reaches laboratory")
	labor.tick(worker, 0.0)
	check(is_zero_approx(tech.state.progress.fabrication), "No research without power")
	labor.tick(worker, 1.0)
	check(is_equal_approx(tech.state.progress.fabrication, 2.0), "Powered lab produces research")
	tech.cancel_project()
	check(tech.select_project("fabrication") and is_equal_approx(tech.state.progress.fabrication, 2.0), "Paused progress retained")
	# Isolate the progression logic from autonomous job scoring.
	tech.research(10.0)
	check(tech.unlocked("workshop"), "Industrial unlock")
	check(tech.select_project("solar_energy"), "Solar research available")
	tech.research(30.0)
	check(tech.completed("solar_energy") and not tech.can_build("solar_array"), "Components still required")
	tech.set_fabrication(true)
	var workshop_site = Vector2i(-1, -3)
	colony.place_building(workshop_site, "workshop", true)
	for u in colony.units:
		labor.idle(u)
	var access = labor.access(workshop_site, colony.cell_of(worker.node.position))
	check(not access.is_empty(), "Workshop reachable")
	if access.is_empty():
		quit(1)
		return
	check(labor.route_to(worker, "work", "Manufacture", access.dest, workshop_site), "Workshop assignment")
	colony.walk_units(20.0)
	var metal_before = colony.stocks.metal
	labor.tick(worker, 1.0)
	check(is_equal_approx(worker.cargo_amount, 1.5), "Worker carries manufactured components")
	check(is_equal_approx(colony.stocks.metal, metal_before - 3.0), "Metal consumed by recipe")
	check(is_zero_approx(colony.stocks.components), "Not yet credited to warehouse")
	labor.tick(worker, 1.0)
	check(worker.task == "deliver", "Components routed to command")
	colony.walk_units(20.0)
	labor.tick(worker, 1.0)
	check(is_equal_approx(colony.stocks.components, 3.0), "Delivery credits components")
	colony.stocks.components = 4.0
	check(tech.can_build("solar_array"), "Solar unlocked and affordable in components")
	var snapshot = colony.save_store.snapshot()
	check(colony.save_store.validate(snapshot) == "", "Research state validates in save")
	tech.state = tech.fresh_state()
	check(colony.save_store.restore(snapshot).ok and tech.completed("solar_energy"), "Saved research restored")
	var invalid = snapshot.duplicate(true)
	invalid.technology.progress.fabrication = 0.0
	check(colony.save_store.validate(invalid) != "", "Reject missing prerequisite")
	print("TECHNOLOGY: ", failures, " failures")
	quit(0 if failures == 0 else 1)
