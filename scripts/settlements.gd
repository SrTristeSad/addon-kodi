extends RefCounted
## Separate regional residents and inventories. The main colony never schedules
## these workers; regional operations use an hourly aggregate simulation.
const KEYS = ["metal", "food", "water", "oxygen"]
const SUPPLY = {"metal": 8, "food": 4, "water": 4, "oxygen": 4}
const MODULES = {"home": ["Habitação", 8, 3], "farm": ["Estufa", 10, 1], "life": ["Suporte vital", 10, 1]}
const TRANSFER_COST = 2.0
var colony
var state: Dictionary = fresh_state()
var residents = []
var window: AcceptDialog
var picker: OptionButton
var people: OptionButton
var summary: Label
var controls: Dictionary = {}
var current_region = "basalt"

func fresh_state() -> Dictionary:
	var result = {}
	for id in ["basalt", "ice", "crystal"]:
		result[id] = {"home": 0, "farm": 0, "life": 0, "stocks": {"metal": 0.0, "food": 0.0, "water": 0.0, "oxygen": 0.0}}
	return result

func attach(owner: Node3D):
	colony = owner

func members(id: String) -> Array:
	return residents.filter(func(u): return u.region == id)

func capacity(id: String) -> int:
	return state[id].home * 2

func has_post(id: String) -> bool:
	return state.has(id) and colony.exploration.state.regions[id].outpost

func can_build(id: String, kind: String) -> bool:
	return has_post(id) and MODULES.has(kind) and state[id][kind] < MODULES[kind][2] and state[id].stocks.metal >= MODULES[kind][1]

func build(id: String, kind: String) -> bool:
	if not can_build(id, kind):
		return false
	state[id].stocks.metal -= MODULES[kind][1]
	state[id][kind] += 1
	colony.message("%s: %s instalada." % [colony.exploration.REGIONS[id].name, MODULES[kind][0]])
	colony.refresh_ui()
	return true

func can_supply(id: String) -> bool:
	if not has_post(id):
		return false
	for key in SUPPLY:
		if colony.stocks[key] < SUPPLY[key] + (2 if key == "metal" else 0):
			return false
	return true

func debit_supply():
	for key in SUPPLY:
		colony.stocks[key] -= SUPPLY[key]

func receive_supply(id: String):
	for key in SUPPLY:
		state[id].stocks[key] += SUPPLY[key]

func transport_ready() -> bool:
	return colony.exploration.state.rover and colony.exploration.state.mission.is_empty() and colony.exploration.station() != colony.exploration.NONE and colony.power >= 3 and colony.environment.weather() == "clear" and colony.stocks.metal >= TRANSFER_COST

func can_transfer(id: String, u: Dictionary) -> bool:
	if not has_post(id) or not transport_ready() or u.is_empty() or u not in colony.units:
		return false
	if u.child or u.partner != -1 or u.gestation >= 0 or u.health < 75 or u.illness >= 35 or u.injury >= 30 or u.cargo_amount > 0.001:
		return false
	var adults = 0
	for v in colony.units:
		if not v.child and v.health > 0:
			adults += 1
	var stock: Dictionary = state[id].stocks
	return adults > 1 and members(id).size() < capacity(id) and minf(stock.food, minf(stock.water, stock.oxygen)) >= 2.0

func transfer(id: String, u: Dictionary) -> bool:
	if not can_transfer(id, u):
		return false
	colony.stocks.metal -= TRANSFER_COST
	colony.labor.idle(u)
	u.region = id
	u.target = "Residente: " + colony.exploration.REGIONS[id].name
	u.node.position = Vector3.ZERO
	u.node.hide()
	colony.units.erase(u)
	residents.append(u)
	if colony.selected == u.id:
		colony.selected = -1
	colony.message(u.name + " transferido para " + colony.exploration.REGIONS[id].name)
	colony.refresh_ui()
	return true

func can_return(u: Dictionary) -> bool:
	return not u.is_empty() and u in residents and transport_ready() and colony.units.size() + colony.population.pregnancies() < colony.count_kind("home") * 6

