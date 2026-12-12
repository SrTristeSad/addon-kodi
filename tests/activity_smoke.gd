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
	var site = Vector2i(0, -2)
	for u in colony.units:
		colony.labor.idle(u)
		u.node.position = colony.position_of(Vector2i.ZERO)
	var worker = colony.units[0]
	var access = colony.labor.access(site, Vector2i.ZERO)
	if access.is_empty():
		printerr("FAIL: Water machine reachable")
		quit(1)
		return
	var activity = colony.activity
	activity.add_site(site, true)
	activity.add_site(site, true)
	check(activity.indicators.size() == 1, "No duplicate effects")
	check(activity.state_at(site) == "idle", "Unstaffed machine is idle")
	colony.labor.route_to(worker, "work", "Extrair agua", access.dest, site)
	check(activity.state_at(site) == "idle", "Walking operator does not activate machine")
	worker.path.clear()
	worker.node.position = colony.position_of(access.dest)
	activity.update(0.1)
	check(activity.state_at(site) == "active" and activity.indicators[site].effect.visible, "Arrived operator activates effect")
	check(colony.labor.animation(worker) == "interact-right", "Water work animation")
	var before = colony.save_store.snapshot()
	activity.update(0.3)
	activity.set_enabled(false)
	check(not activity.indicators[site].node.visible, "Effects can be disabled")
	check(colony.save_store.snapshot() == before, "Visual update does not change simulation state or RNG")
	activity.set_enabled(true)
	colony.power = 0
	activity.update(0.0)
	check(activity.state_at(site) == "off" and not activity.indicators[site].effect.visible, "No power disables working effect")
	worker.task = "hand_mine"
	check(colony.labor.animation(worker) == "attack-melee-right", "Distinct mining animation")
	worker.task = "evacuate"
	worker.path.append(Vector2i.ZERO)
	check(colony.labor.animation(worker) == "sprint", "Evacuation has distinct movement animation")
	check(colony.save_store.restore(before).ok, "Saved state restores")
	check(activity.indicators.is_empty(), "Old effects cleared when world rebuilds headlessly")
	activity.create_weather(true)
	activity.update(0.0)
	check(not activity.dust.visible, "Clear weather hides dust")
	var storm_day = 6 + posmod(colony.seed_value, 3)
	colony.hour = storm_day * 24 + 16
	activity.update(0.1)
	check(activity.dust.visible, "Storm weather shows dust")
	activity.set_enabled(false)
	check(not activity.dust.visible, "Weather respects effects toggle")
	print("ACTIVITY: ", failures, " failures")
	quit(0 if failures == 0 else 1)
