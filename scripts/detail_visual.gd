extends RefCounted
## Cosmetic details only. Never changes resource stock, jobs, RNG or save data.
const STEEL = Color("c4d0d7")
const GRIP = Color("42515b")
const ACCENT = Color("efb95c")
const LIGHT_LIMIT = 8
const MECHANICS = ["mine", "water", "oxygen", "workshop", "expedition"]
var colony
var sites: Dictionary = {}
var angle = 0.0

func attach(owner: Node3D):
	colony = owner

func reset():
	sites.clear()
	angle = 0.0

func tool_for(u: Dictionary) -> String:
	if u.health <= 0 or u.child or (u.get("robot", false) and u.get("battery", 0.0) <= 0):
		return ""
	if u.task == "construct":
		return "wrench"
	if u.task == "hand_mine":
		return "pickaxe"
	if u.task != "work":
		return ""
	match colony.buildings.get(u.site, {}).get("kind", ""):
		"mine": return "pickaxe"
		"farm": return "cultivator"
		"water", "oxygen", "workshop": return "wrench"
		"lab", "expedition", "school": return "scanner"
		"clinic": return "medkit"
		"guard_post": return "scanner" if u.get("guard_gear", false) else ""
	return ""

func arm_index(skeleton: Skeleton3D) -> int:
	for i in range(skeleton.get_bone_count()):
		var name = skeleton.get_bone_name(i).to_lower().replace("-", "").replace("_", "").replace(" ", "")
		if name in ["armright", "rightarm", "handright", "righthand"]:
			return i
	return -1

func grip_offset(u: Dictionary, eva: bool) -> Vector3:
	if eva:
		return Vector3(-0.137, -0.177, -0.009)
	if u.get("robot", false):
		return Vector3(-0.273, 0.0, 0.045)
	var variant: String = u.get("variant", "a")
	if u.get("female", false) and variant == "a":
		return Vector3(-0.313, 0.021, 0.020)
	if not u.get("female", false) and variant == "a":
		return Vector3(-0.275, 0.0, 0.039)
	if not u.get("female", false) and variant == "c":
		return Vector3(-0.277, 0.04, 0.033)
	return Vector3(-0.277, -0.04, 0.04) if variant not in ["f", "g"] or u.get("female", false) else Vector3(-0.273, 0, 0.044)

