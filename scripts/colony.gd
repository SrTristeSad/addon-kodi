extends Node3D
## Prototype: one simulation tick = one colony hour. All stocks are abstract units.
const Labor = preload("res://scripts/labor.gd")
const Population = preload("res://scripts/population.gd")
const Ecology = preload("res://scripts/ecology.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const Technology = preload("res://scripts/technology.gd")
const EnvironmentSim = preload("res://scripts/environment.gd")
const Habitat = preload("res://scripts/habitat.gd")
const Robots = preload("res://scripts/robots.gd")
const Medicine = preload("res://scripts/medicine.gd")
const Trade = preload("res://scripts/trade.gd")
const Defense = preload("res://scripts/defense.gd")
const Society = preload("res://scripts/society.gd")
const Exploration = preload("res://scripts/exploration.gd")
const Settlements = preload("res://scripts/settlements.gd")
const RegionView = preload("res://scripts/region_view.gd")
const VisualActivity = preload("res://scripts/visual_activity.gd")
const DetailVisual = preload("res://scripts/detail_visual.gd")
const PlanetTerrain = preload("res://scripts/planet_terrain.gd")
const GroundTransport = preload("res://scripts/ground_transport.gd")
const Construction = preload("res://scripts/construction.gd")
const Landworks = preload("res://scripts/landworks.gd")
const CELL = 4.0
const RADIUS = 12
const DAY = 24
const FEMALE_VARIANTS = ["a", "b", "c", "d", "e", "f"]
const MALE_VARIANTS = ["a", "b", "c", "d", "e", "f", "g"]
const ROCKS = ["alien/Rock_1.gltf", "alien/Rock_2.gltf", "alien/Rock_4.gltf", "space/rock_largeB.glb", "space/rock_crystalsLargeA.glb", "space/crater.glb", "space/craterLarge.glb"]
const FLORA = ["alien/Tree_Spiral_1.gltf", "alien/Tree_Lava_1.gltf", "alien/Tree_Blob_1.gltf", "alien/Tree_Spikes_1.gltf", "alien/Bush_1.gltf", "alien/Grass_2.gltf"]

const BUILD = {
	"core": ["Comando", 0, "space/hangar_roundA.glb", Color("b5cad9")],
	"home": ["Habitação", 16, "alien/House_Single.gltf", Color("e0aa78")],
	"solar": ["Painel solar", 10, "alien/SolarPanel_Ground.gltf", Color("3769a7")],
	"water": ["Extrator de água", 15, "space/machine_barrelLarge.glb", Color("65bacc")],
	"oxygen": ["Gerador de O2", 15, "space/machine_generatorLarge.glb", Color("9ce2df")],
	"farm": ["Estufa", 20, "space/hangar_roundGlass.glb", Color("78a962")],
	"mine": ["Mineradora", 18, "space/machine_wirelessCable.glb", Color("b58ca5")],
	"lab": ["Laboratório", 18, "alien/GeodesicDome.gltf", Color("82afbe")],
	"workshop": ["Oficina", 20, "space/hangar_largeA.glb", Color("bd977a")],
	"solar_array": ["Solar avançado", 25, "alien/SolarPanel_Ground.gltf", Color("79b4df")],
	"corridor": ["Corredor", 6, "space/corridor_cross.glb", Color("8aa9b5")],
	"school": ["Escola", 18, "alien/House_Long.gltf", Color("b9b87f")],
	"clinic": ["Hospital", 24, "space/hangar_roundB.glb", Color("e1e9e8")],
	"robot_dock": ["Estação robótica", 22, "space/hangar_smallB.glb", Color("d3aa54")],
	"guard_post": ["Posto de guarda", 16, "space/hangar_smallA.glb", Color("b2a18a")],
	"turret": ["Torre defensiva", 24, "space/turret_single.glb", Color("b08065")],
	"expedition": ["Controle de rover", 22, "space/satelliteDish_large.glb", Color("9bafcf")],
	"garage": ["Garagem de rover", 28, "space/hangar_smallA.glb", Color("d4a36b")],
	"landing_pad": ["Plataforma de pouso", 20, "space/platform_large.glb", Color("8198a6")],
}
var planet_terrain = PlanetTerrain.new()
var landworks = Landworks.new()
var construction = Construction.new()
var cancel_order_button: Button
var order_priority: OptionButton
var ground_transport = GroundTransport.new()
var land_buttons = {}
var relief_enabled = true # Legacy saves retain their original flat playable terrain.
var exploration = Exploration.new()
var region_view = RegionView.new()
var activity = VisualActivity.new()
var detail_visual = DetailVisual.new()
var settlements = Settlements.new()
var defense = Defense.new()
var habitat = Habitat.new()
var robots = Robots.new()
var medicine = Medicine.new()
var society = Society.new()
var trade = Trade.new()
var robot_assemble_button: Button
var robot_rescue_button: Button
var labor = Labor.new()
var environment = EnvironmentSim.new()
var technology = Technology.new()
var population = Population.new()
var rng = RandomNumberGenerator.new()
var grid = AStarGrid2D.new()
var buildings = {}
var deposits = {}
var terrain_props = {} # Explicit static scenery, persisted independently of the RNG.
var units = []
var ecology = Ecology.new()
var fauna = [] # Shared array owned by ecology, for speed and existing UI.
var scenes = {}
var stocks = {"metal": 95.0, "food": 45.0, "water": 45.0, "oxygen": 55.0, "components": 0.0, "medicine": 4.0}
var hour = 6
var speed = 1.0
var clock = 0.0
var next_id = 0
var power = 0
var demand = 0
var build_mode = ""
var selected = -1
var selected_site = Labor.NONE
var selected_animal = -1
var selected_plant = Ecology.NONE
var feed_button: Button
var collect_button: Button
var job_picker: OptionButton
var family_button: Button
var family_window: AcceptDialog
var family_picker: OptionButton
var family_details: RichTextLabel
const PREFERENCES = ["auto", "farm", "water", "oxygen", "mine", "lab", "workshop", "clinic", "school", "guard_post", "expedition"]
var seed_value = 0
var camera_pivot: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var world: Node3D
var cursor: MeshInstance3D
var stock_label: Label
var status_label: Label
var inspect_label: Label
var log_label: Label
var build_buttons = {}
var events = []
var save_store = SaveStore.new()
var autosave_enabled = true
var load_dialog: ConfirmationDialog
var pending_load = "manual"
var pending_backup = false
var game_menu: MenuButton
var sidebar: TabContainer
var build_bar: GridContainer
var build_hint: Label
var build_category: OptionButton
const BUILD_GROUPS = {
	"Essenciais": ["home", "solar", "water", "oxygen", "farm", "mine"],
	"Infraestrutura": ["corridor", "lab", "workshop", "solar_array", "school", "clinic"],
	"Expansão e defesa": ["robot_dock", "guard_post", "turret", "expedition", "landing_pad", "garage"],
	"Terreno e caminhos": ["grade", "road", "remove_road"]
}

func _ready():
	construction.attach(self)
	landworks.attach(self)
	ground_transport.attach(self)
	habitat.attach(self)
	activity.attach(self)
	detail_visual.attach(self)
	robots.attach(self)
	medicine.attach(self)
	society.attach(self)
	defense.attach(self)
	trade.attach(self)
	exploration.attach(self)
	region_view.attach(self)
	settlements.attach(self)
	labor.attach(self)
	environment.attach(self)
	technology.attach(self)
	population.attach(self)
	ecology.attach(self)
	save_store.attach(self)
	fauna = ecology.animals
	rng.randomize()
	seed_value = rng.randi()
	rng.seed = seed_value
	world = Node3D.new()
	add_child(world)
	reset_grid()
	setup_view()
	generate_land()
	place_building(Vector2i(0, 0), "core", true)
	place_building(Vector2i(-2, 0), "home", true)
	place_building(Vector2i(2, 0), "solar", true)
	place_building(Vector2i(0, -2), "water", true)
	place_building(Vector2i(0, 2), "oxygen", true)
	place_building(Vector2i(-2, 2), "farm", true)
	place_landing_vehicles()
	for i in range(5):
		spawn_human(Vector2i(i - 2, -1), i % 2 == 0, false, [])
	ecology.seed_world()
	for u in units:
		labor.choose(u)
	power = 15
	demand = 7
	# Do not let a newly launched empty colony overwrite the previous autosave.
	var previous_save = save_store.has_slot("manual") or save_store.has_slot("auto")
	if previous_save:
		autosave_enabled = false
	setup_ui()
	message("A nave pousou. Cinco colonos, um novo mundo.")
	if previous_save:
		set_speed(0.0)
		message("Partida existente: use o menu Partida para carregar. O autosave está desativado nesta nova colônia até ser habilitado.")
	sync_daylight()
	refresh_ui()

func reset_grid():
	construction.reset()
	landworks.reset()
	grid = AStarGrid2D.new()
	grid.region = Rect2i(-RADIUS, -RADIUS, RADIUS * 2 + 1, RADIUS * 2 + 1)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	habitat.reset()
	ground_transport.reset()
	activity.reset()
	detail_visual.reset()

func set_obstacle(p: Vector2i, solid: bool):
	grid.set_point_solid(p, solid)
	habitat.set_obstacle(p, solid)
	ground_transport.set_obstacle(p, solid)

func place_landing_vehicles():
	var ship = make_model("space/craft_cargoA.glb", 3.5, Color("b9c9d1"))
	ship.position = position_of(Vector2i(-3, -3))
	set_obstacle(Vector2i(-3, -3), true)
	var rover = make_model("alien/Rover_1.gltf", 2.7, Color("cbb38b"))
	rover.position = position_of(Vector2i(2, 2))
	set_obstacle(Vector2i(2, 2), true)

func setup_view():
	var env = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("172332")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("d4e3ff")
	env.environment.ambient_light_energy = 0.65
	add_child(env)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_color = Color("ffe3c3")
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	camera_pivot = Node3D.new()
	add_child(camera_pivot)
	camera_pivot.rotation_degrees.y = 40
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 36
	camera.position = Vector3(0, 30, 34)
	camera.rotation_degrees.x = -41.4
	camera_pivot.add_child(camera)
	camera.current = true
	cursor = MeshInstance3D.new()
	var tile = BoxMesh.new()
	tile.size = Vector3(CELL - 0.12, 0.05, CELL - 0.12)
	cursor.mesh = tile
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 1, 0.6, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cursor.material_override = mat
	cursor.visible = false
	add_child(cursor)

func primitive(size: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = size
	m.mesh = box
	var material = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	m.material_override = material
	parent.add_child(m)
	return m

func terrain_color(noise: FastNoiseLite, point: Vector3) -> Color:
	var n = (noise.get_noise_2d(point.x, point.z) + 1.0) * 0.5
	var fine = (noise.get_noise_2d(point.x * 3.2 + 70.0, point.z * 3.2 - 100.0) + 1.0) * 0.5
	var tint = Color("574f60").lerp(Color("9c725d"), smoothstep(0.15, 0.70, n))
	return tint.lerp(Color("d0a17c"), smoothstep(0.62, 0.88, n)).darkened(fine * 0.10)

func generate_land(scatter: bool = true):
	planet_terrain.generate(seed_value, relief_enabled)
	var backdrop = primitive(Vector3(150, 0.5, 150), Color("76635f"), world)
	backdrop.position.y = -4.0
	landworks.apply_grades()
	rebuild_ground()
	var noise = FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.045
	activity.create_weather()
	for x in range(-RADIUS, RADIUS + 1):
		for z in range(-RADIUS, RADIUS + 1):
			var p = Vector2i(x, z)
			if not scatter or maxi(absi(x), absi(z)) < 4 or p == Vector2i(4, 1):
				continue
			var chance = rng.randf()
			if chance < 0.035:
				place_deposit(p, rng.randi_range(55, 120))
			elif chance < 0.07 + 0.06 * smoothstep(-0.35, 0.35, noise.get_noise_2d(x * CELL + 70.0, z * CELL - 110.0)):
				var options = ROCKS if chance < 0.07 else FLORA
				var pick = posmod(seed_value + x * 173 + z * 347, options.size())
				place_decoration(p, options[pick], rng.randf_range(1.0, 2.8), rng.randf_range(0, TAU))
	var ore = Vector2i(4, 1)
	if scatter and not grid.is_point_solid(ore):
		place_deposit(ore, 100)
	# Scenic formations outside the buildable area do not alter pathfinding.
	if DisplayServer.get_name() != "headless":
		for i in range(14):
			var angle = TAU * float(i) / 14.0
			var radial = Vector3(cos(angle), 0, sin(angle))
			var rock = make_model(ROCKS[posmod(seed_value + i, 5)], 6.0 + float(i % 4) * 2.0, Color("716b79"))
			rock.position = radial * 57.0
			rock.position.y = ground_height(rock.position.x, rock.position.z)
			rock.rotation.y = angle

func rebuild_ground():
	var existing = world.get_node_or_null("ContinuousTerrain")
	if existing != null:
		existing.free()
	var noise = FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.045
	# Continuous triangulated ground; all actors sample the same heightfield.
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-37, 37):
		for z in range(-37, 37):
			var a = Vector3(x * 2.0, 0, z * 2.0)
			var b = a + Vector3(2, 0, 0)
			var c = a + Vector3(0, 0, 2)
			var d = a + Vector3(2, 0, 2)
			for point in [a, b, c, b, d, c]:
				point.y = ground_height(point.x, point.z)
				surface.set_normal(planet_terrain.normal_at(point.x, point.z))
				var tint = terrain_color(noise, point)
				tint = tint.lightened(maxf(0.0, point.y) * 0.035).darkened(maxf(0.0, -point.y) * 0.08)
				surface.set_color(tint)
				surface.add_vertex(point)
	var terrain = MeshInstance3D.new()
	terrain.name = "ContinuousTerrain"
	terrain.mesh = surface.commit()
	var material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	terrain.material_override = material
	world.add_child(terrain)

func place_deposit(p: Vector2i, amount: float):
	var ore_models = ["space/rock_crystals.glb", "space/rock_crystalsLargeA.glb"]
	var variant = posmod(seed_value + p.x * 173 + p.y * 347, ore_models.size())
	var model = make_model(ore_models[variant], 2.2, Color("91cee0"))
	model.rotation.y = float(posmod(seed_value + p.x * 67 + p.y * 31, 360)) * PI / 180.0
	model.position = position_of(p)
	deposits[p] = {"amount": amount, "node": model}
	set_obstacle(p, true)

func place_decoration(p: Vector2i, path: String, width: float, yaw: float):
	var model = make_model(path, width, Color("ae776e"))
	model.position = position_of(p)
	model.rotation.y = yaw
	terrain_props[p] = {"model": path, "width": width, "yaw": yaw}
	set_obstacle(p, true)

func make_model(path: String, width: float, color: Color, human: bool = false) -> Node3D:
	var holder = Node3D.new()
	world.add_child(holder)
	var visual = Node3D.new()
	visual.name = "BodyVisual"
	holder.add_child(visual)
	var full = "res://assets/" + path
	if ResourceLoader.exists(full):
		if not scenes.has(full):
			scenes[full] = load(full)
		var model = scenes[full].instantiate() as Node3D
		if model != null:
			visual.add_child(model)
			var bounds = mesh_bounds(model, holder)
			var extent = bounds.size.y if human else maxf(bounds.size.x, bounds.size.z)
			if extent > 0.001:
				var factor = width / extent
				model.scale *= factor
				model.position -= Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * factor
			return holder
	var height = width if human else width * 0.6
	var m = primitive(Vector3(width * (0.5 if human else 1.0), height, width * (0.4 if human else 1.0)), color, visual)
	m.position.y = height * 0.5
	if human:
		var head = primitive(Vector3.ONE * width * 0.34, Color("d7a67e"), visual)
		head.position.y = height
	return holder

func mesh_bounds(node: Node, relative: Node3D) -> AABB:
	var result = AABB()
	var found = false
	var instance = node as MeshInstance3D
	if instance != null and instance.mesh != null:
		result = (relative.global_transform.affine_inverse() * instance.global_transform) * instance.get_aabb()
		found = true
	for child in node.get_children():
		var b = mesh_bounds(child, relative)
		if b.size.length_squared() > 0.000001:
			result = result.merge(b) if found else b
			found = true
	return result

func ground_height(x: float, z: float) -> float:
	return planet_terrain.height_at(x, z)

func position_of(p: Vector2i) -> Vector3:
	return Vector3(p.x * CELL, ground_height(p.x * CELL, p.y * CELL), p.y * CELL)

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))

