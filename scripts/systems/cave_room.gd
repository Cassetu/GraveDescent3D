@tool
class_name CaveRoom
extends DungeonRoom

const CELL := 0.5
const ROW := 0.45
const TORCH_HEIGHT := 2.4

@export var cave_seed: int = 1
@export var chambers: Array[Vector3] = []
@export var tunnels: Array[Vector4] = []
@export var pillars: Array[Vector3] = []
@export var tunnel_radius: float = 3.0
@export var height: float = 6.0
@export var door_position: Vector3 = Vector3(0, 0, -30)
@export var support_spacing: float = 4.5
@export var rebuild: bool = false:
	set(value):
		if is_inside_tree():
			_build()

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _built: Node3D = null
var _torches: Array = []

func _ready() -> void:
	_build()
	if not Engine.is_editor_hint():
		super._ready()

func _build() -> void:
	if _built:
		_built.free()
	_torches.clear()
	_rng.seed = cave_seed
	_noise.seed = cave_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3

	_built = NavigationRegion3D.new()
	add_child(_built)

	var bounds := _bounds()
	var segments := _contour(bounds)
	_pick_torches(segments)
	_build_walls(segments)
	_build_flat(bounds, true)
	_build_flat(bounds, false)
	_build_floor_body(bounds)
	_build_rubble(segments)
	_build_supports()
	_build_door()
	_place_torches()

	if not Engine.is_editor_hint():
		_bake_navigation()

