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
	check(colony.sidebar.get_tab_count() == 3, "Three sidebar pages")
	for page in colony.sidebar.get_children():
		check(page is ScrollContainer, "Scrollable sidebar page")
	var visible_count = 0
	for kind in colony.build_buttons:
		if colony.build_buttons[kind].visible:
			visible_count += 1
	check(visible_count == 6, "Only essential construction group visible")
	colony.show_build_category(2)
	check(colony.build_buttons["landing_pad"].visible and not colony.build_buttons["home"].visible, "Switch build category")
	colony.show_build_category(0)
	colony.stocks.metal = 3.0
	colony.refresh_ui()
	check(colony.build_buttons["mine"].disabled and colony.build_problem(Vector2i(3, 1), "mine").contains("Faltam"), "Affordability and specific error")
	for u in colony.units:
		colony.labor.idle(u)
	var worker = colony.units[0]
	check(colony.labor.emergency_mine(worker), "Emergency mining assigned without machinery")
	if worker.task != "hand_mine":
		quit(1)
		return
	check(not colony.labor.emergency_mine(colony.units[1]), "Only one emergency miner")
	var site = worker.site
	var reserve = float(colony.deposits[site].amount)
	var saved = colony.save_store.snapshot()
	check(colony.save_store.validate(saved) == "", "Manual mining route saves")
	colony.walk_units(50.0)
	colony.labor.tick(worker, 0.0)
	check(worker.task == "deliver" and worker.cargo_amount == 2.0 and colony.stocks.metal == 3.0, "Manual mining produces cargo without electrical power")
	check(colony.deposits[site].amount == reserve - 2.0, "Finite deposit conservation")
	colony.walk_units(50.0)
	colony.labor.tick(worker, 0.0)
	check(colony.stocks.metal == 5.0, "Credit metal only on delivery")
	var legacy = colony.save_store.snapshot()
	legacy.version = 13
	check(colony.save_store.validate(colony.save_store.upgrade_legacy(legacy)) == "", "0.17 migration")
	print("INTERFACE: ", failures, " failures")
	quit(0 if failures == 0 else 1)
