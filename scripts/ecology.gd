extends RefCounted
## Independent ecology. An hour is one simulation tick, movement uses the same
## scaled time as colonists. No automatic spawn after initialization: extinction
## is possible. Plants are edible, renewable biomass, not colony food stock.
const SPECIES = {
	"grazer": {"name": "Flutuante", "model": "alien/Enemy_ExtraSmall.gltf", "width": 1.15, "height": 0.55, "speed": 4.4, "sight": 18.0, "hunger": 3.0, "life": 480, "adult": 36, "birth_interval": 60, "gestation": 24, "limit": 36, "idle": "Flying_Idle", "move": "Fast_Flying"},
	"predator": {"name": "Rastejador", "model": "alien/Enemy_Large.gltf", "width": 1.8, "height": 0.0, "speed": 5.8, "sight": 22.0, "hunger": 3.6, "life": 720, "adult": 54, "birth_interval": 120, "gestation": 48, "limit": 8, "idle": "Idle", "move": "Walk"},
}
const NONE = Vector2i(999, 999)
const PLANT_MAX = 24.0
const MAX_TOTAL = 44
const TAME_COST = 2.0
const BASE_RADIUS = 20.0
var colony
var plants = {}
var animals = []
var next_id = 0
var births = 0
var deaths = 0
var hunts = 0
var eggs_collected = 0

func attach(owner):
	colony = owner

func find_animal(id: int) -> Dictionary:
	for a in animals:
		if a.id == id:
			return a
	return {}

func count_species(species: String, domestic_only: bool = false) -> int:
	var n = 0
	for a in animals:
		if a.species == species and (not domestic_only or a.domestic):
			n += 1
	return n

func ground_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))

func in_base(a: Dictionary) -> bool:
	return ground_distance(a.node.position, colony.position_of(Vector2i.ZERO)) <= BASE_RADIUS

func adult(a: Dictionary) -> bool:
	return colony.hour - a.born >= SPECIES[a.species].adult

func add_plant(p: Vector2i) -> bool:
	if plants.has(p) or not colony.free_cell(p):
		return false
	var path = "alien/Plant_1.gltf" if plants.size() % 2 == 0 else "alien/Plant_2.gltf"
	place_plant(p, path, colony.rng.randf_range(0, TAU), PLANT_MAX)
	return true

func place_plant(p: Vector2i, path: String, yaw: float, biomass: float):
	var model = colony.make_model(path, 1.35, Color("90ac5c"))
	model.position = colony.position_of(p)
	model.rotation.y = yaw
	model.scale = Vector3.ONE * lerpf(0.18, 1.0, biomass / PLANT_MAX)
	plants[p] = {"node": model, "biomass": biomass, "model": path}

func seed_world():
	# Several accessible food patches near the base enable early husbandry.
	for p in [Vector2i(3, -1), Vector2i(2, -3), Vector2i(-3, 2), Vector2i(-1, 3)]:
		add_plant(p)
	for i in range(240):
		if plants.size() >= 34:
			break
		var p = Vector2i(colony.rng.randi_range(-11, 11), colony.rng.randi_range(-11, 11))
		if maxi(absi(p.x), absi(p.y)) >= 5:
			add_plant(p)
	var patches = plants.keys()
	for i in range(8):
		var p = patches[i % patches.size()]
		spawn("grazer", p, i % 2 == 0, true)
	for i in range(2):
		var p = colony.nearest_free(Vector2i(8 if i == 0 else -8, 8))
		spawn("predator", p, i == 0, true)

