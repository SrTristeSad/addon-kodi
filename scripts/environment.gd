extends RefCounted
## Hour-based life support. Shelter is restricted to the walkable indoor cells.
const AIR_MAX = 6.0
const AIR_LOW = 3.0
const BREATH = 0.23
const REFILL = 1.6
const SHELTERS = ["core", "home", "farm", "lab", "workshop", "corridor", "clinic", "school", "expedition"]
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
	return colony.habitat.inside(u.node.position)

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
	if sheltered and u.task in ["eat", "drink", "sleep", "rest", "treat", "study", "leisure"] and (u.path.is_empty() or not storm):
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

func sync_visual(u: Dictionary, force: bool = false, regional: bool = false):
	if not force and DisplayServer.get_name() == "headless":
		return
	var holder = u.node as Node3D
	var casual = holder.get_node_or_null("BodyVisual") as Node3D
	if casual == null:
		return
	var needs_suit = (regional or not breathable(u)) and u.stage != "Bebê"
	var gear = holder.get_node_or_null("EVA") as Node3D
	if needs_suit and gear == null:
		var version = "A" if posmod(u.id, 2) == 0 else "B"
		var path = "human/eva-" + version + ".glb"
		gear = colony.make_model(path, 1.65, Color("d8e1e8"), true)
		gear.name = "EVA"
		gear.reparent(holder, false)
		gear.transform = Transform3D.IDENTITY
		# Geometry fallback still has a recognizable helmet and life-support pack.
		if not ResourceLoader.exists("res://assets/" + path):
			var helmet = colony.primitive(Vector3(0.65, 0.52, 0.60), Color("254655"), gear)
			helmet.position.y = 1.5
			var pack = colony.primitive(Vector3(0.48, 0.65, 0.26), Color("c6cbd2"), gear)
			pack.position = Vector3(0, 0.87, -0.38)
		colony.play_anim(holder, colony.labor.animation(u))
	casual.visible = not needs_suit
	if is_instance_valid(gear):
		gear.visible = needs_suit
