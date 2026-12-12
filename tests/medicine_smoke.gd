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
	var doctor = colony.units[0]
	var patient = colony.units[1]
	var pregnant = colony.units[2]
	for u in colony.units:
		colony.labor.idle(u)
		u.node.position = colony.position_of(Vector2i.ZERO)
	var site = Vector2i(1, 0)
	var metal = float(colony.stocks.metal)
	check(colony.can_build(site, "clinic"), "Hospital accessible")
	colony.place_building(site, "clinic")
	check(colony.buildings.has(site) and colony.stocks.metal == metal - 24.0, "Hospital cost")
	patient.health = 50.0
	patient.illness = 65.0
	patient.injury = 55.0
	patient.cargo_amount = 2.0
	patient.cargo_kind = "food"
	check(colony.medicine.request(patient), "Injured colonist requests care")
	var route = colony.labor.access(site, colony.cell_of(doctor.node.position))
	check(not route.is_empty(), "Hospital accessible to doctor")
	if route.is_empty():
		quit(1)
		return
	colony.labor.route_to(doctor, "work", "Medicina", route.dest, site)
	var kits = float(colony.stocks.medicine)
	colony.medicine.work(doctor, 1.0)
	check(patient.health == 50.0 and colony.stocks.medicine == kits, "No remote treatment")
	colony.walk_units(20.0)
	check(colony.environment.is_sheltered(patient), "Hospital pressurized")
	colony.medicine.work(doctor, 0.0)
	check(patient.health == 50.0 and colony.stocks.medicine == kits, "No treatment without power")
	colony.medicine.work(doctor, 1.0)
	check(patient.health == 64.0 and patient.illness == 37.0 and patient.injury == 31.0 and colony.stocks.medicine == kits - 1.0, "Paid treatment improves health")
	check(patient.cargo_amount == 2.0, "Treatment preserves cargo")
	colony.medicine.work(doctor, 1.0)
	colony.medicine.wait_for_care(patient)
	check(patient.task == "deliver", "Recovered patient resumes delivery")
	pregnant.gestation = colony.hour + 36
	pregnant.father_id = patient.id
	check(colony.medicine.request(pregnant), "Prenatal consultation requested")
	colony.walk_units(20.0)
	colony.medicine.work(doctor, 1.0)
	check(pregnant.prenatal_for == pregnant.gestation, "Prenatal consultation recorded")
	colony.medicine.wait_for_care(pregnant)
	var food = float(colony.stocks.food)
	var water = float(colony.stocks.water)
	kits = float(colony.stocks.medicine)
	colony.medicine.work(doctor, 1.0)
	check(colony.stocks.medicine == kits + 1.0 and colony.stocks.food == food - 1.0 and colony.stocks.water == water - 1.0, "Medical kit recipe conserves supplies")
	var saved = colony.save_store.snapshot()
	check(colony.save_store.validate(saved) == "", "Medical state validates")
	var invalid = saved.duplicate(true)
	invalid.people[0].illness = 101.0
	check(colony.save_store.validate(invalid) != "", "Invalid illness rejected")
	var id = pregnant.id
	check(colony.save_store.restore(saved).ok, "Medical save restores")
	check(colony.population.alive(id).prenatal_for == colony.population.alive(id).gestation and colony.stocks.medicine == kits + 1.0, "Prenatal and kits persisted")
	var old = saved.duplicate(true)
	old.version = 5
	old.stocks.erase("medicine")
	for u in old.people:
		for field in ["illness", "injury", "prenatal_for", "care_retry"]:
			u.erase(field)
	check(colony.save_store.validate(colony.save_store.upgrade_legacy(old)) == "", "Version five migration")
	print("MEDICINE: ", failures, " failures")
	quit(0 if failures == 0 else 1)
