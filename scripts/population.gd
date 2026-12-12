extends RefCounted
## Accelerated life simulation. 48 colony hours = one biological year.
## Genealogy records survive deaths and are included in saved games.
const HOURS_PER_YEAR = 48.0
const ADULT_AGE = 18.0
const GESTATION = 36
const RECOVERY = 72
const TRAITS = ["height", "metabolism", "resilience", "sociability"]
const TRAIT_BOUNDS = {"height": Vector2(0.9, 1.1), "metabolism": Vector2(0.9, 1.1), "resilience": Vector2(0.85, 1.15), "sociability": Vector2(0.0, 1.0)}
const AFFINITY_TO_PAIR = 45.0
var colony
var records: Dictionary = {}
var births = 0
var deaths = 0
var family_history: Array = []

func attach(owner: Node3D):
	colony = owner

func genes_for(parents: Array) -> Dictionary:
	var result = {}
	for gene_key in TRAITS:
		var bounds: Vector2 = TRAIT_BOUNDS[gene_key]
		var value: float
		if parents.size() == 2:
			value = (float(parents[0].genes[gene_key]) + float(parents[1].genes[gene_key])) * 0.5
			value += colony.rng.randf_range(-0.08, 0.08) * (bounds.y - bounds.x)
		else:
			value = colony.rng.randf_range(bounds.x, bounds.y)
		result[gene_key] = clampf(value, bounds.x, bounds.y)
	return result

func initialize(u: Dictionary, parents: Array):
	u.genes = genes_for(parents)
	u.born = colony.hour if u.child else colony.hour - colony.rng.randi_range(22, 36) * int(HOURS_PER_YEAR)
	u.life_years = colony.rng.randi_range(74, 92)
	u.gestation = -1
	u.father_id = -1
	u.recovery_until = colony.hour
	u.affinity = {}
	u.stage = ""
	u.children = []
	u.couples = []
	u.generation = 0
	for parent in parents:
		u.generation = maxi(u.generation, int(parent.generation) + 1)
		if records.has(parent.id):
			records[parent.id].children.append(u.id)
	records[u.id] = {"id": u.id, "name": u.name, "female": u.female, "variant": u.variant, "genes": u.genes.duplicate(), "born": u.born, "parents": u.parents.duplicate(), "children": u.children, "couples": u.couples, "generation": u.generation, "death_hour": -1, "cause": ""}
	apply_growth(u, false)
	if not parents.is_empty():
		births += 1
		u.target = "Recebendo cuidados"

func age(u: Dictionary) -> float:
	var end_hour = int(u.get("death_hour", -1))
	if end_hour < 0:
		end_hour = colony.hour
	return maxf(0.0, (end_hour - int(u.born)) / HOURS_PER_YEAR)

func stage_at(years: float) -> String:
	if years < 3.0:
		return "Bebê"
	if years < 12.0:
		return "Criança"
	if years < ADULT_AGE:
		return "Adolescente"
	if years >= 65.0:
		return "Idoso"
	return "Adulto"

func apply_growth(u: Dictionary, announce: bool = true):
	var years = age(u)
	var next_stage = stage_at(years)
	var prior: String = u.stage
	u.stage = next_stage
	u.child = years < ADULT_AGE
	# Models stay animated: only the holder scale is adjusted, never its skeleton.
	var factor = 1.0
	if u.child:
		factor = lerpf(0.40, 1.0, clampf(years / ADULT_AGE, 0.0, 1.0))
	elif next_stage == "Idoso":
		factor = 0.97
	u.node.scale = Vector3.ONE * factor * float(u.genes.height)
	if announce and prior != "" and prior != next_stage:
		colony.message("%s: nova fase da vida (%s)." % [u.name, next_stage])
		if next_stage == "Adulto":
			colony.labor.choose(u)

func eligible(u: Dictionary) -> bool:
	return age(u) >= ADULT_AGE and u.health >= 75 and u.food >= 50 and u.water >= 50 and u.rest >= 35 and u.get("illness", 0.0) < 35.0 and u.get("injury", 0.0) < 30.0

func alive(id: int) -> Dictionary:
	for u in colony.units + colony.settlements.residents:
		if u.id == id and u.health > 0:
			return u
	return {}

