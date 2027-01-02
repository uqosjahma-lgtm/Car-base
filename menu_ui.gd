extends "res://ui_base.gd"
var panel := Control.new()

func _ready() -> void:
	get_tree().paused = false
	var jet: int = L.read("jet", 0)
	add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# الخلفية تغطي الشاشة دون تمطيط، ومحاذاتها لليسار
	var bg := TextureRect.new()
	bg.texture = load("res://menu_bg.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var view := get_viewport().get_visible_rect().size
	var full := bg.texture.get_size()
	bg.size = full * maxf(view.x / full.x, view.y / full.y)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(bg)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.06, 0.08, 0.82)
	box.set_corner_radius_all(6)
	var theme := Theme.new()
	for state in ["normal", "hover", "pressed"]:
		theme.set_stylebox(state, "Button", box)
	ui.theme = theme
	label("JET STRIKE", Vector2(50, 25), 72)
	label("AIR COMBAT", Vector2(55, 110), 30)
	label("PILOT: VIPER   CREDITS: %d" % L.read("credits", 0), Vector2(55, 170), 24)
	button("PLAY - START MISSION", Vector2(50, 220), Vector2(420, 90), func(): get_tree().change_scene_to_file("res://main.tscn"), true)
	button("HANGAR", Vector2(50, 325), Vector2(420, 80), func(): get_tree().change_scene_to_file("res://hangar_ui.tscn"))
	button("MISSIONS", Vector2(50, 420), Vector2(420, 80), _missions)
	button("SETTINGS", Vector2(50, 515), Vector2(420, 80), _settings)
	label("ACTIVE JET: " + L.JETS[jet][0], Vector2(55, 630))
	ui.add_child(panel)

func _clear() -> void:
	for c in panel.get_children():
		c.queue_free()

func _missions() -> void:
	_clear()
	var now: int = L.read("mission", 0)
	for i in 3:
		button("%s WAVE %d" % [["PATROL", "STRIKE", "ACE"][i], i + 1], Vector2(500, 220 + i * 100), Vector2(330, 80), _pick.bind(i), i == now, panel)

func _settings() -> void:
	_clear()
	var rows := [["easy", "EASY CONTROLS", true], ["shadows", "SHADOWS", true], ["rays", "SUN RAYS", true], ["blur2", "MOTION BLUR", false], ["reflect", "REFLECTIONS", false]]
	for i in rows.size():
		var r: Array = rows[i]
		var on: bool = L.read(r[0], r[2])
		button("%s: %s" % [r[1], "ON" if on else "OFF"], Vector2(500, 220 + i * 65), Vector2(330, 58), _flip.bind(r[0], not on), on, panel)
	for i in 2:
		var key: String = ["sens", "volume"][i]
		label(["SENSITIVITY", "VOLUME"][i], Vector2(500, 560 + i * 70), 24, panel)
		var s := HSlider.new()
		s.position = Vector2(700, 560 + i * 70)
		s.size = Vector2(300, 50)
		s.min_value = [0.5, 0.0][i]
		s.max_value = [1.5, 1.0][i]
		s.step = 0.05
		s.value = L.read(key, 1.0)
		s.value_changed.connect(_slide.bind(key))
		panel.add_child(s)

func _pick(i: int) -> void:
	L.write("mission", i)
	_missions()

func _flip(key: String, value: bool) -> void:
	L.write(key, value)
	_settings()

func _slide(v: float, key: String) -> void:
	L.write(key, v)
	if key == "volume":
		AudioServer.set_bus_volume_db(0, linear_to_db(v))
