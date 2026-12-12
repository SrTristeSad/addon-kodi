extends RefCounted
## A paid order reserves materials. Workers move from the command center to
## the site in batches; interrupted trips leave undelivered material in escrow.
const TASKS = ["build_pickup", "build_deliver", "construct"]
const BATCH = 12
var colony
var orders: Dictionary = {}
var visuals: Dictionary = {}

func attach(owner):
	colony = owner

func reset():
	orders.clear()
	visuals.clear()

func components(kind: String) -> int:
	match kind:
		"solar_array": return colony.technology.SOLAR_COMPONENTS
		"turret": return colony.defense.TURRET_COMPONENTS
		"garage": return colony.ground_transport.COMPONENTS
	return 0

func materials(kind: String) -> int:
	return int(colony.BUILD[kind][1]) + components(kind)

func duration(kind: String) -> int:
	return maxi(2, ceili(float(materials(kind)) / 6.0))

func enqueue(p: Vector2i, kind: String) -> bool:
	var problem = colony.build_problem(p, kind)
	if not problem.is_empty() or not colony.BUILD.has(kind):
		colony.message(problem if not problem.is_empty() else "Ordem inválida.")
		return false
	colony.stocks.metal -= colony.BUILD[kind][1]
	colony.technology.spend_build(kind)
	orders[p] = {"kind": kind, "delivered": 0, "hours": 0}
	colony.set_obstacle(p, true)
	add_visual(p)
	colony.labor.on_construction(p)
	colony.message("Obra encomendada: " + colony.BUILD[kind][0])
	colony.refresh_ui()
	return true

func add_visual(p: Vector2i):
	var node = Node3D.new()
	colony.world.add_child(node)
	node.position = colony.position_of(p)
	var base = colony.primitive(Vector3(3.6, 0.10, 3.6), Color("53616a"), node)
	base.position.y = 0.07
	for x in [-1.6, 1.6]:
		for z in [-1.6, 1.6]:
			var post = colony.primitive(Vector3(0.16, 1.7, 0.16), Color("e6b34e"), node)
			post.position = Vector3(x, 0.85, z)
	var frame = colony.primitive(Vector3(2.9, 1.0, 2.9), Color("81939e"), node)
	var label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.4
	label.font_size = 36
	label.pixel_size = 0.012
	label.outline_size = 7
	node.add_child(label)
	visuals[p] = {"node": node, "frame": frame, "label": label}
	update_visual(p)

func update_visual(p: Vector2i):
	if not visuals.has(p):
		return
	var order = orders[p]
	var fraction = float(order.hours) / duration(order.kind)
	var frame = visuals[p].frame
	frame.scale.y = maxf(0.08, fraction * 1.8)
	frame.position.y = 0.12 + frame.scale.y * 0.5
	visuals[p].label.text = "%s\n%d%%" % [colony.BUILD[order.kind][0], percent(p)]

func percent(p: Vector2i) -> int:
	var o = orders[p]
	return roundi(40.0 * o.delivered / materials(o.kind) + 60.0 * o.hours / duration(o.kind))

func describe(p: Vector2i) -> String:
	var o = orders[p]
	return "\nObra: %s\nMateriais entregues: %d / %d\nMontagem: %d / %d h\nProgresso: %d%%\nMateriais reservados na encomenda." % [colony.BUILD[o.kind][0], o.delivered, materials(o.kind), o.hours, duration(o.kind), percent(p)]

func request(u: Dictionary) -> bool:
	if orders.is_empty() or u.child or u.get("robot", false) or u.health <= 0 or colony.environment.weather() != "clear":
		return false
	# Keep one active builder for the small starting population. No persistent lock.
	for other in colony.units:
		if other.id != u.id and other.health > 0 and other.task in TASKS:
			return false
	for p in orders:
		var o = orders[p]
		var access = colony.labor.access(p, colony.cell_of(u.node.position))
		if access.is_empty():
			continue
		if o.delivered >= materials(o.kind):
			if colony.labor.route_to(u, "construct", "Montar: " + colony.BUILD[o.kind][0], access.dest, p):
				return true
		else:
			var core = colony.labor.best_access("core", u)
			if not core.is_empty() and colony.labor.route_to(u, "build_pickup", "Buscar materiais da obra", core.dest, p):
				return true
	return false

func tick(u: Dictionary):
	var p: Vector2i = u.site
	if not orders.has(p) or u.child or u.get("robot", false):
		colony.labor.choose(u)
		return
	var o = orders[p]
	match u.task:
		"build_pickup":
			var access = colony.labor.access(p, colony.cell_of(u.node.position))
			if access.is_empty() or not colony.labor.route_to(u, "build_deliver", "Levar materiais à obra", access.dest, p):
				colony.labor.choose(u)
		"build_deliver":
			o.delivered = mini(materials(o.kind), o.delivered + BATCH)
			update_visual(p)
			colony.labor.choose(u)
		"construct":
			if o.delivered < materials(o.kind):
				colony.labor.choose(u)
				return
			o.hours = mini(duration(o.kind), o.hours + 1)
			update_visual(p)
			if o.hours >= duration(o.kind):
				# Parking may have become blocked by subsequent orders.
				if o.kind == "garage" and colony.ground_transport.parking(p) == colony.labor.NONE:
					u.target = "Obra pronta: libere uma vaga externa"
					return
				finish(p)
				colony.labor.choose(u)

func remove(p: Vector2i):
	orders.erase(p)
	if visuals.has(p):
		visuals[p].node.free()
		visuals.erase(p)

func finish(p: Vector2i):
	var kind: String = orders[p].kind
	remove(p)
	# Existing immediate placement API is retained for initialization/restores.
	# The order already paid, so no second charge is made.
	colony.place_building(p, kind, true)
	if kind == "garage":
		colony.ground_transport.add_garage(p)
	colony.message(colony.BUILD[kind][0] + " concluída pelos colonos.")
	colony.refresh_ui()

func cancel(p: Vector2i) -> bool:
	if not orders.has(p):
		return false
	var kind: String = orders[p].kind
	colony.stocks.metal += colony.BUILD[kind][1]
	colony.stocks.components += components(kind)
	remove(p)
	colony.set_obstacle(p, false)
	for u in colony.units:
		if u.task in TASKS and u.site == p:
			colony.labor.choose(u)
	colony.message("Obra cancelada. Materiais devolvidos.")
	colony.refresh_ui()
	return true

func restore(data: Dictionary):
	orders = data
	for p in orders:
		colony.set_obstacle(p, true)
		add_visual(p)

func valid_state(data: Dictionary, saved: Dictionary) -> bool:
	if data.size() > 625:
		return false
	for p in data:
		if not colony.save_store.cell(p) or saved.landworks.roads.has(p):
			return false
		var o = data[p]
		if not colony.save_store.shape(o, {"kind": TYPE_STRING, "delivered": TYPE_INT, "hours": TYPE_INT}):
			return false
		if o.kind == "core" or not colony.BUILD.has(o.kind) or not colony.technology.unlocked(o.kind, saved.technology):
			return false
		if o.delivered < 0 or o.delivered > materials(o.kind) or o.hours < 0 or o.hours > duration(o.kind) or (o.hours > 0 and o.delivered != materials(o.kind)):
			return false
	for v in saved.ground_transport.values():
		if typeof(v) != TYPE_DICTIONARY or data.has(v.get("cell")):
			return false
	return true
