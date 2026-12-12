extends RefCounted
## Separate read-only scene. Simulation and all economic state remain in the
## colony and Exploration; the view never consumes simulation RNG or resources.
const THEMES = {
	"basalt": [Color("343f50"), Color("64717c"), Color("424753")],
	"ice": [Color("729db3"), Color("c5e6eb"), Color("a9ced9")],
	"crystal": [Color("584260"), Color("a584af"), Color("684d79")],
}
var colony
var active = ""
var scene: Node3D
var rover: Node3D
var post: Node3D
var markers: Dictionary = {}
var base_camera: Dictionary = {}
var base_panels: Array = []
var base_visibility: Array = []
var panel: PanelContainer
var summary: Label
var buttons: Dictionary = {}
var shown_counts: Dictionary = {}
var settlement_scene: Node3D
var settlement_signature = ""

func attach(owner: Node3D):
	colony = owner

func create_ui(root: Control, panels: Array):
	base_panels = panels
	panel = PanelContainer.new()
	root.add_child(panel)
	panel.position = Vector2(12, 78)
	var box = VBoxContainer.new()
	panel.add_child(box)
	summary = Label.new()
	box.add_child(summary)
	for mode in ["outpost", "haul", "haul_water"]:
		var button = Button.new()
		button.text = colony.exploration.MODES[mode]
		button.pressed.connect(launch.bind(mode))
		box.add_child(button)
		buttons[mode] = button
	var settlement_button = Button.new()
	settlement_button.text = "Gerenciar posto / moradores"
	settlement_button.pressed.connect(func(): colony.settlements.open_window(active))
	box.add_child(settlement_button)
	var map_button = Button.new()
	map_button.text = "Mapa regional"
	map_button.pressed.connect(colony.exploration.open_window)
	box.add_child(map_button)
	var back = Button.new()
	back.text = "Voltar à colônia (Esc)"
	back.pressed.connect(leave)
	box.add_child(back)
	panel.hide()

func launch(mode: String):
	if active != "":
		colony.exploration.launch(active, mode)

func camera_state() -> Dictionary:
	if active != "":
		return base_camera.duplicate()
	return {"position": colony.camera_pivot.position, "yaw": colony.camera_pivot.rotation.y, "size": colony.camera.size}

func can_visit(id: String) -> bool:
	return colony.exploration.REGIONS.has(id) and colony.exploration.state.regions[id].surveyed

func enter(id: String) -> bool:
	if not can_visit(id):
		return false
	if active != "":
		leave()
	base_camera = camera_state()
	if colony.build_mode != "":
		colony.select_build(colony.build_mode)
	colony.cursor.hide()
	colony.world.hide()
	base_visibility.clear()
	for item in base_panels:
		base_visibility.append(item.visible)
		item.hide()
	active = id
	scene = Node3D.new()
	colony.add_child(scene)
	build_scene()
	colony.camera_pivot.position = Vector3.ZERO
	colony.camera_pivot.rotation_degrees.y = 35.0
	colony.camera.size = 43.0
	colony.exploration.window.hide()
	panel.show()
	refresh()
	update_rover(0.0, true)
	return true

func leave():
	if active == "":
		return
	scene.free()
	scene = null
	rover = null
	post = null
	settlement_scene = null
	settlement_signature = ""
	markers.clear()
	shown_counts.clear()
	active = ""
	colony.world.show()
	colony.camera_pivot.position = base_camera.position
	colony.camera_pivot.rotation.y = base_camera.yaw
	colony.camera.size = base_camera.size
	base_camera.clear()
	for i in range(base_panels.size()):
		base_panels[i].visible = base_visibility[i]
	base_visibility.clear()
	panel.hide()

func model(path: String, width: float, tint: Color, at: Vector3) -> Node3D:
	var node = colony.make_model(path, width, tint)
	node.reparent(scene, false)
	node.position = at
	return node

func block(size: Vector3, tint: Color, at: Vector3) -> MeshInstance3D:
	var node = colony.primitive(size, tint, scene)
	node.position = at
	return node