func free_cell(p: Vector2i) -> bool:
	return grid.region.has_point(p) and not grid.is_point_solid(p)

func nearest_free(p: Vector2i) -> Vector2i:
	if free_cell(p):
		return p
	for radius in range(1, 5):
		for x in range(-radius, radius + 1):
			for z in range(-radius, radius + 1):
				var q = p + Vector2i(x, z)
				if free_cell(q):
					return q
	return Vector2i(0, 1)

func ore_near(p: Vector2i) -> Vector2i:
	var best = Vector2i(999, 999)
	var distance = 2.5
	for q in deposits:
		var d = p.distance_to(q)
		if deposits[q].amount <= 0 or d > distance:
			continue
		if d < distance or best == Vector2i(999, 999) or q.x < best.x or (q.x == best.x and q.y < best.y):
			best = q
			distance = d
	return best

func can_build(p: Vector2i, kind: String) -> bool:
	return build_problem(p, kind).is_empty()

func build_problem(p: Vector2i, kind: String) -> String:
	if Landworks.TOOLS.has(kind):
		return landworks.problem(p, kind)
	if not BUILD.has(kind) or kind == "core":
		return "Construção inválida."
	if not technology.unlocked(kind):
		return "Pesquise a tecnologia necessária primeiro."
	if stocks.metal < BUILD[kind][1]:
		return "Faltam %.1f metais para %s." % [BUILD[kind][1] - stocks.metal, BUILD[kind][0]]
	if not technology.can_build(kind):
		return "Componentes insuficientes."
	if not grid.region.has_point(p):
		return "Fora do mapa."
	if not free_cell(p) or ecology.plants.has(p) or landworks.roads.has(p) or ground_transport.occupied(p):
		return "Célula ocupada. Escolha um espaço livre."
	if not planet_terrain.level_site(position_of(p), CELL):
		return "Terreno inclinado. Escolha uma área nivelada."
	if kind in Habitat.ROOM_KINDS:
		for off in Labor.DIRECTIONS:
			if habitat.is_room(p + off) and absf(position_of(p).y - position_of(p + off).y) > PlanetTerrain.MAX_BUILD_VARIATION:
				return "Módulos adjacentes precisam estar no mesmo nível."
	if kind == "garage" and ground_transport.parking(p) == Labor.NONE:
		return "A garagem precisa de uma vaga externa livre."
	if kind == "corridor" and not habitat.attached_to_room(p):
		return "O corredor precisa tocar um módulo pressurizado."
	if kind == "mine" and not deposits.has(ore_near(p)):
		return "Construa a mineradora junto a uma jazida de minério."
	var open_sides = 0
	for off in Labor.DIRECTIONS:
		if habitat.walkable(p + off):
			open_sides += 1
	if open_sides == 0:
		return "Não há acesso ao local."
	for off in Labor.DIRECTIONS:
		var neighbor = p + off
		if buildings.has(neighbor) and not habitat.is_room(neighbor):
			var exits = 0
			for d in Labor.DIRECTIONS:
				var q = neighbor + d
				if (q != p and habitat.walkable(q)) or (q == p and kind in Habitat.ROOM_KINDS):
					exits += 1
			if exits == 0:
				return "A construção bloquearia o acesso a outra máquina."
	for u in units + robots.actors:
		if cell_of(u.node.position) == p or (not u.path.is_empty() and u.path[0] == p):
			return "Aguarde o colono ou robô sair da célula."
	for animal in fauna:
		if animal.species == "predator" and cell_of(animal.node.position) == p:
			return "Há um predador na célula."
	return ""