func piece(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var m = colony.primitive(size, color, parent)
	m.position = pos
	return m

func make_tool(parent: Node3D, kind: String):
	# Grip at origin. All dimensions here in normalized character/world units.
	match kind:
		"pickaxe":
			piece(parent, Vector3(0.075, 0.68, 0.075), Vector3(0, 0.18, 0), GRIP)
			piece(parent, Vector3(0.48, 0.09, 0.12), Vector3(0, 0.49, 0), STEEL)
			for sign_x in [-1.0, 1.0]:
				var tip = piece(parent, Vector3(0.20, 0.07, 0.10), Vector3(sign_x * 0.29, 0.44, 0), STEEL)
				tip.rotation.z = -sign_x * 0.55
		"cultivator":
			piece(parent, Vector3(0.075, 0.47, 0.075), Vector3(0, 0.14, 0), GRIP)
			piece(parent, Vector3(0.21, 0.10, 0.12), Vector3(0, 0.36, 0), STEEL)
			for x in [-0.08, 0.0, 0.08]:
				piece(parent, Vector3(0.045, 0.14, 0.06), Vector3(x, 0.44, 0), STEEL)
		"wrench":
			piece(parent, Vector3(0.085, 0.35, 0.09), Vector3(0, 0.10, 0), GRIP)
			piece(parent, Vector3(0.23, 0.11, 0.11), Vector3(0, 0.27, 0), STEEL)
			for x in [-0.085, 0.085]:
				piece(parent, Vector3(0.065, 0.13, 0.11), Vector3(x, 0.36, 0), STEEL)
		"scanner", "medkit":
			var tint = Color("4c8494") if kind == "scanner" else Color("e9edef")
			piece(parent, Vector3(0.27, 0.34, 0.12), Vector3(0, 0.12, 0), tint)
			if kind == "scanner":
				piece(parent, Vector3(0.20, 0.23, 0.025), Vector3(0, 0.15, 0.074), Color("a4ead6"))
			else:
				piece(parent, Vector3(0.06, 0.20, 0.025), Vector3(0, 0.12, 0.074), Color("c84945"))
				piece(parent, Vector3(0.19, 0.06, 0.025), Vector3(0, 0.12, 0.074), Color("c84945"))

func sync_rig(u: Dictionary, visual: Node3D, kind: String, eva: bool):
	if not is_instance_valid(visual):
		return
	var existing = visual.get_meta("work_prop") if visual.has_meta("work_prop") else null
	if is_instance_valid(existing):
		if existing.get_meta("kind", "") == kind:
			existing.visible = not kind.is_empty()
			return
		visual.remove_meta("work_prop")
		existing.free()
	if kind.is_empty():
		return
	var prop = Node3D.new()
	prop.name = "WorkProp"
	prop.set_meta("kind", kind)
	var skeletons = visual.find_children("*", "Skeleton3D", true, false)
	var attached = false
	for candidate in skeletons:
		var skeleton = candidate as Skeleton3D
		var index = arm_index(skeleton)
		if index < 0:
			continue
		var socket = BoneAttachment3D.new()
		socket.name = "WorkToolSocket"
		skeleton.add_child(socket)
		socket.bone_idx = index
		# Socket contains the prop; removing it also removes all cosmetic meshes.
		socket.add_child(prop)
		prop.position = grip_offset(u, eva)
		var relative_scale = (u.node.global_transform.affine_inverse() * skeleton.global_transform).basis.get_scale()
		prop.scale = Vector3.ONE / maxf(0.01, absf(relative_scale.x))
		prop.rotation.z = -0.65 if eva else -0.25
		socket.set_meta("kind", kind)
		visual.set_meta("work_prop", socket)
		attached = true
		break
	if not attached:
		# Asset-free GitHub fallback is intentionally simple, not an animated rig.
		visual.add_child(prop)
		prop.position = Vector3(-0.44, 0.85, 0.15)
		visual.set_meta("work_prop", prop)
	make_tool(prop, kind)

func sync_actor(u: Dictionary, force: bool = false):
	if not force and DisplayServer.get_name() == "headless":
		return
	var kind = tool_for(u) if colony.activity.enabled else ""
	var body = u.node.get_node_or_null("BodyVisual") as Node3D
	var eva = u.node.get_node_or_null("EVA") as Node3D
	if is_instance_valid(body):
		sync_rig(u, body, kind if body.visible else "", false)
	if is_instance_valid(eva):
		sync_rig(u, eva, kind if eva.visible else "", true)

func add_site(site: Vector2i, force: bool = false):
	if not force and DisplayServer.get_name() == "headless":
		return
	if sites.has(site) or not colony.buildings.has(site):
		return
	var kind: String = colony.buildings[site].kind
	var holder = Node3D.new()
	holder.name = "InfrastructureDetails"
	colony.world.add_child(holder)
	holder.position = colony.position_of(site)
	var tint: Color = colony.BUILD[kind][3].lightened(0.25)
	var lamp = piece(holder, Vector3(0.22, 0.15, 0.20), Vector3(-1.48, 1.08, 1.48), tint)
	var mat = lamp.material_override as StandardMaterial3D
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 0.0
	piece(holder, Vector3(0.09, 1.0, 0.09), Vector3(-1.48, 0.5, 1.48), GRIP)
	var light = OmniLight3D.new()
	light.position = Vector3(-1.48, 1.18, 1.48)
	light.light_color = tint
	light.omni_range = 5.2
	light.light_energy = 0.85
	light.shadow_enabled = false
	holder.add_child(light)
	light.hide()
	var mech: Node3D = null
	if kind in MECHANICS:
		mech = Node3D.new()
		mech.name = "MovingMechanism"
		holder.add_child(mech)
		mech.position = Vector3(1.48, 0.7, -1.48)
		piece(holder, Vector3(0.52, 0.34, 0.52), Vector3(1.48, 0.17, -1.48), GRIP)
		match kind:
			"mine":
				piece(mech, Vector3(0.18, 0.60, 0.18), Vector3.ZERO, STEEL)
				for i in range(3):
					var tooth = piece(mech, Vector3(0.38, 0.07, 0.12), Vector3(0, -0.25 + i * 0.18, 0), ACCENT)
					tooth.rotation.y = float(i) * 1.1
			"water", "oxygen":
				piece(mech, Vector3(0.30, 0.32, 0.30), Vector3.ZERO, STEEL)
				for i in range(4):
					var blade = piece(mech, Vector3(0.50, 0.07, 0.10), Vector3.ZERO, tint)
					blade.rotation.y = float(i) * PI * 0.25
			"workshop":
				piece(mech, Vector3(0.20, 0.64, 0.20), Vector3.ZERO, STEEL)
				piece(mech, Vector3(0.38, 0.12, 0.38), Vector3(0, -0.30, 0), ACCENT)
			"expedition":
				piece(mech, Vector3(0.08, 0.54, 0.08), Vector3.ZERO, STEEL)
				piece(mech, Vector3(0.68, 0.10, 0.15), Vector3(0, 0.28, 0), tint)
	sites[site] = {"node": holder, "light": light, "material": mat, "mechanism": mech, "kind": kind}

func update(delta: float, force: bool = false):
	if not force and DisplayServer.get_name() == "headless":
		return
	angle = fposmod(angle + maxf(0.0, delta) * 3.0, TAU)
	var night = posmod(colony.hour, 24) < 6 or posmod(colony.hour, 24) >= 18 or colony.environment.weather() == "storm"
	var enabled = colony.activity.enabled and colony.power > 0
	var ranked = []
	for site in sites:
		if is_instance_valid(sites[site].node):
			ranked.append(site)
	ranked.sort_custom(func(a, b): return colony.position_of(a).distance_squared_to(colony.camera_pivot.position) < colony.position_of(b).distance_squared_to(colony.camera_pivot.position))
	for i in range(ranked.size()):
		var site = ranked[i]
		var data = sites[site]
		data.node.visible = colony.activity.enabled
		data.light.visible = enabled and night and i < LIGHT_LIMIT
		data.material.emission_energy_multiplier = 1.0 if enabled and night else 0.0
		if is_instance_valid(data.mechanism) and enabled and colony.activity.state_at(site) == "active":
			if data.kind in ["mine", "workshop"]:
				data.mechanism.position.y = 0.7 + sin(angle) * 0.18
				if data.kind == "mine":
					data.mechanism.rotation.y = angle
			else:
				data.mechanism.rotation.y = angle
	for u in colony.units + colony.robots.actors:
		sync_actor(u, force)
