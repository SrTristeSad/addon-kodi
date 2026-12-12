extends SceneTree
## Godot 4.3+: godot --headless --path . --script tests/population_smoke.gd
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
	var pop = colony.population
	var mother = colony.units[0]
	var father = colony.units[1]
	check(mother.female and not father.female, "Test founders")
	check(pop.records.size() == 5, "All founders registered")
	check(pop.age(mother) >= 22 and pop.age(mother) <= 36, "Founder age range")
	for u in colony.units:
		colony.labor.idle(u)
		if u.id != mother.id and u.id != father.id:
			u.health = 50.0
	mother.node.position = colony.position_of(Vector2i(-6, -6))
	father.node.position = colony.position_of(Vector2i(6, 6))
	pop.social_tick()
	check(mother.affinity.is_empty(), "No affinity at a distance")
	father.node.position = mother.node.position
	for i in range(40):
		colony.hour += 6
		pop.social_tick()
	check(mother.partner == father.id and father.partner == mother.id, "Mutual pair formed")
	check(float(mother.affinity.get(father.id, 0.0)) >= 60, "Affinity reached conception threshold")
	mother.food = 100.0
	father.food = 100.0
	mother.water = 100.0
	father.water = 100.0
	colony.stocks.food = 10.0
	check(not pop.can_conceive(mother, father), "No conception when food scarce")
	colony.stocks.food = 45.0
	check(pop.can_conceive(mother, father), "Healthy pair can conceive")
	pop.tick()
	check(mother.gestation == colony.hour + Population.GESTATION, "Pregnancy has a deadline")
	check(pop.pregnancies() == 1, "Pregnancy reserves housing capacity")
	check(not pop.can_conceive(mother, father), "No duplicate pregnancy")
	var due = mother.gestation
	colony.hour = due - 1
	pop.tick()
	check(pop.births == 0 and colony.units.size() == 5, "No premature birth")
	# The deceased parent's genealogy and genes must remain usable at delivery.
	father.health = 0.0
	pop.record_death(father, "Teste")
	colony.units.erase(father)
	father.node.queue_free()
	check(mother.partner == -1, "Widow released from partnership")
	check(pop.records[father.id].death_hour == colony.hour, "Deceased parent archived")
	colony.stocks.food = 5.0
	colony.hour = due
	pop.tick()
	check(pop.births == 1 and mother.gestation == -1, "Birth occurs at deadline despite low stocks")
	if pop.births != 1:
		quit(1)
		return
	var baby = colony.units.back()
	check(baby.stage == "Bebê" and baby.child, "Newborn stage")
	check(baby.parents.has(mother.id) and baby.parents.has(father.id), "Both parent IDs retained")
	check(baby.generation == 1 and pop.records[father.id].children.has(baby.id), "Generation and deceased parent's descendants")
	check(mother.children.has(baby.id) and mother.recovery_until == due + Population.RECOVERY, "Mother genealogy and recovery")
	check(pop.related(mother.id, baby.id) and pop.related(father.id, baby.id), "Direct family excluded")
	for gene_key in Population.TRAITS:
		var bounds: Vector2 = Population.TRAIT_BOUNDS[gene_key]
		var midpoint = (float(mother.genes[gene_key]) + float(pop.records[father.id].genes[gene_key])) / 2.0
		check(absf(float(baby.genes[gene_key]) - midpoint) <= (bounds.y - bounds.x) * 0.08 + 0.00001, "Hereditary mutation bounds: " + gene_key)
	colony.labor.choose(baby)
	check(baby.task == "idle" and baby.path.is_empty(), "Infants cannot take jobs")
	baby.food = 20.0
	var before = colony.stocks.food
	pop.decay_needs(baby)
	check(colony.stocks.food == before - 1.0 and baby.food > 70, "Abstract infant care consumes supplies")
	var sibling = colony.spawn_human(Vector2i(0, 1), not baby.female, true, [mother, pop.records[father.id]])
	check(pop.related(baby.id, sibling.id), "Siblings cannot reproduce together")
	for phase in [[3, "Criança"], [12, "Adolescente"], [18, "Adulto"], [65, "Idoso"]]:
		colony.hour = baby.born + phase[0] * int(Population.HOURS_PER_YEAR)
		pop.apply_growth(baby, false)
		check(baby.stage == phase[1], "Age transition: " + phase[1])
		check(baby.child == (phase[0] < 18), "Work age restriction")
	check(pop.family_text(baby.id).contains("falecido"), "Genealogy UI includes deceased parent")
	# Force old age, and verify removal and preservation of the birth record.
	baby.life_years = 65
	colony.simulate_hour()
	check(pop.alive(baby.id).is_empty(), "Old-age death removes actor")
	check(pop.records[baby.id].cause == "Velhice", "Old-age cause archived")
	print("POPULATION: ", failures, " failures; ", pop.births, " births; ", pop.deaths, " deaths")
	quit(0 if failures == 0 else 1)
