extends RefCounted
## Local NPC trade. A visit has fixed quotes, finite inventory and purchase demand.
const NONE = Vector2i(999, 999)
const INTERVAL = 48
const STAY = 12
const RECRUIT_COST = 35
const START_CREDITS = 120
const BASE = {"metal": 4, "food": 3, "water": 3, "oxygen": 3, "components": 10, "medicine": 8}
const NAMES = {"metal": "Metal", "food": "Comida", "water": "Água", "oxygen": "Oxigênio", "components": "Componentes", "medicine": "Kits médicos"}
var colony
var state: Dictionary = fresh_state()
var ship: Node3D
var window: AcceptDialog
var summary: Label
var rows: Dictionary = {}
var recruit_button: Button

func fresh_state(at_hour: int = 0) -> Dictionary:
	return {"credits": START_CREDITS, "next_visit": at_hour + 24, "departure": -1, "pad": NONE,
		"market": {}, "passengers": [], "visits": 0, "recruited": 0}

func attach(owner: Node3D):
	colony = owner

func active() -> bool:
	return state.departure > colony.hour and colony.buildings.get(state.pad, {}).get("kind", "") == "landing_pad"

func available_pad() -> Vector2i:
	var best = NONE
	for p in colony.buildings:
		if colony.buildings[p].kind != "landing_pad":
			continue
		if colony.labor.access(p, Vector2i.ZERO).is_empty():
			continue
		if best == NONE or p.x < best.x or (p.x == best.x and p.y < best.y):
			best = p
	return best

func tick():
	if state.departure >= 0:
		if not active():
			state.departure = -1
			state.pad = NONE
			state.market.clear()
			state.passengers.clear()
			state.next_visit = colony.hour + INTERVAL
			sync_ship()
			colony.message("A nave mercante partiu.")
		return
	if colony.hour < state.next_visit:
		return
	var pad = available_pad()
	if pad == NONE or colony.environment.weather() == "storm" or colony.power < 3:
		state.next_visit = colony.hour + 1
		return
	state.pad = pad
	state.departure = colony.hour + STAY
	state.next_visit = state.departure + INTERVAL
	state.visits += 1
	for kind in BASE:
		var price = maxi(2, int(BASE[kind]) + colony.rng.randi_range(-1, 2))
		var scarcity = 2 if kind in ["components", "medicine"] else 5
		state.market[kind] = {"buy": price + 2, "sell": maxi(1, price - 1),
			"stock": colony.rng.randi_range(scarcity, scarcity * 4), "demand": colony.rng.randi_range(scarcity, scarcity * 4)}
	state.passengers = []
	for i in range(colony.rng.randi_range(1, 3)):
		state.passengers.append(colony.rng.randi_range(0, 1) == 1)
	sync_ship()
	colony.message("Nave mercante chegou! Permanece por %d horas." % STAY)

func sync_ship():
	if is_instance_valid(ship):
		ship.queue_free()
	ship = null
	if active():
		ship = colony.make_model("space/craft_cargoA.glb", 3.15, Color("c3d7df"))
		ship.position = colony.position_of(state.pad) + Vector3(0, 0.25, 0)

func lot(kind: String) -> int:
	return 1 if kind in ["components", "medicine"] else 5

func can_trade(kind: String, amount: int, buying: bool) -> bool:
	if not active() or not BASE.has(kind) or amount <= 0 or amount > 100 or colony.power < 3:
		return false
	var quote: Dictionary = state.market[kind]
	if buying:
		return quote.stock >= amount and state.credits >= quote.buy * amount
	return quote.demand >= amount and float(colony.stocks[kind]) >= amount and state.credits + quote.sell * amount <= 1000000000

func exchange(kind: String, amount: int, buying: bool) -> bool:
	if not can_trade(kind, amount, buying):
		return false
	var quote: Dictionary = state.market[kind]
	if buying:
		state.credits -= quote.buy * amount
		quote.stock -= amount
		colony.stocks[kind] += amount
	else:
		state.credits += quote.sell * amount
		quote.demand -= amount
		colony.stocks[kind] -= amount
	colony.refresh_ui()
	return true

func recruitment_problem() -> String:
	if not active() or state.passengers.is_empty():
		return "Nenhum passageiro disponível."
	if colony.power < 3:
		return "Plataforma sem energia."
	if state.credits < RECRUIT_COST:
		return "Créditos insuficientes."
	if colony.units.size() + colony.population.pregnancies() >= colony.count_kind("home") * 6:
		return "Sem vaga habitacional (inclui gestações)."
	if colony.stocks.food < 30 or colony.stocks.water < 30 or colony.stocks.oxygen < 30:
		return "Reserve 30 de cada: comida, água e oxigênio."
	if colony.labor.access(state.pad, Vector2i.ZERO).is_empty():
		return "Sem acesso à plataforma."
	return ""

