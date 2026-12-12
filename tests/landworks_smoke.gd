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
	colony.show_build_category(3)
	check(colony.land_buttons["road"].visible and not colony.build_buttons["mine"].visible, "Separate terrain toolbar")
	var works = colony.landworks
	var before = colony.stocks.metal
	check(not works.execute(Vector2i.ZERO, "road") and colony.stocks.metal == before, "Occupied cell rejects road without charge")
	# Deterministically search for a clear sloped tile, including all affected neighbours.
	var pad = Vector2i(999, 999)
	for x in range(-12, 13):
		for z in range(-12, 13):
			var p = Vector2i(x, z)
			if not colony.planet_terrain.level_site(colony.position_of(p), colony.CELL) and works.problem(p, "grade") == "":
				pad = p
				break
		if pad.x != 999:
			break
	check(pad.x != 999, "Clear sloped site exists")
	if pad.x == 999:
		quit(1)
		return
	var random_state = colony.rng.state
	check(works.execute(pad, "grade") and colony.stocks.metal == before - 4.0, "Grading costs exactly four metal")
	check(colony.planet_terrain.level_site(colony.position_of(pad), colony.CELL) and colony.position_of(pad).y == 0.0, "Real level construction pad")
	check(not works.execute(pad, "grade") and colony.stocks.metal == before - 4.0, "No duplicate charge")
	check(colony.rng.state == random_state, "Earthworks consume no simulation RNG")
	# These inner cells are reserved from initial terrain/vegetation scattering.
	var a = Vector2i(-1, 1)
	var b = Vector2i(0, 1)
	check(works.execute(a, "road") and works.execute(b, "road"), "Adjacent roads constructed")
	check(colony.stocks.metal == before - 8.0 and colony.habitat.walkable(a) and colony.habitat.walkable(b), "Roads cost metal and remain walkable")
	check(not colony.can_build(a, "solar"), "Buildings cannot overlap roads")
	var u = colony.units[0]
	colony.labor.idle(u)
	u.node.position = colony.position_of(a)
	u.path = [b]
	colony.walk_units(0.25)
	check(is_equal_approx(u.node.position.distance_to(colony.position_of(a)), 2.08), "Road movement is 30 percent faster")
	colony.labor.idle(u)
	var original = colony.planet_terrain.values.duplicate()
	var saved = colony.save_store.snapshot()
	check(colony.save_store.validate(saved) == "", "Infrastructure snapshot valid")
	var invalid = saved.duplicate(true)
	invalid.landworks.roads[Vector2i.ZERO] = true
	check(colony.save_store.validate(invalid) != "", "Overlapping saved road rejected")
	check(colony.save_store.restore(saved).ok, "Infrastructure save restores")
	check(colony.planet_terrain.values == original and works.graded.has(pad) and works.roads.has(a) and works.road_nodes.has(b), "Heightfield and road meshes reconstructed")
	check(works.execute(a, "remove_road") and not works.roads.has(a) and not works.road_nodes.has(a), "Road removal does not leave a mesh")
	check(colony.stocks.metal == before - 8.0, "Removal neither charges nor creates metal")
	var legacy = saved.duplicate(true)
	legacy.version = 16
	legacy.erase("landworks")
	var migrated = colony.save_store.upgrade_legacy(legacy)
	check(migrated.landworks.roads.is_empty() and migrated.landworks.graded.is_empty() and colony.save_store.validate(migrated) == "", "Old saves gain empty landworks")
	print("LANDWORKS: ", failures, " failures")
	quit(0 if failures == 0 else 1)