func place_building(p: Vector2i, kind: String, initial: bool = false):
	if Landworks.TOOLS.has(kind):
		landworks.execute(p, kind)
		return
	if not initial:
		var problem = build_problem(p, kind)
		if not problem.is_empty():
			message(problem)
			return
	var data = BUILD[kind]
	var model = make_model(data[2], 3.35 if kind not in ["solar", "solar_array"] else (2.9 if kind == "solar" else 3.6), data[3])
	model.position = position_of(p)
	buildings[p] = {"kind": kind, "node": model}
	set_obstacle(p, true)
	habitat.add_room(p)
	activity.add_site(p)
	detail_visual.add_site(p)
	if DisplayServer.get_name() != "headless":
		var sign = Label3D.new()
		sign.text = data[0]
		sign.font_size = 36
		sign.pixel_size = 0.012
		sign.outline_size = 7
		sign.modulate = Color.WHITE
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		world.add_child(sign)
		sign.position = position_of(p) + Vector3(0, maxf(2.35, mesh_bounds(model, model).size.y + 0.35), 0)
	if not initial:
		stocks.metal -= data[1]
		technology.spend_build(kind)
		if kind == "garage":
			ground_transport.add_garage(p)
		labor.on_construction(p)
		message(data[0] + " construída.")
		refresh_ui()

