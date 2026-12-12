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
	var defense = colony.defense
	var eco = colony.ecology
	var guard = colony.units[0]
	var civilian = colony.units[1]
	for u in colony.units:
		colony.labor.idle(u)
		u.node.position = colony.position_of(Vector2i.ZERO)
	for a in eco.animals.duplicate():
		eco.remove_animal(a, "test isolation")
	var post = Vector2i(1, 0)
	var turret = Vector2i(1, 1)
	check(not colony.can_build(post, "guard_post"), "Guard post requires industrial technology")
	colony.technology.state.progress.fabrication = 12.0
	colony.stocks.metal = 100.0
	colony.stocks.components = 10.0
	check(colony.can_build(post, "guard_post"), "Guard post unlocked")
	colony.place_building(post, "guard_post")
	check(colony.stocks.metal == 84.0, "Guard post construction cost")
	var access = colony.labor.access(post, Vector2i.ZERO)
	if access.is_empty():
		check(false, "Guard post accessible")
		quit(1)
		return
	guard.preference = "guard_post"
	colony.labor.route_to(guard, "work", "Defender", access.dest, post)
	colony.walk_units(20.0)
	defense.work(guard, 0.0)
	check(not guard.guard_gear and guard.guard_xp == 0.0, "No equipment or training without power")
	defense.work(guard, 1.0)
	check(guard.guard_gear and guard.guard_xp == 1.0 and colony.stocks.metal == 81.0 and colony.stocks.components == 9.0, "Equipment costs resources exactly once")
	defense.work(guard, 1.0)
	check(guard.guard_xp == 2.0 and colony.stocks.metal == 81.0, "Training does not duplicate gear cost")
	check(colony.can_build(turret, "turret"), "Turret construction unlocked")
	colony.place_building(turret, "turret")
	check(colony.buildings.get(turret, {}).get("kind", "") == "turret" and colony.stocks.metal == 57.0 and colony.stocks.components == 6.0, "Turret consumes metal and components")
	var outdoor = colony.nearest_free(Vector2i(1, -1))
	var predator = eco.spawn("predator", outdoor, true, true)
	predator.food = 10.0
	var health = float(civilian.health)
	check(not defense.hunt_human(predator) and civilian.health == health, "Sealed modules protect civilians")
	civilian.node.position = colony.position_of(outdoor)
	civilian.cargo_kind = "food"
	civilian.cargo_amount = 2.0
	check(defense.hunt_human(predator) and civilian.health == health - 14.0 and civilian.injury == 21.0, "Predator contact causes injury")
	check(defense.redirect(civilian) and civilian.task == "evacuate" and civilian.cargo_amount == 2.0, "Evacuation preserves carried resources")
	colony.walk_units(20.0)
	check(colony.environment.is_sheltered(civilian), "Civilian reaches a sealed room")
	predator.node.position = colony.position_of(outdoor)
	var metal = float(colony.stocks.metal)
	var enemy_health = float(predator.health)
	defense.tick_turrets(0.0)
	check(predator.health == enemy_health and colony.stocks.metal == metal, "No turret shot without power")
	defense.tick_turrets(1.0)
	check(predator.health == enemy_health - 30.0 and colony.stocks.metal == metal - 1.0, "Powered turret consumes one abstract ammunition unit")
	var id = predator.id
	predator.health = 15.0
	defense.work(guard, 1.0)
	check(eco.find_animal(id).is_empty() and colony.stocks.metal == metal - 2.0, "Guard defeats nearby predator and pays for shot")
	check(defense.redirect(civilian) and civilian.task != "evacuate", "Evacuation ends when danger clears")
	var state = colony.save_store.snapshot()
	check(colony.save_store.validate(state) == "", "Defense save validates")
	var invalid = state.duplicate(true)
	invalid.people[0].guard_xp = 61.0
	check(colony.save_store.validate(invalid) != "", "Invalid training rejected")
	var old = state.duplicate(true)
	old.version = 8
	old.buildings.erase(post)
	old.buildings.erase(turret)
	old.people[0].mood = 62.0
	old.people[0].skills.farm = 24.0
	for u in old.people:
		u.erase("guard_gear")
		u.erase("guard_xp")
		u.preference = "auto"
		u.task = "idle"
	var migrated = colony.save_store.upgrade_legacy(old)
	check(migrated.people[0].mood == 62.0 and migrated.people[0].skills.farm == 24.0 and not migrated.people[0].guard_gear, "Version 8 migration preserves prior society")
	var guard_id = guard.id
	check(colony.save_store.restore(state).ok, "Defense state reloads")
	var restored = colony.population.alive(guard_id)
	check(restored.get("guard_gear", false) and restored.get("guard_xp", 0.0) > 0.0 and colony.count_kind("turret") == 1, "Gear, training and turret survive reload")
	print("DEFENSE: ", failures, " failures")
	quit(0 if failures == 0 else 1)
