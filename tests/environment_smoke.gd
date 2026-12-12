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
	var env = colony.environment
	var u = colony.units[0]
	for worker in colony.units:
		colony.labor.idle(worker)
	var outside = Vector2i(3, -2)
	u.node.position = colony.position_of(outside)
	check(not env.is_sheltered(u), "Exterior is not pressurized")
	var stock = float(colony.stocks.oxygen)
	var before = float(u.suit_air)
	check(is_zero_approx(env.use_air(u)), "Full suit supports EVA")
	check(is_equal_approx(u.suit_air, before - env.BREATH) and is_equal_approx(colony.stocks.oxygen, stock), "Exterior consumes only tank air")
	u.suit_air = 1.8
	u.cargo_kind = "food"
	u.cargo_amount = 3.0
	check(env.redirect(u) and u.task == "shelter", "Low tank triggers shelter route")
	colony.walk_units(20.0)
	check(env.is_sheltered(u), "Reach pressurized access cell")
	var total = float(u.suit_air + colony.stocks.oxygen)
	check(is_zero_approx(env.use_air(u)), "Indoor support")
	check(u.suit_air > 1.8 and is_equal_approx(u.suit_air + colony.stocks.oxygen, total - env.BREATH), "Refill transfers oxygen without duplication")
	check(is_equal_approx(u.cargo_amount, 3.0), "Shelter interruption retains cargo")
	for i in range(5):
		env.use_air(u)
		env.redirect(u)
	check(is_equal_approx(u.suit_air, env.AIR_MAX) and u.task == "deliver", "Return to hauling after refill")
	var storm_day = 6 + posmod(colony.seed_value, 3)
	colony.hour = storm_day * 24 + 13
	check(env.weather() == "warning", "Storm warning")
	colony.hour = storm_day * 24 + 15
	check(env.weather() == "storm" and env.temperature() == -65 and is_equal_approx(env.solar_factor(), 0.45), "Storm temperature and solar penalty")
	u.node.position = colony.position_of(outside)
	colony.labor.idle(u)
	u.suit_air = 0.0
	u.exposure = 60.0
	check(env.use_air(u) > 5.0, "Hypoxia and storm exposure harm an exposed worker")
	check(env.redirect(u) and u.task == "shelter", "Storm refuge order")
	var snapshot = colony.save_store.snapshot()
	check(colony.save_store.validate(snapshot) == "", "Environmental save validates")
	var legacy = snapshot.duplicate(true)
	legacy.version = 2
	for person in legacy.people:
		person.erase("suit_air")
		person.erase("exposure")
		if person.task == "shelter":
			person.task = "idle"
	var migrated = colony.save_store.upgrade_legacy(legacy)
	check(colony.save_store.validate(migrated) == "" and is_equal_approx(migrated.people[0].suit_air, env.AIR_MAX), "Version 2 migration")
	var invalid = snapshot.duplicate(true)
	invalid.people[0].suit_air = -1.0
	check(colony.save_store.validate(invalid) != "", "Reject invalid tank")
	var id = int(u.id)
	check(colony.save_store.restore(snapshot).ok, "Restore environmental state")
	u = colony.population.alive(id)
	check(not u.is_empty() and is_zero_approx(u.suit_air) and is_equal_approx(u.exposure, 78.0) and u.task == "shelter" and env.weather() == "storm", "Tank, exposure, route and weather survive restore")
	print("ENVIRONMENT: ", failures, " failures")
	quit(0 if failures == 0 else 1)
