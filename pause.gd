extends CanvasLayer
var box := VBoxContainer.new()
var title := Label.new()
var resume: Button

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	var p := _button("II", func(): open("PAUSED", true), self)
	p.position = Vector2(560, 12)
	add_child(box)
	box.position = Vector2(440, 200)
	title.add_theme_font_size_override("font_size", 48)
	box.add_child(title)
	resume = _button("RESUME", _resume, box)
	_button("RETRY", _retry, box)
	_button("MAIN MENU", func(): get_tree().change_scene_to_file("res://menu_ui.tscn"), box)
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
	resume.visible = can_resume
	box.show()
	get_tree().paused = true

func _resume() -> void:
	get_tree().paused = false
	box.hide()

func _retry() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
