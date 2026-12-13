extends SceneTree
var failures = 0
func _initialize():
	call_deferred("run")
func check(condition: bool, detail: String):
	if not condition:
		failures += 1
		printerr("FAIL: " + detail)
func run():
	var c = load("res://main.tscn").instantiate()
	root.add_child(c)
	c.set_process(false)
	c.autosave_enabled = false
	c.set_speed(0)
	check(c.construction.team_capacity() == 1, "Starting team limit")
	c.spawn_human(Vector2i(-1, -1), false, false, [])
	for u in c.units:
		c.labor.idle(u)
		u.node.position = c.position_of(Vector2i.ZERO)
	check(c.construction.team_capacity() == 2, "Six adults allow two builders")
	var low = Vector2i(-1, -1)
	var high = Vector2i(1, 1)
	var before = float(c.stocks.metal)
	if not c.construction.enqueue(low, "solar") or not c.construction.enqueue(high, "home"):
		check(false, "Two valid orders")
		quit(1)
		return
	check(c.construction.set_priority(low, 0) and c.construction.set_priority(high, 2), "Priorities configurable")
	var a = c.units[0]
	var b = c.units[1]
	var third = c.units[2]
	var aid = a.id
	var bid = b.id
	check(c.construction.request(a) and a.site == high, "Higher priority chosen first")
	check(c.construction.request(b) and b.site == high, "Two distinct material batches")
	check(not c.construction.request(third), "Team limit respected")
	c.labor.idle(b)
	check(c.construction.request(b) and b.site == high, "Interrupted reservation released")
	c.walk_units(10.0)
	c.labor.tick(a, 1.0)
	c.labor.tick(b, 1.0)
	check(a.task == "build_deliver" and b.task == "build_deliver", "Both builders carry materials")
	check(is_instance_valid(a.cargo_node) and a.cargo_node.visible, "Construction crate visible")
	var snapshot = c.save_store.snapshot()
	check(c.save_store.validate(snapshot) == "", "Concurrent delivery save valid")
	var legacy = snapshot.duplicate(true)
	legacy.version = 19
	for order in legacy.construction.values():
		order.erase("priority")
	check(c.save_store.upgrade_legacy(legacy).construction[high].priority == 1, "Old orders default to normal priority")
	var invalid = snapshot.duplicate(true)
	invalid.construction[high].priority = 99
	check(c.save_store.validate(invalid) != "", "Invalid priority rejected")
	if not c.save_store.restore(snapshot).ok:
		check(false, "Restore concurrent delivery")
		quit(1)
		return
	a = c.population.alive(aid)
	b = c.population.alive(bid)
	check(c.construction.orders[high].priority == 2 and c.construction.active_count(high) == 2, "Priority and workers restored")
	check(is_instance_valid(a.cargo_node) and a.cargo_node.visible, "Crate reconstructed")
	c.walk_units(10.0)
	c.labor.tick(a, 1.0)
	check(c.construction.orders[high].delivered == 12 and a.site != high, "Last batch not reserved twice")
	c.labor.tick(b, 1.0)
	check(c.construction.orders[high].delivered == 16, "Only required materials delivered")
	for u in c.units:
		c.labor.idle(u)
	check(c.construction.request(a) and c.construction.request(b), "Two workers assemble")
	check(a.site == high and b.site == high and a.task == "construct" and b.task == "construct", "Joint assembly")
	check(not a.cargo_node.visible and not b.cargo_node.visible, "Crates hidden after delivery")
	c.walk_units(10.0)
	c.labor.tick(a, 1.0)
	c.labor.tick(b, 1.0)
	check(c.construction.orders[high].hours == 2, "Two worker-hours in one simulation hour")
	c.labor.tick(a, 1.0)
	check(c.buildings.has(high) and not c.construction.orders.has(high) and c.construction.active_count(high) == 0, "Finish releases entire team")
	check(c.save_store.validate(c.save_store.snapshot()) == "", "No orphaned construction task after completion")
	check(c.construction.cancel(low) and c.stocks.metal == before - 16, "Refund only cancelled order")
	print("CONSTRUCTION TEAM: ", failures, " failures")
	quit(0 if failures == 0 else 1)
