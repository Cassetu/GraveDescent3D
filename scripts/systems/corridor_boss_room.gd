class_name CorridorBossRoom
extends DungeonRoom

signal boss_defeated

const SEG_LENGTH := 12.0
const Z_STEP := 0.4
const U_COUNT := 56
const HALF_WIDTH := 4.0
const HEIGHT := 6.0
const BREACH_Z0 := 14.0
const BREACH_Z1 := 22.0
const BREACH_U := 13
const BREACH_SEG := 1
const FIRST_SEG := 2

@export var boss_name: String = "SKELETON"
@export var burst_force: float = 8.0
@export var gate_distance: float = 24.0

@onready var trigger: Area3D = $Trigger
@onready var boss: BossSkeleton = $BossSkeleton
@onready var exit_gate: Node3D = $ExitGate
@onready var exit_area: Area3D = $Area3D

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _segments: Dictionary = {}
var _rocks: Array[ArrayMesh] = []
var _wall_mat: StandardMaterial3D
var _floor_mat: StandardMaterial3D
var _loose_mat: StandardMaterial3D
var _shards: Array[RigidBody3D] = []
var _breach_body: StaticBody3D = null
var _player: Player = null
var _started: bool = false
var _finished: bool = false
var _gate_opened: bool = false
var _gate_z: float = -INF
var _barrier_z: float = INF
var _supports: Dictionary = {}
var _door: Node3D = null

func _ready() -> void:
	super._ready()
	process_physics_priority = 10
	_rng.randomize()
	_noise.seed = _rng.randi()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3
	_make_materials()
	for i in 6:
		_rocks.append(RockMesh.boulder(_rng, _noise))

	for k in range(FIRST_SEG, -4, -1):
		_build_segment(k)
	_build_cap((FIRST_SEG + 1) * SEG_LENGTH, -1.0, _wall_mat)
	_build_alcove()
	_build_breach()
	_split_gate()

	boss.visible = false
	exit_area.monitoring = false
	trigger.body_entered.connect(_on_trigger)
	boss_defeated.connect(_on_boss_defeated)

func _make_materials() -> void:
	_wall_mat = load("res://resources/materials/cave_wall.tres").duplicate()
	_wall_mat.heightmap_enabled = false
	_wall_mat.uv1_scale = Vector3.ONE * 0.3
	_wall_mat.normal_scale = 0.8
	_wall_mat.vertex_color_use_as_albedo = true

	_loose_mat = _wall_mat.duplicate()
	_loose_mat.uv1_world_triplanar = false
	_loose_mat.uv1_scale = Vector3.ONE * 0.6
	_loose_mat.vertex_color_use_as_albedo = false
	_loose_mat.albedo_color = Color(0.75, 0.72, 0.7)

	_floor_mat = load("res://resources/materials/cave_floor.tres").duplicate()
	_floor_mat.heightmap_enabled = false
	_floor_mat.metallic = 0.0
	_floor_mat.metallic_texture = null
	_floor_mat.roughness = 0.95
	_floor_mat.uv1_scale = Vector3.ONE * 0.35
	_floor_mat.normal_scale = 1.3
	_floor_mat.vertex_color_use_as_albedo = true

func _surface(u: float, z: float) -> Vector3:
	var angle := PI * (1.0 - u)
	var c := cos(angle)
	var s: float = max(sin(angle), 0.0)
	var p := Vector3(HALF_WIDTH * signf(c) * pow(absf(c), 0.45), HEIGHT * pow(s, 0.65), z)
	var out := Vector3(p.x, p.y - 2.0, 0.0).normalized()
	var big := _noise.get_noise_3dv(p * 0.28)
	var ridge := 1.0 - absf(_noise.get_noise_3dv(p * 0.75 + Vector3(31, 7, 3)))
	var fine := _noise.get_noise_3dv(p * 2.2)
	var depth: float = max(big * 1.6 + 0.35, -0.2) + (ridge * ridge - 0.6) * 0.55 + fine * 0.12
	var fade := smoothstep(2.0, 6.0, absf(z - _gate_z))
	var torch_z := floorf(z / SEG_LENGTH) * SEG_LENGTH + 6.0
	fade *= smoothstep(0.5, 1.6, Vector2(p.y - 2.4, z - torch_z).length())
	p += out * depth * fade
	if u <= 0.001 or u >= 0.999:
		p.y = -0.4
	return p

