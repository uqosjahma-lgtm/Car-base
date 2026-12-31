extends VehicleBody3D

# ========== إعدادات السيارة ==========
@export_group("Vehicle Settings")
@export var max_steer_angle: float = 0.55
@export var steer_speed: float = 3.8
@export var engine_power: float = 380.0
@export var brake_power: float = 22.0
@export var max_rpm: float = 6800.0
@export var idle_rpm: float = 850.0

@export_group("Gauge & Steering Wheel")
@export var max_speed_for_gauge: float = 220.0
@export var speed_needle_max_angle: float = -145.0
@export var rpm_needle_max_angle: float = -145.0
@export var steering_wheel_multiplier: float = 2.9

@export_group("Node References - اسحب العقد هنا")
@export var steering_wheel: Node3D
@export var speed_needle: Node3D
@export var rpm_needle: Node3D

@export var front_left_wheel: VehicleWheel3D
@export var front_right_wheel: VehicleWheel3D
@export var rear_left_wheel: VehicleWheel3D
@export var rear_right_wheel: VehicleWheel3D

# ========== داخلي ==========
var current_steer: float = 0.0
var current_rpm: float = idle_rpm
var current_speed_kmh: float = 0.0

func _ready() -> void:
	if front_left_wheel:
		front_left_wheel.use_as_steering = true
	if front_right_wheel:
		front_right_wheel.use_as_steering = true

func _physics_process(delta: float) -> void:
	_handle_input(delta)
	_update_rpm(delta)
	_update_gauges(delta)
	_update_steering_wheel(delta)

func _handle_input(delta: float) -> void:
	var steer_input = Input.get_axis("ui_right", "ui_left")
	var target_steer = steer_input * max_steer_angle
	current_steer = move_toward(current_steer, target_steer, steer_speed * delta)
	steering = current_steer

	var throttle = Input.get_axis("ui_down", "ui_up")

	if throttle > 0.0:
		var power_factor = clamp(1.0 - (current_rpm / max_rpm), 0.15, 1.0)
		engine_force = throttle * engine_power * power_factor
		brake = 0.0
	elif throttle < 0.0:
		engine_force = throttle * engine_power * 0.5
		brake = 0.0
	else:
		engine_force = 0.0
		brake = 2.0

	if Input.is_action_pressed("handbrake"):
		brake = brake_power

func _update_rpm(delta: float) -> void:
	var wheel_rpm := 0.0
	var count := 0

	if rear_left_wheel:
		wheel_rpm += abs(rear_left_wheel.get_rpm())
		count += 1
	if rear_right_wheel:
		wheel_rpm += abs(rear_right_wheel.get_rpm())
		count += 1
	if front_left_wheel and front_left_wheel.use_as_traction:
		wheel_rpm += abs(front_left_wheel.get_rpm())
		count += 1
	if front_right_wheel and front_right_wheel.use_as_traction:
		wheel_rpm += abs(front_right_wheel.get_rpm())
		count += 1

	if count > 0:
		wheel_rpm /= float(count)

	var target_rpm = idle_rpm + (wheel_rpm * 8.5)
	target_rpm = clamp(target_rpm, idle_rpm, max_rpm)
	current_rpm = lerp(current_rpm, target_rpm, 10.0 * delta)

	# ارتفاع RPM عند انزلاق العجلات
	if engine_force > 70.0 and wheel_rpm < 200.0:
		current_rpm = lerp(current_rpm, max_rpm * 0.9, 5.0 * delta)

func _update_gauges(delta: float) -> void:
	current_speed_kmh = linear_velocity.length() * 3.6

	if speed_needle:
		var ratio = clamp(current_speed_kmh / max_speed_for_gauge, 0.0, 1.0)
		speed_needle.rotation_degrees.z = lerp(speed_needle.rotation_degrees.z, ratio * speed_needle_max_angle, 14.0 * delta)

	if rpm_needle:
		var ratio = clamp((current_rpm - idle_rpm) / (max_rpm - idle_rpm), 0.0, 1.0)
		rpm_needle.rotation_degrees.z = lerp(rpm_needle.rotation_degrees.z, ratio * rpm_needle_max_angle, 16.0 * delta)

func _update_steering_wheel(delta: float) -> void:
	if steering_wheel:
		var target = -current_steer * steering_wheel_multiplier
		steering_wheel.rotation.z = lerp_angle(steering_wheel.rotation.z, target, 16.0 * delta)

# دالة عشان الـ HUD يقدر يقرأ السرعة
func get_speed_kmh() -> float:
	return current_speed_kmh

func get_rpm() -> float:
	return current_rpm