func return_home(u: Dictionary) -> bool:
	if not can_return(u):
		return false
	colony.stocks.metal -= TRANSFER_COST
	residents.erase(u)
	u.region = ""
	colony.labor.idle(u)
	u.node.position = colony.position_of(Vector2i.ZERO)
	u.node.show()
	colony.units.append(u)
	colony.labor.choose(u)
	colony.message(u.name + " retornou à base principal.")
	colony.refresh_ui()
	return true

func tick():
	for id in state:
		var region: Dictionary = state[id]
		var local = members(id)
		if local.is_empty():
			continue
		var stock: Dictionary = region.stocks
		# Fixed regional solar installation; one worker at each active module.
		var productive = local.filter(func(u): return u.health >= 50 and minf(u.food, u.water) >= 25 and u.rest >= 20)
		var staff = 0
		if region.life > 0 and staff < productive.size():
			var worker: Dictionary = productive[staff]
			var reserve: Dictionary = colony.exploration.state.regions[id]
			if reserve.water > 0 and stock.water < 80:
				reserve.water -= 1
				stock.water += 1.0
			stock.oxygen += minf(1.0, maxf(0.0, 80.0 - stock.oxygen))
			worker.target = "Suporte vital regional"
			colony.society.learn(worker, "oxygen", 0.25)
			staff += 1
		if region.farm > 0 and staff < productive.size() and stock.water >= 0.2 and stock.food < 80:
			var worker: Dictionary = productive[staff]
			stock.water -= 0.2
			stock.food += minf(1.0, 80.0 - stock.food)
			worker.target = "Cultivo regional"
			colony.society.learn(worker, "farm", 0.25)
		for u in local:
			colony.population.apply_growth(u, false)
			colony.population.decay_needs(u)
			if u.food < 56 and stock.food >= 2:
				stock.food -= 2.0
				u.food = minf(100.0, u.food + 60)
			if u.water < 56 and stock.water >= 2:
				stock.water -= 2.0
				u.water = minf(100.0, u.water + 65)
			if u.rest < 50:
				u.rest = minf(100.0, u.rest + 20.0)
			var damage = 0.0
			var breath = minf(stock.oxygen, colony.environment.BREATH)
			stock.oxygen -= breath
			u.suit_air = maxf(0.0, u.suit_air - (colony.environment.BREATH - breath))
			if stock.oxygen > 0.0 and u.suit_air < colony.environment.AIR_MAX:
				var refill = minf(0.5, minf(stock.oxygen, colony.environment.AIR_MAX - u.suit_air))
				stock.oxygen -= refill
				u.suit_air += refill
			if u.suit_air <= 0.001:
				damage += 5.0
			if minf(u.food, u.water) <= 0:
				damage += 5.0
			damage += colony.medicine.update_condition(u, 0.0)
			if damage > 0:
				u.health -= damage / float(u.genes.resilience)
			elif u.illness < 35 and u.injury < 30:
				u.health = minf(100.0, u.health + 0.5)
			if u.health <= 0 or colony.population.age(u) >= u.life_years:
				colony.population.record_death(u, "Velhice" if colony.population.age(u) >= u.life_years else "Falta de recursos no posto")
				residents.erase(u)
				u.node.queue_free()
				colony.message(u.name + " faleceu no posto regional.")