func count_kind(kind: String) -> int:
	var count = 0
	for b in buildings.values():
		if b.kind == kind:
			count += 1
	return count

func spawn_human(p: Vector2i, female: bool, child: bool, parents: Array, region: String = "") -> Dictionary:
	next_id += 1
	var sex = "female" if female else "male"
	var variants = FEMALE_VARIANTS if female else MALE_VARIANTS
	var letter = variants[rng.randi_range(0, variants.size() - 1)]
	if not parents.is_empty():
		var inherited: String = parents[rng.randi_range(0, parents.size() - 1)].variant
		if inherited in variants:
			letter = inherited
	var model = make_model("human/character-" + sex + "-" + letter + ".glb", 1.65, Color("c3a8da") if female else Color("a6c6e2"), true)
	model.position = position_of(habitat.nearest_home(p) if child and count_kind("home") > 0 else nearest_free(p))
	var names = ["Lia", "Mara", "Nina", "Iris", "Luna"] if female else ["Alex", "Caio", "Noah", "Davi", "Theo"]
	var u = {"id": next_id, "name": names[rng.randi_range(0, names.size() - 1)] + " " + str(next_id), "node": model, "female": female, "variant": letter, "child": child, "born": hour, "parents": [], "food": 90.0, "water": 90.0, "rest": 85.0, "health": 100.0, "path": [], "target": "", "partner": -1, "bond": 0, "job": ["farm", "water", "oxygen", "mine", "solar"][next_id % 5]}
	for parent in parents:
		u.parents.append(parent.id)
	labor.init_unit(u)
	population.initialize(u, parents)
	environment.init_unit(u)
	medicine.init_unit(u)
	society.init_unit(u)
	defense.init_unit(u)
	u.region = region
	if region == "":
		units.append(u)
	else:
		model.position = Vector3.ZERO
		model.hide()
		settlements.residents.append(u)
	play_anim(model, "idle")
	environment.sync_visual(u)
	return u

func play_anim(model: Node3D, name: String):
	for item in model.find_children("*", "AnimationPlayer", true, false):
		var player = item as AnimationPlayer
		player.speed_scale = speed
		if player.has_animation(name) and player.current_animation != name:
			player.get_animation(name).loop_mode = Animation.LOOP_LINEAR
			player.play(name, 0.18)

func walk_units(delta: float):
	# Delta is simulation time, independent of the UI speed multiplier.
	for u in units + robots.actors:
		var robotic = u.get("robot", false)
		if robotic and (u.battery <= 0.001 or u.health <= 0.001):
			continue
		var remaining = 6.4 * delta * (0.72 if u.child or u.get("stage", "") == "Idoso" else 1.0)
		if robotic:
			remaining = minf(remaining, u.battery / 0.45)
		if not robotic and environment.weather() == "storm" and not environment.is_sheltered(u):
			remaining *= 0.7
		while remaining > 0.0001 and not u.path.is_empty():
			var dest = position_of(u.path[0])
			var dir = dest - u.node.position
			dir.y = 0.0
			var distance = dir.length()
			if distance < 0.001:
				u.node.position = dest
				u.path.pop_front()
				continue
			u.node.rotation.y = lerp_angle(u.node.rotation.y, atan2(dir.x, dir.z), minf(delta * 8, 1))
			var factor = landworks.segment_factor(u.path[0], dir)
			if ground_transport.driving(u):
				factor *= GroundTransport.SPEED
			var step = minf(remaining * factor, distance)
			if robotic:
				step = minf(step, u.battery / 0.45)
				if step <= 0.0001:
					break
			var moved = u.node.position + dir.normalized() * step
			moved.y = ground_height(moved.x, moved.z)
			u.node.position = moved
			remaining -= step / factor
			if robotic:
				u.battery = maxf(0.0, u.battery - step * 0.45)
			if step >= distance - 0.0001:
				u.node.position = dest
				u.path.pop_front()
		ground_transport.sync(u)
		play_anim(u.node, labor.animation(u))
		if not robotic:
			environment.sync_visual(u)
	ecology.move(delta)
	habitat.update_doors(delta)

func advance_simulation(seconds: float):
	# Split large frames at hour boundaries; fast-forward uses identical rules.
	var remaining = maxf(0.0, seconds)
	while remaining > 0.000001:
		var step = minf(remaining, 1.0 - clock)
		walk_units(step)
		clock += step
		remaining -= step
		if clock >= 0.999999:
			clock = 0.0
			simulate_hour()

func simulate_hour():
	hour += 1
	environment.advance_weather()
	var daylight = hour % DAY >= 6 and hour % DAY < 18
	power = roundi((count_kind("solar") * (12 if daylight else 5) + count_kind("solar_array") * (26 if daylight else 9)) * environment.solar_factor()) + 3
	demand = count_kind("water") * 2 + count_kind("oxygen") * 2 + count_kind("farm") * 3 + count_kind("mine") * 2 + count_kind("lab") * 3 + count_kind("workshop") * 4 + count_kind("robot_dock") * 3 + count_kind("clinic") * 3 + count_kind("landing_pad") + count_kind("school") * 2 + count_kind("guard_post") + count_kind("turret") * 2 + count_kind("expedition") * 3
	var efficiency = minf(1.0, float(power) / maxf(1.0, demand))
	# The pressurized network has a small maintenance loss; breathing and
	# refills are accounted per person in EnvironmentSim.
	stocks.oxygen = maxf(0.0, stocks.oxygen - 0.1)
	defense.tick_turrets(efficiency)
	var dead = []
	for u in units:
		population.apply_growth(u)
		population.decay_needs(u)
		society.update_mood(u)
		var damage = environment.use_air(u)
		damage += medicine.update_condition(u, damage)
		if u.stage != "Bebê" and not environment.redirect(u) and not defense.redirect(u):
			labor.tick(u, efficiency)
		if minf(u.food, u.water) <= 0:
			damage += 5.0
		if damage > 0:
			u.health -= damage / float(u.genes.resilience)
		elif u.illness < 35.0 and u.injury < 30.0:
			u.health = minf(100.0, u.health + 0.5)
		if u.health <= 0 or population.age(u) >= u.life_years:
			dead.append(u)
	# Attacks are resolved before the death sweep so a save cannot contain a dead living actor.
	ecology.tick(true)
	for u in units:
		if u.health <= 0.0 and u not in dead:
			dead.append(u)
	for u in dead:
		var cause = "Velhice" if population.age(u) >= u.life_years else ("Ferimentos" if u.injury >= 45.0 else ("Síndrome de exaustão" if u.illness > 70.0 else "Falta de recursos vitais"))
		ground_transport.release(u)
		population.record_death(u, cause)
		message("%s faleceu (%s)." % [u.name, cause])
		u.node.queue_free()
		units.erase(u)
		if selected == u.id:
			selected = -1
	robots.tick(efficiency)
	population.tick()
	society.social_tick()
	trade.tick()
	settlements.tick()
	refresh_ui()
	if autosave_enabled and hour % DAY == 0:
		save_game("auto", false)

