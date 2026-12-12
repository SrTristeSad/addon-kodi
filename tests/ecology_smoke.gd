extends SceneTree
## godot --headless --path . --script tests/ecology_smoke.gd
const Ecology = preload("res://scripts/ecology.gd")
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
	var eco = colony.ecology
	check(eco.count_species("grazer") == 8 and eco.count_species("predator") == 2, "Two founding species")
	check(eco.plants.size() >= 4, "Guaranteed vegetation")
	var patch = Vector2i(3, -1)
	check(eco.plants.has(patch), "Accessible food near command")
	check(not colony.can_build(patch, "home"), "Protected plant cell")
	for a in eco.animals.duplicate():
		eco.remove_animal(a, "test isolation")
	var plant = eco.plants[patch]
	var mother = eco.spawn("grazer", patch, true, true)
	mother.food = 30.0
	var old_mass = float(plant.biomass)
	eco.graze(mother)
	check(mother.state == "Pastando" and mother.food > 30 and plant.biomass < old_mass, "Feeding consumes actual biomass")
	for a in eco.animals.duplicate():
		eco.remove_animal(a, "test isolation")
	var remaining = float(plant.biomass)
	eco.tick()
	check(plant.biomass > remaining and plant.biomass <= Ecology.PLANT_MAX, "Natural regrowth")
	mother = eco.spawn("grazer", patch, true, true)
	var father = eco.spawn("grazer", patch, false, true)
	mother.food = 100.0
	father.food = 100.0
	eco.reproduction(mother)
	check(mother.due == colony.hour + int(Ecology.SPECIES.grazer.gestation), "Gestation requires nearby mature mate")
	var due = int(mother.due)
	if due < 0:
		quit(1)
		return
	colony.hour = due - 1
	eco.reproduction(mother)
	check(eco.animals.size() == 2, "No premature offspring")
	colony.hour = due
	eco.reproduction(mother)
	check(eco.births == 1 and eco.animals.size() == 3 and mother.due < 0, "Birth and cooldown")
	var baby = eco.animals.back()
	check(not eco.adult(baby) and baby.mother == mother.id, "Juvenile stage and mother ID")
	check(baby.node.scale.x < mother.node.scale.x, "Visible juvenile growth")
	var food = float(colony.stocks.food)
	mother.node.position = colony.position_of(patch) + Vector3(0, 0.55, 0)
	mother.state = "Explorando"
	for i in range(3):
		check(eco.feed(mother), "Taming feeding step")
		check(not eco.feed(mother), "Feeding cooldown")
		colony.hour += 8
	check(mother.domestic and mother.trust == 100, "Domestication threshold")
	check(is_equal_approx(colony.stocks.food, food - 6.0), "Taming stock conservation")
	mother.eggs = 4
	food = colony.stocks.food
	check(eco.collect(mother), "Egg harvest")
	check(mother.eggs == 0 and colony.stocks.food == food + 4 and not eco.collect(mother), "No duplicate harvest")
	# A predator outside sensing range must not cause flight.
	var predator = eco.spawn("predator", colony.nearest_free(Vector2i(10, 10)), true, true)
	mother.state = "Explorando"
	eco.graze(mother)
	check(mother.state != "Fugindo", "No omniscient fleeing")
	predator.node.position = colony.position_of(patch)
	mother.node.position = colony.position_of(patch) + Vector3(0, 0.55, 0)
	eco.graze(mother)
	check(mother.state == "Fugindo", "Flees only after detecting predator")
	check(eco.ground_distance(mother.goal, predator.node.position) > 0.1, "Escape target away from predator")
	# Remove other prey, then force contact without movement for deterministic hunting.
	for a in eco.animals.duplicate():
		if a.id != predator.id and a.id != mother.id:
			eco.remove_animal(a, "test isolation")
	predator.food = 10.0
	var hunts_before = eco.hunts
	for i in range(3):
		eco.hunt(predator)
	check(eco.find_animal(mother.id).is_empty(), "Predation requires contact and lethal damage")
	check(eco.hunts == hunts_before + 1 and predator.food > 10, "Predator feeds once on death")
	predator.food = 0.0
	predator.health = 1.0
	eco.tick()
	check(eco.animals.is_empty(), "Starvation can cause local extinction")
	for i in range(40):
		colony.hour += 1
		eco.tick()
	check(eco.animals.is_empty(), "No automatic animal respawn")
	for item in eco.plants.values():
		check(item.biomass >= 0 and item.biomass <= Ecology.PLANT_MAX, "Plant biomass bounds")
	print("ECOLOGY: ", failures, " failures")
	quit(0 if failures == 0 else 1)
