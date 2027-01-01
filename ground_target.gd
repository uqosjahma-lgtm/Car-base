extends Node3D

enum Kind { RADAR, FUEL, BUNKER }

var kind: int = Kind.RADAR
var label := "RADAR"
var max_hp := 1
var hp := 1
var hit_radius := 16.0
var score_value := 150
var destroyed := false

var _beacon_mat: StandardMaterial3D
var _spin_node: Node3D
var _collapse_node: Node3D
var _flare: MeshInstance3D
var _beacon_meshes: Array[MeshInstance3D] = []
var _hit_area: Area3D
var _hit_shape: CollisionShape3D
var _pulse_time := 0.0
var _smoke_puff: Texture2D
var _solid_mats: Array[MeshInstance3D] = []
var _initial_mats: Array[Material] = []
var _collapse_base := Transform3D.IDENTITY

func setup(target_kind: int, puff_tex: Texture2D) -> void:
	kind = target_kind
	_smoke_puff = puff_tex
	_pulse_time = randf() * TAU
	_build()

func _mat(c: Color, rough := 0.72, metal := 0.15) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _add_mesh(mesh: Mesh, pos: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	_solid_mats.append(mi)
	_initial_mats.append(mat)
	return mi

func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b

func _cyl(top_r: float, bot_r: float, h: float, segs := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = h
	c.radial_segments = segs
	return c

func _build() -> void:
	var concrete := _mat(Color(0.50, 0.50, 0.47), 0.9, 0.05)
	var steel := _mat(Color(0.28, 0.31, 0.34), 0.48, 0.65)
	var olive := _mat(Color(0.32, 0.36, 0.25), 0.78, 0.12)
	var hazard_red := _mat(Color(0.86, 0.16, 0.10), 0.45, 0.1)
	var hazard_white := _mat(Color(0.88, 0.88, 0.84), 0.5, 0.08)

	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mat.albedo_color = Color(1.0, 0.25, 0.1)

	match kind:
		Kind.RADAR:
			label = "RADAR"
			max_hp = 1
			hp = 1
			hit_radius = 16.0
			score_value = 150
			_add_mesh(_box(Vector3(18, 1.4, 18)), Vector3(0, 0.7, 0), concrete)
			_add_mesh(_box(Vector3(7.5, 4.2, 6.5)), Vector3(-3.0, 3.5, 2.0), olive)
			_add_mesh(_cyl(1.4, 2.0, 8.5, 10), Vector3(3.0, 5.6, -1.5), steel)
			_spin_node = Node3D.new()
			_spin_node.position = Vector3(3.0, 10.6, -1.5)
			add_child(_spin_node)
			_collapse_node = _spin_node
			var dish_frame := _add_mesh(_box(Vector3(8.5, 3.6, 0.7)), Vector3(0, 1.2, 0), hazard_white, _spin_node)
			dish_frame.rotation_degrees = Vector3(-18, 0, 0)
			_add_mesh(_box(Vector3(8.8, 0.65, 0.8)), Vector3(0, 2.9, 0.4), hazard_red, _spin_node).rotation_degrees = Vector3(-18, 0, 0)
			var feed := _add_mesh(_cyl(0.2, 0.25, 2.8, 6), Vector3(0, 1.2, 1.5), steel, _spin_node)
			feed.rotation_degrees = Vector3(72, 0, 0)
			_add_beacon(Vector3(3.0, 14.5, -1.5), 1.1)

		Kind.FUEL:
			label = "FUEL"
			max_hp = 1
			hp = 1
			hit_radius = 19.0
			score_value = 200
			_add_mesh(_box(Vector3(24, 1.2, 18)), Vector3(0, 0.6, 0), concrete)
			# Low containment berm
			for side in [-1.0, 1.0]:
				_add_mesh(_box(Vector3(24, 2.2, 0.9)), Vector3(0, 1.6, side * 8.6), concrete)
			_collapse_node = Node3D.new()
			add_child(_collapse_node)
			for x_off in [-5.6, 5.6]:
				_add_mesh(_cyl(4.2, 4.2, 9.0, 14), Vector3(x_off, 5.5, 0), hazard_white, _collapse_node)
				_add_mesh(_cyl(4.32, 4.32, 1.5, 14), Vector3(x_off, 7.6, 0), hazard_red, _collapse_node)
				_add_mesh(_cyl(0.4, 4.2, 1.6, 14), Vector3(x_off, 10.8, 0), steel, _collapse_node)
			var pipe := _add_mesh(_cyl(0.55, 0.55, 11.2, 8), Vector3(0, 4.2, 0), hazard_red, _collapse_node)
			pipe.rotation.z = PI / 2
			_add_beacon(Vector3(0, 12.2, 0), 1.2)

		Kind.BUNKER:
			label = "BUNKER"
			max_hp = 2
			hp = 2
			hit_radius = 19.0
			score_value = 350
			_add_mesh(_box(Vector3(24, 1.6, 20)), Vector3(0, 0.8, 0), concrete)
			_add_mesh(_box(Vector3(18, 5.8, 13)), Vector3(0, 4.5, 0), concrete)
			var roof := _add_mesh(_box(Vector3(19.5, 1.8, 14.5)), Vector3(0, 8.2, 0), olive)
			roof.rotation.x = 0.0
			_add_mesh(_box(Vector3(5.2, 3.6, 0.8)), Vector3(0, 3.4, 6.6), steel)
			_add_mesh(_box(Vector3(18.4, 0.9, 13.4)), Vector3(0, 7.0, 0), hazard_red)
			_collapse_node = Node3D.new()
			_collapse_node.position = Vector3(0, 9.0, 0)
			add_child(_collapse_node)
			_add_mesh(_cyl(0.18, 0.42, 11.0, 6), Vector3(-5.0, 5.5, -2.0), steel, _collapse_node)
			_add_mesh(_cyl(0.14, 0.30, 8.0, 6), Vector3(5.0, 4.0, 2.0), steel, _collapse_node)
			_add_beacon(Vector3(-5.0, 20.5, -2.0), 1.25)

	if _collapse_node:
		_collapse_base = _collapse_node.transform
	# Tall subtle marker flare helps pilots spot ground targets cleanly from altitude
	var flare_mesh := CylinderMesh.new()
	flare_mesh.top_radius = 0.15
	flare_mesh.bottom_radius = 1.6
	flare_mesh.height = 75.0
	flare_mesh.radial_segments = 8
	var flare_mat := StandardMaterial3D.new()
	flare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flare_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flare_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	flare_mat.albedo_color = Color(1.0, 0.28, 0.08, 0.22)
	_flare = MeshInstance3D.new()
	_flare.mesh = flare_mesh
	_flare.material_override = flare_mat
	_flare.position = Vector3(0, 42.0, 0)
	_flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flare)
	_hit_area = Area3D.new()
	_hit_area.name = "TargetHitArea"
	_hit_area.collision_layer = 2
	_hit_area.collision_mask = 0
	_hit_area.monitoring = true
	_hit_area.monitorable = true
	add_child(_hit_area)
	_hit_shape = CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = hit_radius
	_hit_shape.shape = sphere
	_hit_area.add_child(_hit_shape)
	add_to_group("targets")
	add_to_group("ground")

func reset_target() -> void:
	destroyed = false
	hp = max_hp
	_pulse_time = randf() * TAU
	for i in _solid_mats.size():
		var mi := _solid_mats[i]
		if is_instance_valid(mi):
			mi.visible = true
			mi.material_override = _initial_mats[i]
	if _collapse_node:
		_collapse_node.transform = _collapse_base
	if _flare:
		_flare.visible = true
	for beacon in _beacon_meshes:
		if is_instance_valid(beacon):
			beacon.visible = true
	if _beacon_mat:
		_beacon_mat.albedo_color = Color(1.0, 0.25, 0.1)
	if _hit_area:
		_hit_area.collision_layer = 2
		_hit_area.monitorable = true
		_hit_area.monitoring = true
	if _hit_shape:
		_hit_shape.disabled = false
	add_to_group("targets")
	add_to_group("ground")

func _add_beacon(pos: Vector3, radius: float) -> void:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = _beacon_mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_beacon_meshes.append(mi)

func _process(delta: float) -> void:
	if destroyed:
		return
	_pulse_time += delta
	if _spin_node:
		_spin_node.rotation.y += delta * 1.15
	var blink := 0.45 + 0.55 * maxf(0.0, sin(_pulse_time * 4.2))
	_beacon_mat.albedo_color = Color(1.0, 0.22 * blink + 0.06, 0.05)
	if _flare:
		var fm: StandardMaterial3D = _flare.material_override
		fm.albedo_color = Color(1.0, 0.26, 0.08, 0.14 + 0.10 * blink)

func take_damage(amount: int) -> bool:
	if destroyed:
		return false
	hp = maxi(hp - amount, 0)
	if hp == 0:
		_destroy()
		return true
	# Scorch partially on non-lethal hit (e.g. bunker after 1st missile)
	var damaged := _mat(Color(0.24, 0.22, 0.20), 0.95, 0.05)
	for i in _solid_mats.size():
		if i % 2 == 0:
			_solid_mats[i].material_override = damaged
	_spawn_smoke(26, 3.0)
	return false

func _destroy() -> void:
	destroyed = true
	remove_from_group("targets")
	remove_from_group("ground")
	if _hit_area:
		_hit_area.collision_layer = 0
		_hit_area.monitoring = false
		_hit_area.monitorable = false
	if _hit_shape:
		_hit_shape.set_deferred("disabled", true)
	if _flare:
		_flare.visible = false
	for mi in _solid_mats:
		if is_instance_valid(mi):
			mi.visible = false
	for beacon in _beacon_meshes:
		if is_instance_valid(beacon):
			beacon.visible = false
	_beacon_mat.albedo_color = Color(0.08, 0.05, 0.05)
	if _collapse_node:
		_collapse_node.basis = _collapse_node.basis * Basis(Vector3(0, 0, 1), deg_to_rad(28.0)) * Basis(Vector3(1, 0, 0), deg_to_rad(14.0))
		_collapse_node.position.y -= 1.2
	_spawn_smoke(52, 6.5)

func _spawn_smoke(amount: int, lifetime_s: float) -> void:
	if not _smoke_puff:
		return
	var q := QuadMesh.new()
	q.size = Vector2(12, 12)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _smoke_puff
	q.material = m
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.95, 0.42, 0.12, 0.75))
	ramp.add_point(0.2, Color(0.16, 0.14, 0.13, 0.75))
	ramp.set_color(1, Color(0.09, 0.09, 0.09, 0.0))
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 22.0
	pm.gravity = Vector3(0, 2.5, 0)
	pm.initial_velocity_min = 6.0
	pm.initial_velocity_max = 18.0
	pm.scale_min = 0.8
	pm.scale_max = 2.6
	pm.color_ramp = tex
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.position = Vector3(0, 3.5, 0)
	p.amount = amount
	p.lifetime = lifetime_s
	p.explosiveness = 0.12
	p.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 120, 80))
	add_child(p)
	p.emitting = true