func sidebar_page(title: String) -> VBoxContainer:
	var scroll = ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sidebar.add_child(scroll)
	var content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	return content

func show_build_category(index: int):
	if build_mode != "":
		select_build(build_mode)
	var groups = BUILD_GROUPS.values()
	for kind in build_buttons:
		build_buttons[kind].visible = kind in groups[index]
	for kind in land_buttons:
		land_buttons[kind].visible = kind in groups[index]
	build_hint.text = "Escolha uma construção. Clique em uma célula livre."

func center_camera():
	camera_pivot.position = Vector3.ZERO
	camera.size = 42.0

func setup_ui():
	var canvas = CanvasLayer.new()
	add_child(canvas)
	var root = Control.new()
	canvas.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme = Theme.new()
	theme.default_font_size = 15
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.055, 0.085, 0.13, 0.94)
	panel_style.border_color = Color("4a7585")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(9)
	panel_style.content_margin_left = 14
	panel_style.content_margin_right = 14
	panel_style.content_margin_top = 10
	panel_style.content_margin_bottom = 10
	theme.set_stylebox("panel", "PanelContainer", panel_style)
	root.theme = theme
	var top = PanelContainer.new()
	root.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 12
	top.offset_right = -12
	top.offset_top = 12
	var top_column = VBoxContainer.new()
	top.add_child(top_column)
	var top_row = HBoxContainer.new()
	top_column.add_child(top_row)
	var heading = Label.new()
	heading.text = "GENESIS COLONY"
	heading.modulate = Color("a4e7df")
	top_row.add_child(heading)
	stock_label = Label.new()
	stock_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_column.add_child(stock_label)
	var top_spacer = Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_spacer)
	for s in [0, 1, 2, 4]:
		var button = Button.new()
		button.text = "II" if s == 0 else str(s) + "x"
		button.pressed.connect(set_speed.bind(float(s)))
		top_row.add_child(button)
	game_menu = MenuButton.new()
	game_menu.text = "Partida"
	top_row.add_child(game_menu)
	var menu = game_menu.get_popup()
	menu.add_item("Salvar manualmente", 0)
	menu.add_item("Carregar manual", 1)
	menu.add_item("Carregar automático", 2)
	menu.add_separator()
	menu.add_item("Recuperar backup manual", 3)
	menu.add_item("Recuperar backup automático", 4)
	menu.add_check_item("Salvar automaticamente a cada dia", 5)
	menu.set_item_checked(menu.get_item_index(5), autosave_enabled)
	menu.id_pressed.connect(on_game_menu)
	load_dialog = ConfirmationDialog.new()
	load_dialog.title = "Carregar partida"
	load_dialog.ok_button_text = "Carregar"
	load_dialog.cancel_button_text = "Cancelar"
	load_dialog.confirmed.connect(confirm_load_game)
	root.add_child(load_dialog)
	var info = PanelContainer.new()
	root.add_child(info)
	info.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	info.offset_left = 12
	info.offset_right = 300
	info.offset_top = 94
	info.offset_bottom = -152
	sidebar = TabContainer.new()
	info.add_child(sidebar)
	var overview = sidebar_page("Colônia")
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	overview.add_child(status_label)
	var details = sidebar_page("Seleção")
	inspect_label = Label.new()
	inspect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(inspect_label)
	job_picker = OptionButton.new()
	job_picker.fit_to_longest_item = false
	for title in ["Prioridade: automática", "Prioridade: agricultura", "Prioridade: água", "Prioridade: oxigênio", "Prioridade: mineração", "Prioridade: pesquisa", "Prioridade: fabricação", "Prioridade: medicina", "Prioridade: educação", "Prioridade: defesa", "Prioridade: exploração"]:
		job_picker.add_item(title)
	job_picker.item_selected.connect(set_job_preference)
	job_picker.disabled = true
	details.add_child(job_picker)
	feed_button = Button.new()
	feed_button.text = "Oferecer alimento (2 comida)"
	feed_button.pressed.connect(feed_selected)
	feed_button.visible = false
	details.add_child(feed_button)
	collect_button = Button.new()
	collect_button.text = "Recolher ovos"
	collect_button.pressed.connect(collect_selected)
	collect_button.visible = false
	details.add_child(collect_button)
	robot_assemble_button = Button.new()
	robot_assemble_button.text = "Montar robô (12 M + 4 comp.)"
	robot_assemble_button.pressed.connect(func(): robots.assemble(selected_site))
	robot_assemble_button.visible = false
	details.add_child(robot_assemble_button)
	robot_rescue_button = Button.new()
	robot_rescue_button.text = "Bateria auxiliar (1 comp.)"
	robot_rescue_button.pressed.connect(func():
		robots.rescue(robots.find(selected))
		refresh_ui())
	robot_rescue_button.visible = false
	details.add_child(robot_rescue_button)
	cancel_order_button = Button.new()
	cancel_order_button.text = "Cancelar obra / recuperar materiais"
	cancel_order_button.pressed.connect(func(): construction.cancel(selected_site))
	cancel_order_button.hide()
	details.add_child(cancel_order_button)
	order_priority = OptionButton.new()
	for priority in Construction.PRIORITIES:
		order_priority.add_item("Prioridade: " + priority)
	order_priority.item_selected.connect(func(index): construction.set_priority(selected_site, index))
	order_priority.hide()
	details.add_child(order_priority)
	var management = sidebar_page("Gestão")
	family_button = Button.new()
	family_button.text = "Registro genealógico"
	family_button.pressed.connect(open_family)
	management.add_child(family_button)
	var cutaway_button = CheckButton.new()
	cutaway_button.text = "Mostrar interiores"
	cutaway_button.button_pressed = habitat.cutaway
	cutaway_button.toggled.connect(habitat.set_cutaway)
	management.add_child(cutaway_button)
	var effects_button = CheckButton.new()
	effects_button.text = "Indicadores de atividade"
	effects_button.button_pressed = activity.enabled
	effects_button.toggled.connect(activity.set_enabled)
	management.add_child(effects_button)
	var research_button = Button.new()
	research_button.text = "Pesquisa e fabricação"
	research_button.pressed.connect(technology.open_window)
	management.add_child(research_button)
	technology.create_ui(root)
	var society_button = Button.new()
	society_button.text = "Sociedade e habilidades"
	society_button.pressed.connect(society.open_window)
	management.add_child(society_button)
	society.create_ui(root)
	var trade_button = Button.new()
	trade_button.text = "Comércio espacial"
	trade_button.pressed.connect(trade.open_window)
	management.add_child(trade_button)
	trade.create_ui(root)
	var exploration_button = Button.new()
	exploration_button.text = "Exploração planetária"
	exploration_button.pressed.connect(exploration.open_window)
	management.add_child(exploration_button)
	exploration.create_ui(root)
	settlements.create_ui(root)
	family_window = AcceptDialog.new()
	family_window.title = "Famílias da colônia"
	family_window.min_size = Vector2i(560, 400)
	root.add_child(family_window)
	var family_box = VBoxContainer.new()
	family_window.add_child(family_box)
	family_picker = OptionButton.new()
	family_picker.item_selected.connect(show_family)
	family_box.add_child(family_picker)
	family_details = RichTextLabel.new()
	family_details.custom_minimum_size = Vector2(520, 300)
	family_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	family_box.add_child(family_details)
	var log_panel = PanelContainer.new()
	root.add_child(log_panel)
	log_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	log_panel.offset_left = -310
	log_panel.offset_right = -12
	log_panel.offset_top = 94
	log_label = Label.new()
	log_label.custom_minimum_size.x = 268
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_panel.add_child(log_label)
	log_panel.hide()
	var log_toggle = Button.new()
	log_toggle.text = "Registro"
	log_toggle.pressed.connect(func():
		if region_view.active == "":
			log_panel.visible = not log_panel.visible)
	top_row.add_child(log_toggle)
	var center = Button.new()
	center.text = "Centralizar"
	center.pressed.connect(center_camera)
	top_row.add_child(center)
	var bottom = PanelContainer.new()
	root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 12
	bottom.offset_right = -12
	bottom.offset_bottom = -12
	bottom.offset_top = -132
	var column = VBoxContainer.new()
	bottom.add_child(column)
	var tools_row = HBoxContainer.new()
	column.add_child(tools_row)
	build_category = OptionButton.new()
	for group in BUILD_GROUPS:
		build_category.add_item(group)
	build_category.item_selected.connect(show_build_category)
	tools_row.add_child(build_category)
	build_hint = Label.new()
	build_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tools_row.add_child(build_hint)
	var collapse = Button.new()
	collapse.text = "Ocultar"
	collapse.toggle_mode = true
	tools_row.add_child(collapse)
	build_bar = GridContainer.new()
	build_bar.columns = 6
	column.add_child(build_bar)
	collapse.toggled.connect(func(hidden):
		build_bar.visible = not hidden
		collapse.text = "Construir" if hidden else "Ocultar"
		bottom.offset_top = -64 if hidden else -132
		info.offset_bottom = -84 if hidden else -152
		if hidden and build_mode != "":
			select_build(build_mode))
	for kind in BUILD:
		if kind == "core":
			continue
		var b = Button.new()
		b.text = "%s\n%d metal%s" % [BUILD[kind][0], BUILD[kind][1], " + 4 comp." if kind == "solar_array" else (" + 3 comp." if kind in ["turret", "garage"] else "")]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.pressed.connect(select_build.bind(kind))
		build_bar.add_child(b)
		build_buttons[kind] = b
	for kind in Landworks.TOOLS:
		var button = Button.new()
		button.text = "%s\n%d metal" % Landworks.TOOLS[kind]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.pressed.connect(select_build.bind(kind))
		build_bar.add_child(button)
		land_buttons[kind] = button
	show_build_category(0)
	region_view.create_ui(root, [info, log_panel, bottom])

