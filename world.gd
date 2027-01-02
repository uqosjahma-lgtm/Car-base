extends RefCounted
## أشجار وقرى ومدرج وأهداف أرضية

static var tree: ArrayMesh

static func _tree() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for d in [[0.6, 0.8, 4.0, 2.0, Color(0.3, 0.18, 0.08)], [0.0, 4.0, 11.0, 9.0, Color(0.07, 0.26, 0.08)]]:
		var c := CylinderMesh.new()
		c.top_radius = d[0]
		c.bottom_radius = d[1]
		c.height = d[2]
		c.radial_segments = 6
		c.rings = 0
		var st := SurfaceTool.new()
		st.append_from(c, 0, Transform3D(Basis.IDENTITY, Vector3(0, d[3], 0)))
		var m := StandardMaterial3D.new()
		m.albedo_color = d[4]
		st.set_material(m)
		st.commit(mesh)
	return mesh

static func in_airfield(x: float, z: float) -> bool:
	return absf(x) < 180.0 and absf(z) < 900.0

static func decorate(chunk: Node3D, k: Vector2i, size: float, main: Node3D) -> void:
	if tree == null:
		tree = _tree()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	var places: Array[Transform3D] = []
	for g in 30:  # غابات على شكل مجموعات
		var cx := (k.x + rng.randf()) * size
		var cz := (k.y + rng.randf()) * size
		for n in 14:
			var x := cx + rng.randf_range(-70, 70)
			var z := cz + rng.randf_range(-70, 70)
			var h: float = main._height(x, z)
			if h > 14.0 and h < 170.0 and not in_airfield(x, z):
				places.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.7, 1.5)), Vector3(x, h - 0.5, z)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tree
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(inst)
	if rng.randf() > 0.4:
		return
	var vx := (k.x + rng.randf()) * size
	var vz := (k.y + rng.randf()) * size
	for i in 14:  # قرية
		var x := vx + rng.randf_range(-90, 90)
		var z := vz + rng.randf_range(-90, 90)
		var h: float = main._height(x, z)
		if h < 12.0 or h > 120.0 or in_airfield(x, z):
			continue
		main._part(main._box(Vector3(12, 8, 16)), Vector3(x, h + 3, z), chunk, Color(0.85, 0.8, 0.7))
		var roof := PrismMesh.new()
		roof.size = Vector3(14, 5, 17)
		main._part(roof, Vector3(x, h + 9.5, z), chunk, Color(0.65, 0.2, 0.12))

static func airfield(main: Node3D) -> void:
	city(main)
	main._part(main._box(Vector3(70, 1, 1500)), Vector3(0, 12.2, 0), main, Color(0.16, 0.16, 0.18))
	for i in range(-7, 8):
		main._part(main._box(Vector3(3, 1, 40)), Vector3(0, 12.4, i * 95.0), main, Color.WHITE)
	for i in 4:
		main._part(main._box(Vector3(50, 22, 60)), Vector3(110, 23, -200 + i * 90.0), main, Color(0.45, 0.48, 0.5))
	main._part(main._box(Vector3(12, 55, 12)), Vector3(-100, 39, 0), main, Color(0.8, 0.8, 0.75))
	main._part(main._box(Vector3(26, 10, 26)), Vector3(-100, 70, 0), main, Color(0.2, 0.4, 0.55))

static func sam(main: Node3D, pos: Vector3) -> Node3D:
	var t := Node3D.new()
	t.position = pos
	main.add_child(t)
	var green := Color(0.25, 0.3, 0.14)
	main._part(main._box(Vector3(10, 4, 14)), Vector3(0, -2, 0), t, green)
	for x in [-2.5, 2.5]:  # أنابيب الإطلاق
		var tube: Node3D = main._part(main._box(Vector3(2, 2, 11)), Vector3(x, 3, 0), t, green.lightened(0.15))
		tube.rotation.x = 0.7
	main._part(main._box(Vector3(7, 5, 0.6)), Vector3(0, 5, 8), t, Color(0.6, 0.62, 0.65))
	return t

static func city(main: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 8:
		for j in 8:
			var x := 550.0 + i * 55.0
			var z := -700.0 + j * 55.0
			var ground: float = main._height(x, z)
			if ground < 10.0 or ground > 150.0:
				continue
			var h := rng.randf_range(15.0, 70.0)
			var tone := rng.randf_range(0.45, 0.8)
			main._part(main._box(Vector3(28, h + 10, 28)), Vector3(x, ground + h / 2.0 - 5.0, z), main, Color(tone, tone, tone + 0.05))

static func target(main: Node3D, pos: Vector3, at_sea: bool) -> Node3D:
	var t := Node3D.new()
	t.position = pos
	main.add_child(t)
	var green := Color(0.22, 0.26, 0.12)
	var grey := Color(0.45, 0.48, 0.52)
	# مجسم حقيقي إن وُجد، وإلا الشكل البسيط
	var file := "res://ship.glb" if at_sea else "res://tank.glb"
	if ResourceLoader.exists(file):
		_model(t, file, 110.0 if at_sea else 16.0, -11.7 if at_sea else -5.0)
		return t
	if at_sea:  # سفينة
		main._part(main._box(Vector3(14, 8, 60)), Vector3(0, -2, 0), t, grey)
		main._part(main._box(Vector3(9, 10, 16)), Vector3(0, 6, 6), t, grey.lightened(0.2))
	elif randf() < 0.5:  # دبابة
		main._part(main._box(Vector3(9, 4, 15)), Vector3(0, -2, 0), t, green)
		main._part(main._box(Vector3(6, 3, 6)), Vector3(0, 1.5, 0), t, green.darkened(0.2))
		main._part(main._box(Vector3(1, 1, 10)), Vector3(0, 1.8, -7), t, Color(0.1, 0.1, 0.1))
	else:  # خزانات وقود
		for x in [-7.0, 7.0]:
			var c := CylinderMesh.new()
			c.top_radius = 6.0
			c.bottom_radius = 6.0
			c.height = 12.0
			main._part(c, Vector3(x, 1, 0), t, Color(0.85, 0.85, 0.82))
	return t

static func _model(parent: Node3D, file: String, length: float, bottom: float) -> void:
	var n: Node3D = load(file).instantiate()
	parent.add_child(n)
	var tool = load("res://combat.gd").new()
	var b: AABB = tool._box(n, Transform3D.IDENTITY)
	tool.free()
	var yaw := PI / 2 if b.size.x > b.size.z else 0.0  # الطول على محور Z
	n.basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * length / maxf(b.size.x, b.size.z))
	var c := n.basis * b.get_center()
	n.position = Vector3(-c.x, bottom - (c.y - b.size.y * n.basis.get_scale().y / 2.0), -c.z)
