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
var age := 0.0
var flame: MeshInstance3D
var trail: MeshInstance3D

func _ready() -> void:
	add_to_group("missiles")
	flame = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.4
	cone.height = 3.0
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.albedo_color = Color(1.0, 0.65, 0.2, 0.85)
	cone.material = fm
	flame.mesh = cone
	flame.rotation.x = PI / 2
	flame.position.z = 3.8
	flame.visible = false
	add_child(flame)
	trail = Trail.new()
	trail.width = 0.7
	trail.color = Color(0.9, 0.9, 0.9, 0.6)
	get_parent().add_child.call_deferred(trail)

func _physics_process(delta: float) -> void:
	life -= delta
	age += delta
	var lit := age > 0.3 and not bomb  # يسقط أولاً ثم يشتعل المحرك
	flame.visible = lit
	flame.scale.y = randf_range(0.8, 1.25)
	var dir := vel.normalized()
	if ir:
		for f in get_tree().get_nodes_in_group("flares"):
			var id: int = f.get_instance_id()
			if f.hostile != hostile and not seen.has(id) and global_position.distance_to(f.global_position) < 500.0:
				seen[id] = true
				if randf() < 0.45:
					target = f
	if age > 0.3 and is_instance_valid(target):
		var to := target.global_position - global_position
		if dir.angle_to(to) < 1.4 and dir.angle_to(to) > 0.002:
			dir = dir.slerp(to.normalized(), minf(1.0, turn * delta)).normalized()
	vel = dir * minf(vel.length() + (180.0 if lit else 0.0) * delta, top)
	if age <= 0.3:
		vel.y -= 18.0 * delta
	if bomb:
		vel.y -= 30.0 * delta
	var from := global_position
	var next := from + vel * delta
	var victims: Array = [game.player] if hostile else get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("ground")
	for v in victims:
		var near := Geometry3D.get_closest_point_to_segment(v.global_position, from, next)
		if near.distance_to(v.global_position) < 16.0:
			_end(near)
			game.hit(v)
			return
	if next.y <= game.main._surface(next.x, next.z) or life <= 0.0:
		_end(next)
		return
	global_position = next
	if absf(dir.y) < 0.99:
		look_at(next + dir)
	if lit:
		trail.push(next - dir * 2.4)

func _end(at: Vector3) -> void:
	game.main.explode(at)
	trail.done = true
	set_physics_process(false)
	queue_free()
