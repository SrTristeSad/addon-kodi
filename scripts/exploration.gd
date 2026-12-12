extends RefCounted
## Remote planetary operations: one mission, one staffed control station.
## Finite remote reservoirs, with a separate read-only 3D regional view.
const NONE = Vector2i(999, 999)
const REGIONS = {
	"basalt": {"name": "Planície basáltica", "terrain": "Rochoso / -18°C", "hours": 6.0, "metal": 140, "water": 20},
	"ice": {"name": "Vale glacial", "terrain": "Gelo / -52°C", "hours": 10.0, "metal": 40, "water": 160},
	"crystal": {"name": "Cânion cristalino", "terrain": "Montanhoso / -30°C", "hours": 14.0, "metal": 220, "water": 10},
}
const MODES = {"survey": "Mapear", "outpost": "Instalar posto", "haul": "Priorizar metal", "haul_water": "Priorizar água", "supply": "Abastecer"}
const ROVER_METAL = 12.0
const ROVER_COMPONENTS = 3.0
var colony
var state: Dictionary = fresh_state()
var window: AcceptDialog
var summary: Label
var assemble_button: Button
var rows: Dictionary = {}

func fresh_state() -> Dictionary:
	var regions = {}
	for id in REGIONS:
		regions[id] = {"surveyed": false, "outpost": false, "metal": REGIONS[id].metal, "water": REGIONS[id].water}
	return {"rover": false, "regions": regions, "mission": {}, "completed": 0}

func attach(owner: Node3D):
	colony = owner

func station() -> Vector2i:
	var best = NONE
	for p in colony.buildings:
		if colony.buildings[p].kind == "expedition" and not colony.labor.access(p, Vector2i.ZERO).is_empty():
			if best == NONE or p.x < best.x or (p.x == best.x and p.y < best.y):
				best = p
	return best

func can_assemble() -> bool:
	return not state.rover and station() != NONE and colony.power >= 3 and colony.stocks.metal >= ROVER_METAL and colony.stocks.components >= ROVER_COMPONENTS

func assemble() -> bool:
	if not can_assemble():
		return false
	colony.stocks.metal -= ROVER_METAL
	colony.stocks.components -= ROVER_COMPONENTS
	state.rover = true
	colony.message("Rover de exploração montado.")
	colony.refresh_ui()
	return true

func duration(id: String, mode: String) -> float:
	return float(REGIONS[id].hours) + (4.0 if mode == "outpost" else 0.0)

func costs(mode: String) -> Dictionary:
	if mode == "outpost":
		return {"metal": 16.0, "components": 2.0}
	return {"metal": 2.0, "components": 0.0} # abstract rover supplies

func can_launch(id: String, mode: String) -> bool:
	if not REGIONS.has(id) or not MODES.has(mode) or not state.rover or not state.mission.is_empty() or station() == NONE or colony.power < 3 or colony.environment.weather() != "clear":
		return false
	var r: Dictionary = state.regions[id]
	if mode == "survey" and r.surveyed:
		return false
	if mode == "outpost" and (not r.surveyed or r.outpost):
		return false
	if mode in ["haul", "haul_water"] and (not r.outpost or r.metal + r.water <= 0):
		return false
	if mode == "supply" and not colony.settlements.can_supply(id):
		return false
	var cost = costs(mode)
	return colony.stocks.metal >= cost.metal and colony.stocks.components >= cost.components

func launch(id: String, mode: String) -> bool:
	if not can_launch(id, mode):
		return false
	var cost = costs(mode)
	colony.stocks.metal -= cost.metal
	colony.stocks.components -= cost.components
	if mode == "supply":
		colony.settlements.debit_supply()
	state.mission = {"region": id, "mode": mode, "site": station(), "progress": 0.0}
	colony.message("Expedição programada: %s / %s." % [REGIONS[id].name, MODES[mode]])
	colony.refresh_ui()
	return true

func score(u: Dictionary, site: Vector2i, distance: int) -> float:
	if state.mission.is_empty() or site != state.mission.site or u.get("robot", false) or u.child:
		return -INF
	return 48.0 + (40.0 if u.preference == "expedition" else 0.0) + colony.society.job_bonus(u, "lab") - distance * 1.4

func work(u: Dictionary, efficiency: float):
	if state.mission.is_empty() or score(u, u.site, 0) == -INF or u.task != "work" or not colony.labor.arrived(u) or colony.buildings.get(u.site, {}).get("kind", "") != "expedition" or colony.labor.reserved(u.site, "work", u.id) > 0:
		return
	if efficiency <= 0.0 or colony.environment.weather() != "clear":
		return
	var mission: Dictionary = state.mission
	mission.progress = minf(duration(mission.region, mission.mode), mission.progress + clampf(efficiency, 0.0, 1.0))
	colony.society.learn(u, "lab", efficiency * 0.5)
	if mission.progress < duration(mission.region, mission.mode):
		return
	var r: Dictionary = state.regions[mission.region]
	var name: String = REGIONS[mission.region].name
	match mission.mode:
		"survey":
			r.surveyed = true
			colony.message("Região mapeada: " + name)
		"outpost":
			r.outpost = true
			colony.message("Posto remoto instalado: " + name)
		"supply":
			colony.settlements.receive_supply(mission.region)
			colony.message("Suprimentos entregues: " + name)
		"haul", "haul_water":
			var water = mini(20, r.water) if mission.mode == "haul_water" else 0
			var metal = mini(20 - water, r.metal)
			water = mini(20 - metal, r.water)
			r.metal -= metal
			r.water -= water
			# Rover cargo is delivered when the entire round trip is complete.
			colony.stocks.metal += metal
			colony.stocks.water += water
			colony.message("Rover retornou: %d metal / %d água." % [metal, water])
	state.completed += 1
	state.mission = {}

