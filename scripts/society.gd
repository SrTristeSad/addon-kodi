extends RefCounted
## Social and vocational simulation. No extra RNG draws: legacy migration and
## social updates are deterministic and do not disturb the world's RNG stream.
const JOBS = ["farm", "water", "oxygen", "mine", "lab", "workshop", "clinic", "school"]
const JOB_NAMES = {"farm": "Agricultura", "water": "Hidrologia", "oxygen": "Suporte vital", "mine": "Mineração", "lab": "Pesquisa", "workshop": "Indústria", "clinic": "Medicina", "school": "Educação"}
const SEATS = 4
const XP_PER_LEVEL = 12.0
const MAX_XP = 60.0
const FRIEND = 35.0
const RIVAL = -35.0
var colony
var window: AcceptDialog
var picker: OptionButton
var detail: RichTextLabel

func attach(owner: Node3D):
	colony = owner

func init_unit(u: Dictionary):
	# Stable, independent of generation order. Aptitude affects task preference
	# and learning speed, but never overwrites the player's chosen priority.
	var id = int(u.get("id", 1))
	var genes = u.get("genes", {})
	var raw_sociability = genes.get("sociability", 0.5) if typeof(genes) == TYPE_DICTIONARY else 0.5
	var sociability = float(raw_sociability) if typeof(raw_sociability) in [TYPE_FLOAT, TYPE_INT] else 0.5
	u.mood = 75.0
	u.temperament = ["Calmo", "Curioso", "Reservado", "Impulsivo"][posmod(id, 4)]
	u.aptitude = JOBS[posmod(id - 1, JOBS.size())]
	u.skills = {}
	for kind in JOBS:
		u.skills[kind] = 0.0
	u.education = 0.0
	u.social = {}
	u.mood = clampf(70.0 + sociability * 10.0, 0.0, 100.0)

func level(u: Dictionary, kind: String) -> int:
	return int(floor(float(u.get("skills", {}).get(kind, 0.0)) / XP_PER_LEVEL))

func learn(u: Dictionary, kind: String, amount: float):
	if u.get("robot", false) or not JOBS.has(kind) or amount <= 0.0:
		return
	var before = level(u, kind)
	u.skills[kind] = minf(MAX_XP, float(u.skills[kind]) + amount * (1.25 if u.aptitude == kind else 1.0))
	if level(u, kind) > before:
		colony.message("%s: %s nível %d." % [u.name, JOB_NAMES[kind], level(u, kind)])

func output_factor(u: Dictionary, kind: String) -> float:
	if u.get("robot", false):
		return 1.0
	return (1.0 + level(u, kind) * 0.05) * (0.8 if u.mood < 20.0 else 1.0)

func job_bonus(u: Dictionary, kind: String) -> float:
	if u.get("robot", false) or not JOBS.has(kind):
		return 0.0
	return level(u, kind) * 2.0 + (5.0 if u.preference == "auto" and u.aptitude == kind else 0.0)

func update_mood(u: Dictionary):
	var comfort = minf(float(u.health), (float(u.food) + float(u.water) + float(u.rest)) / 3.0)
	var target = 35.0 + comfort * 0.65
	if u.exposure > 40.0 or u.suit_air < 1.0:
		target -= 20.0
	if u.task in ["play", "leisure"] and colony.labor.arrived(u):
		target += 12.0
	var friend_bonus = 0.0
	var region: String = u.get("region", "")
	var group: Array = colony.units if region == "" else colony.settlements.members(region)
	for v in group:
		if u.id != v.id and v.health > 0 and (region != "" or u.node.position.distance_to(v.node.position) <= 6.0):
			var bond = float(u.social.get(v.id, 0.0))
			if bond >= FRIEND:
				friend_bonus += 4.0
			elif bond <= RIVAL:
				friend_bonus -= 4.0
	target = clampf(target + clampf(friend_bonus, -12.0, 12.0), 0.0, 100.0)
	u.mood = move_toward(float(u.mood), target, 2.0)

func update_pair(a: Dictionary, b: Dictionary):
	if a.id == b.id or a.health <= 0 or b.health <= 0 or a.stage == "Bebê" or b.stage == "Bebê":
		return
	if a.node.position.distance_to(b.node.position) > 6.0:
		return
	var before = float(a.social.get(b.id, 0.0))
	var incompatible = absf(float(a.genes.sociability) - float(b.genes.sociability)) > 0.45 or a.temperament == "Impulsivo" or b.temperament == "Impulsivo"
	var stressed = minf(a.mood, b.mood) < 40.0
	var gain = 4.0
	if a.temperament == "Reservado" and b.temperament == "Reservado":
		gain = 3.0
	var change = -6.0 if stressed and incompatible else (gain if not stressed else 0.0)
	if change == 0.0:
		return
	var value = clampf(before + change, -100.0, 100.0)
	a.social[b.id] = value
	b.social[a.id] = value
	if before < FRIEND and value >= FRIEND:
		colony.message("%s e %s tornaram-se amigos." % [a.name, b.name])
	elif before > RIVAL and value <= RIVAL:
		colony.message("Surgiu uma rivalidade entre %s e %s." % [a.name, b.name])

