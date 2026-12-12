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
	var view = colony.region_view
	check(not view.enter("ice") and not view.enter("unknown"), "Only surveyed regions accessible")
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
	colony.camera_pivot.position = Vector3(8, 0, -4)
	colony.camera.size = 29.0
	var before = colony.save_store.snapshot()
	check(view.enter("ice"), "Enter regional scene")
	check(not colony.world.visible and view.scene.visible and view.post.visible, "Independent scene and visible outpost")
	check(colony.rng.state == before.rng_state and colony.stocks == before.stocks, "Viewing does not consume resources or simulation RNG")
	check(view.markers.water.size() == 8, "Water markers reflect reserve")
	colony.camera.size = 50.0
	check(colony.save_store.snapshot().camera == before.camera, "Save uses main colony camera")
	var metal = float(colony.stocks.metal)
	var water = float(colony.stocks.water)
	check(ex.launch("ice", "haul_water"), "Water-priority expedition")
	var operator = colony.units[0]
	var route = colony.labor.access(site, Vector2i.ZERO)
	if route.is_empty():
		quit(1)
		return
	colony.labor.route_to(operator, "work", "Controle", route.dest, site)
	colony.walk_units(20.0)
	ex.work(operator, 1.0)
	view.update_rover(0.0, true)
	var first = view.rover.position
	for i in range(4):
		ex.work(operator, 1.0)
	view.update_rover(0.0, true)
	check(view.rover.visible and view.rover.position.x > first.x, "Rover display follows mission progress")
	for i in range(5):
		ex.work(operator, 1.0)
	view.refresh()
	check(ex.state.regions.ice.water == 140 and ex.state.regions.ice.metal == 40, "Water chosen before metal")
	check(colony.stocks.water == water + 20.0 and colony.stocks.metal == metal - 2.0, "Transport conserves both stocks")
	check(not view.markers.water[7].visible, "Depleted marker hidden")
	var saved = colony.save_store.snapshot()
	var old = saved.duplicate(true)
	old.version = 10
	check(colony.save_store.upgrade_legacy(old).exploration == saved.exploration, "Legacy exploration preserved")
	view.leave()
	check(colony.world.visible and view.active == "" and colony.camera.size == 29.0, "Exit restores colony camera and scene")
	check(view.enter("ice"), "Revisit region")
	var invalid = saved.duplicate(true)
	invalid.version = 999
	check(not colony.save_store.restore(invalid).ok and view.active == "ice", "Invalid save does not close current scene")
	check(colony.save_store.restore(saved).ok and view.active == "" and colony.world.visible, "Valid load returns to colony safely")
	check(ex.state.regions.ice.water == 140 and colony.camera.size == 29.0, "Reserve and camera restored")
	print("REGION VIEW: ", failures, " failures")
	quit(0 if failures == 0 else 1)