func save_game(slot: String = "manual", notify: bool = true) -> bool:
	var result = save_store.save_slot(slot)
	if not result.ok:
		message("Falha ao salvar: " + result.error)
	elif notify:
		message("Partida salva no computador.")
	return result.ok

func load_game(slot: String = "manual", backup: bool = false) -> bool:
	var result = save_store.load_slot(slot, backup)
	if not result.ok:
		message("Falha ao carregar: " + result.error)
		return false
	message("Partida carregada. Tempo pausado.")
	return true

func on_game_menu(id: int):
	if id == 0:
		save_game()
	elif id == 5:
		autosave_enabled = not autosave_enabled
		var popup = game_menu.get_popup()
		popup.set_item_checked(popup.get_item_index(5), autosave_enabled)
	else:
		pending_load = "auto" if id in [2, 4] else "manual"
		pending_backup = id in [3, 4]
		var label = "automática" if pending_load == "auto" else "manual"
		load_dialog.dialog_text = "Carregar a partida %s%s?\nO progresso atual não salvo será descartado." % [label, " (backup anterior)" if pending_backup else ""]
		load_dialog.popup_centered(Vector2i(470, 180))

func confirm_load_game():
	load_game(pending_load, pending_backup)

func sync_daylight():
	var daylight = sin(float(hour % DAY) / DAY * TAU - PI * 0.5) * 0.5 + 0.5
	sun.light_energy = lerpf(0.25, 1.2, daylight) * (0.55 if environment.weather() == "storm" else 1.0)

func open_family():
	family_picker.clear()
	var index = 0
	for id in population.records:
		family_picker.add_item(population.name_of(id), id)
		if id == selected:
			index = family_picker.item_count - 1
	if family_picker.item_count > 0:
		family_picker.select(index)
		show_family(index)
	else:
		family_details.text = "Nenhum registro."
	family_window.popup_centered(Vector2i(580, 420))

func show_family(index: int):
	if index >= 0 and index < family_picker.item_count:
		family_details.text = population.family_text(family_picker.get_item_id(index))

func set_speed(value: float):
	speed = value
	for actor in units + fauna + robots.actors:
		for player in actor.node.find_children("*", "AnimationPlayer", true, false):
			player.speed_scale = speed
	refresh_ui()

func set_job_preference(index: int):
	var robot = robots.find(selected)
	if not robot.is_empty():
		var preference = PREFERENCES[index]
		if preference in Robots.PREFS:
			robot.preference = preference
			if robot.task in ["idle", "work"]:
				robots.choose(robot)
		refresh_ui()
		return
	for u in units:
		if u.id == selected and not u.child:
			u.preference = PREFERENCES[index]
			if u.task in ["idle", "work"] and u.cargo_amount <= 0.001:
				labor.choose(u)
			refresh_ui()
			return

func feed_selected():
	ecology.feed(ecology.find_animal(selected_animal))
	refresh_ui()

func collect_selected():
	ecology.collect(ecology.find_animal(selected_animal))
	refresh_ui()

func build_name(kind: String) -> String:
	return Landworks.TOOLS[kind][0] if Landworks.TOOLS.has(kind) else BUILD[kind][0]