func build_scene():
	var palette: Array = THEMES[active]
	var random = RandomNumberGenerator.new()
	random.seed = int(colony.seed_value) + active.hash()
	var noise = FastNoiseLite.new()
	noise.seed = int(random.randi())
	noise.frequency = 0.12
	block(Vector3(100, 0.5, 100), palette[0], Vector3(0, -0.35, 0))
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-25, 25):
		for z in range(-25, 25):
			var a = Vector3(x * 2.0, -0.045, z * 2.0)
			var b = a + Vector3(2, 0, 0)
			var c = a + Vector3(0, 0, 2)
			var d = a + Vector3(2, 0, 2)
			for point in [a, b, c, b, d, c]:
				var n = (noise.get_noise_2d(point.x, point.z) + 1.0) * 0.5
				surface.set_normal(Vector3.UP)
				surface.set_color(palette[0].lerp(palette[1], n))
				surface.add_vertex(point)
	var terrain = MeshInstance3D.new()
	terrain.mesh = surface.commit()
	var material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	terrain.material_override = material
	scene.add_child(terrain)
	block(Vector3(46, 0.08, 3.0), palette[2], Vector3(0, 0.04, 0))
	# Decoration is outside the driving corridor, depot and reserve marker rows.
	for j in range(38):
		var x = random.randf_range(-43, 43)
		var z = random.randf_range(23, 43) * (-1 if j % 2 == 0 else 1)
		var path = "space/rock_crystals.glb" if active == "crystal" else "space/rock_largeA.glb"
		if active == "ice":
			var ice = block(Vector3(random.randf_range(1.8, 4.0), random.randf_range(0.8, 3.8), 2.3), palette[1], Vector3(x, 0.6, z))
			ice.rotation.y = random.randf_range(0, TAU)
		else:
			var stone = model(path, random.randf_range(1.5, 4.8), palette[2], Vector3(x, 0, z))
			stone.rotation.y = random.randf_range(0, TAU)
	post = Node3D.new()
	scene.add_child(post)
	var hub = model("alien/GeodesicDome.gltf", 4.3, Color("a1bbc4"), Vector3(12, 0, 5))
	hub.reparent(post, true)
	var solar = model("alien/SolarPanel_Ground.gltf", 3.0, Color("4c8bbb"), Vector3(17, 0, 5))
	solar.reparent(post, true)
	var crate = model("alien/Pickup_Crate.gltf", 1.4, Color("c3ae87"), Vector3(12, 0, 9))
	crate.reparent(post, true)
	for key in ["metal", "water"]:
		var nodes: Array = []
		var count = ceili(float(colony.exploration.REGIONS[active][key]) / 20.0)
		for index in range(count):
			var x = -20.0 + float(index % 6) * 5.0
			var z = (-8.0 - float(index / 6) * 5.0) if key == "metal" else (8.0 + float(index / 6) * 5.0)
			var at = Vector3(x, 0, z)
			if key == "metal":
				nodes.append(model("space/rock_crystals.glb", 2.5, Color("b694d8"), at))
			else:
				var deposit = block(Vector3(2.8, 0.45, 2.8), Color("79d5ee"), at + Vector3(0, 0.22, 0))
				nodes.append(deposit)
		markers[key] = nodes
	rover = model("alien/Rover_1.gltf", 2.7, Color("cbb38b"), Vector3(-22, 0, 0))

func refresh():
	if active == "":
		return
	var ex = colony.exploration
	var r: Dictionary = ex.state.regions[active]
	post.visible = r.outpost
	refresh_settlement()
	for key in markers:
		var count = ceili(float(r[key]) / 20.0)
		if shown_counts.get(key, -1) != count:
			for i in range(markers[key].size()):
				markers[key][i].visible = i < count
			shown_counts[key] = count
	for mode in buttons:
		buttons[mode].disabled = not ex.can_launch(active, mode)
	summary.text = "%s\n%s\nMetal: %d | Água: %d\n%s\n%s\nColônia continua simulando.\nMarcadores: até 20 unidades cada." % [ex.REGIONS[active].name, ex.REGIONS[active].terrain, r.metal, r.water, "Posto instalado" if r.outpost else "Sem posto", ex.status()]

	summary.text += "\nMoradores: %d/%d" % [colony.settlements.members(active).size(), colony.settlements.capacity(active)]

func refresh_settlement():
	var data: Dictionary = colony.settlements.state[active]
	var residents = colony.settlements.members(active)
	var ids = []
	for u in residents:
		ids.append([u.id, u.stage, int(colony.population.age(u))])
	var signature = str([data.home, data.farm, data.life, data.mine, ids])
	if signature == settlement_signature and is_instance_valid(settlement_scene):
		return
	if is_instance_valid(settlement_scene):
		settlement_scene.free()
	settlement_scene = Node3D.new()
	scene.add_child(settlement_scene)
	settlement_signature = signature
	for i in range(data.home):
		var home = model("alien/House_Single.gltf", 4.0, Color("e0aa78"), Vector3(24 + i * 5, 0, 7))
		home.reparent(settlement_scene, true)
	if data.farm > 0:
		var farm = model("space/hangar_roundGlass.glb", 4.0, Color("78a962"), Vector3(24, 0, 13))
		farm.reparent(settlement_scene, true)
	if data.life > 0:
		var life = model("space/machine_generator.glb", 3.5, Color("9ce2df"), Vector3(30, 0, 13))
		life.reparent(settlement_scene, true)
	if data.mine > 0:
		var mine = model("space/machine_wireless.glb", 3.5, Color("b58ca5"), Vector3(36, 0, 13))
		mine.reparent(settlement_scene, true)
	for i in range(residents.size()):
		var u: Dictionary = residents[i]
		var sex = "female" if u.female else "male"
		var avatar = colony.make_model("human/character-" + sex + "-" + u.variant + ".glb", 1.65, Color("c3a8da") if u.female else Color("a6c6e2"), true)
		avatar.reparent(settlement_scene, false)
		avatar.position = Vector3(23 + i * 2.0, 0, 3.8)
		avatar.scale = u.node.scale
		var display_unit = u.duplicate()
		display_unit.node = avatar
		colony.environment.sync_visual(display_unit, false, true)
		colony.play_anim(avatar, "idle")

func update_rover(delta: float, snap: bool = false):
	if active == "" or not is_instance_valid(rover):
		return
	var ex = colony.exploration
	var m: Dictionary = ex.state.mission
	var moving = not m.is_empty() and m.region == active
	var was_visible = rover.visible
	rover.visible = moving
	if not moving:
		return
	var fraction = clampf(float(m.progress) / ex.duration(m.region, m.mode), 0.0, 1.0)
	# The outward and return legs are a visualization of authoritative progress.
	var travel = 1.0 - absf(2.0 * fraction - 1.0)
	var target = Vector3(lerpf(-22.0, 18.0, travel), 0.0, 0.0)
	rover.position = target if snap or not was_visible else rover.position.move_toward(target, delta * 9.0)
	rover.rotation.y = PI / 2.0 if fraction <= 0.5 else -PI / 2.0