func valid_state(data: Dictionary, buildings: Dictionary) -> bool:
	if typeof(data.get("rover")) != TYPE_BOOL or typeof(data.get("regions")) != TYPE_DICTIONARY or typeof(data.get("mission")) != TYPE_DICTIONARY or typeof(data.get("completed")) != TYPE_INT or data.completed < 0:
		return false
	if data.regions.size() != REGIONS.size():
		return false
	if data.rover and "expedition" not in buildings.values():
		return false
	for id in REGIONS:
		var r = data.regions.get(id)
		if typeof(r) != TYPE_DICTIONARY or typeof(r.get("surveyed")) != TYPE_BOOL or typeof(r.get("outpost")) != TYPE_BOOL:
			return false
		if r.outpost and not r.surveyed or r.surveyed and not data.rover:
			return false
		for key in ["metal", "water"]:
			if typeof(r.get(key)) != TYPE_INT or r[key] < 0 or r[key] > REGIONS[id][key] or (not r.outpost and r[key] != REGIONS[id][key]):
				return false
	var m: Dictionary = data.mission
	if m.is_empty():
		return true
	if not data.rover or typeof(m.get("region")) != TYPE_STRING or typeof(m.get("mode")) != TYPE_STRING or not REGIONS.has(m.region) or not MODES.has(m.mode) or typeof(m.get("site")) != TYPE_VECTOR2I or buildings.get(m.site, "") != "expedition":
		return false
	if typeof(m.get("progress")) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(m.progress)) or m.progress < 0 or m.progress >= duration(m.region, m.mode):
		return false
	var r: Dictionary = data.regions[m.region]
	return (m.mode == "survey" and not r.surveyed) or (m.mode == "outpost" and r.surveyed and not r.outpost) or (m.mode in ["haul", "haul_water"] and r.outpost) or (m.mode == "supply" and r.outpost)

func status() -> String:
	if not state.rover:
		return "Exploração: sem rover"
	if state.mission.is_empty():
		return "Exploração: rover disponível"
	var m: Dictionary = state.mission
	return "%s: %.1f/%.0fh" % [MODES[m.mode], m.progress, duration(m.region, m.mode)]

func create_ui(root: Control):
	window = AcceptDialog.new()
	window.title = "Mapa regional — expedições remotas"
	window.min_size = Vector2i(820, 410)
	root.add_child(window)
	var box = VBoxContainer.new()
	window.add_child(box)
	summary = Label.new()
	box.add_child(summary)
	assemble_button = Button.new()
	assemble_button.text = "Montar rover (12 metal + 3 comp.)"
	assemble_button.pressed.connect(assemble)
	box.add_child(assemble_button)
	for id in REGIONS:
		var row = HBoxContainer.new()
		box.add_child(row)
		var info = Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var buttons = {}
		for mode in ["survey", "outpost", "haul", "haul_water"]:
			var button = Button.new()
			button.text = MODES[mode]
			button.pressed.connect(launch.bind(id, mode))
			row.add_child(button)
			buttons[mode] = button
		var visit = Button.new()
		visit.text = "Ver 3D"
		visit.pressed.connect(colony.region_view.enter.bind(id))
		row.add_child(visit)
		var settle = Button.new()
		settle.text = "Colônia"
		settle.pressed.connect(func():
			window.hide()
			colony.settlements.open_window(id))
		row.add_child(settle)
		rows[id] = {"info": info, "buttons": buttons, "visit": visit, "settle": settle}
	var note = Label.new()
	note.text = "Mapear/transportar: 2 metal. Posto: 16 metal + 2 comp.\nAté 20 recursos por viagem, com prioridade escolhida. Operador, energia e tempo estável necessários."
	box.add_child(note)

func open_window():
	refresh_ui()
	window.popup_centered()

func refresh_ui():
	if not is_instance_valid(window):
		return
	summary.text = status() + " | Missões concluídas: %d" % state.completed
	assemble_button.disabled = not can_assemble()
	for id in REGIONS:
		var r: Dictionary = state.regions[id]
		var row: Dictionary = rows[id]
		row.info.text = "%s\n%s" % [REGIONS[id].name, REGIONS[id].terrain]
		row.visit.disabled = not r.surveyed
		row.info.text += "\n" + ("Não mapeado" if not r.surveyed else "%d M / %d A%s" % [r.metal, r.water, " | Posto ativo" if r.outpost else ""])
		row.settle.disabled = not r.outpost
		for mode in row.buttons:
			row.buttons[mode].disabled = not can_launch(id, mode)