func _shade(p: Vector3) -> Color:
	var v := 0.8 + _noise.get_noise_3dv(p * 0.4 + Vector3(5, 90, 12)) * 0.45
	v *= lerp(0.55, 1.0, smoothstep(0.0, 1.2, p.y))
	return Color(v, v * 0.97, v * 0.94)

func _vertex(st: SurfaceTool, p: Vector3) -> void:
	st.set_color(_shade(p))
	st.add_vertex(p)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, toward: Vector3) -> void:
	for t in [[a, b, c], [a, c, d]]:
		var p0: Vector3 = t[0]
		var p1: Vector3 = t[1]
		var p2: Vector3 = t[2]
		if (p0 - p2).cross(p0 - p1).dot(toward - p0) < 0.0:
			var swap := p1
			p1 = p2
			p2 = swap
		_vertex(st, p0)
		_vertex(st, p1)
		_vertex(st, p2)

func _mesh_node(parent: Node3D, st: SurfaceTool, mat: Material) -> void:
	st.index()
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = mat
	parent.add_child(node)

func _solid(parent: Node3D, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	parent.add_child(body)
	return body

func _build_segment(k: int) -> void:
	var holder := Node3D.new()
	add_child(holder)
	_segments[k] = holder
	var z0 := k * SEG_LENGTH
	var rows := int(round(SEG_LENGTH / Z_STEP))

	var walls := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows:
		var za := z0 + r * Z_STEP
		var zb := za + Z_STEP
		var in_breach := k == BREACH_SEG and za > BREACH_Z0 - 0.01 and zb < BREACH_Z1 + 0.01
		for i in U_COUNT:
			if in_breach and i < BREACH_U:
				continue
			var ua := float(i) / U_COUNT
			var ub := float(i + 1) / U_COUNT
			_quad(walls, _surface(ua, za), _surface(ub, za), _surface(ub, zb), _surface(ua, zb), Vector3(0, 2.5, za))
	_mesh_node(holder, walls, _wall_mat)

	var ground := SurfaceTool.new()
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows:
		var za := z0 + r * Z_STEP
		var zb := za + Z_STEP
		for i in 30:
			var xa := -6.0 + i * 0.4
			var xb := xa + 0.4
			_quad(ground, _ground_point(xa, za), _ground_point(xb, za), _ground_point(xb, zb), _ground_point(xa, zb), Vector3(xa, 50.0, za))
	_mesh_node(holder, ground, _floor_mat)

	var mid := z0 + SEG_LENGTH * 0.5
	_solid(holder, Vector3(13, 1, SEG_LENGTH), Vector3(-1, -0.5, mid))
	_solid(holder, Vector3(1, 7, SEG_LENGTH), Vector3(4.7, 3.5, mid))
	if k == BREACH_SEG:
		_solid(holder, Vector3(1, 7, BREACH_Z0 - z0), Vector3(-4.7, 3.5, (z0 + BREACH_Z0) * 0.5))
		_solid(holder, Vector3(1, 7, z0 + SEG_LENGTH - BREACH_Z1), Vector3(-4.7, 3.5, (BREACH_Z1 + z0 + SEG_LENGTH) * 0.5))
	else:
		_solid(holder, Vector3(1, 7, SEG_LENGTH), Vector3(-4.7, 3.5, mid))

	_scatter_rubble(holder, k)
	_place_support(holder, k)
	_place_torch(holder, k)

func _ground_point(x: float, z: float) -> Vector3:
	var p := Vector3(x, 0.0, z)
	p.y = _noise.get_noise_3dv(p * 0.9) * 0.14 + _noise.get_noise_3dv(p * 3.0) * 0.04 - 0.04
	return p

func _scatter_rubble(holder: Node3D, k: int) -> void:
	var z0 := k * SEG_LENGTH
	for i in 90:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := z0 + _rng.randf() * SEG_LENGTH
		if k == BREACH_SEG and side < 0.0 and z > BREACH_Z0 - 0.5 and z < BREACH_Z1 + 0.5:
			continue
		var spread := pow(_rng.randf(), 2.5)
		var big := i < 8
		var size := _rng.randf_range(0.7, 1.4) if big else lerpf(0.4, 0.07, spread) * _rng.randf_range(0.6, 1.3)
		var x := side * (4.25 - spread * 1.9)
		if big:
			x = side * _rng.randf_range(4.2, 4.8)
		var rock := MeshInstance3D.new()
		rock.mesh = _rocks[_rng.randi() % _rocks.size()]
		rock.material_override = _loose_mat
		rock.position = Vector3(x, size * 0.15, z)
		rock.rotation = Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf() * TAU, _rng.randf_range(-0.4, 0.4))
		rock.scale = Vector3(size, size * _rng.randf_range(0.45, 0.8), size * _rng.randf_range(0.7, 1.2))
		holder.add_child(rock)

