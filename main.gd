extends Node3D

@onready var car: VehicleBody3D = $Car
@onready var hud: CanvasLayer = $HUD

func _process(_delta: float) -> void:
	hud.set_speed(car.linear_velocity.length() * 3.6)