func select_build(kind: String):
	if build_mode != kind:
		if Landworks.TOOLS.has(kind):
			if stocks.metal < Landworks.TOOLS[kind][1]:
				return
		elif not technology.can_build(kind) or stocks.metal < BUILD[kind][1]:
			return
	build_mode = "" if build_mode == kind else kind
	for k in build_buttons:
		build_buttons[k].set_pressed_no_signal(k == build_mode)
	for k in land_buttons:
		land_buttons[k].set_pressed_no_signal(k == build_mode)
	if is_instance_valid(build_hint):
		build_hint.text = "Escolha uma construção. Esc cancela." if build_mode.is_empty() else build_name(build_mode) + ": escolha o local (Esc cancela)."

func message(value: String):
	events.push_front(value)
	if events.size() > 4:
		events.pop_back()
	if is_instance_valid(log_label):
		log_label.text = "REGISTRO\n" + "\n\n".join(PackedStringArray(events))

func refresh_ui():
	if not is_instance_valid(stock_label):
		return
	stock_label.text = "Metal %d | Comida %d | Água %d | O2 %d | Comp. %d | Kits %d" % [int(stocks.metal), int(stocks.food), int(stocks.water), int(stocks.oxygen), int(stocks.components), int(stocks.medicine)]
	technology.refresh_ui()
	for kind in land_buttons:
		land_buttons[kind].disabled = stocks.metal < Landworks.TOOLS[kind][1]
		if land_buttons[kind].disabled and build_mode == kind:
			select_build(kind)
	society.refresh_ui()
	trade.refresh_ui()
	exploration.refresh_ui()
	region_view.refresh()
	settlements.refresh_ui()
	stock_label.modulate = Color("ffd092") if stocks.metal < BUILD["mine"][1] else Color.WHITE
	status_label.text = "DIA %02d  /  %02d:00  /  %sx\nPopulação: %d / %d\nEnergia: %d / %d\nConstruções: %d | Fauna: %d\nOperadores no posto: %d\nEntregas: %d M / %d C / %d A\nNascimentos: %d | Óbitos: %d\nGestações: %d\nSemente: %d" % [int(hour / DAY) + 1, hour % DAY, str(speed), units.size(), count_kind("home") * 6, power, demand, buildings.size(), fauna.size(), labor.staffed_count(), int(labor.delivered.metal), int(labor.delivered.food), int(labor.delivered.water), population.births, population.deaths, population.pregnancies(), seed_value]
	status_label.text += "\nFlutuantes: %d (%d dom.) | Pred.: %d\nFauna: +%d / -%d | Ovos: %d" % [ecology.count_species("grazer"), ecology.count_species("grazer", true), ecology.count_species("predator"), ecology.births, ecology.deaths, ecology.eggs_collected]
	status_label.text += "\nRobôs: %d / %d" % [robots.actors.size(), count_kind("robot_dock") * 2]
	status_label.text += "\nPacientes potenciais: %d" % medicine.demand()
	status_label.text += "\n" + defense.status()
	status_label.text += "\n" + trade.status()
	status_label.text += "\n" + exploration.status()
	status_label.text += "\nObras: %d | Construtores: %d/%d" % [construction.orders.size(), construction.active_count(), construction.team_capacity()]
	status_label.text += "\nRovers terrestres: %d" % ground_transport.vehicles.size()
	status_label.text += "\nCaminhos: %d | Terreno nivelado: %d" % [landworks.roads.size(), landworks.graded.size()]
	status_label.text += "\nMoradores regionais: %d" % settlements.residents.size()
	status_label.text += "\n" + environment.describe()
	if stocks.metal < BUILD["mine"][1]:
		status_label.text += "\n\nMetal baixo: mineração manual de emergência disponível."
	cancel_order_button.visible = construction.orders.has(selected_site)
	order_priority.visible = cancel_order_button.visible
	inspect_label.text = "\nSelecione um colono, construção ou animal."
	if construction.orders.has(selected_site):
		inspect_label.text = construction.describe(selected_site)
		order_priority.select(construction.orders[selected_site].priority)
	job_picker.disabled = true
	feed_button.visible = false
	collect_button.visible = false
	robot_assemble_button.visible = false
	robot_rescue_button.visible = false
	for index in range(PREFERENCES.size()):
		job_picker.set_item_disabled(index, false)
	var animal = ecology.find_animal(selected_animal)
	if not animal.is_empty():
		inspect_label.text = ecology.inspect(animal)
		feed_button.visible = animal.species == "grazer"
		feed_button.disabled = not ecology.can_feed(animal)
		collect_button.visible = animal.domestic
		collect_button.disabled = not ecology.can_collect(animal)
	elif ecology.plants.has(selected_plant):
		inspect_label.text = "\nVegetação alienígena\nBiomassa: %.1f / %.1f\nRegenera naturalmente." % [ecology.plants[selected_plant].biomass, Ecology.PLANT_MAX]
	if deposits.has(selected_site):
		inspect_label.text = "\nJazida de minério\nReserva: %.1f metais\nConstrua uma mineradora perto.\nCom pouco metal, um adulto pode coletar manualmente." % deposits[selected_site].amount
	if buildings.has(selected_site):
		var b = buildings[selected_site]
		var staff = labor.reserved(selected_site, "work")
		var text = "\n" + BUILD[b.kind][0]
		if Labor.JOBS.has(b.kind):
			text += "\nOperador reservado: %d / 1" % staff
			text += "\nProduz com trabalho e energia."
		if b.kind == "garage":
			var v = ground_transport.vehicles.get(selected_site, {})
			text += "\nRover: " + ("Em uso" if v.get("driver", -1) != -1 else "Estacionado") + "\nTransporte automático de minério.\nVelocidade: +65%"
		if b.kind == "guard_post":
			text += "\n1 guarda | Equipamento: 3 M + 1 comp.\nDisparo: 1 metal"
		if b.kind == "turret":
			text += "\nDefesa automática | Disparo: 1 metal"
		if b.kind == "expedition":
			text += "\n" + exploration.status() + "\n1 operador humano / 3 energia"
		if b.kind == "landing_pad":
			text += "\n" + trade.status()
			text += "\nAbra Comércio espacial para negociar."
		if b.kind == "school":
			text += "\nAlunos: %d / %d\nAulas das 07:00 às 18:00" % [labor.reserved(selected_site, "study"), Society.SEATS]
		if b.kind == "clinic":
			text += "\nLeitos reservados: %d / %d\nKits médicos: %.1f" % [labor.reserved(selected_site, "treat"), Medicine.CAPACITY, stocks.medicine]
		if b.kind == "robot_dock":
			text += "\nRecarga: %d / 1\nCapacidade global: %d robôs" % [labor.reserved(selected_site, "charge"), count_kind("robot_dock") * 2]
			robot_assemble_button.visible = true
			robot_assemble_button.disabled = not robots.can_assemble(selected_site)
		if b.kind == "lab":
			text += "\n" + technology.research_status()
		if b.kind == "workshop":
			text += "\n2 metal → 1 componente.\n" + ("Produção autorizada" if technology.state.fabricate else "Produção desativada")
		if b.kind == "solar_array":
			text += "\nEnergia: 26 dia / 9 noite"
		if b.kind == "mine":
			var ore = ore_near(selected_site)
			text += "\nMinério restante: %d" % (int(deposits[ore].amount) if deposits.has(ore) else 0)
		if b.kind == "home":
			text += "\nCamas ocupadas: %d / 6" % labor.reserved(selected_site, "sleep")
		if b.kind in EnvironmentSim.SHELTERS:
			text += "\nInterior pressurizado / recarga EVA\nPessoas no módulo: %d" % habitat.occupancy(selected_site)
		inspect_label.text = text
	for u in units:
		if u.id == selected:
			var partner_name = "Sem parceiro"
			for v in units:
				if v.id == u.partner:
					partner_name = v.name
			inspect_label.text = "\n%s  •  %s\n%s\nSaciedade: %d%%\nHidratação: %d%%\nDescanso: %d%%\nSaúde: %d%%\nPar: %s" % [u.name, u.stage + " (%d anos)" % int(population.age(u)), u.target, int(u.food), int(u.water), int(u.rest), int(u.health), partner_name]
			inspect_label.text += "\nGeração: %d | Filhos: %d" % [u.generation + 1, u.children.size()]
			inspect_label.text += "\nO2 traje: %d%% | Exposição: %d%%\n%s" % [int(u.suit_air / EnvironmentSim.AIR_MAX * 100), int(u.exposure), "Interior pressurizado" if environment.breathable(u) else "EVA"]
			if u.gestation >= 0:
				inspect_label.text += "\nGravidez: %d%%" % int(clampf(1.0 - float(u.gestation - hour) / Population.GESTATION, 0.0, 1.0) * 100)
			elif hour < u.recovery_until:
				inspect_label.text += "\nEm recuperação"
			if u.partner >= 0:
				inspect_label.text += "\nAfinidade: %d%%" % int(u.affinity.get(u.partner, 0))
			inspect_label.text += "\nAltura: %d%% | Metab.: %d%%" % [int(u.genes.height * 100), int(u.genes.metabolism * 100)]
			if u.cargo_amount > 0.001:
				inspect_label.text += "\nCarga: %.1f %s" % [u.cargo_amount, Labor.NAMES[u.cargo_kind]]
			inspect_label.text += medicine.inspect(u)
			inspect_label.text += "\nDefesa: nível %d | %s" % [int(u.guard_xp / 12.0), "Equipado" if u.guard_gear else "Sem equipamento"]
			inspect_label.text += "\nHumor: %d%% | Educação: %d%%" % [int(u.mood), int(u.education)]
			job_picker.select(PREFERENCES.find(u.preference))
			job_picker.disabled = u.child
			break
	var robot = robots.find(selected)
	if not robot.is_empty():
		inspect_label.text = robots.inspect(robot)
		job_picker.disabled = false
		job_picker.select(PREFERENCES.find(robot.preference))
		for index in range(PREFERENCES.size()):
			job_picker.set_item_disabled(index, PREFERENCES[index] not in Robots.PREFS)
		robot_rescue_button.visible = robot.battery <= 0.001 or robot.health <= 0.001
		robot_rescue_button.disabled = not robots.can_rescue(robot)
	if is_instance_valid(family_window) and family_window.visible:
		show_family(family_picker.selected)

