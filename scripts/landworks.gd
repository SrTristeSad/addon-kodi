extends RefCounted
## Infrastructure is independent from buildings: paths remain walkable.
const TOOLS = {"grade": ["Nivelar terreno", 4], "road": ["Pavimentar caminho", 2], "remove_road": ["Remover caminho", 0]}
const ROAD_SPEED = 1.3
var colony
var graded: Dictionary = {}
var roads: Dictionary = {}
var road_nodes: Dictionary = {}

func attach(owner):
	colony = owner

func reset():
	graded.clear()
	roads.clear()
	road_nodes.clear()

func occupied(p: Vector2i) -> bool:
	if not colony.free_cell(p) or colony.ecology.plants.has(p) or colony.ground_transport.occupied(p):
		return true
	for u in colony.units + colony.robots.actors + colony.fauna:
		if colony.cell_of(u.node.position) == p:
			return true
	return false

func problem(p: Vector2i, kind: String) -> String:
	if not TOOLS.has(kind) or not colony.grid.region.has_point(p):
		return "Fora do mapa ou ferramenta inválida."
	if colony.stocks.metal < TOOLS[kind][1]:
		return "Metal insuficiente."
	if kind == "remove_road":
		return "" if roads.has(p) else "Não há caminho aqui."
	if kind == "road":
		if roads.has(p):
			return "Já existe um caminho."
		if not colony.free_cell(p) or colony.ecology.plants.has(p):
			return "Caminhos exigem uma célula livre."
		return ""
	if graded.has(p) or colony.planet_terrain.level_site(colony.position_of(p), colony.CELL) and absf(colony.position_of(p).y) < 0.01:
		return "Terreno já nivelado."
	# Shared boundary vertices affect neighbouring cells. Protect all assets and
	# actors in that footprint rather than moving them or invalidating their saves.
	for x in range(-1, 2):
		for z in range(-1, 2):
			var q = p + Vector2i(x, z)
			if colony.grid.region.has_point(q) and (occupied(q) or roads.has(q)):
				return "Mantenha uma célula de distância de objetos, atores e caminhos."
	return ""

func execute(p: Vector2i, kind: String) -> bool:
	var error = problem(p, kind)
	if error != "":
		colony.message(error)
		return false
	colony.stocks.metal -= TOOLS[kind][1]
	match kind:
		"grade":
			graded[p] = true
			colony.planet_terrain.flatten_cell(p, colony.CELL)
			colony.rebuild_ground()
		"road":
			roads[p] = true
			add_road_visual(p)
		"remove_road":
			roads.erase(p)
			colony.habitat.navigation.set_point_weight_scale(p, ROAD_SPEED)
			colony.ground_transport.set_road(p, false)
			if road_nodes.has(p):
				road_nodes[p].free()
				road_nodes.erase(p)
	colony.message(TOOLS[kind][0] + ": concluído.")
	colony.refresh_ui()
	return true

func apply_grades():
	for p in graded:
		colony.planet_terrain.flatten_cell(p, colony.CELL)

func add_road_visual(p: Vector2i):
	colony.habitat.navigation.set_point_weight_scale(p, 1.0)
	colony.ground_transport.set_road(p, true)
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c = colony.position_of(p)
	# Use the identical heightfield triangle spacing and diagonal as the terrain.
	for x in range(-1, 1):
		for z in range(-1, 1):
			var a = c + Vector3(x * 2.0, 0, z * 2.0)
			var b = a + Vector3(2, 0, 0)
			var d = a + Vector3(0, 0, 2)
			var e = a + Vector3(2, 0, 2)
			for v in [a, b, d, b, e, d]:
				v.y = colony.ground_height(v.x, v.z) + 0.035
				surface.set_normal(colony.planet_terrain.normal_at(v.x, v.z))
				surface.add_vertex(v)
	var node = MeshInstance3D.new()
	node.mesh = surface.commit()
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color("566575")
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = mat
	colony.world.add_child(node)
	road_nodes[p] = node

func segment_factor(destination: Vector2i, direction: Vector3) -> float:
	var off = Vector2i(roundi(signf(direction.x)), roundi(signf(direction.z)))
	return ROAD_SPEED if roads.has(destination) and roads.has(destination - off) else 1.0

func valid_state(s: Dictionary, saved: Dictionary) -> bool:
	if not s.has("graded") or not s.has("roads") or typeof(s.graded) != TYPE_DICTIONARY or typeof(s.roads) != TYPE_DICTIONARY:
		return false
	for group in [s.graded, s.roads]:
		if group.size() > 625:
			return false
		for p in group:
			if typeof(p) != TYPE_VECTOR2I or absi(p.x) > colony.RADIUS or absi(p.y) > colony.RADIUS or typeof(group[p]) != TYPE_BOOL or not group[p]:
				return false
	for p in s.roads:
		if saved.buildings.has(p) or saved.deposits.has(p) or saved.terrain.has(p) or saved.plants.has(p) or p in [Vector2i(-3,-3), Vector2i(2,2)]:
			return false
	return true
