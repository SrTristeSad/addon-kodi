extends RefCounted
## Walkable modular interiors. The human grid opens room cells; fauna keeps the
## original obstacle grid. All four sides can be crossed through automatic doors.
## Pressure is a shared life-support stock, not a fluid simulation.
const ROOM_KINDS = ["core", "home", "farm", "lab", "workshop", "corridor", "clinic", "school", "expedition"]
const DIRECTIONS = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const WALL = Color("8199a4")
const FRAME = Color("354c5c")
const DOOR = Color("b9d4df")
var colony
var navigation = AStarGrid2D.new()
var rooms = {}
var cutaway = false

func attach(owner: Node3D):
	colony = owner

func reset():
	rooms.clear()
	navigation = AStarGrid2D.new()
	navigation.region = colony.grid.region
	navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	navigation.update()
	for x in range(-colony.RADIUS, colony.RADIUS + 1):
		for z in range(-colony.RADIUS, colony.RADIUS + 1):
			navigation.set_point_weight_scale(Vector2i(x, z), colony.landworks.ROAD_SPEED)

func is_room(p: Vector2i) -> bool:
	return colony.buildings.has(p) and colony.buildings[p].kind in ROOM_KINDS

func walkable(p: Vector2i) -> bool:
	return navigation.region.has_point(p) and not navigation.is_point_solid(p)

func set_obstacle(p: Vector2i, solid: bool):
	navigation.set_point_solid(p, solid and not is_room(p))

func route(start: Vector2i, dest: Vector2i) -> Array[Vector2i]:
	if not walkable(start) or not walkable(dest):
		return []
	return navigation.get_id_path(start, dest)

func attached_to_room(p: Vector2i) -> bool:
	for off in DIRECTIONS:
		if is_room(p + off):
			return true
	return false

func inside(pos: Vector3) -> bool:
	var p = colony.cell_of(pos)
	if not is_room(p):
		return false
	var local = pos - colony.position_of(p)
	return absf(local.x) <= colony.CELL * 0.5 and absf(local.z) <= colony.CELL * 0.5

func nearest_home(p: Vector2i) -> Vector2i:
	var best = p
	var dist = INF
	for q in colony.buildings:
		if colony.buildings[q].kind == "home" and p.distance_to(q) < dist:
			best = q
			dist = p.distance_to(q)
	return best

func occupancy(p: Vector2i) -> int:
	var count = 0
	for u in colony.units:
		if colony.cell_of(u.node.position) == p and inside(u.node.position):
			count += 1
	return count

