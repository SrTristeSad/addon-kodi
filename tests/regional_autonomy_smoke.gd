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
	var bases = colony.settlements
	var ex = colony.exploration
	var pop = colony.population
	var site = Vector2i(1, 0)
	for u in colony.units:
		colony.labor.idle(u)
		u.node.position = Vector3.ZERO
	colony.technology.state.progress.fabrication = 12.0
	colony.stocks.metal = 200.0
	colony.stocks.components = 10.0
	colony.place_building(site, "expedition")
	if not ex.assemble():
		check(false, "Rover assembled")
		quit(1)
		return
	ex.state.regions.ice.surveyed = true
	ex.state.regions.ice.outpost = true
	var region = bases.state.ice
	region.stocks = {"metal": 40.0, "food": 40.0, "water": 40.0, "oxygen": 40.0}
	check(bases.build("ice", "home"), "Housing built")
	var mother = colony.units[0]
	var father = colony.units[1]
	check(bases.transfer("ice", mother) and bases.transfer("ice", father), "Two settlers transferred")
	if bases.members("ice").size() != 2:
		quit(1)
		return
	mother.affinity[father.id] = 80.0
	father.affinity[mother.id] = 80.0
	pop.social_group(bases.members("ice"), true)
	check(mother.partner == father.id and father.partner == mother.id, "Regional pair formed")
	check(not pop.can_conceive(mother, father), "Full housing prevents pregnancy")
	check(bases.build("ice", "home"), "Room for family")
	check(pop.can_conceive(mother, father), "Local supplies permit conception")
	colony.hour = 12
	pop.tick_group(bases.members("ice"), "ice")
	check(mother.gestation == colony.hour + pop.GESTATION and pop.pregnancies("ice") == 1, "Regional pregnancy reserved")
	check(not bases.can_return(mother) and not bases.can_return(father), "Family cannot be split by individual transfer")
	var saved = colony.save_store.snapshot()
	check(colony.save_store.validate(saved) == "", "Pregnancy snapshot valid")
	var invalid = saved.duplicate(true)
	invalid.settlements.ice.home = 1
	check(colony.save_store.validate(invalid) != "", "Pregnancy capacity validated")
	colony.hour = mother.gestation
	var main_count = colony.units.size()
	pop.tick_group(bases.members("ice"), "ice")
	check(bases.members("ice").size() == 3 and colony.units.size() == main_count, "Birth stays in region")
	if bases.members("ice").size() != 3:
		quit(1)
		return
	var baby = bases.members("ice")[2]
	check(baby.child and baby.parents == [mother.id, father.id] and baby.id in mother.children and baby.id in father.children, "Genealogy and age retained")
	baby.food = 40.0
	baby.water = 40.0
	var local_food = float(region.stocks.food)
	var central_food = float(colony.stocks.food)
	var central_water = float(colony.stocks.water)
	bases.tick()
	check(region.stocks.food == local_food - 1.0 and colony.stocks.food == central_food and colony.stocks.water == central_water, "Infant care consumes local resources only")
	check(bases.build("ice", "mine"), "Regional mine built")
	var ore = int(ex.state.regions.ice.metal)
	var metal = float(region.stocks.metal)
	bases.tick()
	check(ex.state.regions.ice.metal == ore - 1 and region.stocks.metal == metal + 1, "Mine conserves regional ore")
	check(baby.target == "Cuidados familiares", "Baby never assigned to production")
	region.auto_supply = true
	region.stocks.food = 1.0
	colony.stocks.food = 30.0
	check(not bases.auto_dispatch(), "Automatic supply protects central reserve")
	colony.stocks.food = 60.0
	colony.stocks.water = 60.0
	colony.stocks.oxygen = 60.0
	# Choose a clear hour; do not assume storm schedule.
	while colony.environment.weather() != "clear":
		colony.hour += 1
	var before = colony.stocks.duplicate(true)
	check(bases.auto_dispatch(), "Automatic expedition dispatched")
	check(ex.state.mission.get("mode", "") == "supply" and ex.state.mission.get("region", "") == "ice", "Correct destination and cargo")
	check(colony.stocks.metal == before.metal - 10 and colony.stocks.food == before.food - 4 and not bases.auto_dispatch(), "Cargo charged once; no duplicate launch")
	var id = int(baby.id)
	saved = colony.save_store.snapshot()
	check(colony.save_store.restore(saved).ok, "Regional family and automatic supply round trip")
	check(pop.alive(id).get("region", "") == "ice" and bases.state.ice.auto_supply and ex.state.mission.get("mode", "") == "supply", "Child, policy and mission persisted")
	# A legacy save without the new mine or automatic toggle keeps its stocks and residents.
	var old = saved.duplicate(true)
	old.version = 12
	for key in old.settlements:
		old.settlements[key].erase("mine")
		old.settlements[key].erase("auto_supply")
	var migrated = colony.save_store.upgrade_legacy(old)
	check(colony.save_store.validate(migrated) == "" and migrated.settlements.ice.stocks == saved.settlements.ice.stocks and not migrated.settlements.ice.auto_supply, "Legacy regional state preserved")
	print("REGIONAL AUTONOMY: ", failures, " failures")
	quit(0 if failures == 0 else 1)
