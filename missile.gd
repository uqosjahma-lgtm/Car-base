extends Node3D

const Trail = preload("res://trail.gd")
const AfterburnerShader = preload("res://afterburner.gdshader")

var vel := Vector3.ZERO
var life := 9.0
var age := 0.0
var height_fn: Callable
var target: Node3D = null
var trail: MeshInstance3D
var _plume: MeshInstance3D
var _plume_mat: ShaderMaterial
var _exploded := false

func _ready() -> void:
	_build_body()
	trail = Trail.new()
	trail.width = 0.85
	trail.length = 38
	trail.color = Color(0.92, 0.90, 0.86, 0.55)
	if get_parent():
		get_parent().add_child.call_deferred(trail)

func _build_body() -> void:
	# Main fuselage tube
	_cyl_part(0.20, 0.20, 2.8, 0.0, Color(0.84, 0.86, 0.89), 0.35, 0.65)
	# Radome nose cone
	_cyl_part(0.0, 0.20, 0.85, -1.825, Color(0.16, 0.17, 0.20), 0.45, 0.3)
	# Warhead identification bands (red & amber)
	_cyl_part(0.21, 0.21, 0.20, -1.1, Color(0.88, 0.14, 0.10), 0.5, 0.1)
	_cyl_part(0.21, 0.21, 0.16, -0.75, Color(0.96, 0.72, 0.12), 0.5, 0.1)
	# Exhaust collar ring
	_cyl_part(0.16, 0.20, 0.25, 1.50, Color(0.22, 0.22, 0.24), 0.4, 0.75)

	var fin_mat := StandardMaterial3D.new()
	fin_mat.albedo_color = Color(0.32, 0.35, 0.39)
	fin_mat.roughness = 0.45
	fin_mat.metallic = 0.6

	# 4 forward steering canards + 4 rear stabilizing fins
	for i in 4:
		var ang := i * PI / 2.0 + PI / 4.0
		var canard := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(0.04, 0.34, 0.42)
		canard.mesh = cb
		canard.material_override = fin_mat
		canard.position = Vector3(0, 0.31, -0.95).rotated(Vector3.BACK, ang)
		canard.rotation.z = ang
		add_child(canard)

		var fin := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(0.05, 0.62, 0.78)
		fin.mesh = fb
		fin.material_override = fin_mat
		fin.position = Vector3(0, 0.44, 1.15).rotated(Vector3.BACK, ang)
		fin.rotation.z = ang
		add_child(fin)

	# Additive rocket motor exhaust plume (zero external GLB)
	var pm := CylinderMesh.new()
	pm.top_radius = 0.02
	pm.bottom_radius = 0.28
	pm.height = 1.0
	pm.radial_segments = 10
	pm.cap_top = false
	pm.cap_bottom = false
	_plume_mat = ShaderMaterial.new()
	_plume_mat.shader = AfterburnerShader
	_plume_mat.set_shader_parameter("core_color", Color(1.0, 0.92, 0.62))
	_plume_mat.set_shader_parameter("outer_color", Color(1.0, 0.34, 0.06))
	_plume_mat.set_shader_parameter("is_core", 1.0)
	_plume_mat.set_shader_parameter("boost_mix", 0.9)
	_plume_mat.set_shader_parameter("power", 1.6)
	_plume_mat.set_shader_parameter("speed_ratio", 1.0)
	_plume_mat.set_shader_parameter("phase", randf() * 10.0)
	_plume = MeshInstance3D.new()
	_plume.mesh = pm
	_plume.material_override = _plume_mat
	_plume.rotation.x = PI / 2.0
	_plume.position = Vector3(0, 0, 3.2)
	_plume.scale = Vector3(1.0, 3.4, 1.0)
	_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plume)

func _cyl_part(top: float, bottom: float, h: float, z: float, c: Color, rough := 0.5, metal := 0.3) -> void:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 10
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = rough
	mat.metallic = metal
	mi.mesh = m
	mi.material_override = mat
	mi.position.z = z
	mi.rotation.x = -PI / 2.0
	add_child(mi)

func _physics_process(delta: float) -> void:
	if _exploded:
		return
	age += delta
	life -= delta

	var spd := vel.length()
	var dir := vel.normalized() if spd > 0.01 else -global_basis.z

	# Acquire or maintain target lock
	var guide_node: Node3D = null
	if is_instance_valid(target) and target.is_in_group("targets"):
		guide_node = target
	else:
		var best_ang := deg_to_rad(20.0)
		for t in get_tree().get_nodes_in_group("targets"):
			if not is_instance_valid(t):
				continue
			var t_aim: Vector3 = t.global_position + Vector3(0, 5.0, 0)
			var to_t: Vector3 = t_aim - global_position
			var ang := dir.angle_to(to_t)
			if ang < best_ang:
				best_ang = ang
				guide_node = t

	if guide_node and age > 0.12:
		var aim_pos: Vector3 = guide_node.global_position + Vector3(0, 5.0, 0)
		var desired := (aim_pos - global_position).normalized()
		# Stronger terminal steering close to target while keeping realistic flight arc
		var dist := global_position.distance_to(aim_pos)
		var turn_rate := 3.8 if dist < 450.0 else 2.4
		if dir.angle_to(desired) > 0.001:
			dir = dir.slerp(desired, minf(1.0, turn_rate * delta)).normalized()

	var accel := 310.0 if age < 4.5 else 40.0
	var max_spd := 720.0
	vel = dir * minf(spd + accel * delta, max_spd)

	if _plume and _plume_mat:
		var burn := 1.45 if age < 4.5 else 0.55
		var ln := 1.2 + burn * 2.4
		_plume.scale = Vector3(1.0, ln, 1.0)
		_plume.position = Vector3(0, 0, 1.62 + ln * 0.5)
		_plume_mat.set_shader_parameter("power", burn)
		_plume_mat.set_shader_parameter("speed_ratio", clampf(vel.length() / 350.0, 0.2, 1.8))

	var from := global_position
	var to_pos := from + vel * delta

	# Swept collision against all active ground targets to prevent high-speed tunneling
	for t in get_tree().get_nodes_in_group("targets"):
		if not is_instance_valid(t):
			continue
		var center: Vector3 = t.global_position + Vector3(0, 5.0, 0)
		var r: float = t.hit_radius if "hit_radius" in t else 16.0
		var near := Geometry3D.get_closest_point_to_segment(center, from, to_pos)
		if near.distance_to(center) <= r:
			_explode(near, t)
			return

	# Terrain / water surface impact check
	if height_fn.is_valid():
		for i in range(1, 5):
			var p := from.lerp(to_pos, i / 4.0)
			if p.y <= float(height_fn.call(p.x, p.z)):
				_explode(p, null)
				return

	global_position = to_pos
	if absf(dir.y) < 0.99:
		look_at(to_pos + dir)
	if is_instance_valid(trail):
		trail.push(global_position - dir * 1.8)
	if life <= 0.0:
		_explode(global_position, null)

func _explode(at: Vector3, direct_target: Node3D) -> void:
	if _exploded:
		return
	_exploded = true
	if get_parent() and get_parent().has_method("explode"):
		get_parent().explode(at, direct_target)
	if is_instance_valid(trail):
		trail.done = true
	set_physics_process(false)
	queue_free()