func piece(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh = colony.primitive(size, color, parent)
	mesh.position = at
	return mesh

func add_room(p: Vector2i):
	var b = colony.buildings[p]
	if not is_room(p):
		return
	# Keep imported exterior art available; cutaway adds functional interior geometry.
	if DisplayServer.get_name() == "headless":
		return
	var room = Node3D.new()
	room.name = "Interior"
	colony.world.add_child(room)
	room.position = colony.position_of(p)
	var base: Color = colony.BUILD[b.kind][3].darkened(0.48)
	piece(room, Vector3(3.96, 0.10, 3.96), Vector3(0, 0.01, 0), base)
	piece(room, Vector3(1.34, 0.03, 3.94), Vector3(0, 0.073, 0), Color("84989b"))
	piece(room, Vector3(3.94, 0.03, 1.34), Vector3(0, 0.073, 0), Color("84989b"))
	# The four crossing lanes stay clear. Furnish only corners.
	match b.kind:
		"home":
			for x in [-1.37, 1.37]:
				for z in [-1.35, 1.35]:
					piece(room, Vector3(0.84, 0.35, 0.86), Vector3(x, 0.27, z), FRAME)
					piece(room, Vector3(0.76, 0.14, 0.78), Vector3(x, 0.52, z), Color("c0d5df"))
					if z < 0:
						for post in [-0.35, 0.35]:
							piece(room, Vector3(0.09, 1.15, 0.09), Vector3(x + post, 0.88, z - 0.34), FRAME)
						piece(room, Vector3(0.84, 0.15, 0.86), Vector3(x, 1.35, z), FRAME)
						piece(room, Vector3(0.76, 0.14, 0.78), Vector3(x, 1.49, z), Color("c0d5df"))
		"farm":
			for x in [-1.38, 1.38]:
				for z in [-1.38, 1.38]:
					piece(room, Vector3(0.83, 0.35, 0.83), Vector3(x, 0.26, z), Color("514b42"))
					piece(room, Vector3(0.66, 0.30, 0.66), Vector3(x, 0.55, z), Color("79ae69"))
		"clinic":
			for x in [-1.37, 1.37]:
				piece(room, Vector3(0.85, 0.35, 0.86), Vector3(x, 0.27, -1.35), FRAME)
				piece(room, Vector3(0.77, 0.15, 0.78), Vector3(x, 0.52, -1.35), Color("cbe9ea"))
				piece(room, Vector3(0.78, 0.72, 0.78), Vector3(x, 0.42, 1.35), Color("dce6e8"))
		"school":
			for x in [-1.37, 1.37]:
				for z in [-1.35, 1.35]:
					piece(room, Vector3(0.82, 0.62, 0.68), Vector3(x, 0.42, z), Color("b5aa79"))
					piece(room, Vector3(0.68, 0.06, 0.52), Vector3(x, 0.76, z), Color("d9ddc1"))
		"lab":
			for x in [-1.37, 1.37]:
				piece(room, Vector3(0.84, 0.72, 0.88), Vector3(x, 0.42, -1.35), Color("e2e8ea"))
				piece(room, Vector3(0.40, 0.60, 0.40), Vector3(x, 1.08, -1.35), Color("68b5d9"))
				piece(room, Vector3(0.72, 1.12, 0.70), Vector3(x, 0.67, 1.35), Color("415d7d"))
		"workshop":
			for x in [-1.37, 1.37]:
				piece(room, Vector3(0.83, 0.9, 0.83), Vector3(x, 0.52, -1.36), Color("d09b4e"))
				piece(room, Vector3(0.65, 0.20, 0.65), Vector3(x, 1.05, -1.36), FRAME)
				piece(room, Vector3(0.8, 0.75, 0.8), Vector3(x, 0.45, 1.36), Color("735b46"))
		"expedition", "core":
			for x in [-1.37, 1.37]:
				piece(room, Vector3(0.83, 0.85, 0.83), Vector3(x, 0.52, -1.36), FRAME)
				piece(room, Vector3(0.63, 0.06, 0.62), Vector3(x, 0.97, -1.36), Color("74c8c5"))
				var console = colony.make_model("space/desk_computer.glb", 0.70, Color("a2c7d0"))
				console.reparent(room, false)
				console.position = Vector3(x, 0.99, -1.36)
				piece(room, Vector3(0.77, 0.62, 0.77), Vector3(x, 0.41, 1.36), Color("a8aa93"))
	var doors = []
	for off in DIRECTIONS:
		var frame = Node3D.new()
		room.add_child(frame)
		frame.position = Vector3(off.x, 0, off.y) * 1.96
		frame.rotation.y = PI * 0.5 if off.x != 0 else 0.0
		# Low walls in the cutaway preserve visibility. Each boundary has a portal.
		for x in [-1.38, 1.38]:
			piece(frame, Vector3(1.14, 0.55, 0.12), Vector3(x, 0.36, 0), colony.BUILD[b.kind][3])
			piece(frame, Vector3(0.12, 2.0, 0.16), Vector3(x * 0.55, 1.08, 0), FRAME)
		piece(frame, Vector3(1.65, 0.15, 0.16), Vector3(0, 2.15, 0), FRAME)
		var left = piece(frame, Vector3(0.72, 2.0, 0.08), Vector3(-0.36, 1.08, 0), DOOR)
		var right = piece(frame, Vector3(0.72, 2.0, 0.08), Vector3(0.36, 1.08, 0), DOOR)
		doors.append({"node": frame, "left": left, "right": right, "off": off})
	rooms[p] = {"node": room, "doors": doors}
	refresh_geometry()

func refresh_geometry():
	for p in rooms:
		var r = rooms[p]
		r.node.visible = cutaway
		colony.buildings[p].node.visible = not cutaway
		for d in r.doors:
			# Shared portals have one frame, owned by the lexicographically lower cell.
			var q = p + d.off
			d.node.visible = not is_room(q) or d.off.x > 0 or d.off.y > 0

func set_cutaway(value: bool):
	cutaway = value
	refresh_geometry()

func update_doors(delta: float):
	if rooms.is_empty() or not cutaway:
		return
	# Only check the current cell and its neighbours for each human. The doors
	# are automatic; they don't introduce artificial path reservations or delays.
	var nearby = {}
	for u in colony.units + colony.robots.actors:
		var p = colony.cell_of(u.node.position)
		for q in [p, p + Vector2i.UP, p + Vector2i.DOWN, p + Vector2i.LEFT, p + Vector2i.RIGHT]:
			if rooms.has(q):
				if not nearby.has(q):
					nearby[q] = []
				nearby[q].append(u.node.position)
	for p in rooms:
		for d in rooms[p].doors:
			if not d.node.visible:
				continue
			var open = false
			for pos in nearby.get(p, []):
				if pos.distance_to(d.node.global_position) < 1.35:
					open = true
					break
			var target = 1.10 if open else 0.36
			d.left.position.x = move_toward(d.left.position.x, -target, delta * 5.0)
			d.right.position.x = move_toward(d.right.position.x, target, delta * 5.0)
