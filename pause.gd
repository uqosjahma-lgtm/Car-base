extends CanvasLayer

var root := Control.new()
var overlay := ColorRect.new()
var panel := PanelContainer.new()
var title := Label.new()
var pause_button: Button
var resume_button: Button

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(root)
	overlay.color = Color(0.01, 0.02, 0.04, 0.76)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.hide()
	root.add_child(overlay)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.hide()
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	resume_button = _button("RESUME", _resume, box)
	_button("RETRY", _retry, box)
	_button("MAIN MENU", _main_menu, box)
	pause_button = _button("II", func(): open("PAUSED", true), root)
	get_viewport().size_changed.connect(_layout_ui)
	_layout_ui()

func _button(text: String, action: Callable, parent: Control) -> Button:
	var button := Button.new()
	button.text = text
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _layout_ui() -> void:
	var size := get_viewport().get_visible_rect().size
	var scale := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.65, 1.4)
	var margin := 20.0 * scale
	var safe := Rect2(Vector2(margin, margin), size - Vector2(margin * 2.0, margin * 2.0))
	if OS.has_feature("mobile"):
		var screen := DisplayServer.screen_get_size()
		var safe_area := DisplayServer.get_display_safe_area()
		if screen.x > 0 and screen.y > 0 and safe_area.size.x > 0 and safe_area.size.y > 0:
			var ratio := size / Vector2(screen)
			var mapped := Rect2(Vector2(safe_area.position) * ratio, Vector2(safe_area.size) * ratio)
			safe = Rect2(mapped.position + Vector2(margin, margin), mapped.size - Vector2(margin * 2.0, margin * 2.0))
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel_size := Vector2(390.0, 360.0) * scale
	panel.position = safe.position + (safe.size - panel_size) / 2.0
	panel.size = panel_size
	panel.custom_minimum_size = panel_size
	panel.add_theme_constant_override("margin_left", int(22 * scale))
	panel.add_theme_constant_override("margin_right", int(22 * scale))
	panel.add_theme_constant_override("margin_top", int(18 * scale))
	panel.add_theme_constant_override("margin_bottom", int(18 * scale))
	title.add_theme_font_size_override("font_size", int(38 * scale))
	for child in panel.get_children():
		if child is VBoxContainer:
			for button in child.get_children():
				if button is Button:
					button.custom_minimum_size = Vector2(320.0, 64.0) * scale
					button.add_theme_font_size_override("font_size", int(26 * scale))
	pause_button.position = Vector2(safe.end.x - 70.0 * scale, safe.position.y + 8.0 * scale)
	pause_button.size = Vector2(56.0, 48.0) * scale
	pause_button.custom_minimum_size = pause_button.size
	pause_button.add_theme_font_size_override("font_size", int(22 * scale))

func open(text: String, can_resume: bool) -> void:
	title.text = text
	resume_button.visible = can_resume
	pause_button.visible = can_resume
	overlay.show()
	panel.show()
	get_tree().paused = true

func _resume() -> void:
	get_tree().paused = false
	overlay.hide()
	panel.hide()

func _retry() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _main_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu_ui.tscn")
