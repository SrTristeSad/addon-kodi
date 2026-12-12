extends SceneTree
## godot --headless --path . --script tests/save_smoke.gd
const SaveStore = preload("res://scripts/save_store.gd")
var failures = 0
var test_path = "user://genesis_test_save_" + str(OS.get_process_id()) + ".gcs"

func _initialize():
	call_deferred("run")

func check(condition: bool, detail: String):
	if not condition:
		failures += 1
		printerr("FAIL: " + detail)

func cleanup():
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(test_path + suffix)

func run():
	cleanup()
	var colony = load("res://main.tscn").instantiate()
	root.add_child(colony)
	colony.set_process(false)
	colony.autosave_enabled = false
	colony.set_speed(0.0)
	var store = colony.save_store
	check(store.validate(store.snapshot()) == "", "Initial world validates")
	# Record construction over a depleted deposit; it must not reappear on load.
	var depleted = Vector2i(4, 1)
	colony.deposits[depleted].node.queue_free()
	colony.deposits.erase(depleted)
	colony.grid.set_point_solid(depleted, false)
	colony.place_building(depleted, "home", true)
	var mother = colony.units[0]
	var father = colony.units[1]
	mother.partner = father.id
	father.partner = mother.id
	mother.affinity[father.id] = 82.0
	father.affinity[mother.id] = 82.0
	mother.couples.append(father.id)
	father.couples.append(mother.id)
	# A deceased father must still be available in the genealogy and pregnancy.
	mother.gestation = colony.hour + 36
	mother.father_id = father.id
	var father_id = int(father.id)
	var mother_id = int(mother.id)
	colony.population.record_death(father, "Teste")
	father.node.queue_free()
	colony.units.erase(father)
	var worker = colony.units[1]
	var worker_id = int(worker.id)
	worker.cargo_kind = "food"
	worker.cargo_amount = 7.25
	worker.preference = "farm"
	colony.labor.sync_cargo(worker)
	var routed = colony.labor.deliver(worker)
	check(routed, "Cargo delivery has a route")
	colony.labor.delivered.food = 12.5
	colony.labor.oxygen_generated = 19.0
	colony.clock = 0.37
	var patch = colony.ecology.plants.keys()[0]
	colony.ecology.plants[patch].biomass = 4.25
	var animal = colony.ecology.animals[0]
	var animal_id = int(animal.id)
	animal.trust = 100
	animal.domestic = true
	animal.eggs = 4
	animal.due = colony.hour + 12
	colony.ecology.eggs_collected = 6
	colony.ecology.route(animal, colony.nearest_free(Vector2i(3, 1)))
	colony.camera_pivot.position = Vector3(12, 0, -8)
	colony.camera.size = 27.5
	colony.camera_pivot.rotation.y = 0.7
	colony.stocks.metal = 43.125
	var before = store.snapshot()
	var expected_random = colony.rng.randi()
	colony.rng.state = before.rng_state
	var result = store.write_file(test_path, before)
	check(result.ok, "Write and verify file: " + result.get("error", ""))
	if not result.ok:
		cleanup()
		quit(1)
		return
	var read = store.read_file(test_path)
	check(read.ok, "Read valid file")
	if not read.ok:
		cleanup()
		quit(1)
		return
	# Change live state then restore the saved copy.
	colony.stocks.metal = 999.0
	colony.hour += 5
	colony.ecology.remove_animal(animal, "Teste")
	result = store.restore(read.state)
	check(result.ok, "Restore: " + result.get("error", ""))
	if not result.ok:
		cleanup()
		quit(1)
		return
	check(colony.hour == before.hour and is_equal_approx(colony.clock, 0.37), "Clock and partial hour")
	check(colony.seed_value == before.seed and colony.rng.state == before.rng_state, "Seed and RNG state")
	check(colony.rng.randi() == expected_random, "Next random outcome preserved")
	colony.rng.state = before.rng_state
	check(is_equal_approx(colony.stocks.metal, 43.125), "Stock restored")
	check(colony.buildings[depleted].kind == "home" and not colony.deposits.has(depleted) and colony.grid.is_point_solid(depleted), "Depleted mineral replaced by home")
	for p in before.terrain:
		check(colony.terrain_props.has(p) and colony.grid.is_point_solid(p), "Scenery and obstacle restored")
	check(colony.units.size() == before.people.size(), "Population restored without duplication")
	mother = colony.population.alive(mother_id)
	worker = colony.population.alive(worker_id)
	check(not mother.is_empty() and mother.gestation == before.hour + 36 and mother.father_id == father_id, "Pregnancy preserved")
	check(colony.population.records[father_id].death_hour >= 0 and colony.population.alive(father_id).is_empty(), "Deceased parent stays deceased")
	check(not worker.is_empty() and is_equal_approx(worker.cargo_amount, 7.25) and worker.preference == "farm" and is_instance_valid(worker.cargo_node), "In-transit cargo and preference restored")
	check(is_equal_approx(colony.labor.delivered.food, 12.5), "Labor counters")
	check(is_equal_approx(colony.ecology.plants[patch].biomass, 4.25), "Biomass restored")
	animal = colony.ecology.find_animal(animal_id)
	check(not animal.is_empty() and animal.domestic and animal.trust == 100 and animal.eggs == 4 and animal.due == before.hour + 12, "Domestication, eggs and gestation")
	check(colony.fauna.size() == before.animals.size() and colony.ecology.eggs_collected == 6, "Fauna and counters")
	check(colony.camera_pivot.position.is_equal_approx(Vector3(12, 0, -8)) and is_equal_approx(colony.camera.size, 27.5) and colony.speed == 0.0, "Camera and paused load")
	# Genealogy array aliases must survive the disk round-trip.
	colony.hour = mother.gestation
	colony.population.tick()
	check(mother.children.size() == 1 and colony.population.records[mother_id].children == mother.children, "New birth updates living mother's record after loading")
	check(colony.population.records[father_id].children == mother.children, "Posthumous parent linked")
	# Previous valid data survives a second save, and a damaged main save is refused.
	colony.clock = 0.0
	result = store.write_file(test_path, store.snapshot())
	check(result.ok and FileAccess.file_exists(test_path + ".bak"), "Backup of previous version")
	var corrupt = FileAccess.open(test_path, FileAccess.WRITE)
	corrupt.store_string("corrupted save")
	corrupt.close()
	var live_hour = colony.hour
	check(not store.read_file(test_path).ok and colony.hour == live_hour, "Reject corrupted file without mutation")
	var backup = store.read_file(test_path + ".bak")
	check(backup.ok and backup.state.hour == before.hour, "Previous valid save recoverable")
	var invalid = before.duplicate(true)
	invalid.version = 999
	check(not store.restore(invalid).ok and colony.hour == live_hour, "Reject incompatible schema before modifying world")
	# Save test files are separate from the player's real manual and auto slots.
	cleanup()
	print("SAVE: ", failures, " failures")
	quit(0 if failures == 0 else 1)
