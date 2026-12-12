extends RefCounted
## Research is earned only by a colonist working at a lab. Components must be
## manufactured from metal and delivered to command before they can be spent.
const TECHS = {
	"fabrication": {"name": "Engenharia industrial", "cost": 12.0, "requires": "", "effect": "Desbloqueia oficina, componentes, estação robótica, defesa e exploração."},
	"life_support": {"name": "Suporte vital eficiente", "cost": 20.0, "requires": "fabrication", "effect": "+25% de produção de oxigênio."},
	"solar_energy": {"name": "Energia solar avançada", "cost": 30.0, "requires": "fabrication", "effect": "Desbloqueia o painel solar avançado."},
}
const COMPONENT_GOAL = 12.0
const SOLAR_COMPONENTS = 4.0
var colony
var state: Dictionary = fresh_state()
var window: AcceptDialog
var summary: Label
var research_buttons: Dictionary = {}
var manufacture_toggle: CheckButton
var cancel_button: Button

func fresh_state() -> Dictionary:
	return {"active": "", "progress": {"fabrication": 0.0, "life_support": 0.0, "solar_energy": 0.0}, "fabricate": false}

func attach(world: Node3D):
	colony = world

func completed(id: String, data: Dictionary = {}) -> bool:
	var source = state if data.is_empty() else data
	return TECHS.has(id) and float(source.progress.get(id, 0)) >= float(TECHS[id].cost)

func requirements_met(id: String, data: Dictionary = {}) -> bool:
	if not TECHS.has(id):
		return false
	var required: String = TECHS[id].requires
	return required.is_empty() or completed(required, data)

func unlocked(kind: String, data: Dictionary = {}) -> bool:
	match kind:
		"workshop", "robot_dock", "guard_post", "turret", "expedition", "garage":
			return completed("fabrication", data)
		"solar_array":
			return completed("solar_energy", data)
	return true

func can_build(kind: String) -> bool:
	return unlocked(kind) and (kind != "solar_array" or colony.stocks.components >= SOLAR_COMPONENTS) and (kind != "turret" or colony.stocks.components >= colony.defense.TURRET_COMPONENTS) and (kind != "garage" or colony.stocks.components >= colony.ground_transport.COMPONENTS)

func spend_build(kind: String):
	if kind == "solar_array":
		colony.stocks.components -= SOLAR_COMPONENTS
	if kind == "garage":
		colony.stocks.components -= colony.ground_transport.COMPONENTS
	if kind == "turret":
		colony.stocks.components -= colony.defense.TURRET_COMPONENTS

func research_available() -> bool:
	return not state.active.is_empty() and requirements_met(state.active) and not completed(state.active)

func select_project(id: String) -> bool:
	if not requirements_met(id) or completed(id):
		return false
	state.active = id
	colony.message("Pesquisa selecionada: " + TECHS[id].name)
	refresh_ui()
	return true

func cancel_project():
	state.active = ""
	refresh_ui()

func research(amount: float):
	if amount <= 0.0 or not research_available():
		return
	var id: String = state.active
	state.progress[id] = minf(TECHS[id].cost, state.progress[id] + amount)
	if completed(id):
		state.active = ""
		colony.message("Tecnologia concluída: " + TECHS[id].name)

func in_transit() -> float:
	var total = 0.0
	for u in colony.units + colony.robots.actors:
		if u.cargo_kind == "components":
			total += u.cargo_amount
	return total

func fabrication_available() -> bool:
	return state.fabricate and completed("fabrication") and colony.stocks.metal >= 2.0 and colony.stocks.components + in_transit() < COMPONENT_GOAL - 0.001

func fabricate(amount: float) -> float:
	if not fabrication_available() or amount <= 0.0:
		return 0.0
	var output = minf(amount, minf(colony.stocks.metal / 2.0, COMPONENT_GOAL - colony.stocks.components - in_transit()))
	colony.stocks.metal -= output * 2.0
	return output

func set_fabrication(enabled: bool):
	state.fabricate = enabled and completed("fabrication")
	refresh_ui()

func valid_state(data: Dictionary) -> bool:
	if typeof(data.get("active")) != TYPE_STRING or typeof(data.get("progress")) != TYPE_DICTIONARY or typeof(data.get("fabricate")) != TYPE_BOOL:
		return false
	if data.progress.size() != TECHS.size():
		return false
	for id in TECHS:
		var amount = data.progress.get(id)
		if typeof(amount) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(amount)) or amount < 0 or amount > TECHS[id].cost:
			return false
	for id in TECHS:
		if data.progress[id] > 0 and not requirements_met(id, data):
			return false
	if not data.active.is_empty() and (not requirements_met(data.active, data) or completed(data.active, data)):
		return false
	return not data.fabricate or completed("fabrication", data)

func research_status() -> String:
	if not research_available():
		return "Nenhuma pesquisa selecionada."
	return "%s: %.1f / %.0f" % [TECHS[state.active].name, state.progress[state.active], TECHS[state.active].cost]

func create_ui(root: Control):
	window = AcceptDialog.new()
	window.title = "Pesquisa e indústria"
	window.min_size = Vector2i(600, 420)
	root.add_child(window)
	var content = VBoxContainer.new()
	window.add_child(content)
	summary = Label.new()
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(summary)
	for id in TECHS:
		var label = Label.new()
		label.text = TECHS[id].effect
		content.add_child(label)
		var button = Button.new()
		button.pressed.connect(select_project.bind(id))
		content.add_child(button)
		research_buttons[id] = button
	cancel_button = Button.new()
	cancel_button.text = "Pausar pesquisa (preserva pontos)"
	cancel_button.pressed.connect(cancel_project)
	content.add_child(cancel_button)
	content.add_child(HSeparator.new())
	manufacture_toggle = CheckButton.new()
	manufacture_toggle.text = "Fabricar componentes (2 metal por unidade; estoque-alvo: 12)"
	manufacture_toggle.toggled.connect(set_fabrication)
	content.add_child(manufacture_toggle)
	refresh_ui()

func open_window():
	refresh_ui()
	window.popup_centered()

func close_window():
	if is_instance_valid(window):
		window.hide()

func refresh_ui():
	if not is_instance_valid(window):
		return
	summary.text = "%s\nLaboratórios: %d | Oficinas: %d | Componentes: %.1f (+%.1f em transporte)\nPesquisas dependem de trabalhadores e energia." % [research_status(), colony.count_kind("lab"), colony.count_kind("workshop"), colony.stocks.components, in_transit()]
	for id in TECHS:
		var status = "Concluída" if completed(id) else ("Em andamento" if state.active == id else ("Selecionar" if requirements_met(id) else "Bloqueada"))
		var button: Button = research_buttons[id]
		button.text = "%s | %.1f / %.0f | %s" % [TECHS[id].name, state.progress[id], TECHS[id].cost, status]
		button.disabled = completed(id) or not requirements_met(id) or state.active == id
	cancel_button.disabled = state.active.is_empty()
	manufacture_toggle.disabled = not completed("fabrication")
	manufacture_toggle.set_pressed_no_signal(state.fabricate)
	for kind in colony.build_buttons:
		var button: Button = colony.build_buttons[kind]
		button.disabled = not can_build(kind) or colony.stocks.metal < colony.BUILD[kind][1]
		button.tooltip_text = "Pesquisa necessária" if not unlocked(kind) else ("Metal insuficiente" if colony.stocks.metal < colony.BUILD[kind][1] else ("Componentes insuficientes" if not can_build(kind) else ""))
		if button.disabled and colony.build_mode == kind:
			colony.select_build(kind)