func ancestors(id: int, max_depth: int = -1) -> Array:
	var found: Array = []
	var todo: Array = [[id, 0]]
	while not todo.is_empty():
		var item = todo.pop_front()
		if not records.has(item[0]) or (max_depth >= 0 and item[1] >= max_depth):
			continue
		for parent_id in records[item[0]].parents:
			if parent_id not in found:
				found.append(parent_id)
				todo.append([parent_id, item[1] + 1])
	return found

func related(a: int, b: int) -> bool:
	if a == b or a in ancestors(b) or b in ancestors(a):
		return true
	var nearby = ancestors(a, 2)
	for id in ancestors(b, 2):
		if id in nearby:
			return true
	return false

func compatibility(a: Dictionary, b: Dictionary) -> float:
	var diff = absf(float(a.genes.sociability) - float(b.genes.sociability))
	return 0.6 + (1.0 - diff) * 0.65

func best_partner(u: Dictionary, group: Array = []) -> int:
	if group.is_empty():
		group = colony.units
	var best = -1
	var score = AFFINITY_TO_PAIR
	for v in group:
		if v.id == u.id or v.partner != -1 or not eligible(v) or related(u.id, v.id):
			continue
		# This prototype models reproductive couples only.
		if v.female == u.female:
			continue
		var current = float(u.affinity.get(v.id, 0.0))
		if current > score or (current >= score and (best < 0 or v.id < best)):
			best = v.id
			score = current
	return best

func social_tick():
	social_group(colony.units)

func social_group(group: Array, regional: bool = false):
	# Affinity is mutual and requires time spent nearby, not a random forced pairing.
	for i in range(group.size()):
		var a = group[i]
		if not eligible(a):
			continue
		for j in range(i + 1, group.size()):
			var b = group[j]
			if not eligible(b) or (not regional and a.node.position.distance_to(b.node.position) > 16.0):
				continue
			if related(a.id, b.id):
				continue
			var gain = 3.5 * compatibility(a, b)
			a.affinity[b.id] = minf(100.0, float(a.affinity.get(b.id, 0.0)) + gain)
			b.affinity[a.id] = minf(100.0, float(b.affinity.get(a.id, 0.0)) + gain)
			if a.partner == b.id:
				a.bond = int(a.affinity[b.id])
				b.bond = int(b.affinity[a.id])
	for a in group:
		if a.partner != -1 or not eligible(a):
			continue
		var id = best_partner(a, group)
		if id == -1:
			continue
		var b = alive(id)
		if b.is_empty() or best_partner(b, group) != a.id:
			continue
		a.partner = b.id
		b.partner = a.id
		a.bond = int(a.affinity[b.id])
		b.bond = int(b.affinity[a.id])
		if b.id not in a.couples:
			a.couples.append(b.id)
		if a.id not in b.couples:
			b.couples.append(a.id)
		colony.message("%s e %s formaram um casal." % [a.name, b.name])
		family_history.append({"hour": colony.hour, "kind": "couple", "people": [a.id, b.id]})

func pregnancies(region: String = "") -> int:
	var count = 0
	var group: Array = colony.units if region == "" else colony.settlements.members(region)
	for u in group:
		if u.gestation >= 0 and u.health > 0:
			count += 1
	return count

func can_conceive(mother: Dictionary, father: Dictionary) -> bool:
	if father.is_empty() or not mother.female or father.female or mother.partner != father.id or father.partner != mother.id:
		return false
	if mother.get("region", "") != father.get("region", "") or not eligible(mother) or not eligible(father) or related(mother.id, father.id):
		return false
	if age(mother) >= 46 or age(father) >= 65 or mother.gestation >= 0 or colony.hour < mother.recovery_until:
		return false
	if float(mother.affinity.get(father.id, 0.0)) < 60 or float(father.affinity.get(mother.id, 0.0)) < 60:
		return false
	var region: String = mother.get("region", "")
	if region != "":
		var stock: Dictionary = colony.settlements.state[region].stocks
		return colony.settlements.members(region).size() + pregnancies(region) < colony.settlements.capacity(region) and minf(stock.food, minf(stock.water, stock.oxygen)) >= 12.0
	if colony.units.size() + pregnancies() >= colony.count_kind("home") * 6:
		return false
	return colony.stocks.food >= 30 and colony.stocks.water >= 30 and colony.stocks.oxygen >= 30

