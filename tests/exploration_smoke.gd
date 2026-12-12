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
	var labor = colony.labor
	var site = Vector2i(1, 0)
	for u in colony.units:
		labor.idle(u)
		u.node.position = colony.position_of(Vector2i.ZERO)
	check(not colony.can_build(site, "expedition"), "Industrial research required")
	colony.technology.state.progress.fabrication = 12.0
	colony.stocks.metal = 200.0
	colony.stocks.components = 12.0
	check(colony.can_build(site, "expedition"), "Station accessible")
	colony.place_building(site, "expedition")
	check(colony.stocks.metal == 178.0, "Station construction costs metal")
	check(ex.assemble() and not ex.assemble(), "One rover assembled")
	check(colony.stocks.metal == 166.0 and colony.stocks.components == 9.0, "Assembly consumes inputs once")
	check(not ex.launch("basalt", "haul") and not ex.launch("basalt", "outpost"), "Survey prerequisites")
	check(ex.launch("basalt", "survey") and not ex.launch("ice", "survey"), "One mission at a time")
	check(colony.stocks.metal == 164.0, "Survey consumes supplies")
	var worker = colony.units[0]
	worker.preference = "expedition"
	worker.food = 100.0
	worker.water = 100.0
	worker.rest = 100.0
	labor.idle(worker)
	ex.work(worker, 1.0)
	check(ex.state.mission.progress == 0.0, "Unstaffed station cannot progress")
	var route = labor.access(site, Vector2i.ZERO)
	if route.is_empty():
		quit(1)
		return
	labor.route_to(worker, "work", "Controle", route.dest, site)
	ex.work(worker, 1.0)
	check(ex.state.mission.progress == 0.0, "No progress in transit")
	colony.walk_units(20.0)
	check(labor.arrived(worker) and colony.environment.is_sheltered(worker), "Operator reaches pressurized station")
	ex.work(worker, 0.0)
	check(ex.state.mission.progress == 0.0, "No progress without energy")
	var start_hour = colony.hour
	colony.hour = (6 + posmod(colony.seed_value, 3)) * 24 + 16
	ex.work(worker, 1.0)
	check(ex.state.mission.progress == 0.0, "Storm pauses rover")
	colony.hour = start_hour
	labor.work(worker, 1.0)
	check(ex.state.mission.progress == 1.0, "Labor scheduler advances expedition")
	var saved = colony.save_store.snapshot()
	check(colony.save_store.validate(saved) == "", "Active expedition snapshot valid")
	var invalid = saved.duplicate(true)
	invalid.exploration.regions.basalt.metal = 10000
	check(colony.save_store.validate(invalid) != "", "Impossible reserve rejected")
	var id = worker.id
	check(colony.save_store.restore(saved).ok, "Active expedition reloads")
	worker = colony.population.alive(id)
	check(ex.state.mission.progress == 1.0 and worker.preference == "expedition", "Progress and operator preference preserved")
	for i in range(5):
		ex.work(worker, 1.0)
	check(ex.state.regions.basalt.surveyed and ex.state.mission.is_empty(), "Survey finishes")
	check(ex.launch("basalt", "outpost"), "Survey enables remote outpost")
	check(colony.stocks.metal == 148.0 and colony.stocks.components == 7.0, "Remote construction cost")
	for i in range(10):
		ex.work(worker, 1.0)
	check(ex.state.regions.basalt.outpost, "Remote outpost established")
	var before = float(colony.stocks.metal)
	check(ex.launch("basalt", "haul"), "Outpost enables transport")
	for i in range(6):
		ex.work(worker, 1.0)
	check(ex.state.regions.basalt.metal == 120 and colony.stocks.metal == before + 18.0, "Cargo conserved; two metal expedition cost")
	check(ex.state.completed == 3 and ex.state.mission.is_empty(), "Mission count")
	var old = saved.duplicate(true)
	old.version = 9
	old.erase("exploration")
	old.buildings.erase(site)
	old.people[0].guard_gear = true
	old.people[0].guard_xp = 6.0
	var migrated = colony.save_store.upgrade_legacy(old)
	check(not migrated.exploration.rover and migrated.people[0].guard_gear and migrated.people[0].guard_xp == 6.0, "Version 9 migration preserves guard training")
	print("EXPLORATION: ", failures, " failures")
	quit(0 if failures == 0 else 1)
