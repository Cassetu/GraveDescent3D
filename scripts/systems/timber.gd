class_name Timber

static var _wood: StandardMaterial3D = null
static var _iron: StandardMaterial3D = null

static func wood() -> StandardMaterial3D:
	if _wood:
		return _wood
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0
	noise.fractal_octaves = 4
	var size := 256
	var albedo := Image.create(size, size, false, Image.FORMAT_RGB8)
	var height := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		var ty := TAU * y / size
		for x in size:
			var tx := TAU * x / size
			var p := Vector3(cos(tx) * 5.0, sin(tx) * 5.0, cos(ty) * 0.5)
			var warp := noise.get_noise_3dv(p * 0.5 + Vector3(0, 0, sin(ty) * 0.5))
			var grain := absf(noise.get_noise_3dv(p * 2.2 + Vector3(warp * 2.0, warp * 2.0, sin(ty) * 0.8)))
			var crack := 1.0 - smoothstep(0.0, 0.05, grain)
			var shade := 0.55 + warp * 0.5 + grain * 0.5 - crack * 0.4
			var colour := Color(0.11, 0.065, 0.035).lerp(Color(0.36, 0.24, 0.14), clamp(shade, 0.0, 1.0))
			albedo.set_pixel(x, y, colour)
			var h: float = clamp(shade, 0.0, 1.0)
			height.set_pixel(x, y, Color(h, h, h))
	albedo.generate_mipmaps()
	height.bump_map_to_normal_map(6.0)
	height.generate_mipmaps()

	_wood = StandardMaterial3D.new()
	_wood.albedo_texture = ImageTexture.create_from_image(albedo)
	_wood.normal_enabled = true
	_wood.normal_texture = ImageTexture.create_from_image(height)
	_wood.roughness = 0.92
	_wood.uv1_triplanar = true
	_wood.uv1_scale = Vector3(1.2, 0.6, 1.2)
	return _wood

static func iron() -> StandardMaterial3D:
	if _iron:
		return _iron
	_iron = StandardMaterial3D.new()
	_iron.albedo_color = Color(0.07, 0.055, 0.05)
	_iron.metallic = 0.7
	_iron.roughness = 0.6
	return _iron

static func beam(length: float, width: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var rings: int = max(2, int(length / 0.35))
	var half := width * 0.5
	var cut := width * 0.16
	var shape: Array[Vector2] = [
		Vector2(-half + cut, -half), Vector2(half - cut, -half), Vector2(half, -half + cut), Vector2(half, half - cut),
		Vector2(half - cut, half), Vector2(-half + cut, half), Vector2(-half, half - cut), Vector2(-half, -half + cut)]
	var loops: Array = []
	for r in rings + 1:
		var y := -length * 0.5 + length * r / rings
		var loop: Array[Vector3] = []
		for corner in shape:
			var wobble := width * 0.05
			loop.append(Vector3(corner.x + rng.randf_range(-wobble, wobble), y, corner.y + rng.randf_range(-wobble, wobble)))
		loops.append(loop)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for r in rings:
		for i in 8:
			var a: Vector3 = loops[r][i]
			var b: Vector3 = loops[r][(i + 1) % 8]
			var c: Vector3 = loops[r + 1][(i + 1) % 8]
			var d: Vector3 = loops[r + 1][i]
			var out := Vector3(a.x + b.x, 0.0, a.z + b.z)
			RockMesh.tri(st, a, b, c, out)
			RockMesh.tri(st, a, c, d, out)
	for end in [0, rings]:
		var y := -length * 0.5 if end == 0 else length * 0.5
		for i in 8:
			RockMesh.tri(st, Vector3(0, y, 0), loops[end][i], loops[end][(i + 1) % 8], Vector3(0, y, 0))
	st.generate_normals()
	return st.commit()

static func _piece(parent: Node3D, from: Vector3, to: Vector3, width: float, rng: RandomNumberGenerator) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var span := to - from
	node.mesh = beam(span.length(), width, rng)
	node.material_override = wood()
	node.position = (from + to) * 0.5
	node.quaternion = Quaternion(Vector3.UP, span.normalized())
	parent.add_child(node)
	return node

static func _band(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.material_override = iron()
	node.position = pos
	parent.add_child(node)

static func support(parent: Node3D, centre: Vector3, yaw: float, left: float, right: float, height: float, rng: RandomNumberGenerator) -> Node3D:
	var frame := Node3D.new()
	frame.position = centre
	frame.rotation.y = yaw
	parent.add_child(frame)

	for side in [-1.0, 1.0]:
		var x: float = -left if side < 0.0 else right
		var foot := Vector3(x, -0.15, rng.randf_range(-0.08, 0.08))
		var head := Vector3(x - side * rng.randf_range(0.05, 0.2), height, 0.0)
		_piece(frame, foot, head, 0.38, rng)
		_piece(frame, head + Vector3(0, -1.1, 0), head + Vector3(-side * 1.0, -0.05, 0), 0.22, rng)
		_band(frame, head + Vector3(0, -0.28, 0), Vector3(0.46, 0.09, 0.46))

		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.4, height, 0.4)
		shape.shape = box
		body.add_child(shape)
		body.position = Vector3(x, height * 0.5, 0)
		frame.add_child(body)

	_piece(frame, Vector3(-left - 0.45, height + 0.2, 0), Vector3(right + 0.45, height + 0.2 + rng.randf_range(-0.1, 0.1), 0), 0.44, rng)
	_piece(frame, Vector3(-left * 0.55, height + 0.5, -0.9), Vector3(-left * 0.55, height + 0.5, 0.9), 0.18, rng)
	_piece(frame, Vector3(right * 0.55, height + 0.5, -0.9), Vector3(right * 0.55, height + 0.5, 0.9), 0.18, rng)
	return frame
