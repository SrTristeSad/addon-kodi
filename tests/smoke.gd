extends SceneTree
## After importing assets: godot --headless --path . --script tests/smoke.gd
const Population = preload("res://scripts/population.gd")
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
	colony.set_speed(0)
	check(colony.units.size() == 5, "Initial population")
	check(colony.buildings.size() == 6, "Initial buildings")
	check(colony.deposits.has(Vector2i(4, 1)), "Guaranteed ore")
	check(not colony.can_build(Vector2i(0, 0), "home"), "Occupied cell")
	var site = Vector2i(3, 1)
	var metal_before = colony.stocks.metal
	colony.place_building(site, "mine")
	check(colony.buildings.has(site), "Mine construction")
	check(is_equal_approx(colony.stocks.metal, metal_before - 18), "Build cost")
	var ore = Vector2i(4, 1)
	var ore_before = float(colony.deposits[ore].amount)
	var u = colony.units[0]
	# Isolate the mining loop, with no other workers on the mine.
	for worker in colony.units:
		colony.labor.idle(worker)
	var target = colony.labor.access(site, colony.cell_of(u.node.position))
	check(not target.is_empty(), "Reachable mine")
	if target.is_empty():
		quit(1)
		return
	var initial_metal = colony.stocks.metal
	# No production during transit; work begins only at the actual access cell.
	check(colony.labor.route_to(u, "work", "Mining", target.dest, site), "Assigned mine")
	check(colony.labor.reserved(site, "work") == 1, "Exclusive reservation")
	var old_path = u.path.duplicate()
	if not old_path.is_empty():
		colony.labor.tick(u, 1.0)
		check(is_equal_approx(colony.deposits[ore].amount, ore_before), "No extraction before arrival")
	colony.walk_units(20.0)
	check(colony.labor.arrived(u), "Arrival")
	colony.labor.tick(u, 1.0)
	check(is_equal_approx(u.cargo_amount, 3.0), "First mining batch")
	check(is_equal_approx(colony.stocks.metal, initial_metal), "Cargo not yet credited")
	colony.labor.tick(u, 1.0)
	check(is_equal_approx(u.cargo_amount, 6.0) and u.task == "deliver", "Delivery route")
	check(is_equal_approx(colony.deposits[ore].amount, ore_before - 6.0), "Ore conservation")
	# Urgent thirst interrupts hauling but must preserve all cargo.
	u.water = 10.0
	colony.labor.tick(u, 1.0)
	check(u.task == "drink" and is_equal_approx(u.cargo_amount, 6.0), "Urgent need preserves cargo")
	colony.walk_units(20.0)
	colony.labor.tick(u, 1.0)
	check(u.task == "deliver" and u.water >= 70, "Resume delivery after drink")
	colony.walk_units(20.0)
	colony.labor.tick(u, 1.0)
	check(is_equal_approx(colony.stocks.metal, initial_metal + 6.0), "Stock credited on arrival")
	check(is_zero_approx(u.cargo_amount), "Cargo cleared after delivery")
	# Remove all adults; no production may occur without staff.
	var original_ages = {}
	for worker in colony.units:
		original_ages[worker.id] = worker.born
		colony.labor.idle(worker)
		worker.born = colony.hour - 8 * int(Population.HOURS_PER_YEAR)
		colony.population.apply_growth(worker, false)
	var snapshot = colony.stocks.duplicate()
	var deposit_snapshot = float(colony.deposits[ore].amount)
	colony.simulate_hour()
	check(is_equal_approx(colony.stocks.metal, snapshot.metal), "No automatic mining")
	check(is_equal_approx(colony.stocks.food, snapshot.food), "No automatic farming")
	check(is_equal_approx(colony.stocks.water, snapshot.water), "No automatic water production")
	check(colony.stocks.oxygen < snapshot.oxygen, "Oxygen consumption continues")
	check(is_equal_approx(colony.deposits[ore].amount, deposit_snapshot), "Untouched ore")
	for worker in colony.units:
		worker.born = original_ages[worker.id]
		colony.population.apply_growth(worker, false)
		colony.labor.idle(worker)
	var start_hour = colony.hour
	for i in range(120):
		colony.advance_simulation(1.0)
		for p in colony.buildings:
			check(colony.labor.reserved(p, "work") <= 1, "Machine reservation invariant")
		for stock in colony.stocks.values():
			check(stock >= 0, "Nonnegative resources")
	check(colony.hour == start_hour + 120, "Simulation clock")
	check(colony.units.size() > 0, "Colony survives normal opening")
	print("SMOKE: ", failures, " failures; ", colony.units.size(), " humans; ", colony.labor.delivered)
	quit(0 if failures == 0 else 1)