func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t: float = clamp((p - a).dot(ab) / max(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _field(p: Vector2) -> float:
	var d := 1000.0
	for c in chambers:
		d = min(d, p.distance_to(Vector2(c.x, c.y)) - c.z)
	for t in tunnels:
		d = min(d, _segment_distance(p, Vector2(t.x, t.y), Vector2(t.z, t.w)) - tunnel_radius)
	d += _noise.get_noise_2d(p.x * 0.22, p.y * 0.22) * 1.3 + _noise.get_noise_2d(p.x * 0.8, p.y * 0.8) * 0.3
	for c in pillars:
		d = max(d, c.z + _noise.get_noise_2d(p.x * 1.1, p.y * 1.1) * 0.35 - p.distance_to(Vector2(c.x, c.y)))
	return d

func _outward(p: Vector2) -> Vector2:
	var e := 0.3
	return Vector2(
		_field(p + Vector2(e, 0)) - _field(p - Vector2(e, 0)),
		_field(p + Vector2(0, e)) - _field(p - Vector2(0, e))).normalized()

func _bounds() -> Rect2:
	var rect := Rect2(Vector2(chambers[0].x, chambers[0].y), Vector2.ZERO)
	for c in chambers:
		rect = rect.expand(Vector2(c.x - c.z, c.y - c.z)).expand(Vector2(c.x + c.z, c.y + c.z))
	for t in tunnels:
		for p in [Vector2(t.x, t.y), Vector2(t.z, t.w)]:
			rect = rect.expand(p - Vector2.ONE * tunnel_radius).expand(p + Vector2.ONE * tunnel_radius)
	return rect.grow(4.0)

func _contour(bounds: Rect2) -> Array:
	var cols := int(ceil(bounds.size.x / CELL))
	var rows := int(ceil(bounds.size.y / CELL))
	var values := PackedFloat32Array()
	values.resize((cols + 1) * (rows + 1))
	for j in rows + 1:
		for i in cols + 1:
			values[j * (cols + 1) + i] = _field(bounds.position + Vector2(i, j) * CELL)

	var segments: Array = []
	for j in rows:
		for i in cols:
			var corners := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			var hits: Array[Vector2] = []
			for k in 4:
				var a: Vector2i = corners[k]
				var b: Vector2i = corners[(k + 1) % 4]
				if b.x < a.x or b.y < a.y:
					var swap := a
					a = b
					b = swap
				var va := values[a.y * (cols + 1) + a.x]
				var vb := values[b.y * (cols + 1) + b.x]
				if (va < 0.0) != (vb < 0.0):
					hits.append(bounds.position + Vector2(a).lerp(Vector2(b), va / (va - vb)) * CELL)
			for k in range(0, hits.size(), 2):
				segments.append([hits[k], hits[k + 1]])
	return segments

func _pick_torches(segments: Array) -> void:
	var door := Vector2(door_position.x, door_position.z)
	var order := range(segments.size())
	for i in range(order.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var swap: int = order[i]
		order[i] = order[j]
		order[j] = swap
	for i in order:
		var p: Vector2 = segments[i][0]
		if p.distance_to(door) < 6.0:
			continue
		var clear := true
		for t in _torches:
			if p.distance_to(t[0]) < 9.0:
				clear = false
				break
		if clear:
			_torches.append([p, _outward(p)])

func _wall_point(p: Vector2, out: Vector2, h: float) -> Vector3:
	var at := Vector3(p.x, h, p.y)
	var big := _noise.get_noise_3dv(at * 0.35)
	var ridge := 1.0 - absf(_noise.get_noise_3dv(at * 0.8 + Vector3(31, 7, 3)))
	var push: float = max(big * 1.3 + 0.25, -0.2) + (ridge * ridge - 0.6) * 0.55 + _noise.get_noise_3dv(at * 2.4) * 0.12
	for t in _torches:
		var mount := Vector3(t[0].x, TORCH_HEIGHT, t[0].y)
		push *= smoothstep(0.5, 1.6, at.distance_to(mount))
	push *= smoothstep(3.0, 5.0, Vector2(door_position.x, door_position.z).distance_to(p))
	push -= pow(smoothstep(height - 2.5, height, h), 2.0) * 1.1
	var flat := p + out * push
	return Vector3(flat.x, h, flat.y)

func _shade(p: Vector3) -> Color:
	var v := 0.8 + _noise.get_noise_3dv(p * 0.4 + Vector3(5, 90, 12)) * 0.45
	v *= lerp(0.55, 1.0, smoothstep(0.0, 1.2, p.y))
	return Color(v, v * 0.97, v * 0.94)

func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, facing: Vector3) -> void:
	if (a - c).cross(a - b).dot(facing) < 0.0:
		var swap := b
		b = c
		c = swap
	for p in [a, b, c]:
		st.set_color(_shade(p))
		st.add_vertex(p)

func _finish(st: SurfaceTool, mat: Material) -> ArrayMesh:
	st.index()
	st.generate_normals()
	var mesh := st.commit()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	_built.add_child(node)
	return mesh

func _wall_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = load("res://resources/materials/cave_wall.tres").duplicate()
	mat.heightmap_enabled = false
	mat.uv1_scale = Vector3.ONE * 0.3
	mat.normal_scale = 0.8
	mat.vertex_color_use_as_albedo = true
	return mat

func _build_walls(segments: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var levels := int(ceil((height + 1.4) / ROW))
	var outs := {}
	for seg in segments:
		for p in seg:
			if not outs.has(p):
				outs[p] = _outward(p)
	for seg in segments:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var inward: Vector2 = -(outs[a] + outs[b])
		var facing := Vector3(inward.x, 0.0, inward.y)
		var low_a := _wall_point(a, outs[a], -0.4)
		var low_b := _wall_point(b, outs[b], -0.4)
		for level in range(1, levels + 1):
			var h := -0.4 + level * ROW
			var high_a := _wall_point(a, outs[a], h)
			var high_b := _wall_point(b, outs[b], h)
			_triangle(st, low_a, low_b, high_b, facing)
			_triangle(st, low_a, high_b, high_a, facing)
			low_a = high_a
			low_b = high_b
	var mesh := _finish(st, _wall_material())

	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var faces := mesh.create_trimesh_shape()
	faces.backface_collision = true
	shape.shape = faces
	body.add_child(shape)
	_built.add_child(body)

func _flat_point(p: Vector2, floor_side: bool) -> Vector3:
	var at := Vector3(p.x, 0.0, p.y)
	if floor_side:
		at.y = _noise.get_noise_3dv(at * 0.9) * 0.14 + _noise.get_noise_3dv(at * 3.0) * 0.04 - 0.04
	else:
		var lump := 1.0 - absf(_noise.get_noise_3dv(at * 0.45 + Vector3(9, 4, 2)))
		at.y = height + _noise.get_noise_3dv(at * 0.2) * 1.2 - (lump * lump - 0.5) * 0.9
	return at

func _build_flat(bounds: Rect2, floor_side: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := CELL
	var facing := Vector3.UP if floor_side else Vector3.DOWN
	var z := bounds.position.y
	while z < bounds.end.y:
		var x := bounds.position.x
		while x < bounds.end.x:
			if _field(Vector2(x, z)) < 2.5:
				var a := _flat_point(Vector2(x, z), floor_side)
				var b := _flat_point(Vector2(x + step, z), floor_side)
				var c := _flat_point(Vector2(x + step, z + step), floor_side)
				var d := _flat_point(Vector2(x, z + step), floor_side)
				_triangle(st, a, b, c, facing)
				_triangle(st, a, c, d, facing)
			x += step
		z += step

	var mat: StandardMaterial3D
	if floor_side:
		mat = load("res://resources/materials/cave_floor.tres").duplicate()
		mat.heightmap_enabled = false
		mat.metallic = 0.0
		mat.metallic_texture = null
		mat.roughness = 0.95
		mat.uv1_scale = Vector3.ONE * 0.35
		mat.normal_scale = 1.3
		mat.vertex_color_use_as_albedo = true
	else:
		mat = _wall_material()
	_finish(st, mat)

func _build_floor_body(bounds: Rect2) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(bounds.size.x, 1.0, bounds.size.y)
	shape.shape = box
	body.add_child(shape)
	var centre := bounds.get_center()
	body.position = Vector3(centre.x, -0.5, centre.y)
	_built.add_child(body)

func _build_rubble(segments: Array) -> void:
	var rocks: Array[ArrayMesh] = []
	for i in 6:
		rocks.append(RockMesh.boulder(_rng, _noise))
	var mat := _wall_material()
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3.ONE * 0.6
	mat.vertex_color_use_as_albedo = false
	mat.albedo_color = Color(0.75, 0.72, 0.7)

	for seg in segments:
		if _rng.randf() > 0.55:
			continue
		var p: Vector2 = seg[0]
		if p.distance_to(Vector2(door_position.x, door_position.z)) < 4.5:
			continue
		var out := _outward(p)
		var spread := pow(_rng.randf(), 2.5)
		var size := lerpf(0.55, 0.08, spread) * _rng.randf_range(0.6, 1.3)
		if _rng.randf() < 0.05:
			size = _rng.randf_range(0.9, 1.5)
		var flat := p - out * (0.1 + spread * 1.5)
		var rock := MeshInstance3D.new()
		rock.mesh = rocks[_rng.randi() % rocks.size()]
		rock.material_override = mat
		rock.position = Vector3(flat.x, size * 0.15, flat.y)
		rock.rotation = Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf() * TAU, _rng.randf_range(-0.4, 0.4))
		rock.scale = Vector3(size, size * _rng.randf_range(0.45, 0.8), size * _rng.randf_range(0.7, 1.2))
		_built.add_child(rock)

func _reach(from: Vector2, dir: Vector2) -> float:
	var d := 0.0
	while d < 8.0 and _field(from + dir * d) < 0.0:
		d += 0.15
	return d

func _build_supports() -> void:
	for t in tunnels:
		var a := Vector2(t.x, t.y)
		var b := Vector2(t.z, t.w)
		var along := (b - a).normalized()
		var side := Vector2(along.y, -along.x)
		var d := support_spacing * 0.5
		while d < a.distance_to(b):
			var p := a + along * d
			d += support_spacing
			if p.distance_to(Vector2(door_position.x, door_position.z)) < 4.0:
				continue
			var left := _reach(p, -side)
			var right := _reach(p, side)
			if left + right > 9.0 or left + right < 3.5:
				continue
			var yaw := atan2(-side.y, side.x)
			Timber.support(_built, Vector3(p.x, 0.0, p.y), yaw, left - 0.15, right - 0.15, 3.7, _rng)

func _build_door() -> void:
	var gate: Node3D = load("res://scenes/sceneAssets/decorum/portcullis.tscn").instantiate()
	_built.add_child(gate)
	gate.transform = Transform3D(Basis(Vector3.UP, PI / 2) * Basis.from_scale(Vector3(1, 1.05, 0.96)), door_position)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(9, 6, 0.6)
	shape.shape = box
	body.add_child(shape)
	body.position = door_position + Vector3(0, 3, -0.2)
	_built.add_child(body)

func _place_torches() -> void:
	var scene: PackedScene = load("res://scenes/sceneAssets/torch.tscn")
	var spots: Array = _torches.duplicate()
	for spot in spots:
		var p: Vector2 = spot[0]
		var inward: Vector2 = -spot[1]
		var torch: Node3D = scene.instantiate()
		_built.add_child(torch)
		var yaw := atan2(inward.x, inward.y)
		torch.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * 1.4), Vector3(p.x, TORCH_HEIGHT, p.y))
	for x in [-3.4, 3.4]:
		var torch: Node3D = scene.instantiate()
		_built.add_child(torch)
		torch.transform = Transform3D(Basis().scaled(Vector3.ONE * 1.4), door_position + Vector3(x, TORCH_HEIGHT, 0.65))

func _bake_navigation() -> void:
	var region := _built as NavigationRegion3D
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = 0.75
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.25
	region.navigation_mesh = mesh
	region.bake_navigation_mesh(false)