func recruit() -> bool:
	if recruitment_problem() != "":
		return false
	var access = colony.labor.access(state.pad, Vector2i.ZERO)
	var female: bool = state.passengers.pop_front()
	state.credits -= RECRUIT_COST
	var u = colony.spawn_human(access.dest, female, false, [])
	state.recruited += 1
	colony.labor.choose(u)
	colony.message("%s desembarcou e se juntou à colônia." % u.name)
	colony.refresh_ui()
	return true

func valid_state(data: Dictionary, buildings: Dictionary, hour: int) -> bool:
	for key in ["credits", "next_visit", "departure", "visits", "recruited"]:
		if typeof(data.get(key)) != TYPE_INT:
			return false
	if data.credits < 0 or data.credits > 1000000000 or data.next_visit < 0 or data.visits < 0 or data.recruited < 0:
		return false
	if typeof(data.get("pad")) != TYPE_VECTOR2I or typeof(data.get("market")) != TYPE_DICTIONARY or typeof(data.get("passengers")) != TYPE_ARRAY:
		return false
	if data.departure == -1:
		return data.pad == NONE and data.market.is_empty() and data.passengers.is_empty()
	if data.departure <= hour or data.departure > hour + STAY or data.next_visit != data.departure + INTERVAL or buildings.get(data.pad, "") != "landing_pad" or data.market.size() != BASE.size() or data.passengers.size() > 3 or data.visits < 1:
		return false
	for p in data.passengers:
		if typeof(p) != TYPE_BOOL:
			return false
	for kind in BASE:
		var q = data.market.get(kind)
		if typeof(q) != TYPE_DICTIONARY:
			return false
		for key in ["buy", "sell", "stock", "demand"]:
			if typeof(q.get(key)) != TYPE_INT:
				return false
		var minimum = maxi(2, int(BASE[kind]) - 1)
		if q.buy < minimum + 2 or q.buy > int(BASE[kind]) + 4 or q.sell != q.buy - 3 or q.stock < 0 or q.stock > lot(kind) * 8 or q.demand < 0 or q.demand > lot(kind) * 8:
			return false
	return true

func status() -> String:
	if active():
		return "Mercador: %dh | %d cr" % [state.departure - colony.hour, state.credits]
	return "Mercador: %s | %d cr" % [("sem plataforma" if available_pad() == NONE else "em %dh" % maxi(0, state.next_visit - colony.hour)), state.credits]

func create_ui(root: Control):
	window = AcceptDialog.new()
	window.title = "Comércio espacial — créditos locais"
	window.min_size = Vector2i(600, 420)
	root.add_child(window)
	var box = VBoxContainer.new()
	window.add_child(box)
	summary = Label.new()
	box.add_child(summary)
	for kind in BASE:
		var row = HBoxContainer.new()
		box.add_child(row)
		var info = Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var buy = Button.new()
		buy.pressed.connect(exchange.bind(kind, lot(kind), true))
		row.add_child(buy)
		var sell = Button.new()
		sell.pressed.connect(exchange.bind(kind, lot(kind), false))
		row.add_child(sell)
		rows[kind] = {"info": info, "buy": buy, "sell": sell}
	recruit_button = Button.new()
	recruit_button.pressed.connect(recruit)
	box.add_child(recruit_button)

func open_window():
	refresh_ui()
	window.popup_centered()

func refresh_ui():
	if not is_instance_valid(window):
		return
	summary.text = status() + "\nEstoque da nave e demanda são limitados por visita."
	for kind in BASE:
		var row: Dictionary = rows[kind]
		var q: Dictionary = state.market.get(kind, {})
		var n = lot(kind)
		row.info.text = "%s: %.1f | nave: %d / procura: %d" % [NAMES[kind], colony.stocks[kind], q.get("stock", 0), q.get("demand", 0)]
		row.buy.text = "+%d (%d cr)" % [n, n * q.get("buy", 0)]
		row.sell.text = "-%d (+%d cr)" % [n, n * q.get("sell", 0)]
		row.buy.disabled = not can_trade(kind, n, true)
		row.sell.disabled = not can_trade(kind, n, false)
	var reason = recruitment_problem()
	recruit_button.text = "Recrutar (%d cr) — %d passageiro(s)" % [RECRUIT_COST, state.passengers.size()] if reason == "" else reason
	recruit_button.disabled = reason != ""