func social_tick():
	if colony.hour % 6 != 0:
		return
	for i in range(colony.units.size()):
		for j in range(i + 1, colony.units.size()):
			update_pair(colony.units[i], colony.units[j])

func school_open() -> bool:
	return posmod(colony.hour, 24) in range(7, 18)

func school_age(u: Dictionary) -> bool:
	return u.child and colony.population.age(u) >= 6.0 and u.stage != "Bebê"

func request_study(u: Dictionary) -> bool:
	if not school_age(u) or not school_open() or u.education >= 100.0:
		return false
	var school = colony.labor.best_access("school", u, "study", SEATS)
	return not school.is_empty() and colony.labor.route_to(u, "study", "Estudar", school.dest, school.site)

func teacher_score(u: Dictionary, site: Vector2i, distance: int) -> float:
	if u.get("robot", false) or u.child or not school_open():
		return -INF
	var students = colony.labor.reserved(site, "study")
	if students == 0:
		return -INF
	return 20.0 + students * 5.0 + (25.0 if u.preference == "school" else 0.0) + job_bonus(u, "school") - distance * 1.4

func teacher_work(teacher: Dictionary, efficiency: float):
	if not school_open() or efficiency <= 0.0 or not colony.labor.arrived(teacher):
		return
	if teacher.child or teacher.get("robot", false) or teacher.task != "work" or colony.buildings.get(teacher.site, {}).get("kind", "") != "school":
		return
	var taught = false
	for u in colony.units:
		if u.task != "study" or u.site != teacher.site or not school_age(u) or not colony.labor.arrived(u) or u.education >= 100.0:
			continue
		var amount = 1.0 * clampf(efficiency, 0.0, 1.0) * output_factor(teacher, "school")
		u.education = minf(100.0, u.education + amount)
		learn(u, u.aptitude, amount * 0.5)
		taught = true
	if taught:
		learn(teacher, "school", 1.0 * efficiency)

func request_leisure(u: Dictionary) -> bool:
	# Never compete with urgent colony supplies or personal needs.
	if u.mood >= 38.0 or minf(colony.stocks.food, minf(colony.stocks.water, colony.stocks.oxygen)) < 30.0:
		return false
	var target = colony.labor.best_access("core", u, "leisure", 3)
	return not target.is_empty() and colony.labor.route_to(u, "leisure", "Descansar e conviver", target.dest, target.site)

func valid_unit(u: Dictionary, records: Dictionary) -> bool:
	if typeof(u.get("mood")) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(u.mood)) or u.mood < 0 or u.mood > 100:
		return false
	if typeof(u.get("education")) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(u.education)) or u.education < 0 or u.education > 100:
		return false
	if u.get("temperament") not in ["Calmo", "Curioso", "Reservado", "Impulsivo"] or u.get("aptitude") not in JOBS:
		return false
	if typeof(u.get("skills")) != TYPE_DICTIONARY or u.skills.size() != JOBS.size() or typeof(u.get("social")) != TYPE_DICTIONARY or u.social.size() > records.size():
		return false
	for kind in JOBS:
		var xp = u.skills.get(kind)
		if typeof(xp) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(xp)) or xp < 0 or xp > MAX_XP:
			return false
	for id in u.social:
		var value = u.social[id]
		if typeof(id) != TYPE_INT or id == u.id or not records.has(id) or typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(value)) or value < -100 or value > 100:
			return false
	return true

func describe(u: Dictionary) -> String:
	var lines = ["%s — %s" % [u.name, u.stage], "Temperamento: " + u.temperament, "Humor: %d%% | Educação: %d%%" % [int(u.mood), int(u.education)], "Aptidão: " + JOB_NAMES[u.aptitude], "", "HABILIDADES"]
	for kind in JOBS:
		lines.append("%s: nível %d • %.1f XP" % [JOB_NAMES[kind], level(u, kind), u.skills[kind]])
	lines.append("\nVÍNCULOS SOCIAIS")
	var found = false
	for id in u.social:
		if absf(float(u.social[id])) >= FRIEND:
			var relation = "Amizade" if u.social[id] >= FRIEND else "Rivalidade"
			lines.append("%s: %s (%d)" % [relation, colony.population.name_of(id), int(u.social[id])])
			found = true
	if not found:
		lines.append("Nenhum vínculo forte ainda.")
	return "\n".join(PackedStringArray(lines))

func create_ui(root: Control):
	window = AcceptDialog.new()
	window.title = "Sociedade e habilidades"
	window.min_size = Vector2i(500, 480)
	root.add_child(window)
	var box = VBoxContainer.new()
	window.add_child(box)
	picker = OptionButton.new()
	box.add_child(picker)
	picker.item_selected.connect(func(_index): refresh_ui())
	detail = RichTextLabel.new()
	detail.custom_minimum_size = Vector2(460, 380)
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(detail)

func open_window():
	picker.clear()
	for u in colony.units + colony.settlements.residents:
		picker.add_item(u.name, u.id)
	for index in range(picker.item_count):
		if picker.get_item_id(index) == colony.selected:
			picker.select(index)
			break
	window.popup_centered()
	refresh_ui()

func refresh_ui():
	if not is_instance_valid(window) or not window.visible:
		return
	var u = colony.population.alive(picker.get_selected_id())
	detail.text = "Selecione um colono vivo." if u.is_empty() else describe(u)
