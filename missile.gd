extends Node3D

const Trail = preload("res://trail.gd")

var vel := Vector3.ZERO
var life := 7.0
var height_fn: Callable
var trail: MeshInstance3D

func _ready() -> void:
	_part(0.18, 0.18, 2.4, 0.0, Color(0.85, 0.85, 0.88))
	_part(0.0, 0.18, 0.6, -1.5, Color(0.8, 0.15, 0.1))
	for i in 4:
		var fin := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.04, 0.4, 0.5)
		fin.mesh = b
		fin.position = Vector3(0, 0.3, 0.9).rotated(Vector3.BACK, i * PI / 2)
		fin.rotation.z = i * PI / 2
		add_child(fin)
	trail = Trail.new()
	trail.width = 0.7
	trail.color = Color(0.9, 0.9, 0.9, 0.6)
	get_parent().add_child.call_deferred(trail)

func _part(top: float, bottom: float, h: float, z: float, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mi.mesh = m
	mi.material_override = mat
	mi.position.z = z
	mi.rotation.x = -PI / 2  # رأس الأسطوانة نحو -Z
	add_child(mi)

func _physics_process(delta: float) -> void:
	life -= delta
	var dir := vel.normalized()
	var aim := dir
	var best := deg_to_rad(12.0)  # مساعدة تصويب خفيفة
	for t in get_tree().get_nodes_in_group("targets"):
		var to: Vector3 = t.global_position - global_position
		if dir.angle_to(to) < best:
			best = dir.angle_to(to)
			aim = to.normalized()
	if dir.angle_to(aim) > 0.001:
		dir = dir.slerp(aim, minf(1.0, 2.0 * delta)).normalized()
	vel = dir * minf(vel.length() + 250.0 * delta, 650.0)
	var from := global_position
	var to_pos := from + vel * delta
	# فحص على طول المسار حتى لا يخترق الصاروخ الهدف
	for t in get_tree().get_nodes_in_group("targets"):
		var near := Geometry3D.get_closest_point_to_segment(t.global_position, from, to_pos)
		if near.distance_to(t.global_position) < 14.0:
			_explode(near)
			return
	for i in range(1, 5):
		var p := from.lerp(to_pos, i / 4.0)
		if p.y <= height_fn.call(p.x, p.z):
			_explode(p)
			return
	global_position = to_pos
	if absf(dir.y) < 0.99:
		look_at(to_pos + dir)
	trail.push(global_position - dir * 1.4)
	if life <= 0.0:
		_explode(global_position)

func _explode(at: Vector3) -> void:
	get_parent().explode(at)
	trail.done = true
	set_physics_process(false)
	queue_free()
