extends CanvasLayer
var box := VBoxContainer.new()
var title := Label.new()
var resume: Button
var checks: Array[CheckButton] = []
const L = preload("res://loadout.gd")

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	var p := _button("II", func(): open("PAUSED", true), self)
	p.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	p.offset_left = -240
	p.offset_right = -160
	p.offset_top = 44
	p.offset_bottom = 116
	p.modulate.a = 0.75
	add_child(box)
	box.position = Vector2(440, 90)
	title.add_theme_font_size_override("font_size", 48)
	box.add_child(title)
	resume = _button("RESUME", _resume, box)
	_button("RETRY", _retry, box)
	_button("MAIN MENU", func(): get_tree().change_scene_to_file("res://menu_ui.tscn"), box)
	for i in 1:
		var c := CheckButton.new()
		c.text = ["REFLECT", "RAYS", "BLUR"][i]
		c.add_theme_font_size_override("font_size", 26)
		c.toggled.connect(_graphics.bind(i))
		box.add_child(c)
		checks.append(c)
	box.hide()

func _button(text: String, action: Callable, parent: Node) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360 if parent == box else 80, 72)
	b.add_theme_font_size_override("font_size", 30)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func open(text: String, can_resume: bool) -> void:
	title.text = text
	for i in checks.size():
		checks[i].set_pressed_no_signal(get_parent().hud.states[i])
	resume.visible = can_resume
	box.show()
	get_tree().paused = true

func _resume() -> void:
	get_tree().paused = false
	box.hide()

func _retry() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _graphics(on: bool, i: int) -> void:
	var hud = get_parent().hud
	hud.states[i] = on
	hud.toggled.emit(i, on)
	L.write(["water_fx", "rays", "blur2"][i], on)