func _place_support(holder: Node3D, k: int) -> void:
	var z := k * SEG_LENGTH + 1.0
	if absf(z - _gate_z) < 9.0:
		return
	_supports[k] = Timber.support(holder, Vector3(0, 0, z), 0.0, 3.8, 3.8, 4.8, _rng)

func _place_torch(holder: Node3D, k: int) -> void:
	var z := k * SEG_LENGTH + 6.0
	var side := 1.0 if posmod(k, 2) == 1 else -1.0
	if absf(z - _gate_z) < 7.0:
		return
	_add_torch(holder, side, z)

func _add_torch(holder: Node3D, side: float, z: float) -> void:
	var wall := _surface(0.08 if side < 0.0 else 0.92, z)
	var torch: Node3D = preload("res://scenes/sceneAssets/torch.tscn").instantiate()
	holder.add_child(torch)
	torch.transform = Transform3D(Basis(Vector3.UP, -side * PI / 2).scaled(Vector3.ONE * 1.4), Vector3(wall.x - side * 0.03, wall.y, z))

func _build_cap(z: float, facing: float, mat: Material, solid: bool = true) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hub := Vector3(0, 2.0, z)
	var toward := Vector3(0, 2.0, z + facing * 10.0)
	for i in U_COUNT:
		var a := _surface(float(i) / U_COUNT, z)
		var b := _surface(float(i + 1) / U_COUNT, z)
		_quad(st, hub, a, b, hub, toward)
	_quad(st, hub, _surface(0.0, z), _surface(1.0, z), hub, toward)
	_mesh_node(self, st, mat)
	if solid:
		_solid(self, Vector3(14, 8, 0.5), Vector3(0, 4, z))

func _build_alcove() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inside := Vector3(-6.0, 2.0, 18.0)
	var cols := 24
	var rows := 14
	for i in cols:
		for j in rows:
			var corners: Array[Vector3] = []
			for c in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
				corners.append(_alcove_point(c.x / cols, c.y / rows))
			_quad(st, corners[0], corners[1], corners[2], corners[3], inside)
	_mesh_node(holder, st, _wall_mat)
	_solid(holder, Vector3(0.5, 7, 10), Vector3(-8.2, 3.5, 18))

func _alcove_point(u: float, v: float) -> Vector3:
	var spread := u * PI
	var rise := v * PI * 0.5
	var p := Vector3(
		-3.8 - 4.4 * pow(absf(sin(spread)), 0.5) * pow(absf(cos(rise)), 0.4),
		6.0 * pow(sin(rise), 0.8) - 0.3,
		18.0 - 5.0 * signf(cos(spread)) * pow(absf(cos(spread)), 0.5) * pow(absf(cos(rise)), 0.3))
	p.x -= _noise.get_noise_3dv(p * 0.8) * 0.8
	p.y += _noise.get_noise_3dv(p * 1.3) * 0.4
	return p

