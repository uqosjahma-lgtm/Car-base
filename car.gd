extends VehicleBody3D

@export var power := 2500.0
@export var brake_force := 40.0
@export var max_steer := 0.5

func _ready() -> void:
	# مقدمة السيارة باتجاه +Z
	$Camera3D.look_at(to_global(Vector3(0, 0.8, 2)), Vector3.UP)

func _physics_process(delta: float) -> void:
	var throttle := Input.get_axis("ui_down", "ui_up")
	var turn := Input.get_axis("ui_right", "ui_left")
	var forward_speed := linear_velocity.dot(global_basis.z)

	steering = move_toward(steering, turn * max_steer, 2.0 * delta)

	var braking := (throttle < 0.0 and forward_speed > 1.0) or (throttle > 0.0 and forward_speed < -1.0)
	brake = brake_force if braking else 0.0
	engine_force = 0.0 if braking else throttle * power
