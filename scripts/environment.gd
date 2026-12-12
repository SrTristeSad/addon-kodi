extends RefCounted
## Hour-based life support. Access cells of pressurized structures are an
## abstraction of indoor/airlock space until walkable interiors are implemented.
const AIR_MAX = 6.0
const AIR_LOW = 3.0
const BREATH = 0.23
const REFILL = 1.6
const SHELTERS = ["core", "home", "farm", "lab", "workshop"]
var colony

func attach(owner: Node3D):
	colony = owner

func init_unit(u: Dictionary):
	u.suit_air = AIR_MAX
	u.exposure = 0.0

func weather_at(at_hour: int) -> String:
	# Predictable from seed and clock, including after saving/loading.
	# Give the opening five days time to establish life support.
	var day = int(at_hour / 24)
	var phase = posmod(colony.seed_value, 3)
	if day < 6 or posmod(day - 6, 5) != phase:
		return "clear"
	var h = posmod(at_hour, 24)
	if h >= 12 and h < 15:
		return "warning"
	if h >= 15 and h < 22:
		return "storm"
	return "clear"

func weather() -> String:
	return weather_at(colony.hour)

func advance_weather():
	var now = weather()
	if now == weather_at(colony.hour - 1):
		return
	match now:
		"warning": colony.message("Alerta: tempestade em até 3 horas. Procurem abrigo.")
		"storm": colony.message("Tempestade planetária! Energia solar reduzida.")
		"clear": colony.message("Tempestade encerrada. Atividades externas liberadas.")

func temperature() -> int:
	if weather() == "storm":
		return -65
	return -8 if posmod(colony.hour, 24) in range(6, 18) else -35

func solar_factor() -> float:
	return 0.45 if weather() == "storm" else 1.0

func is_sheltered(u: Dictionary) -> bool:
	if u.stage == "Bebê":
		return true # Care of infants is still abstract.
	var cell = colony.cell_of(u.node.position)
	if u.node.position.distance_to(colony.position_of(cell)) > 0.25:
		return false
	for off in colony.labor.DIRECTIONS:
		var p = cell + off
		if colony.buildings.has(p) and colony.buildings[p].kind in SHELTERS:
			return true
	return false

func breathable(u: Dictionary) -> bool:
	return is_sheltered(u) and colony.stocks.oxygen > 0.001

func use_air(u: Dictionary) -> float:
	var shelter = is_sheltered(u)
	var breath = BREATH * (0.65 if u.child else 1.0)
	var required = breath
	if shelter:
		var indoor = minf(required, float(colony.stocks.oxygen))
		colony.stocks.oxygen -= indoor
		required -= indoor
	var provided = minf(required, float(u.suit_air))
	u.suit_air = maxf(0.0, u.suit_air - provided)
	if shelter and colony.stocks.oxygen > 0.0:
		var refill = minf(REFILL, minf(AIR_MAX - u.suit_air, float(colony.stocks.oxygen)))
		u.suit_air += refill
		colony.stocks.oxygen -= refill
	if shelter:
		u.exposure = maxf(0.0, u.exposure - 16.0)
	elif weather() == "storm":
		u.exposure = minf(100.0, u.exposure + 18.0)
	else:
		u.exposure = maxf(0.0, u.exposure - 4.0)
	var damage = 0.0
	if required - provided > 0.001:
		damage += 5.0
	if u.exposure >= 65.0:
		damage += 3.0
	return damage

func shelter_access(u: Dictionary) -> Dictionary:
	var best = {}
	for kind in SHELTERS:
		var candidate = colony.labor.best_access(kind, u)
		if not candidate.is_empty() and (best.is_empty() or candidate.distance < best.distance):
			best = candidate
	return best

func redirect(u: Dictionary) -> bool:
	# A reserved task is released when EVA needs interrupt it; cargo stays intact.
	if u.stage == "Bebê" or u.health <= 0:
		return false
	var sheltered = is_sheltered(u)
	var storm = weather() != "clear"
	var needs_air = u.suit_air <= AIR_LOW and colony.stocks.oxygen > BREATH
	if u.task == "shelter":
		var must_stay = storm or (u.suit_air < AIR_MAX - 0.05 and colony.stocks.oxygen > BREATH)
		if not must_stay:
			colony.labor.choose(u)
			return true
		if sheltered or not u.path.is_empty():
			return true
	if not storm and not needs_air:
		return false
	# Let indoor meals and sleep continue, and urgent food/water trips reach core.
	if sheltered and u.task in ["eat", "drink", "sleep", "rest"] and (u.path.is_empty() or not storm):
		return false
	if storm and sheltered and u.task == "work" and colony.buildings.has(u.site) and colony.buildings[u.site].kind in SHELTERS and u.path.is_empty():
		return false
	var target = shelter_access(u)
	if target.is_empty():
		return false
	return colony.labor.route_to(u, "shelter", "Abrigo: tempestade" if storm else "Recarregar O2", target.dest, target.site)

func describe() -> String:
	var names = {"clear": "Estável", "warning": "Alerta de tempestade", "storm": "Tempestade"}
	return "%s | %d°C" % [names[weather()], temperature()]

func sync_visual(u: Dictionary):
	if DisplayServer.get_name() == "headless":
		return
	var holder = u.node as Node3D
	var gear = holder.get_node_or_null("EVA") as Node3D
	if gear == null:
		gear = Node3D.new()
		gear.name = "EVA"
		holder.add_child(gear)
		# Temporary accessories on the normalized character holder, not a new rig.
		var helmet = MeshInstance3D.new()
		var sphere = SphereMesh.new()
		sphere.radius = 0.37
		sphere.height = 0.74
		helmet.mesh = sphere
		var glass = StandardMaterial3D.new()
		glass.albedo_color = Color(0.48, 0.78, 0.91, 0.27)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.roughness = 0.22
		helmet.material_override = glass
		gear.add_child(helmet)
		helmet.position.y = 1.38
		var pack = colony.primitive(Vector3(0.38, 0.52, 0.22), Color("d2d9df"), gear)
		pack.position = Vector3(0, 0.83, -0.28)
	gear.visible = not breathable(u) and u.stage != "Bebê"