func _clip(poly: PackedVector2Array, point: Vector2, normal: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := (a - point).dot(normal)
		var db := (b - point).dot(normal)
		if da <= 0.0:
			out.append(a)
		if da * db < 0.0:
			out.append(a.lerp(b, da / (da - db)))
	return out

func _build_breach() -> void:
	var u_max := float(BREACH_U) / U_COUNT
	var arc := 14.0
	var height := u_max * arc
	var seeds: Array[Vector2] = []
	for i in 7:
		for j in 4:
			seeds.append(Vector2(
				(j + _rng.randf_range(0.1, 0.9)) / 4.0 * height,
				BREACH_Z0 + (i + _rng.randf_range(0.1, 0.9)) / 7.0 * (BREACH_Z1 - BREACH_Z0)))

	for seed_point in seeds:
		var poly := PackedVector2Array([Vector2(0, BREACH_Z0), Vector2(height, BREACH_Z0), Vector2(height, BREACH_Z1), Vector2(0, BREACH_Z1)])
		for other in seeds:
			if other != seed_point:
				poly = _clip(poly, (seed_point + other) * 0.5, (other - seed_point).normalized())
		if poly.size() >= 3:
			_make_shard(poly, arc)

	_breach_body = _solid(self, Vector3(1, 7, BREACH_Z1 - BREACH_Z0), Vector3(-4.7, 3.5, (BREACH_Z0 + BREACH_Z1) * 0.5))

func _make_shard(poly: PackedVector2Array, arc: float) -> void:
	var edge := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var steps: int = max(1, int(ceil(a.distance_to(b) / 0.3)))
		for s in steps:
			edge.append(a.lerp(b, float(s) / steps))

	var centre := Vector2.ZERO
	for p in edge:
		centre += p
	centre /= edge.size()

	var thickness := _rng.randf_range(0.45, 0.75)
	var lift := func(flat: Vector2, back: float) -> Vector3:
		var p := _surface(flat.x / arc, flat.y)
		return p + Vector3(p.x, p.y - 2.0, 0.0).normalized() * thickness * back

	var middle: Vector3 = lift.call(centre, 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var points := PackedVector3Array()

	for i in edge.size():
		var a := edge[i]
		var b := edge[(i + 1) % edge.size()]
		for back in [0.0, 1.0]:
			var c3: Vector3 = lift.call(centre, back)
			var am: Vector3 = lift.call(centre.lerp(a, 0.5), back)
			var bm: Vector3 = lift.call(centre.lerp(b, 0.5), back)
			var a3: Vector3 = lift.call(a, back)
			var b3: Vector3 = lift.call(b, back)
			for t in [[c3, am, bm], [am, a3, b3], [am, b3, bm]]:
				RockMesh.tri(st, t[0] - middle, t[1] - middle, t[2] - middle, c3 - middle)
			points.append(a3 - middle)
		var f0: Vector3 = lift.call(a, 0.0) - middle
		var f1: Vector3 = lift.call(b, 0.0) - middle
		var b0: Vector3 = lift.call(a, 1.0) - middle
		var b1: Vector3 = lift.call(b, 1.0) - middle
		var out := (f0 + f1 + b0 + b1) * 0.25
		RockMesh.tri(st, f0, f1, b1, out)
		RockMesh.tri(st, f0, b1, b0, out)
	st.generate_normals()

	var body := RigidBody3D.new()
	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 20.0
	var mesh := MeshInstance3D.new()
	mesh.mesh = st.commit()
	mesh.material_override = _loose_mat
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	shape.shape = hull
	body.add_child(shape)
	body.position = middle
	add_child(body)
	_shards.append(body)

func _split_gate() -> void:
	var source: MeshInstance3D = exit_gate.find_children("*", "MeshInstance3D", true, false)[0]
	var arrays := source.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var material := source.get_active_material(0)

	var ids := PackedInt32Array()
	var welded := {}
	var parents := PackedInt32Array()
	for p in points:
		var key := Vector3i(p * 1000.0)
		if not welded.has(key):
			welded[key] = parents.size()
			parents.append(parents.size())
		ids.append(welded[key])
	var root := func(i: int) -> int:
		while parents[i] != i:
			i = parents[i]
		return i
	for t in range(0, indices.size(), 3):
		for j in [1, 2]:
			var a: int = root.call(ids[indices[t]])
			var b: int = root.call(ids[indices[t + j]])
			if a != b:
				parents[a] = b

	var to_gate := exit_gate.global_transform.affine_inverse() * source.global_transform
	var bounds := {}
	for i in points.size():
		var part: int = root.call(ids[i])
		var p := to_gate * points[i]
		bounds[part] = bounds[part].expand(p) if bounds.has(part) else AABB(p, Vector3.ZERO)

	var door_indices := PackedInt32Array()
	var frame_indices := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		var part: int = root.call(ids[indices[t]])
		var is_door: bool = bounds[part].size.x < 6.0
		for j in 3:
			if is_door:
				door_indices.append(indices[t + j])
			else:
				frame_indices.append(indices[t + j])

	var door := MeshInstance3D.new()
	door.mesh = _mesh_from(arrays, door_indices, material)
	source.get_parent().add_child(door)
	door.transform = source.transform
	source.mesh = _mesh_from(arrays, frame_indices, material)

	_door = Node3D.new()
	exit_gate.add_child(_door)
	door.reparent(_door)
	exit_gate.get_node("GateBody").reparent(_door)

func _mesh_from(arrays: Array, indices: PackedInt32Array, material: Material) -> ArrayMesh:
	var data := arrays.duplicate()
	data[Mesh.ARRAY_INDEX] = indices
	for channel in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_BONES):
		data[channel] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh.surface_set_material(0, material)
	return mesh

func _break_supports() -> void:
	for k in _supports.keys():
		var frame = _supports[k]
		if not is_instance_valid(frame):
			_supports.erase(k)
			continue
		var z: float = frame.position.z
		if z < 18.0 and boss.global_position.z - z < 1.2:
			_supports.erase(k)
			_break_support(frame)
			_collapse(frame.get_parent(), z + 3.2)

func _break_support(frame: Node3D) -> void:
	for child in frame.get_children():
		if child is StaticBody3D:
			child.queue_free()
			continue
		var piece := child as MeshInstance3D
		var bounds := piece.mesh.get_aabb()
		var body := RigidBody3D.new()
		body.collision_layer = 0
		body.collision_mask = 1
		body.mass = 8.0
		frame.add_child(body)
		body.transform = piece.transform
		piece.reparent(body)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = (bounds.size * 0.65).max(Vector3.ONE * 0.1)
		shape.shape = box
		shape.position = bounds.get_center()
		body.add_child(shape)
		body.linear_velocity = Vector3(-body.position.x * _rng.randf_range(0.2, 0.9), _rng.randf_range(-1.0, 3.0), _rng.randf_range(-4.0, 1.0))
		body.angular_velocity = Vector3(_rng.randf_range(-4, 4), _rng.randf_range(-4, 4), _rng.randf_range(-4, 4))

func _collapse(holder: Node3D, z: float) -> void:
	var first := -2 if z > BREACH_Z0 and z < BREACH_Z1 else 0
	for col in range(first, 7):
		for row in 5:
			var x := -3.9 + col * 1.3 + _rng.randf_range(-0.3, 0.3)
			var y := 0.4 + row * 1.25 + _rng.randf_range(-0.3, 0.3)
			_drop_rock(holder, Vector3(x, y, z + _rng.randf_range(-0.6, 0.6) + row * 0.25), _rng.randf_range(1.5, 2.0))
	for i in 40:
		var size := _rng.randf_range(0.25, 0.8)
		_drop_rock(holder, Vector3(_rng.randf_range(-4.0, 4.0), size * 0.3, z - _rng.randf_range(0.6, 2.2)), size)

	_dust(Vector3(0, 2.0, z - 1.0))
	_player.apply_shake(0.07, 0.8)
	var sound := Sfx.play(self, "wall_burst", 2.0, 0.15)
	if sound:
		sound.position = Vector3(0, 2.0, z)

func _drop_rock(holder: Node3D, target: Vector3, size: float) -> void:
	var rock := MeshInstance3D.new()
	rock.mesh = _rocks[_rng.randi() % _rocks.size()]
	rock.material_override = _loose_mat
	rock.scale = Vector3(size, size * _rng.randf_range(0.7, 1.0), size)
	rock.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
	rock.position = Vector3(target.x, HEIGHT + _rng.randf_range(0.5, 2.5), target.z)
	holder.add_child(rock)
	var fall := rock.create_tween()
	fall.tween_property(rock, "position", target, _rng.randf_range(0.35, 0.8))\
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

func _on_trigger(body: Node3D) -> void:
	if _started or not body is Player:
		return
	_started = true
	_player = body as Player
	_smash_wall()
	boss.visible = true
	boss.start()
	BossBar.attach(boss, boss_name)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.55, 0.4)
	glow.light_energy = 2.0
	glow.omni_range = 6.0
	glow.position = Vector3(0, 3.0, -2.2)
	boss.add_child(glow)

