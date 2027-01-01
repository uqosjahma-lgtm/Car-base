extends Node3D

const Trail = preload("res://trail.gd")

var vel := Vector3.ZERO
var life := 10.0
var game: Node
var target: Node3D
var ir := true       # حراري: ينخدع بالفلير
var hostile := false
var turn := 1.5
var top := 650.0
var seen := {}
var bomb := false
var trail: MeshInstance3D

func _ready() -> void:
	add_to_group("missiles")
	_build_visual()
	trail = Trail.new()
	trail.width = 0.55
	trail.color = Color(0.9, 0.9, 0.9, 0.6)
	trail.length = 52
	game.main.add_child(trail)
	if vel.length_squared() > 0.01:
		look_at(global_position + vel.normalized(), Vector3.UP)

func _build_visual() -> void:
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.72, 0.74, 0.72)
	body_mat.metallic = 0.42
	body_mat.roughness = 0.38
	var fin_mat := StandardMaterial3D.new()
	fin_mat.albedo_color = Color(0.3, 0.33, 0.34)
	fin_mat.metallic = 0.5
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = Color(0.95, 0.38, 0.08)
	band_mat.emission_enabled = true
	band_mat.emission = Color(0.45, 0.08, 0.01)
	_add_cylinder(0.18, 0.18, 2.8, 10, Vector3.ZERO, body_mat)
	_add_cylinder(0.015, 0.18, 0.55, 10, Vector3(0, 0, -1.65), body_mat)
	_add_cylinder(0.19, 0.19, 0.14, 10, Vector3(0, 0, -0.95), band_mat)
	for side in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		var fin_mesh := BoxMesh.new()
		fin_mesh.size = Vector3(0.58, 0.07, 0.5)
		fin.mesh = fin_mesh
		fin.material_override = fin_mat
		fin.position = Vector3(side * 0.31, 0, 0.91)
		add_child(fin)
		var vertical_fin := MeshInstance3D.new()
		var vertical_mesh := BoxMesh.new()
		vertical_mesh.size = Vector3(0.07, 0.58, 0.5)
		vertical_fin.mesh = vertical_mesh
		vertical_fin.material_override = fin_mat
		vertical_fin.position = Vector3(0, side * 0.31, 0.91)
		add_child(vertical_fin)

func _add_cylinder(top: float, bottom: float, height: float, segments: int, at: Vector3, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.rotation.x = PI / 2.0
	part.position = at
	add_child(part)

func _physics_process(delta: float) -> void:
	life -= delta
	var dir := vel.normalized()
	if ir:
		for f in get_tree().get_nodes_in_group("flares"):
			var id: int = f.get_instance_id()
			if f.hostile != hostile and not seen.has(id) and global_position.distance_to(f.global_position) < 500.0:
				seen[id] = true
				if randf() < 0.45:
					target = f
	var target_alive := is_instance_valid(target)
	if target_alive and target.has_method("take_damage"):
		target_alive = not target.get("destroyed")
	if target_alive:
		var to := target.global_position - global_position
		if dir.angle_to(to) < 1.4 and dir.angle_to(to) > 0.002:
			dir = dir.slerp(to.normalized(), minf(1.0, turn * delta)).normalized()
	elif target != null:
		target = null
	vel = dir * minf(vel.length() + (0.0 if bomb else 250.0) * delta, top)
	if bomb:
		vel.y -= 30.0 * delta
	var from := global_position
	var next := from + vel * delta
	var victims: Array = [game.player] if hostile else get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("ground")
	for v in victims:
		if not is_instance_valid(v):
			continue
		if v.has_method("take_damage") and v.get("destroyed") == true:
			continue
		var near := Geometry3D.get_closest_point_to_segment(v.global_position, from, next)
		var radius := 16.0
		if v.has_method("take_damage"):
			radius = v.get("hit_radius")
		if near.distance_to(v.global_position) < radius:
			_end(near)
			game.hit(v)
			return
	if next.y <= game.main._surface(next.x, next.z) or life <= 0.0:
		_end(next)
		return
	global_position = next
	if absf(dir.y) < 0.99:
		look_at(next + dir)
	trail.push(next - dir * 1.6)

func _end(at: Vector3) -> void:
	game.main.explode(at)
	trail.done = true
	remove_from_group("missiles")
	set_physics_process(false)
	queue_free()
