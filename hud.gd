extends CanvasLayer

@onready var speed_label: Label = $Speed

func set_speed(kmh: float) -> void:
	speed_label.text = "%d km/h" % roundi(kmh)