func _smash_wall() -> void:
	_breach_body.queue_free()
	_player.apply_shake(0.14, 1.6)
	var impact := Vector3(-4.8, 1.8, 18.0)
	var burst_sound := Sfx.play(self, "wall_burst", 6.0)
	if burst_sound:
		burst_sound.position = impact

	for shard in _shards:
		var away := (shard.position - impact)
		away.x = 0.0
		shard.freeze = false
		var punch: float = clamp(1.3 - away.length() * 0.2, 0.3, 1.0)
		shard.linear_velocity = Vector3(burst_force * punch, _rng.randf_range(0.0, 2.5), 0.0) + away * 0.8
		shard.angular_velocity = Vector3(_rng.randf_range(-4, 4), _rng.randf_range(-4, 4), _rng.randf_range(-4, 4))

	for i in 60:
		var size := _rng.randf_range(0.08, 0.3)
		var pebble := RigidBody3D.new()
		pebble.collision_layer = 0
		pebble.collision_mask = 1
		var mesh := MeshInstance3D.new()
		var rock := _rocks[_rng.randi() % _rocks.size()]
		mesh.mesh = rock
		mesh.material_override = _loose_mat
		mesh.scale = Vector3.ONE * size
		pebble.add_child(mesh)
		var shape := CollisionShape3D.new()
		var ball := SphereShape3D.new()
		ball.radius = size * 0.35
		shape.shape = ball
		pebble.add_child(shape)
		pebble.position = Vector3(-4.3, _rng.randf_range(0.3, 4.0), _rng.randf_range(BREACH_Z0, BREACH_Z1))
		pebble.linear_velocity = Vector3(_rng.randf_range(2.0, 11.0), _rng.randf_range(0.0, 4.0), _rng.randf_range(-3.0, 3.0))
		pebble.angular_damp = 2.0
		add_child(pebble)

	_dust(Vector3(-4.0, 1.8, 18.0))

