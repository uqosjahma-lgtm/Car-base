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
	trail = Trail.new()
	trail.width = 0.7
	trail.color = Color(0.9, 0.9, 0.9, 0.6)
	get_parent().add_child.call_deferred(trail)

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
	if is_instance_valid(target):
		var to := target.global_position - global_position
		if dir.angle_to(to) < 1.4 and dir.angle_to(to) > 0.002:
			dir = dir.slerp(to.normalized(), minf(1.0, turn * delta)).normalized()
	vel = dir * minf(vel.length() + (0.0 if bomb else 250.0) * delta, top)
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
	trail.push(next - dir * 1.6)

func _end(at: Vector3) -> void:
	game.main.explode(at)
	trail.done = true
	set_physics_process(false)
	queue_free()
