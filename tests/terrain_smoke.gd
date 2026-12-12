extends SceneTree
const Terrain = preload("res://scripts/planet_terrain.gd")
var failures = 0

func _initialize():
	call_deferred("run")

func check(condition: bool, detail: String):
	if not condition:
		failures += 1
		printerr("FAIL: " + detail)

func run():
	var terrain = Terrain.new()
	terrain.generate(73, true)
	var heights = terrain.values.duplicate()
	terrain.generate(73, true)
	check(terrain.values == heights, "Deterministic terrain from seed")
	terrain.generate(74, true)
	check(terrain.values != heights, "Seeds produce different terrain")
	terrain.generate(0, true)
	check(absf(terrain.height_at(0, 0)) < 0.001, "Landing plateau")
	check(terrain.height_at(39, 0) < -2.0 and terrain.height_at(-39, 0) > 2.0, "Real basin and hill within playable area")
	check(terrain.level_site(Vector3.ZERO, 4.0), "Initial construction is level")
	var sloped = false
	for x in range(-12, 13):
		for z in range(-12, 13):
			if not terrain.level_site(Vector3(x * 4.0, 0, z * 4.0), 4.0):
				sloped = true
	check(sloped, "Steep sites excluded from building")
	var origin = Vector3(-40, 28, -12)
	var dir = Vector3(0.2, -1.0, 0.25).normalized()
	var hit = terrain.pick(origin, dir)
	check(absf(hit.y - terrain.height_at(hit.x, hit.z)) < 0.001 and (hit - origin).normalized().dot(dir) > 0.9999, "Mouse ray intersects relief")
	var colony = load("res://main.tscn").instantiate()
	root.add_child(colony)
	colony.set_process(false)
	colony.autosave_enabled = false
	colony.set_speed(0.0)
	var rng_state = colony.rng.state
	var original = colony.planet_terrain.values.duplicate()
	colony.planet_terrain.generate(colony.seed_value, colony.relief_enabled)
	check(colony.rng.state == rng_state and colony.planet_terrain.values == original, "Relief uses no gameplay RNG")
	var u = colony.units[0]
	colony.labor.idle(u)
	# Test a short slope route independently of reservations and other actors.
	var start = Vector2i(8, 8)
	var dest = Vector2i(9, 8)
	u.node.position = colony.position_of(start)
	u.path = [dest]
	colony.walk_units(0.2)
	check(absf(u.node.position.y - colony.ground_height(u.node.position.x, u.node.position.z)) < 0.001, "Walking follows surface between cells")
	colony.walk_units(2.0)
	check(u.path.is_empty() and u.node.position.is_equal_approx(colony.position_of(dest)), "Actor reaches elevated destination")
	colony.labor.idle(u)
	var a = colony.fauna[0]
	var offset = float(colony.ecology.SPECIES[a.species].height)
	a.node.position = colony.position_of(start) + Vector3(0, offset, 0)
	colony.ecology.route(a, dest)
	colony.ecology.move(0.2)
	check(absf(a.node.position.y - colony.ground_height(a.node.position.x, a.node.position.z) - offset) < 0.001, "Fauna follows terrain with flight offset")
	var before = colony.save_store.snapshot()
	check(colony.save_store.restore(before).ok, "Relief save restores")
	check(colony.relief_enabled and colony.planet_terrain.values == original, "Same terrain on reload")
	var legacy = before.duplicate(true)
	legacy.version = 15
	legacy.erase("relief")
	var migrated = colony.save_store.upgrade_legacy(legacy)
	check(not migrated.relief and colony.save_store.validate(migrated) == "", "Legacy saves preserve original flat map")
	terrain.generate(0, false)
	check(absf(terrain.height_at(39, 0)) < 0.001 and terrain.height_at(70, 0) > 1.0, "Legacy map stays flat with distant hills")
	print("TERRAIN: ", failures, " failures")
	quit(0 if failures == 0 else 1)