func spawn(species: String, p: Vector2i, female: bool, mature: bool = false, mother: Dictionary = {}) -> Dictionary:
	if not SPECIES.has(species) or animals.size() >= MAX_TOTAL or count_species(species) >= SPECIES[species].limit:
		return {}
	var spec = SPECIES[species]
	var cell = colony.nearest_free(p)
	if not colony.free_cell(cell):
		return {}
	next_id += 1
	var model = colony.make_model(spec.model, spec.width, Color("a3ce70") if species == "grazer" else Color("ab6559"))
	model.position = colony.position_of(cell) + Vector3(0, spec.height, 0)
	var a = {"id": next_id, "species": species, "node": model, "female": female,
		"born": colony.hour - int(spec.adult) if mature else colony.hour,
		"health": 100.0, "food": 90.0, "state": "Explorando", "goal": model.position,
		"path": [], "target_id": -1, "plant": NONE, "anchor": cell,
		"last_birth": colony.hour - int(spec.birth_interval) if mature else colony.hour,
		"due": -1, "trust": 0, "domestic": false, "last_feed": -10000,
		"eggs": 0, "last_egg": colony.hour, "mother": mother.get("id", -1)}
	if mother.get("domestic", false):
		a.domestic = true
		a.trust = 100
	animals.append(a)
	grow(a)
	colony.play_anim(model, spec.idle)
	return a

func grow(a: Dictionary):
	var progress = clampf(float(colony.hour - a.born) / float(SPECIES[a.species].adult), 0.0, 1.0)
	a.node.scale = Vector3.ONE * lerpf(0.42, 1.0, progress)

func remove_animal(a: Dictionary, cause: String):
	if not animals.has(a):
		return
	if cause == "predação":
		hunts += 1
	deaths += 1
	if a.domestic:
		colony.message("%s #%d morreu (%s)." % [SPECIES[a.species].name, a.id, cause])
	animals.erase(a)
	a.node.queue_free()

func nearest_seen(a: Dictionary, species: String) -> Dictionary:
	var best = {}
	var distance = float(SPECIES[a.species].sight)
	for b in animals:
		if b.id == a.id or b.species != species or b.health <= 0:
			continue
		var d = ground_distance(a.node.position, b.node.position)
		if d <= distance:
			distance = d
			best = b
	return best

func route(a: Dictionary, dest: Vector2i) -> bool:
	if not colony.free_cell(dest):
		return false
	var spec = SPECIES[a.species]
	var start = colony.cell_of(a.node.position)
	a.goal = colony.position_of(dest) + Vector3(0, spec.height, 0)
	a.path.clear()
	if a.species == "grazer":
		# Flying grazers can pass over terrain obstacles.
		a.path.append(a.goal)
		return true
	if not colony.free_cell(start):
		return false
	var cells = colony.grid.get_id_path(start, dest)
	if cells.is_empty():
		return false
	for p in cells:
		a.path.append(colony.position_of(p))
	if not a.path.is_empty() and a.node.position.distance_to(a.path[0]) < 0.05:
		a.path.pop_front()
	return true

func stop(a: Dictionary, state: String):
	a.path.clear()
	a.goal = a.node.position
	a.state = state
	a.target_id = -1
	a.plant = NONE

func roam(a: Dictionary):
	if a.state == "Explorando" and not a.path.is_empty():
		return
	stop(a, "Explorando")
	var current = colony.cell_of(a.node.position)
	# Small home range; tamed creatures prefer the area around command.
	var center = Vector2i.ZERO if a.domestic else a.anchor
	var radius = 4 if a.domestic else 5
	for i in range(10):
		var p = current + Vector2i(colony.rng.randi_range(-3, 3), colony.rng.randi_range(-3, 3))
		if p.distance_to(center) > radius:
			p = center + Vector2i(colony.rng.randi_range(-radius, radius), colony.rng.randi_range(-radius, radius))
		if route(a, p):
			return

func flee(a: Dictionary, threat: Dictionary):
	stop(a, "Fugindo")
	var current = colony.cell_of(a.node.position)
	var best = NONE
	var score = -INF
	for x in range(-4, 5):
		for z in range(-4, 5):
			var p = current + Vector2i(x, z)
			if not colony.free_cell(p):
				continue
			var pos = colony.position_of(p)
			var value = ground_distance(pos, threat.node.position) - ground_distance(pos, a.node.position) * 0.25
			if value > score:
				score = value
				best = p
	if best != NONE:
		route(a, best)