func tick():
	tick_group(colony.units)

func tick_group(group: Array, region: String = ""):
	if colony.hour % 6 == 0:
		social_group(group, region != "")
	# Advance all existing pregnancies before considering new ones. A birth does
	# not vanish when the stockpile becomes low; capacity gates conception only.
	for u in group.duplicate():
		if u.gestation < 0 or u.health <= 0:
			continue
		if colony.hour < u.gestation:
			continue
		var father = records.get(u.father_id, {})
		if father.is_empty():
			u.gestation = -1
			u.father_id = -1
			continue
		var child = colony.spawn_human(colony.cell_of(u.node.position), colony.rng.randf() < 0.5, true, [u, father], region)
		u.gestation = -1
		u.father_id = -1
		u.recovery_until = colony.hour + RECOVERY
		family_history.append({"hour": colony.hour, "kind": "birth", "people": [child.id, u.id, father.id]})
		colony.message("Nasceu %s! Geração %d." % [child.name, child.generation + 1])
	if colony.hour % 6 != 0:
		return
	for u in group:
		if u.female and u.partner >= 0:
			var v = alive(u.partner)
			if can_conceive(u, v):
				u.gestation = colony.hour + GESTATION
				u.father_id = v.id
				colony.message(u.name + " espera um bebê.")

func decay_needs(u: Dictionary, stock: Dictionary = {}):
	if stock.is_empty():
		stock = colony.stocks
	var factor = float(u.genes.metabolism) * (0.65 if u.child else 1.0)
	if u.gestation >= 0:
		factor *= 1.18
	u.food = maxf(0.0, u.food - 1.6 * factor)
	u.water = maxf(0.0, u.water - 2.1 * factor)
	u.rest = maxf(0.0, u.rest - (2.4 if u.gestation >= 0 else 2.0))
	if u.stage == "Bebê":
		# Temporary abstract family care. Infants do not walk or take jobs.
		if u.food < 56 and stock.food >= 1:
			stock.food -= 1
			u.food = minf(100.0, u.food + 60)
		if u.water < 56 and stock.water >= 1:
			stock.water -= 1
			u.water = minf(100.0, u.water + 65)
		u.rest = minf(100.0, u.rest + 4.0)

func record_death(u: Dictionary, cause: String):
	deaths += 1
	records[u.id].death_hour = colony.hour
	records[u.id].cause = cause
	family_history.append({"hour": colony.hour, "kind": "death", "people": [u.id]})
	var partner = alive(u.partner)
	if not partner.is_empty():
		partner.partner = -1
		partner.bond = 0
		partner.recovery_until = maxi(partner.recovery_until, colony.hour + 24)
	for other in colony.units + colony.settlements.residents:
		other.affinity.erase(u.id)
	# Parent IDs and the pregnancy's father remain valid through records.

func name_of(id: int) -> String:
	if not records.has(id):
		return "Desconhecido"
	var r = records[id]
	return r.name + (" (falecido)" if r.death_hour >= 0 else "")

func names_of(ids: Array) -> String:
	var names = PackedStringArray()
	for id in ids:
		names.append(name_of(id))
	return ", ".join(names) if not names.is_empty() else "Nenhum registrado"

func family_text(id: int) -> String:
	if not records.has(id):
		return "Sem registro."
	var r = records[id]
	var lines = PackedStringArray(["%s — geração %d" % [name_of(id), r.generation + 1], "Idade: %d anos" % int(age(r)), "Pais: " + names_of(r.parents), "Avós: " + names_of(ancestors(id, 2).filter(func(a): return a not in r.parents)), "Filhos: " + names_of(r.children), "Histórico de casais: " + names_of(r.couples)])
	for child_id in r.children:
		if records.has(child_id) and not records[child_id].children.is_empty():
			lines.append("Netos por %s: %s" % [name_of(child_id), names_of(records[child_id].children)])
	if r.death_hour >= 0:
		lines.append("Causa da morte: " + r.cause)
	return "\n\n".join(lines)
