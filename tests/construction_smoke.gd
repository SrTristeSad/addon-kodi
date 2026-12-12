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
	for u in c.units:
		c.labor.idle(u)
		u.node.position = c.position_of(Vector2i.ZERO)
	var site = Vector2i(1, 1)
	var u = c.units[0]
	var id = u.id
	var before = float(c.stocks.metal)
	check(c.construction.enqueue(site, "home"), "Order accepted")
	check(not c.buildings.has(site) and c.count_kind("home") == 1 and c.stocks.metal == before - 16, "Materials escrowed; no functional building")
	check(not c.free_cell(site) and not c.construction.enqueue(site, "home"), "Reserved cell prevents overlapping orders")
	if not c.construction.orders.has(site):
		quit(1)
		return
	check(c.construction.request(u), "Worker requests pickup")
	check(not c.construction.request(c.units[1]), "One active builder")
	c.walk_units(10.0)
	c.labor.tick(u, 1.0)
	check(u.task == "build_deliver" and c.construction.orders[site].delivered == 0, "Pickup does not deliver instantly")
	var snapshot = c.save_store.snapshot()
	check(c.save_store.validate(snapshot) == "", "In-flight construction save valid")
	var corrupt = snapshot.duplicate(true)
	corrupt.construction[site].delivered = 999
	check(c.save_store.validate(corrupt) != "", "Excess delivery rejected")
	check(c.save_store.restore(snapshot).ok, "Restore active construction")
	u = c.population.alive(id)
	c.walk_units(10.0)
	c.labor.tick(u, 1.0)
	check(c.construction.orders[site].delivered == 12, "First batch delivered")
	for i in range(12):
		if not c.construction.orders.has(site):
			break
		c.walk_units(10.0)
		c.labor.tick(u, 1.0)
	check(c.buildings.has(site) and c.count_kind("home") == 2 and not c.construction.orders.has(site), "Building completed by worker")
	check(c.stocks.metal == before - 16, "No duplicate charge")
	for actor in c.units:
		c.labor.idle(actor)
		actor.node.position = c.position_of(Vector2i.ZERO)
	var cancel_site = Vector2i(-1, -1)
	check(c.construction.enqueue(cancel_site, "solar"), "Second order")
	check(c.construction.cancel(cancel_site) and c.free_cell(cancel_site) and c.stocks.metal == before - 16, "Cancellation refunds and frees tile")
	var legacy = c.save_store.snapshot()
	legacy.version = 18
	legacy.erase("construction")
	check(c.save_store.upgrade_legacy(legacy).construction.is_empty(), "Legacy migration")
	print("CONSTRUCTION: ", failures, " failures")
	quit(0 if failures == 0 else 1)