func mouse_ground() -> Vector3:
	var screen = get_viewport().get_mouse_position()
	var origin = camera.project_ray_origin(screen)
	var direction = camera.project_ray_normal(screen)
	return planet_terrain.pick(origin, direction)

func _unhandled_input(event):
	if region_view.active != "":
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			region_view.leave()
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				camera.size = maxf(12, camera.size * 0.9)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				camera.size = minf(90, camera.size / 0.9)
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if build_mode != "":
			select_build(build_mode)
		else:
			selected = -1
			selected_site = Labor.NONE
			selected_animal = -1
			selected_plant = Ecology.NONE
			refresh_ui()
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				camera.size = maxf(12, camera.size * 0.9)
			MOUSE_BUTTON_WHEEL_DOWN:
				camera.size = minf(90, camera.size / 0.9)
			MOUSE_BUTTON_RIGHT:
				if build_mode != "":
					select_build(build_mode)
			MOUSE_BUTTON_LEFT:
				var p = mouse_ground()
				if build_mode != "":
					if Landworks.TOOLS.has(build_mode):
						place_building(cell_of(p), build_mode)
					else:
						construction.enqueue(cell_of(p), build_mode)
				else:
					var best = 2.0
					selected = -1
					selected_site = Labor.NONE
					selected_animal = -1
					selected_plant = Ecology.NONE
					for u in units + robots.actors:
						var d = ecology.ground_distance(p, u.node.position)
						if d < best:
							selected = u.id
							best = d
					for a in fauna:
						var d = ecology.ground_distance(p, a.node.position)
						if d < best:
							selected = -1
							selected_animal = a.id
							best = d
					if selected == -1 and selected_animal == -1:
						if buildings.has(cell_of(p)) or deposits.has(cell_of(p)) or construction.orders.has(cell_of(p)):
							selected_site = cell_of(p)
						elif ecology.plants.has(cell_of(p)):
							selected_plant = cell_of(p)
					if selected != -1 or selected_animal != -1 or selected_site != Labor.NONE or selected_plant != Ecology.NONE:
						sidebar.current_tab = 1
					refresh_ui()

func _process(delta):
	var move = Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		move.z -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		move.z += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		move.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		move.x += 1
	camera_pivot.position += move.normalized().rotated(Vector3.UP, camera_pivot.rotation.y) * delta * camera.size * 0.65
	camera_pivot.position.x = clampf(camera_pivot.position.x, -48, 48)
	camera_pivot.position.z = clampf(camera_pivot.position.z, -48, 48)
	if Input.is_physical_key_pressed(KEY_Q):
		camera_pivot.rotation.y += delta
	if Input.is_physical_key_pressed(KEY_E):
		camera_pivot.rotation.y -= delta
	region_view.update_rover(delta)
	activity.update(delta * speed)
	detail_visual.update(delta * speed)
	cursor.visible = region_view.active == "" and build_mode != ""
	if cursor.visible:
		var p = cell_of(mouse_ground())
		cursor.position = position_of(p) + Vector3(0, 0.08, 0)
		for dx in [-2.0, 2.0]:
			for dz in [-2.0, 2.0]:
				cursor.position.y = maxf(cursor.position.y, ground_height(p.x * CELL + dx, p.y * CELL + dz) + 0.08)
		var problem = build_problem(p, build_mode)
		cursor.material_override.albedo_color = Color(0.3, 1, 0.6, 0.4) if problem.is_empty() else Color(1, 0.25, 0.2, 0.45)
		build_hint.text = build_name(build_mode) + ": local válido" if problem.is_empty() else problem
	if speed == 0 or (is_instance_valid(load_dialog) and load_dialog.visible):
		return
	advance_simulation(delta * speed)
	sync_daylight()
