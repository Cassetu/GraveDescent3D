class_name RockMesh

static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	if (a - c).cross(a - b).dot(outward) < 0.0:
		var swap := b
		b = c
		c = swap
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func boulder(rng: RandomNumberGenerator, noise: FastNoiseLite) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 16
	sphere.rings = 10
	var arrays := sphere.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var seed_offset := Vector3(rng.randf(), rng.randf(), rng.randf()) * 100.0

	var cuts: Array[Plane] = []
	for i in 8:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		cuts.append(Plane(dir, rng.randf_range(0.28, 0.45)))

	for i in points.size():
		var p := points[i]
		p *= 1.0 + noise.get_noise_3dv(p * 4.0 + seed_offset) * 0.7
		for cut in cuts:
			var over := cut.distance_to(p)
			if over > 0.0:
				p -= cut.normal * over
		p += p.normalized() * noise.get_noise_3dv(p * 14.0 + seed_offset) * 0.06
		points[i] = p

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		tri(st, a, b, c, a + b + c)
	st.generate_normals()
	return st.commit()