func _dust(pos: Vector3) -> void:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var puff := GradientTexture2D.new()
	puff.gradient = fade
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = puff

	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 2.2)
	quad.material = mat

	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.42, 0.34, 0.28, 0.55))
	ramp.set_color(1, Color(0.3, 0.26, 0.23, 0.0))

	var dust := CPUParticles3D.new()
	dust.mesh = quad
	dust.one_shot = true
	dust.explosiveness = 0.92
	dust.amount = 60
	dust.lifetime = 3.5
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(0.4, 1.8, 3.8)
	dust.direction = Vector3(1, 0.2, 0)
	dust.spread = 40.0
	dust.initial_velocity_min = 1.0
	dust.initial_velocity_max = 6.0
	dust.damping_min = 2.0
	dust.damping_max = 4.0
	dust.gravity = Vector3(0, -0.15, 0)
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.5
	dust.color_ramp = ramp
	dust.position = pos
	add_child(dust)
	dust.emitting = true

func _process(_delta: float) -> void:
	if not _player:
		_player = get_tree().get_first_node_in_group("player") as Player
		return
	_stream_segments()
	if _finished and not _gate_opened and _player.global_position.z - _gate_z < 7.0:
		_open_gate()

func _stream_segments() -> void:
	var front := _player.global_position.z - 54.0
	if _finished:
		front = _gate_z - 12.0
	var lowest: int = _segments.keys().min()
	if (lowest) * SEG_LENGTH > front:
		_build_segment(lowest - 1)

	if _started:
		var behind: float = max(boss.global_position.z, _player.global_position.z) + 30.0
		for k in _segments.keys():
			if k * SEG_LENGTH > behind:
				_segments[k].queue_free()
				_segments.erase(k)

func _physics_process(_delta: float) -> void:
	if not _started or not _player:
		return
	if not _finished:
		_barrier_z = boss.global_position.z - 0.8
		_break_supports()
	if _player.global_position.z > _barrier_z:
		_player.global_position.z = _barrier_z
	if _gate_opened:
		return
	if _finished:
		_player.global_position.z = max(_player.global_position.z, _gate_z + 0.8)

func _on_boss_defeated() -> void:
	_finished = true
	var nearest: float = min(_player.global_position.z, boss.global_position.z)
	_gate_z = floorf((nearest - gate_distance) / SEG_LENGTH) * SEG_LENGTH + 6.0

	var rebuild: Array[int] = []
	for k in _segments.keys():
		if k * SEG_LENGTH < _gate_z + 6.0:
			rebuild.append(k)
	for k in rebuild:
		_segments[k].queue_free()
		_segments.erase(k)
	var from := int(floor((_gate_z + 6.0) / SEG_LENGTH))
	for k in range(from, int(floor(_gate_z / SEG_LENGTH)) - 2, -1):
		if not _segments.has(k):
			_build_segment(k)

	exit_gate.position = Vector3(0, 0, _gate_z)
	exit_gate.visible = true
	_add_torch(self, -1.0, _gate_z + 2.5)
	_add_torch(self, 1.0, _gate_z + 2.5)

	var black := StandardMaterial3D.new()
	black.albedo_color = Color.BLACK
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.disable_fog = true
	_build_cap(_gate_z - 0.7, 1.0, black, false)
	_solid(self, Vector3(14, 8, 0.5), Vector3(0, 4, _gate_z - 1.8))
	exit_area.position = Vector3(0, 2, _gate_z - 0.3)

func _open_gate() -> void:
	_gate_opened = true
	Sfx.play(exit_gate, "gate_raise", 4.0)
	var tween := create_tween()
	tween.tween_property(_door, "position:y", 5.3, 2.8)\
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	await tween.finished
	exit_area.monitoring = true
