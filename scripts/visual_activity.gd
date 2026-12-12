extends RefCounted
## Presentation only: no random draws, resource changes or saved state.
const MACHINES = ["mine", "water", "oxygen", "farm", "lab", "workshop", "clinic", "school", "expedition", "robot_dock", "solar", "solar_array"]
const ACTIVE = Color("5bdca5")
const IDLE = Color("8996a5")
const OFF = Color("efad62")
var colony
var indicators: Dictionary = {}
var phase = 0.0
var enabled = true
var dust: Node3D
var wind_time = 0.0

func attach(owner: Node3D):
	colony = owner

func reset():
	indicators.clear()
	phase = 0.0
	dust = null
	wind_time = 0.0

func state_at(site: Vector2i) -> String:
	var kind = colony.buildings.get(site, {}).get("kind", "")
	if kind not in MACHINES:
		return "idle"
	if kind in ["solar", "solar_array"]:
		return "active" if colony.power > 3 else "off"
	if colony.power <= 0:
		return "off"
	for u in colony.units + colony.robots.actors:
		if u.health <= 0 or u.site != site or not colony.labor.arrived(u):
			continue
		if u.get("robot", false) and u.battery <= 0 and kind != "robot_dock":
			continue
		if u.task == "work" or (kind == "robot_dock" and u.task == "charge"):
			return "active"
	return "idle"

func add_site(site: Vector2i, force: bool = false):
	if not force and DisplayServer.get_name() == "headless":
		return
	var kind: String = colony.buildings[site].kind
	if kind not in MACHINES or indicators.has(site):
		return
	var holder = Node3D.new()
	holder.name = "ActivityIndicator"
	colony.world.add_child(holder)
	holder.position = colony.position_of(site) + Vector3(1.55, 0.0, 1.55)
	var post = colony.primitive(Vector3(0.12, 0.62, 0.12), Color("394c57"), holder)
	post.position.y = 0.31
	var lamp = colony.primitive(Vector3(0.24, 0.22, 0.24), IDLE, holder)
	lamp.position.y = 0.73
	var mat = lamp.material_override as StandardMaterial3D
	mat.emission_enabled = true
	mat.emission = IDLE
	mat.emission_energy_multiplier = 0.35
	var sparks = Node3D.new()
	sparks.name = "WorkingEffect"
	holder.add_child(sparks)
	var color: Color = colony.BUILD[kind][3].lightened(0.32)
	for i in range(4):
		var dot = colony.primitive(Vector3.ONE * 0.13, color, sparks)
		var glow = dot.material_override as StandardMaterial3D
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.position = Vector3(0, 0.95 + i * 0.13, 0)
	sparks.hide()
	indicators[site] = {"node": holder, "material": mat, "effect": sparks, "state": "idle", "kind": kind}
	update(0.0)

func set_enabled(value: bool):
	enabled = value
	update(0.0)

func create_weather(force: bool = false):
	if not force and DisplayServer.get_name() == "headless":
		return
	if is_instance_valid(dust):
		return
	dust = Node3D.new()
	dust.name = "StormDust"
	colony.world.add_child(dust)
	for i in range(44):
		var streak = colony.primitive(Vector3(1.0 + float(i % 4) * 0.22, 0.045, 0.065), Color("c8aa8e"), dust)
		var mat = streak.material_override as StandardMaterial3D
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = 0.42
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		streak.rotation.y = -0.15
	dust.hide()

func update(delta: float):
	wind_time = fposmod(wind_time + maxf(0.0, delta) * 9.0, 100.0)
	if is_instance_valid(dust):
		dust.visible = enabled and colony.environment.weather() == "storm"
		if dust.visible:
			for i in range(dust.get_child_count()):
				var streak = dust.get_child(i) as Node3D
				streak.position = Vector3(fposmod(float(i * 17) + wind_time, 100.0) - 50.0, 0.18 + float(i % 7) * 0.28, float(posmod(i * 31, 100)) - 50.0)
				streak.position.y += colony.ground_height(streak.position.x, streak.position.z)
	phase = fposmod(phase + maxf(0.0, delta) * 3.0, TAU)
	for site in indicators:
		var item = indicators[site]
		if not is_instance_valid(item.node):
			continue
		var status = state_at(site)
		item.state = status
		var tint = ACTIVE if status == "active" else (OFF if status == "off" else IDLE)
		item.material.albedo_color = tint
		item.material.emission = tint
		item.material.emission_energy_multiplier = 0.8 if status == "active" else 0.25
		item.node.visible = enabled
		item.effect.visible = status == "active"
		if status == "active":
			for i in range(item.effect.get_child_count()):
				var dot = item.effect.get_child(i) as Node3D
				var angle = phase + float(i) * TAU / 4.0
				match item.kind:
					"mine", "workshop":
						var rise = fposmod(angle, TAU) / TAU
						dot.position = Vector3(cos(angle) * rise * 0.42, 0.85 + rise * 0.62, sin(angle) * rise * 0.42)
					"water", "oxygen":
						dot.position = Vector3(cos(angle) * 0.13, 0.85 + fposmod(angle, TAU) / TAU * 0.7, sin(angle) * 0.13)
					"farm":
						dot.position = Vector3(cos(angle * 0.5) * 0.26, 0.88 + float(i % 2) * 0.15, sin(angle * 0.5) * 0.26)
					_:
						dot.position = Vector3(cos(angle) * 0.25, 1.06, sin(angle) * 0.25)
