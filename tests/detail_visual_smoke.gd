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
	var details = colony.detail_visual
	var u = colony.units[0]
	for person in colony.units:
		colony.labor.idle(person)
		person.node.position = colony.position_of(Vector2i.ZERO)
	colony.environment.sync_visual(u, true)
	var body = u.node.get_node("BodyVisual")
	# CI does not ship the CC0 asset archives. Exercise the actual BoneAttachment3D
	# path using an artificial rig, not only the geometry fallback.
	var synthetic = Node3D.new()
	u.node.add_child(synthetic)
	var skeleton = Skeleton3D.new()
	synthetic.add_child(skeleton)
	skeleton.add_bone("arm-right")
	skeleton.set_bone_rest(0, Transform3D.IDENTITY)
	details.sync_rig(u, synthetic, "pickaxe", false)
	check(synthetic.has_meta("work_prop"), "Mining equips a tool")
	if not synthetic.has_meta("work_prop"):
		quit(1)
		return
	var socket = synthetic.get_meta("work_prop")
	check(socket is BoneAttachment3D and socket.bone_idx == 0, "Tool socket attached to animated right arm")
	check(socket.get_child_count() == 1 and socket.get_meta("kind") == "pickaxe", "Complete pickaxe attached")
	details.sync_rig(u, synthetic, "pickaxe", false)
	check(synthetic.get_meta("work_prop") == socket, "Repeated updates do not duplicate tools")
	synthetic.free()
	u.task = "hand_mine"
	details.sync_actor(u, true)
	check(body.has_meta("work_prop"), "Civilian tool visible")
	u.node.position = colony.position_of(Vector2i(0, -1))
	colony.environment.sync_visual(u, true)
	details.sync_actor(u, true)
	var eva = u.node.get_node("EVA")
	check(not body.has_meta("work_prop") and eva.has_meta("work_prop"), "Tool follows suit change")
	colony.labor.idle(u)
	details.sync_actor(u, true)
	check(not eva.has_meta("work_prop"), "Idle colonists put tools away")
	var site = Vector2i(0, -2)
	var access = colony.labor.access(site, colony.cell_of(u.node.position))
	if access.is_empty():
		printerr("FAIL: water access")
		quit(1)
		return
	colony.labor.route_to(u, "work", "Water", access.dest, site)
	u.path.clear()
	u.node.position = colony.position_of(access.dest)
	details.add_site(site, true)
	details.add_site(site, true)
	check(details.sites.size() == 1, "No duplicate infrastructure details")
	var data = details.sites[site]
	colony.hour = 22
	colony.power = 10
	var before = colony.save_store.snapshot()
	details.update(0.2, true)
	check(data.light.visible and data.material.emission_energy_multiplier > 0.0, "Powered night lights")
	var old_angle = data.mechanism.rotation.y
	details.update(0.3, true)
	check(not is_equal_approx(data.mechanism.rotation.y, old_angle), "Active equipment rotates")
	check(colony.save_store.snapshot() == before, "Presentation leaves simulation state and RNG untouched")
	colony.power = 0
	details.update(0.3, true)
	check(not data.light.visible, "Power outage turns lights off")
	colony.activity.set_enabled(false)
	details.update(0.0, true)
	check(not data.node.visible and not eva.has_meta("work_prop"), "Graphics toggle hides all new details")
	check(colony.save_store.restore(before).ok, "Save reload succeeds")
	check(details.sites.is_empty(), "Reload clears old presentation nodes in headless mode")
	print("DETAIL VISUAL: ", failures, " failures")
	quit(0 if failures == 0 else 1)
