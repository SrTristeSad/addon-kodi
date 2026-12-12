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
	var u = colony.units[0]
	colony.labor.idle(u)
	u.node.position = colony.position_of(Vector2i(0, -1))
	colony.environment.sync_visual(u, true)
	var suit = u.node.get_node_or_null("EVA")
	var casual = u.node.get_node_or_null("BodyVisual")
	check(is_instance_valid(suit) and is_instance_valid(casual), "EVA and casual visuals exist")
	if not is_instance_valid(suit) or not is_instance_valid(casual):
		quit(1)
		return
	check(suit.visible and not casual.visible, "Outdoor colonist wears suit")
	u.node.position = colony.position_of(Vector2i.ZERO)
	colony.environment.sync_visual(u, true)
	check(not suit.visible and casual.visible, "Pressurized room restores casual clothes")
	colony.stocks.oxygen = 0.0
	colony.environment.sync_visual(u, true)
	check(suit.visible and not casual.visible, "Oxygen failure restores suit")
	check(u.node.get_node("EVA") == suit, "No duplicate suits on repeated switching")
	check(colony.world.has_node("ContinuousTerrain"), "Continuous terrain generated")
	check(colony.FEMALE_VARIANTS.size() == 6 and colony.MALE_VARIANTS.size() == 7, "All civilian variants available")
	check(colony.BUILD["school"][2] != colony.BUILD["core"][2] and colony.BUILD["clinic"][2] != colony.BUILD["farm"][2], "Distinct building models")
	var old = colony.save_store.snapshot()
	old.version = 14
	check(colony.save_store.validate(colony.save_store.upgrade_legacy(old)) == "", "0.18 save migration")
	print("VISUAL: ", failures, " failures")
	quit(0 if failures == 0 else 1)