func valid_state(data: Dictionary, exploration: Dictionary, people_data: Array) -> bool:
	if data.size() != 3:
		return false
	var counts = {}
	for id in ["basalt", "ice", "crystal"]:
		var r = data.get(id)
		if typeof(r) != TYPE_DICTIONARY or typeof(r.get("stocks")) != TYPE_DICTIONARY or r.stocks.size() != KEYS.size():
			return false
		for kind in MODULES:
			if typeof(r.get(kind)) != TYPE_INT or r[kind] < 0 or r[kind] > MODULES[kind][2] or (r[kind] > 0 and not exploration.regions[id].outpost):
				return false
		for key in KEYS:
			var value = r.stocks.get(key)
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or value < 0 or (value > 0 and not exploration.regions[id].outpost):
				return false
		counts[id] = 0
	for u in people_data:
		if typeof(u) != TYPE_DICTIONARY or typeof(u.get("region")) != TYPE_STRING:
			return false
		if u.region == "":
			continue
		if not counts.has(u.region) or not exploration.regions[u.region].outpost or u.get("child", true) or u.get("partner", 0) != -1 or u.get("gestation", 0) != -1 or u.get("cargo_amount", 1) > 0.001 or u.get("task", "") != "idle" or u.get("path", [0]) != []:
			return false
		counts[u.region] += 1
	for id in counts:
		if counts[id] > data[id].home * 2:
			return false
	return true

func create_ui(root: Control):
	window = AcceptDialog.new()
	window.title = "Colônias secundárias"
	window.min_size = Vector2i(510, 410)
	root.add_child(window)
	var box = VBoxContainer.new()
	window.add_child(box)
	picker = OptionButton.new()
	for id in state:
		picker.add_item(colony.exploration.REGIONS[id].name)
		picker.set_item_metadata(picker.item_count - 1, id)
	picker.item_selected.connect(func(index):
		current_region = picker.get_item_metadata(index)
		refresh_ui())
	box.add_child(picker)
	summary = Label.new()
	box.add_child(summary)
	for kind in MODULES:
		var b = Button.new()
		b.text = "%s (%d metal local)" % [MODULES[kind][0], MODULES[kind][1]]
		b.pressed.connect(func(): build(current_region, kind))
		box.add_child(b)
		controls[kind] = b
	var supplies = Button.new()
	supplies.text = "Enviar 8 M / 4 C / 4 A / 4 O2 (+2 M viagem)"
	supplies.pressed.connect(func(): colony.exploration.launch(current_region, "supply"))
	box.add_child(supplies)
	controls.supply = supplies
	people = OptionButton.new()
	people.item_selected.connect(func(_index): refresh_controls())
	box.add_child(people)
	var send = Button.new()
	send.text = "Transferir adulto (2 metal)"
	send.pressed.connect(func(): transfer(current_region, chosen()))
	box.add_child(send)
	controls.send = send
	var back = Button.new()
	back.text = "Retornar à base principal (2 metal)"
	back.pressed.connect(func(): return_home(chosen()))
	box.add_child(back)
	controls.back = back

func chosen() -> Dictionary:
	if people.selected < 0:
		return {}
	return colony.population.alive(people.get_selected_id())

func refresh_controls():
	var u = chosen()
	controls.send.disabled = not can_transfer(current_region, u)
	controls.back.disabled = not can_return(u)

func open_window(id: String = "basalt"):
	if state.has(id):
		current_region = id
	for i in range(picker.item_count):
		if picker.get_item_metadata(i) == current_region:
			picker.select(i)
	window.popup_centered()
	refresh_ui()

func refresh_ui():
	if not is_instance_valid(window) or not window.visible:
		return
	var r: Dictionary = state[current_region]
	var stock: Dictionary = r.stocks
	summary.text = "%s\nHabitantes: %d/%d | Estufa: %d | Suporte vital: %d\nMetal %.1f | Comida %.1f | Água %.1f | O2 %.1f" % ["Posto instalado" if has_post(current_region) else "Instale um posto primeiro", members(current_region).size(), capacity(current_region), r.farm, r.life, stock.metal, stock.food, stock.water, stock.oxygen]
	for kind in MODULES:
		controls[kind].disabled = not can_build(current_region, kind)
	controls.supply.disabled = not colony.exploration.can_launch(current_region, "supply")
	var prior = people.get_selected_id()
	people.clear()
	for u in colony.units + members(current_region):
		people.add_item("%s | %s | Saúde %d%%" % [u.name, "Principal" if u.region == "" else "Posto", int(u.health)], u.id)
		if u.id == prior:
			people.select(people.item_count - 1)
	refresh_controls()
