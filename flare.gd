extends MeshInstance3D

var vel := Vector3.ZERO
var life := 3.0
var hostile := false

func _ready() -> void:
	var s := SphereMesh.new()
	s.radius = 0.9
	s.height = 1.8
	s.radial_segments = 6
	s.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.9, 0.5)
	s.material = m
	mesh = s
	add_to_group("flares")

func _physics_process(delta: float) -> void:
	life -= delta
	vel = vel * (1.0 - delta) + Vector3.DOWN * 30.0 * delta
	position += vel * delta
	scale = Vector3.ONE * randf_range(0.7, 1.4)
	if life <= 0.0:
		queue_free()
