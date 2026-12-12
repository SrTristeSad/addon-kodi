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
	c.set_speed(0.0)
	var fleet = c.ground_transport
	var garage = Vector2i(1, 1)
	var mine = Vector2i(3, 1)
	for u in c.units:
		c.labor.idle(u)
		u.node.position = c.position_of(Vector2i.ZERO)
	check(not c.can_build(garage, "garage"), "Garage requires industrial research")
	c.technology.state.progress.fabrication = 12.0
	c.stocks.metal = 200.0
	c.stocks.components = 8.0
	check(c.can_build(garage, "garage"), "Garage unlock and parking")
	c.place_building(garage, "garage")
	check(fleet.vehicles.has(garage) and c.stocks.metal == 172.0 and c.stocks.components == 5.0, "One paid rover per garage")
	if not fleet.vehicles.has(garage):
		quit(1)
		return
	c.place_building(mine, "mine")
	check(c.buildings.has(mine), "Mine constructed near guaranteed deposit")
	var v = fleet.vehicles[garage]
	var parked = v.cell
	check(not c.can_build(parked, "solar"), "Parking cell protected")
	# The route weights prefer paved cells, and both grids are updated.
	var a = Vector2i(1, -1)
	check(c.landworks.execute(a, "road"), "Paved cell constructed")
	check(c.habitat.navigation.get_point_weight_scale(a) == 1.0 and fleet.navigation.get_point_weight_scale(a) == 1.0, "Both pathfinders prefer pavement")
	check(c.landworks.execute(a, "remove_road"), "Pavement removed")
	check(is_equal_approx(c.habitat.navigation.get_point_weight_scale(a), 1.3), "Natural terrain cost restored")
	var u = c.units[0]
	var other = c.units[1]
	u.node.position = c.position_of(parked + Vector2i.LEFT)
	var before = u.node.position
	check(fleet.request(u, "work", mine), "Miner reserves nearby rover")
	check(u.task == "board_rover" and u.node.position == before and not v.boarded, "No teleport while boarding")
	check(not fleet.request(other, "work", mine), "No duplicate vehicle reservation")
	c.walk_units(10.0)
	c.labor.tick(u, 1.0)
	check(v.boarded and u.task == "work" and c.labor.reserved(mine, "work") == 1, "Boarding leads to mining")
	for p in u.path:
		check(c.free_cell(p), "Vehicle does not cross buildings")
	c.walk_units(10.0)
	check(c.labor.arrived(u), "Vehicle reaches mine exterior")
	var metal_before = float(c.stocks.metal)
	for i in range(4):
		c.labor.work(u, 1.0)
	check(u.cargo_kind == "metal" and u.cargo_amount > 0.0 and c.stocks.metal == metal_before, "Ore remains in cargo until delivery")
	var cargo = float(u.cargo_amount)
	check(u.task == "deliver" and v.boarded, "Miner reboards for delivery")
	var snapshot = c.save_store.snapshot()
	check(c.save_store.validate(snapshot) == "", "In-flight rover save valid")
	var corrupt = snapshot.duplicate(true)
	corrupt.ground_transport[garage].driver = 99999
	check(c.save_store.validate(corrupt) != "", "Invalid driver rejected")
	var id = u.id
	check(c.save_store.restore(snapshot).ok, "In-flight rover restored")
	u = c.population.alive(id)
	v = fleet.vehicles[garage]
	check(v.driver == id and v.boarded and fleet.models.has(garage), "Driver and vehicle reconstructed")
	c.walk_units(20.0)
	c.labor.tick(u, 1.0)
	check(is_equal_approx(c.stocks.metal, metal_before + cargo) and u.cargo_amount == 0.0, "Exact cargo delivered once")
	c.labor.idle(u)
	check(v.driver == -1 and not v.boarded and u.node.visible, "Interrupted driver releases rover")
	var old = snapshot.duplicate(true)
	old.version = 17
	old.erase("ground_transport")
	old.buildings.erase(garage)
	var migrated = c.save_store.upgrade_legacy(old)
	check(migrated.ground_transport.is_empty(), "Older saves migrate without fabricated vehicles")
	print("GROUND TRANSPORT: ", failures, " failures")
	quit(0 if failures == 0 else 1)
