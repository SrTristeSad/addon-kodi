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
	colony.hour = 10
	var society = colony.society
	var labor = colony.labor
	var teacher = colony.units[0]
	var friend = colony.units[1]
	var rival = colony.units[2]
	for u in colony.units:
		labor.idle(u)
		u.node.position = colony.position_of(Vector2i.ZERO)
	check(society.valid_unit(teacher, colony.population.records), "Founder has valid social attributes")
	var water = labor.access(Vector2i(0, -2), Vector2i.ZERO)
	check(not water.is_empty(), "Water site accessible")
	if water.is_empty():
		quit(1)
		return
	labor.route_to(friend, "work", "Extrair água", water.dest, water.site)
	labor.tick(friend, 1.0)
	check(friend.skills.water == 0.0, "No experience while travelling")
	friend.node.position = colony.position_of(water.dest)
	friend.path.clear()
	labor.tick(friend, 0.0)
	check(friend.skills.water == 0.0, "No experience without output")
	labor.route_to(friend, "work", "Extrair água", water.dest, water.site)
	labor.tick(friend, 1.0)
	check(friend.skills.water > 0.0 and friend.cargo_amount > 0.0, "Actual production trains skill")
	friend.skills.water = 24.0
	check(society.level(friend, "water") == 2 and is_equal_approx(society.output_factor(friend, "water"), 1.1), "Experience improves output")
	labor.idle(friend)
	friend.node.position = colony.position_of(Vector2i.ZERO)
	teacher.mood = 80.0
	friend.mood = 80.0
	for i in range(9):
		society.update_pair(teacher, friend)
	check(teacher.social[friend.id] >= society.FRIEND and friend.social[teacher.id] == teacher.social[friend.id], "Mutual friendship")
	rival.temperament = "Impulsivo"
	rival.mood = 20.0
	for i in range(6):
		society.update_pair(teacher, rival)
	check(teacher.social[rival.id] <= society.RIVAL and rival.social[teacher.id] == teacher.social[rival.id], "Mutual rivalry under stress")
	check(teacher.partner == -1 and friend.partner == -1, "Friendship does not force romance")
	var site = Vector2i(1, 0)
	var metal = float(colony.stocks.metal)
	check(colony.can_build(site, "school"), "School can be built")
	colony.place_building(site, "school")
	check(colony.buildings.get(site, {}).get("kind", "") == "school" and is_equal_approx(colony.stocks.metal, metal - 18.0), "School consumes resources")
	if not colony.buildings.has(site):
		quit(1)
		return
	var students = []
	for i in range(5):
		var child = colony.spawn_human(Vector2i.ZERO, i % 2 == 0, true, [])
		child.born = colony.hour - 8 * 48
		colony.population.records[child.id].born = child.born
		colony.population.apply_growth(child, false)
		check(society.request_study(child) == (i < 4), "School capacity / seat reservation")
		students.append(child)
	var student = students[0]
	check(society.teacher_score(teacher, site, 1) > 0.0, "Students create a teaching job")
	var access = labor.access(site, Vector2i.ZERO)
	check(not access.is_empty(), "School interior reachable")
	if access.is_empty():
		quit(1)
		return
	labor.route_to(teacher, "work", "Ensinar", access.dest, site)
	society.teacher_work(teacher, 1.0)
	check(student.education == 0.0, "No remote teaching")
	colony.walk_units(20.0)
	check(labor.arrived(teacher) and labor.arrived(student) and colony.environment.is_sheltered(student), "Teacher and students enter pressurized school")
	society.teacher_work(teacher, 0.0)
	check(student.education == 0.0, "No lesson without power")
	society.teacher_work(teacher, 1.0)
	check(is_equal_approx(student.education, 1.0) and student.skills[student.aptitude] > 0.0 and teacher.skills.school > 0.0, "Lesson gives education and experience")
	check(students[4].education == 0.0, "Unenrolled child does not receive remote education")
	colony.hour = 20
	labor.tick(student, 1.0)
	check(student.task != "study", "School closes at night")
	teacher.mood = 25.0
	colony.stocks.food = 45.0
	colony.stocks.water = 45.0
	colony.stocks.oxygen = 55.0
	check(society.request_leisure(teacher), "Low mood can schedule recreation")
	colony.walk_units(20.0)
	labor.tick(teacher, 1.0)
	check(teacher.mood > 25.0, "Recreation improves mood")
	var snapshot = colony.save_store.snapshot()
	check(colony.save_store.validate(snapshot) == "", "New social save validates")
	var invalid = snapshot.duplicate(true)
	invalid.people[0].skills.farm = 61.0
	check(colony.save_store.validate(invalid) != "", "Out of range experience rejected")
	var old = snapshot.duplicate(true)
	old.version = 7
	old.trade.credits = 223
	for u in old.people:
		for field in ["mood", "education", "temperament", "aptitude", "skills", "social"]:
			u.erase(field)
		if u.task in ["study", "leisure"]:
			u.task = "idle"
		if u.preference == "school":
			u.preference = "auto"
	var migrated = colony.save_store.upgrade_legacy(old)
	check(migrated.trade.credits == 223 and colony.save_store.validate(migrated) == "", "Version 7 migration preserves market and initializes society")
	var student_id = student.id
	var teacher_id = teacher.id
	var friend_id = friend.id
	check(colony.save_store.restore(snapshot).ok, "Social save restores")
	check(colony.population.alive(student_id).education == 1.0 and colony.population.alive(teacher_id).social[friend_id] >= society.FRIEND, "Schooling and friendship survive reload")
	print("SOCIETY: ", failures, " failures")
	quit(0 if failures == 0 else 1)
