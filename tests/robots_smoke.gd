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
	var fleet = colony.robots
	var dock = Vector2i(1, 0)
	for u in colony.units:
		colony.labor.idle(u)
		u.node.position = colony.position_of(Vector2i.ZERO)
	check(not colony.can_build(dock, "robot_dock"), "Robot station requires industrial research")
	colony.technology.state.progress.fabrication = 12.0
	colony.stocks.metal = 100.0
	colony.stocks.components = 12.0
	check(colony.can_build(dock, "robot_dock"), "Unlocked station has accessible tile")
	colony.place_building(dock, "robot_dock")
	check(is_equal_approx(colony.stocks.metal, 78.0), "Station construction cost")
	var people = colony.units.size()
	check(fleet.assemble(dock), "Assembly succeeds with stock and energy")
	check(is_equal_approx(colony.stocks.metal, 66.0) and is_equal_approx(colony.stocks.components, 8.0), "Robot assembly consumes exact inputs")
	if fleet.actors.is_empty():
		quit(1)
		return
	var robot = fleet.actors[0]
	check(colony.units.size() == people and not colony.population.records.has(robot.id), "Robot does not enter human genealogy")
	# Isolate the scheduler from human workers and test real cargo delivery.
	colony.labor.idle(robot)
	var water = colony.labor.access(Vector2i(0, -2), colony.cell_of(robot.node.position))
	check(not water.is_empty(), "Water station is reachable")
	if water.is_empty():
		quit(1)
		return
	colony.stocks.water = 1.0
	robot.node.position = colony.position_of(water.dest)
	colony.labor.route_to(robot, "work", "Extrair água", water.dest, water.site)
	check(colony.labor.reserved(water.site, "work") == 1, "Robots and humans share machine reservation")
	var water_before = float(colony.stocks.water)
	fleet.tick(1.0)
	check(robot.cargo_kind == "water" and robot.cargo_amount > 0 and is_equal_approx(colony.stocks.water, water_before), "Production enters robot cargo before stock")
	var carried = float(robot.cargo_amount)
	check(colony.labor.deliver(robot), "Robot routes to stockpile")
	var travel_battery = float(robot.battery)
	colony.walk_units(20.0)
	check(robot.battery < travel_battery, "Movement consumes battery")
	fleet.tick(1.0)
	check(is_equal_approx(colony.stocks.water, water_before + carried) and robot.cargo_amount == 0.0, "Robot delivery conserves cargo")
	robot.battery = 35.0
	robot.health = 50.0
	fleet.choose(robot)
	check(robot.task == "charge", "Low battery and wear prioritize station")
	colony.walk_units(20.0)
	var battery = float(robot.battery)
	var metal = float(colony.stocks.metal)
	var oxygen = float(colony.stocks.oxygen)
	fleet.tick(0.0)
	check(is_equal_approx(robot.battery, battery) and is_equal_approx(colony.stocks.metal, metal), "No charge or repair without power")
	fleet.tick(1.0)
	check(robot.battery > battery and robot.health == 75.0 and is_equal_approx(colony.stocks.metal, metal - 2.0), "Recharge and paid maintenance")
	check(is_equal_approx(colony.stocks.oxygen, oxygen), "Robots do not consume oxygen")
	check(fleet.assemble(dock) and not fleet.assemble(dock), "Two robots maximum per station")
	robot.battery = 0.0
	fleet.tick(1.0)
	var components = float(colony.stocks.components)
	check(fleet.rescue(robot) and robot.battery == 45.0 and is_equal_approx(colony.stocks.components, components - 1.0), "Paid emergency battery restores immobilized robot")
	var snapshot = colony.save_store.snapshot()
	check(colony.save_store.validate(snapshot) == "", "Robot snapshot validates")
	var invalid = snapshot.duplicate(true)
	invalid.robots[0].battery = 101.0
	check(colony.save_store.validate(invalid) != "", "Invalid battery rejected")
	var id = robot.id
	var old_battery = float(robot.battery)
	check(colony.save_store.restore(snapshot).ok, "Robot snapshot restores")
	check(fleet.actors.size() == 2 and fleet.find(id).get("battery", -1) == old_battery and colony.units.size() == people, "Restored robots preserve battery and population separation")
	print("ROBOTS: ", failures, " failures")
	quit(0 if failures == 0 else 1)