func graze(a: Dictionary):
	var threat = nearest_seen(a, "predator")
	if not threat.is_empty():
		flee(a, threat)
		return
	if a.food >= 85:
		roam(a)
		return
	var best = NONE
	var score = INF
	for p in plants:
		if plants[p].biomass < 1.0:
			continue
		if a.domestic and ground_distance(colony.position_of(p), colony.position_of(Vector2i.ZERO)) > BASE_RADIUS:
			continue
		var d = ground_distance(a.node.position, colony.position_of(p))
		if d > float(SPECIES.grazer.sight) * 1.5:
			continue
		if d < score:
			best = p
			score = d
	if best == NONE:
		roam(a)
		return
	stop(a, "Buscando vegetação")
	a.plant = best
	if score <= 1.3:
		var portion = minf(3.0, plants[best].biomass)
		plants[best].biomass -= portion
		a.food = minf(100.0, a.food + portion * 8.0)
		a.state = "Pastando"
	else:
		route(a, best)

func hunt(a: Dictionary):
	if a.food >= 80:
		roam(a)
		return
	var prey = nearest_seen(a, "grazer")
	if prey.is_empty():
		roam(a)
		return
	stop(a, "Caçando")
	a.target_id = prey.id
	if ground_distance(a.node.position, prey.node.position) <= 2.5 and colony.free_cell(colony.cell_of(prey.node.position)):
		prey.health -= 42.0 if adult(a) else 28.0
		a.state = "Atacando"
		if prey.health <= 0:
			remove_animal(prey, "predação")
			a.food = minf(100.0, a.food + 70.0)
			stop(a, "Alimentado")
	else:
		route(a, colony.nearest_free(colony.cell_of(prey.node.position)))

func mate_ready(a: Dictionary) -> bool:
	var spec = SPECIES[a.species]
	return adult(a) and a.health >= 75 and a.food >= 75 and a.due < 0 and colony.hour - a.last_birth >= spec.birth_interval and a.state != "Fugindo" and a.state != "Atacando" and a.state != "Caçando"

func expected_births(species: String) -> int:
	var n = 0
	for a in animals:
		if a.species == species and a.due >= 0:
			n += 1
	return n

func reproduction(a: Dictionary):
	if not a.female:
		return
	var spec = SPECIES[a.species]
	if a.due >= 0:
		if colony.hour >= a.due:
			var child = spawn(a.species, colony.cell_of(a.node.position), colony.rng.randf() < 0.5, false, a)
			a.due = -1
			a.last_birth = colony.hour
			if not child.is_empty():
				births += 1
				if a.domestic:
					colony.message("Nasceu um filhote de %s." % spec.name)
		return
	if not mate_ready(a) or count_species(a.species) + expected_births(a.species) >= spec.limit:
		return
	for b in animals:
		if b.species == a.species and not b.female and b.domestic == a.domestic and mate_ready(b) and ground_distance(a.node.position, b.node.position) <= 4.5:
			a.due = colony.hour + int(spec.gestation)
			b.last_birth = colony.hour
			return

func can_feed(a: Dictionary) -> bool:
	return not a.is_empty() and a.species == "grazer" and in_base(a) and a.state != "Fugindo" and colony.stocks.food >= TAME_COST and colony.hour - a.last_feed >= 8

func feed(a: Dictionary) -> bool:
	if not can_feed(a):
		return false
	colony.stocks.food -= TAME_COST
	a.food = minf(100.0, a.food + 35.0)
	a.last_feed = colony.hour
	a.trust = mini(100, a.trust + 34)
	if a.trust >= 100 and not a.domestic:
		a.domestic = true
		a.anchor = Vector2i.ZERO
		colony.message("Flutuante #%d domesticado." % a.id)
	return true

func can_collect(a: Dictionary) -> bool:
	return not a.is_empty() and a.domestic and a.eggs > 0 and in_base(a)

