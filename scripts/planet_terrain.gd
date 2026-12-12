extends RefCounted
## Deterministic heightfield, independent of the simulation RNG. Render and
## movement share the same triangulated surface, including the mouse ray.
const EDGE = 74
const STEP = 2.0
const SIDE = 75
const LEVEL_RADIUS = 24.0
const MAX_BUILD_VARIATION = 0.12
var values = PackedFloat32Array()

func generate(seed_value: int, relief: bool):
	var noise = FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.038
	var angle = TAU * float(posmod(seed_value, 360)) / 360.0
	var bearing = Vector2(cos(angle), sin(angle))
	var crater = bearing * (39.0 / maxf(absf(bearing.x), absf(bearing.y)))
	var hill = -crater
	values.resize(SIDE * SIDE)
	for ix in range(SIDE):
		for iz in range(SIDE):
			var p = Vector2(ix * STEP - EDGE, iz * STEP - EDGE)
			var edge_distance = maxf(absf(p.x), absf(p.y))
			var mask = smoothstep(LEVEL_RADIUS, 34.0, edge_distance) if relief else 0.0
			var n = noise.get_noise_2d(p.x, p.y)
			var h = n * 2.6
			# A basin with a raised rim and a hill opposite the basin.
			var d = p.distance_to(crater)
			h = lerpf(h, -2.8, 1.0 - smoothstep(2.0, 10.0, d))
			h += 0.9 * maxf(0.0, 1.0 - absf(d - 11.0) / 4.0)
			h = lerpf(h, 3.2, 1.0 - smoothstep(3.0, 13.0, p.distance_to(hill)))
			# Some crater centres lie diagonally closer to the central square;
			# keep all relief blended into the landing plateau.
			var outer = smoothstep(51.0, 70.0, edge_distance)
			var ridge = outer * (4.0 + n * 3.0)
			values[ix * SIDE + iz] = clampf(h * mask, -3.2, 3.2) + ridge

func height_at(x: float, z: float) -> float:
	if values.is_empty():
		return 0.0
	var gx = clampf((x + EDGE) / STEP, 0.0, SIDE - 1.0)
	var gz = clampf((z + EDGE) / STEP, 0.0, SIDE - 1.0)
	var ix = mini(floori(gx), SIDE - 2)
	var iz = mini(floori(gz), SIDE - 2)
	var fx = gx - ix
	var fz = gz - iz
	var a = values[ix * SIDE + iz]
	var b = values[(ix + 1) * SIDE + iz]
	var c = values[ix * SIDE + iz + 1]
	var d = values[(ix + 1) * SIDE + iz + 1]
	# Same diagonal as the triangles a,b,c and b,d,c in the rendered mesh.
	if fx + fz <= 1.0:
		return a + (b - a) * fx + (c - a) * fz
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)

func normal_at(x: float, z: float) -> Vector3:
	return Vector3(height_at(x - STEP, z) - height_at(x + STEP, z), STEP * 2.0, height_at(x, z - STEP) - height_at(x, z + STEP)).normalized()

func level_site(center: Vector3, cell_size: float) -> bool:
	var min_height = INF
	var max_height = -INF
	for dx in [-0.5, 0.0, 0.5]:
		for dz in [-0.5, 0.0, 0.5]:
			var h = height_at(center.x + dx * cell_size, center.z + dz * cell_size)
			min_height = minf(min_height, h)
			max_height = maxf(max_height, h)
	return max_height - min_height <= MAX_BUILD_VARIATION

func pick(origin: Vector3, direction: Vector3) -> Vector3:
	# Orthographic camera rays point down. March only between the elevation
	# limits, then bisect the first surface intersection. No physics bodies.
	if direction.y >= -0.00001:
		return origin
	var start = maxf(0.0, (12.0 - origin.y) / direction.y)
	var finish = maxf(start, (-5.0 - origin.y) / direction.y)
	var t = start
	var last = start
	while t <= finish + 0.0001:
		var p = origin + direction * t
		if p.y <= height_at(p.x, p.z):
			var lo = last
			var hi = t
			for i in range(13):
				var mid = (lo + hi) * 0.5
				var q = origin + direction * mid
				if q.y > height_at(q.x, q.z):
					lo = mid
				else:
					hi = mid
			p = origin + direction * hi
			p.y = height_at(p.x, p.z)
			return p
		last = t
		t += 0.5
	var flat = origin + direction * (-origin.y / direction.y)
	flat.y = height_at(flat.x, flat.z)
	return flat

func flatten_cell(p: Vector2i, cell_size: float):
	# All pads use datum zero: shared vertices commute during save reconstruction.
	var center_x = roundi((p.x * cell_size + EDGE) / STEP)
	var center_z = roundi((p.y * cell_size + EDGE) / STEP)
	var half = roundi(cell_size * 0.5 / STEP)
	for ix in range(center_x - half, center_x + half + 1):
		for iz in range(center_z - half, center_z + half + 1):
			values[ix * SIDE + iz] = 0.0
