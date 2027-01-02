extends RefCounted
## أشجار وقرى ومدرج وأهداف أرضية

static var tree: ArrayMesh
static var tree2: ArrayMesh
static var glass: StandardMaterial3D

static func _add(mesh: ArrayMesh, shape: PrimitiveMesh, y: float, c: Color) -> void:
	var st := SurfaceTool.new()
	st.append_from(shape, 0, Transform3D(Basis.IDENTITY, Vector3(0, y, 0)))
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c * 0.15  # حتى لا تبدو سوداء في الظل
	st.set_material(m)
	st.commit(mesh)

static func _cone(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 7
	c.rings = 0
	return c

static func _build_trees() -> void:
	var trunk := Color(0.42, 0.27, 0.14)
	tree = ArrayMesh.new()  # صنوبر
	_add(tree, _cone(0.6, 0.8, 4.0), 2.0, trunk)
	_add(tree, _cone(0.0, 4.5, 6.0), 6.0, Color(0.10, 0.40, 0.18))
	_add(tree, _cone(0.0, 3.5, 5.0), 9.0, Color(0.14, 0.48, 0.20))
	_add(tree, _cone(0.0, 2.4, 4.0), 12.0, Color(0.20, 0.56, 0.22))
	tree2 = ArrayMesh.new()  # شجرة ورقية
	_add(tree2, _cone(0.6, 0.9, 5.0), 2.5, trunk)
	var crown := SphereMesh.new()
	crown.radius = 4.2
	crown.height = 7.5
	crown.radial_segments = 8
	crown.rings = 4
	_add(tree2, crown, 7.5, Color(0.40, 0.62, 0.16))

static func _windows() -> StandardMaterial3D:
	if glass == null:
		var img := Image.create(32, 32, true, Image.FORMAT_RGB8)
		img.fill(Color(0.82, 0.76, 0.66))
		img.fill_rect(Rect2i(8, 8, 16, 18), Color(0.16, 0.28, 0.42))
		img.generate_mipmaps()
		glass = StandardMaterial3D.new()
		glass.albedo_texture = ImageTexture.create_from_image(img)
		glass.uv1_triplanar = true
		glass.uv1_world_triplanar = true
		glass.uv1_scale = Vector3.ONE / 7.0
	return glass

static func _cyl(main: Node3D, r: float, h: float, pos: Vector3, parent: Node3D, c: Color) -> MeshInstance3D:
	var m := _cone(r, r, h)
	m.radial_segments = 16
	return main._part(m, pos, parent, c)

static func in_airfield(x: float, z: float) -> bool:
	return absf(x) < 180.0 and absf(z) < 900.0

static func decorate(chunk: Node3D, k: Vector2i, size: float, main: Node3D) -> void:
	if tree == null:
		_build_trees()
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
	for kind in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tree if kind == 0 else tree2
		mm.instance_count = places.size() / 2
		for i in places.size() / 2:
			mm.set_instance_transform(i, places[i * 2 + kind])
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
		main._part(main._box(Vector3(12, 8, 16)), Vector3(x, h + 3, z), chunk, Color.WHITE).material_override = _windows()
		var roof := PrismMesh.new()
		roof.size = Vector3(14, 5, 17)
		main._part(roof, Vector3(x, h + 9.5, z), chunk, Color(0.65, 0.2, 0.12))

static func airfield(main: Node3D) -> void:
	city(main, Vector2(550, -700), 7)
	city(main, land(main, Vector2(1300, -3000)), 11)
	city(main, land(main, Vector2(-2400, -2600)), 23)
	city(main, land(main, Vector2(-900, 1800)), 31)
	main._part(main._box(Vector3(70, 1, 1500)), Vector3(0, 12.2, 0), main, Color(0.16, 0.16, 0.18))
	for i in range(-7, 8):
		main._part(main._box(Vector3(3, 1, 40)), Vector3(0, 12.4, i * 95.0), main, Color.WHITE)
	for i in 4:
		var hangar := _cyl(main, 26.0, 60.0, Vector3(110, 12, -200 + i * 90.0), main, Color(0.55, 0.60, 0.55))
		hangar.rotation.x = PI / 2  # حظيرة مقوسة
		main._part(main._box(Vector3(30, 16, 1)), Vector3(110, 20, -169.5 + i * 90.0), main, Color(0.2, 0.22, 0.26))
	_cyl(main, 6.0, 55.0, Vector3(-100, 39, 0), main, Color(0.85, 0.82, 0.75))
	_cyl(main, 13.0, 9.0, Vector3(-100, 70, 0), main, Color(0.15, 0.45, 0.62))
	_cyl(main, 15.0, 2.0, Vector3(-100, 76, 0), main, Color(0.8, 0.2, 0.15))
	_cyl(main, 0.6, 16.0, Vector3(-100, 85, 0), main, Color(0.3, 0.3, 0.3))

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

static func land(main: Node3D, at: Vector2) -> Vector2:
	# أقرب نقطة على اليابسة
	for r in 20:
		for a in 8:
			var p: Vector2 = at + Vector2.from_angle(a * TAU / 8.0) * r * 90.0
			var h: float = main._height(p.x, p.y)
			if h > 11.0 and h < 110.0:
				return p
	return at

static func city(main: Node3D, origin: Vector2, seed_id: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_id
	for i in 6:
		for j in 6:
			var x := origin.x + i * 55.0
			var z := origin.y + j * 55.0
			var ground: float = main._height(x, z)
			if ground < 10.0 or ground > 150.0:
				continue
			var h := rng.randf_range(15.0, 70.0)
			var tone := rng.randf_range(0.45, 0.8)
			main._part(main._box(Vector3(28, h + 10, 28)), Vector3(x, ground + h / 2.0 - 5.0, z), main, Color.WHITE).material_override = _windows()
			main._part(main._box(Vector3(20, 3, 20)), Vector3(x, ground + h + 1.5, z), main, Color(tone * 0.6, tone * 0.5, tone * 0.5))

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