func collect(a: Dictionary) -> bool:
	if not can_collect(a):
		return false
	var amount = int(a.eggs)
	colony.stocks.food += amount
	eggs_collected += amount
	a.eggs = 0
	colony.message("%d ovos recolhidos para o estoque." % amount)
	return true

func tick(human_encounters: bool = false):
	for p in plants:
		var patch = plants[p]
		patch.biomass = minf(PLANT_MAX, patch.biomass + 0.55)
		patch.node.scale = Vector3.ONE * lerpf(0.18, 1.0, patch.biomass / PLANT_MAX)
	# Predators decide first. Removal is safe because iteration uses a snapshot.
	for a in animals.duplicate():
		if a.species == "predator":
			if not human_encounters or not colony.defense.hunt_human(a):
				hunt(a)
	for a in animals.duplicate():
		var spec = SPECIES[a.species]
		grow(a)
		a.food = maxf(0.0, a.food - spec.hunger * (1.25 if a.due >= 0 else 1.0))
		if a.species == "grazer":
			graze(a)
		if a.food <= 0:
			a.health -= 8.0
		elif a.food >= 55:
			a.health = minf(100.0, a.health + 0.6)
		if a.health <= 0 or colony.hour - a.born >= spec.life:
			remove_animal(a, "fome" if a.health <= 0 else "velhice")
			continue
		reproduction(a)
		# Domestic adult females can supply eggs; harvesting is a manual abstract action.
		if a.domestic and a.female and adult(a) and a.food >= 70 and a.health >= 80 and a.due < 0 and a.eggs < 6 and colony.hour - a.last_egg >= 20:
			a.eggs += 2
			a.last_egg = colony.hour
			a.food -= 12.0

func move(delta: float):
	for a in animals:
		var spec = SPECIES[a.species]
		var rate = float(spec.speed) * (0.75 if not adult(a) else 1.0)
		if a.state == "Fugindo":
			rate *= 1.5
		elif a.species == "predator" and a.state == "Caçando":
			rate *= 1.45
		var budget = delta * rate
		while budget > 0.001 and not a.path.is_empty():
			var dest = a.path[0]
			if a.species == "predator" and not colony.free_cell(colony.cell_of(dest)):
				a.path.clear()
				break
			var direction = dest - a.node.position
			direction.y = 0.0
			var dist = direction.length()
			if dist < 0.001:
				a.node.position = dest
				a.path.pop_front()
				continue
			a.node.rotation.y = lerp_angle(a.node.rotation.y, atan2(direction.x, direction.z), minf(delta * 8, 1))
			var step = minf(budget, dist)
			var moved = a.node.position + direction.normalized() * step
			moved.y = colony.ground_height(moved.x, moved.z) + spec.height
			a.node.position = moved
			budget -= step
			if step >= dist - 0.001:
				a.node.position = dest
				a.path.pop_front()
		var animation = spec.idle if a.path.is_empty() else spec.move
		if a.state == "Atacando":
			animation = "Punch"
		elif a.species == "predator" and a.state == "Caçando" and not a.path.is_empty():
			animation = "Run"
		colony.play_anim(a.node, animation)

func inspect(a: Dictionary) -> String:
	if a.is_empty():
		return ""
	var spec = SPECIES[a.species]
	var text = "\n%s #%d | %s\n%s • %s\nIdade: %dh\nSaciedade: %d%%\nSaúde: %d%%" % [spec.name, a.id, "Fêmea" if a.female else "Macho", "Adulto" if adult(a) else "Filhote", a.state, colony.hour - a.born, int(a.food), int(a.health)]
	if a.due >= 0:
		text += "\nGestação: %dh restantes" % maxi(0, a.due - colony.hour)
	if a.species == "grazer":
		text += "\n%s | Confiança: %d%%" % ["Doméstico" if a.domestic else "Selvagem", a.trust]
		if a.domestic:
			text += "\nOvos disponíveis: %d" % a.eggs
		if not in_base(a):
			text += "\nFora do alcance da base"
	return text
