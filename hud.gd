extends CanvasLayer

signal toggled(id: int, on: bool)
signal play_pressed
signal resume_pressed
signal restart_pressed
signal next_wave_pressed
signal menu_pressed
signal pause_pressed
signal lock_pressed

const STATE_MENU := 0
const STATE_PLAYING := 1
const STATE_PAUSED := 2
const STATE_VICTORY := 3
const STATE_CRASHED := 4

const NAMES := ["REFLECT", "RAYS", "BLUR"]
const COL_HUD := Color(0.24, 0.96, 0.72)
const COL_HUD_DIM := Color(0.24, 0.96, 0.72, 0.42)
const COL_PANEL := Color(0.03, 0.07, 0.10, 0.62)
const COL_BORDER := Color(0.24, 0.96, 0.72, 0.55)
const COL_WARN := Color(1.0, 0.74, 0.18)
const COL_DANGER := Color(1.0, 0.25, 0.20)
const COL_BOOST := Color(1.0, 0.50, 0.14)
const COL_TEXT := Color(0.92, 0.97, 0.96)

var states := [false, true, true]
var game_state := STATE_MENU
var fingers := {}  # finger_index -> {role, start, pos}
var pulse_t := 0.0

var data := {
	"spd": 0.0,
	"alt": 0.0,
	"agl": 0.0,
	"b": Basis.IDENTITY,
	"thr": 0.65,
	"boost": false,
	"stall": false,
	"pull_up": false,
	"markers": [],
	"blips": [],
	"rem": 8,
	"total": 8,
	"wave": 1,
	"score": 0,
	"kills": 0,
}

var ammo := 8
var max_ammo := 8
var cd := 0.0
var cd_max := 0.42
var reload_ratio := 0.0

var fx := ShaderMaterial.new()
var draw := Control.new()
var menu_layer := Control.new()
var pause_layer := Control.new()
var victory_layer := Control.new()
var crash_layer := Control.new()
var pause_btn := Button.new()

var _fx_buttons: Array[Button] = []
var _victory_stats := Label.new()
var _crash_stats := Label.new()

func _ready() -> void:
	# 1. Screen post-process shader (gl_compatibility safe)
	var rect := ColorRect.new()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float blur = 0.0;
uniform vec2 sun = vec2(0.5);
uniform float rays = 0.0;
void fragment() {
	vec2 d = (SCREEN_UV - 0.5) * blur;
	vec3 c = vec3(0.0);
	for (int i = 0; i < 4; i++) c += texture(screen, SCREEN_UV - d * float(i)).rgb;
	c /= 4.0;
	if (rays > 0.0) {
		vec2 step_uv = (sun - SCREEN_UV) / 14.0;
		float light = 0.0;
		for (int i = 1; i <= 14; i++) {
			vec2 p = SCREEN_UV + step_uv * float(i);
			float near = max(0.0, 1.0 - distance(p, sun) * 4.0);
			light += smoothstep(0.8, 1.0, texture(screen, p).r) * near;
		}
		c += vec3(1.0, 0.85, 0.6) * light / 14.0 * rays;
	}
	c = (c - 0.5) * 1.06 + 0.5;
	c = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, 1.10);
	float vig = 1.0 - smoothstep(0.38, 0.88, distance(SCREEN_UV, vec2(0.5))) * 0.30;
	COLOR = vec4(c * vec3(1.04, 1.0, 0.94) * vig, 1.0);
}"""
	fx.shader = sh
	rect.material = fx
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)

	# 2. Live vector fighter HUD canvas
	draw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw.draw.connect(_paint)
	add_child(draw)

	# 3. Top-right Pause button (visible only during active flight)
	pause_btn.text = "II"
	pause_btn.custom_minimum_size = Vector2(56, 48)
	pause_btn.focus_mode = Control.FOCUS_NONE
	_style_button(pause_btn, COL_PANEL, COL_BORDER, 20)
	pause_btn.anchor_left = 1.0
	pause_btn.anchor_right = 1.0
	pause_btn.anchor_top = 0.0
	pause_btn.anchor_bottom = 0.0
	pause_btn.offset_left = -78
	pause_btn.offset_right = -22
	pause_btn.offset_top = 20
	pause_btn.offset_bottom = 68
	pause_btn.pressed.connect(func(): pause_pressed.emit())
	add_child(pause_btn)

	# 4. Overlay screens
	_build_menu()
	_build_pause()
	_build_victory()
	_build_crash()
	_sync_overlays()

func _panel_style(bg := COL_PANEL, border := COL_BORDER, radius := 12, width := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb

func _style_button(btn: Button, bg: Color, border: Color, font_size := 22) -> void:
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", _panel_style(bg, border, 10, 2))
	btn.add_theme_stylebox_override("hover", _panel_style(bg.lightened(0.14), border.lightened(0.2), 10, 2))
	btn.add_theme_stylebox_override("pressed", _panel_style(border * Color(0.5, 0.5, 0.5, 0.85), Color.WHITE, 10, 2))
	btn.focus_mode = Control.FOCUS_NONE

func _make_label(txt: String, size: int, color := COL_TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _build_menu() -> void:
	menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(menu_layer)

	# Subtle left-side scrim so title stays readable while F-22 orbits on the right
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.02, 0.05, 0.08, 0.72), COL_BORDER, 16, 2))
	card.anchor_left = 0.0
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = 48
	card.offset_right = 468
	card.offset_top = -220
	card.offset_bottom = 220
	menu_layer.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	vb.add_child(_make_label("TACTICAL AIR COMBAT", 16, COL_HUD))
	vb.add_child(_make_label("RAPTOR // F-22", 44, Color.WHITE))
	vb.add_child(_make_label("Eliminate hostile radar sites, fuel depots, and armored bunkers using guided missiles.", 16, Color(0.76, 0.85, 0.84)))

	var play_btn := Button.new()
	play_btn.text = "LAUNCH MISSION"
	play_btn.custom_minimum_size = Vector2(0, 62)
	_style_button(play_btn, Color(0.08, 0.42, 0.34, 0.92), COL_HUD, 24)
	play_btn.pressed.connect(func(): play_pressed.emit())
	vb.add_child(play_btn)

	vb.add_child(_make_label("GRAPHICS", 14, COL_HUD_DIM))
	var fx_row := HBoxContainer.new()
	fx_row.add_theme_constant_override("separation", 8)
	vb.add_child(fx_row)
	for i in 3:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 42)
		b.pressed.connect(_on_fx_toggle.bind(i))
		fx_row.add_child(b)
		_fx_buttons.append(b)
	_refresh_fx_buttons()

	var hint := _make_label("TOUCH: L-Stick Yaw/Thr  •  R-Stick Pitch/Roll  •  FIRE / BOOST\nPC: WASD  •  Arrows  •  Space Boost  •  F Fire  •  T Lock", 13, Color(0.68, 0.78, 0.77))
	vb.add_child(hint)

func _build_pause() -> void:
	pause_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.05, 0.52)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_layer.add_child(dim)
	add_child(pause_layer)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.07, 0.11, 0.88), COL_BORDER, 16, 2))
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -210
	card.offset_right = 210
	card.offset_top = -185
	card.offset_bottom = 185
	pause_layer.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)
	vb.add_child(_make_label("MISSION PAUSED", 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))

	var b_res := Button.new()
	b_res.text = "RESUME"
	b_res.custom_minimum_size = Vector2(0, 52)
	_style_button(b_res, Color(0.08, 0.42, 0.34, 0.92), COL_HUD, 20)
	b_res.pressed.connect(func(): resume_pressed.emit())
	vb.add_child(b_res)

	var b_rst := Button.new()
	b_rst.text = "RESTART WAVE 1"
	b_rst.custom_minimum_size = Vector2(0, 48)
	_style_button(b_rst, COL_PANEL, COL_BORDER, 18)
	b_rst.pressed.connect(func(): restart_pressed.emit())
	vb.add_child(b_rst)

	var fx_row := HBoxContainer.new()
	fx_row.add_theme_constant_override("separation", 8)
	vb.add_child(fx_row)
	for i in 3:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 40)
		b.pressed.connect(_on_fx_toggle.bind(i))
		fx_row.add_child(b)
		_fx_buttons.append(b)
	_refresh_fx_buttons()

	var b_menu := Button.new()
	b_menu.text = "MAIN MENU"
	b_menu.custom_minimum_size = Vector2(0, 46)
	_style_button(b_menu, Color(0.14, 0.08, 0.09, 0.8), Color(0.85, 0.32, 0.26, 0.7), 18)
	b_menu.pressed.connect(func(): menu_pressed.emit())
	vb.add_child(b_menu)

func _build_victory() -> void:
	victory_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(victory_layer)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.08, 0.09, 0.88), COL_HUD, 16, 2))
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -220
	card.offset_right = 220
	card.offset_top = -150
	card.offset_bottom = 150
	victory_layer.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	vb.add_child(_make_label("SECTOR CLEARED", 32, COL_HUD, HORIZONTAL_ALIGNMENT_CENTER))
	_victory_stats = _make_label("WAVE 1  •  SCORE 0", 18, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_victory_stats)

	var b_next := Button.new()
	b_next.text = "NEXT WAVE"
	b_next.custom_minimum_size = Vector2(0, 56)
	_style_button(b_next, Color(0.08, 0.42, 0.34, 0.92), COL_HUD, 22)
	b_next.pressed.connect(func(): next_wave_pressed.emit())
	vb.add_child(b_next)

	var b_menu := Button.new()
	b_menu.text = "MAIN MENU"
	b_menu.custom_minimum_size = Vector2(0, 44)
	_style_button(b_menu, COL_PANEL, COL_BORDER, 18)
	b_menu.pressed.connect(func(): menu_pressed.emit())
	vb.add_child(b_menu)

func _build_crash() -> void:
	crash_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(crash_layer)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.11, 0.04, 0.04, 0.88), COL_DANGER, 16, 2))
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -220
	card.offset_right = 220
	card.offset_top = -150
	card.offset_bottom = 150
	crash_layer.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	vb.add_child(_make_label("AIRCRAFT LOST", 32, COL_DANGER, HORIZONTAL_ALIGNMENT_CENTER))
	_crash_stats = _make_label("WAVE 1  •  SCORE 0", 18, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_crash_stats)

	var b_retry := Button.new()
	b_retry.text = "RETRY MISSION"
	b_retry.custom_minimum_size = Vector2(0, 56)
	_style_button(b_retry, Color(0.45, 0.12, 0.10, 0.92), COL_DANGER, 22)
	b_retry.pressed.connect(func(): restart_pressed.emit())
	vb.add_child(b_retry)

	var b_menu := Button.new()
	b_menu.text = "MAIN MENU"
	b_menu.custom_minimum_size = Vector2(0, 44)
	_style_button(b_menu, COL_PANEL, COL_BORDER, 18)
	b_menu.pressed.connect(func(): menu_pressed.emit())
	vb.add_child(b_menu)

func _on_fx_toggle(i: int) -> void:
	states[i] = not states[i]
	_refresh_fx_buttons()
	toggled.emit(i, states[i])

func _refresh_fx_buttons() -> void:
	for idx in _fx_buttons.size():
		var i := idx % 3
		var b := _fx_buttons[idx]
		var on: bool = states[i]
		b.text = "%s: %s" % [NAMES[i], "ON" if on else "OFF"]
		var bg := Color(0.08, 0.34, 0.28, 0.88) if on else Color(0.06, 0.08, 0.10, 0.72)
		var bd := COL_HUD if on else Color(0.45, 0.52, 0.52, 0.45)
		_style_button(b, bg, bd, 13)

func set_game_state(new_state: int, wave: int, rem: int, total: int, kills: int, score: int) -> void:
	game_state = new_state
	fingers.clear()
	data.wave = wave
	data.rem = rem
	data.total = total
	data.kills = kills
	data.score = score
	_victory_stats.text = "WAVE %d  •  KILLS %d  •  SCORE %d" % [wave, kills, score]
	_crash_stats.text = "WAVE %d  •  KILLS %d  •  SCORE %d" % [wave, kills, score]
	_sync_overlays()
	draw.queue_redraw()

func _sync_overlays() -> void:
	menu_layer.visible = (game_state == STATE_MENU)
	pause_layer.visible = (game_state == STATE_PAUSED)
	victory_layer.visible = (game_state == STATE_VICTORY)
	crash_layer.visible = (game_state == STATE_CRASHED)
	pause_btn.visible = (game_state == STATE_PLAYING)

func _size() -> Vector2:
	return draw.size if draw.size.x > 10.0 else Vector2(1280, 720)

func _safe_margins() -> Rect2:
	# Convert DisplayServer safe area cleanly on notched Android devices
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var s := _size()
	if win.x <= 0 or win.y <= 0 or safe.size.x <= 0:
		return Rect2(22, 18, 22, 18)
	var sx := s.x / float(win.x)
	var sy := s.y / float(win.y)
	var l := maxf(safe.position.x * sx, 20.0)
	var t := maxf(safe.position.y * sy, 16.0)
	var r := maxf((win.x - (safe.position.x + safe.size.x)) * sx, 20.0)
	var b := maxf((win.y - (safe.position.y + safe.size.y)) * sy, 16.0)
	return Rect2(l, t, r, b)

func _left_stick_center() -> Vector2:
	var s := _size()
	var m := _safe_margins()
	return Vector2(m.position.x + 112.0, s.y - m.size.y - 110.0)

func _right_stick_center() -> Vector2:
	var s := _size()
	var m := _safe_margins()
	return Vector2(s.x - m.size.x - 112.0, s.y - m.size.y - 110.0)

func _fire_pos() -> Vector2:
	var s := _size()
	var m := _safe_margins()
	return Vector2(s.x - m.size.x - 285.0, s.y - m.size.y - 102.0)

func _boost_pos() -> Vector2:
	var s := _size()
	var m := _safe_margins()
	return Vector2(s.x - m.size.x - 265.0, s.y - m.size.y - 232.0)

func _lock_pos() -> Vector2:
	var s := _size()
	var m := _safe_margins()
	return Vector2(s.x - m.size.x - 112.0, s.y - m.size.y - 270.0)

func _pause_rect() -> Rect2:
	var s := _size()
	return Rect2(s.x - 84, 14, 68, 60)

func set_weapon(a: int, max_a: int, c: float, c_max: float, rel_ratio: float) -> void:
	ammo = a
	max_ammo = max_a
	cd = c
	cd_max = maxf(c_max, 0.01)
	reload_ratio = clampf(rel_ratio, 0.0, 1.0)

func _input(e: InputEvent) -> void:
	if game_state != STATE_PLAYING:
		return
	if e is InputEventScreenTouch:
		if not e.pressed:
			fingers.erase(e.index)
			return
		# Leave top-right Pause button to Control node
		if _pause_rect().has_point(e.position):
			return
		if e.position.distance_to(_lock_pos()) <= 48.0:
			lock_pressed.emit()
			return
		if e.position.distance_to(_fire_pos()) <= 68.0:
			fingers[e.index] = {"role": "fire", "start": _fire_pos(), "pos": e.position}
			return
		if e.position.distance_to(_boost_pos()) <= 58.0:
			fingers[e.index] = {"role": "boost", "start": _boost_pos(), "pos": e.position}
			return
		if e.position.x < _size().x * 0.5:
			fingers[e.index] = {"role": "left", "start": e.position, "pos": e.position}
		else:
			fingers[e.index] = {"role": "right", "start": e.position, "pos": e.position}
	elif e is InputEventScreenDrag and fingers.has(e.index):
		fingers[e.index].pos = e.position

func _key(a: Key, b: Key) -> float:
	return float(Input.is_key_pressed(b)) - float(Input.is_key_pressed(a))

func read_input() -> Dictionary:
	var r := {
		"yaw": _key(KEY_A, KEY_D),
		"throttle": _key(KEY_S, KEY_W),
		"roll": _key(KEY_LEFT, KEY_RIGHT),
		"pitch": _key(KEY_UP, KEY_DOWN),
		"boost": Input.is_key_pressed(KEY_SPACE),
		"fire": Input.is_key_pressed(KEY_F),
	}
	for f in fingers.values():
		var v: Vector2 = ((f.pos - f.start) / 92.0).limit_length(1.0)
		match f.role:
			"left":
				r.yaw = v.x
				r.throttle = -v.y
			"right":
				r.roll = v.x
				r.pitch = v.y
			"fire":
				r.fire = true
			"boost":
				r.boost = true
	return r

func show_data(
	spd: float,
	alt: float,
	agl: float,
	b: Basis,
	thr: float,
	boosting: bool,
	stall: bool,
	pull_up: bool,
	markers: Array,
	blips: Array,
	rem: int,
	total: int,
	wave: int,
	score: int,
	kills: int
) -> void:
	data = {
		"spd": spd,
		"alt": alt,
		"agl": agl,
		"b": b,
		"thr": thr,
		"boost": boosting,
		"stall": stall,
		"pull_up": pull_up,
		"markers": markers,
		"blips": blips,
		"rem": rem,
		"total": total,
		"wave": wave,
		"score": score,
		"kills": kills,
	}
	fx.set_shader_parameter("blur", clampf(spd / 1100.0, 0.0, 1.0) * 0.025 if states[2] else 0.0)
	draw.queue_redraw()

func set_sun(uv: Vector2, ahead: bool) -> void:
	fx.set_shader_parameter("sun", uv)
	fx.set_shader_parameter("rays", 0.85 if ahead and states[1] else 0.0)

func _process(delta: float) -> void:
	pulse_t += delta
	if game_state == STATE_PLAYING:
		draw.queue_redraw()

func _txt(p: Vector2, s: String, sz := 18, c := COL_TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	draw.draw_string(font, p + Vector2(1, 1), s, align, -1, sz, Color(0, 0, 0, 0.65))
	draw.draw_string(font, p, s, align, -1, sz, c)

func _panel_rect(r: Rect2, accent := COL_HUD) -> void:
	draw.draw_rect(r, COL_PANEL, true)
	draw.draw_rect(r, Color(accent.r, accent.g, accent.b, 0.45), false, 1.5)
	draw.draw_rect(Rect2(r.position, Vector2(3.5, r.size.y)), accent, true)

func _paint() -> void:
	if game_state != STATE_PLAYING:
		return
	var s := _size()
	var m := _safe_margins()

	_draw_target_markers(s)
	_draw_reticle_and_horizon(s)
	_draw_compass_and_warnings(s, m)
	_draw_telemetry_panel(m)
	_draw_mission_panel(s, m)
	_draw_radar(s, m)
	_draw_touch_controls()

func _draw_telemetry_panel(m: Rect2) -> void:
	var r := Rect2(m.position.x, m.position.y, 232, 134)
	_panel_rect(r, COL_BOOST if data.boost else COL_HUD)
	var x := r.position.x + 14
	var y := r.position.y

	var mach: float = data.spd / 1234.8
	_txt(Vector2(x, y + 26), "SPD", 13, COL_HUD_DIM)
	_txt(Vector2(x + 42, y + 31), "%d" % int(data.spd), 28, COL_TEXT)
	_txt(Vector2(x + 116, y + 28), "km/h  M %.2f" % mach, 13, COL_HUD)

	_txt(Vector2(x, y + 62), "ALT", 13, COL_HUD_DIM)
	_txt(Vector2(x + 42, y + 67), "%d" % int(data.alt), 26, COL_TEXT)
	_txt(Vector2(x + 118, y + 64), "m  AGL %d" % int(data.agl), 13, COL_WARN if data.agl < 85.0 else COL_HUD_DIM)

	var thr_pct := int(data.thr * 100.0)
	_txt(Vector2(x, y + 96), "THR %d%%" % thr_pct, 14, COL_BOOST if data.boost else COL_HUD)
	if data.boost:
		_txt(Vector2(x + 118, y + 96), "AFTERBURNER", 12, COL_BOOST)
	var bar_bg := Rect2(x, y + 106, 200, 12)
	draw.draw_rect(bar_bg, Color(0, 0, 0, 0.55), true)
	var fill_col := COL_BOOST if data.boost else COL_HUD.lerp(COL_WARN, clampf((data.thr - 0.7) / 0.3, 0.0, 1.0))
	draw.draw_rect(Rect2(bar_bg.position, Vector2(bar_bg.size.x * clampf(data.thr, 0.0, 1.0), bar_bg.size.y)), fill_col, true)
	draw.draw_rect(bar_bg, Color(1, 1, 1, 0.25), false, 1.0)

func _draw_mission_panel(s: Vector2, m: Rect2) -> void:
	var r := Rect2(s.x - m.size.x - 248, m.position.y, 178, 86)
	_panel_rect(r, COL_WARN if data.rem > 0 else COL_HUD)
	var x := r.position.x + 14
	var y := r.position.y
	_txt(Vector2(x, y + 24), "WAVE %d  •  TGT" % data.wave, 13, COL_HUD_DIM)
	_txt(Vector2(x, y + 54), "%d / %d" % [data.rem, data.total], 28, COL_WARN if data.rem > 0 else COL_HUD)
	_txt(Vector2(x + 102, y + 50), "LEFT", 13, COL_HUD_DIM)
	_txt(Vector2(x, y + 76), "SCORE %d" % data.score, 14, COL_TEXT)

func _draw_compass_and_warnings(s: Vector2, m: Rect2) -> void:
	var b: Basis = data.b
	var fwd := -b.z
	var heading := fmod(rad_to_deg(atan2(fwd.x, -fwd.z)) + 360.0, 360.0)
	var cx := s.x * 0.5
	var top_y := m.position.y + 8.0
	var tape_w := 320.0
	draw.draw_rect(Rect2(cx - tape_w * 0.5, top_y, tape_w, 34), COL_PANEL, true)
	draw.draw_rect(Rect2(cx - tape_w * 0.5, top_y, tape_w, 34), Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, 0.35), false, 1.0)

	var degs_per_px := 0.35
	var base_tick := floori((heading - tape_w * 0.5 * degs_per_px) / 15.0) * 15
	for k in 12:
		var deg := base_tick + k * 15
		var diff := deg - heading
		var px := cx + diff / degs_per_px
		if px < cx - tape_w * 0.5 + 8 or px > cx + tape_w * 0.5 - 8:
			continue
		var norm := int(fposmod(float(deg), 360.0))
		draw.draw_line(Vector2(px, top_y + 22), Vector2(px, top_y + 33), COL_HUD_DIM, 1.5)
		var lbl := "%03d" % norm
		if norm == 0: lbl = "N"
		elif norm == 90: lbl = "E"
		elif norm == 180: lbl = "S"
		elif norm == 270: lbl = "W"
		if norm % 30 == 0 or norm in [0, 90, 180, 270]:
			_txt(Vector2(px - 10, top_y + 18), lbl, 13, COL_HUD if norm % 90 == 0 else COL_TEXT)

	# Center heading caret
	draw.draw_colored_polygon(PackedVector2Array([
		Vector2(cx, top_y + 34),
		Vector2(cx - 6, top_y + 42),
		Vector2(cx + 6, top_y + 42),
	]), COL_HUD)

	var warn_y := top_y + 72.0
	var blink := sin(pulse_t * 14.0) > 0.0
	if data.stall and blink:
		var wr := Rect2(cx - 68, warn_y - 24, 136, 30)
		draw.draw_rect(wr, Color(0.45, 0.05, 0.05, 0.85), true)
		draw.draw_rect(wr, COL_DANGER, false, 2.0)
		_txt(Vector2(cx - 32, warn_y - 2), "STALL", 20, COL_DANGER)
		warn_y += 38.0
	if data.pull_up and blink:
		var pr := Rect2(cx - 78, warn_y - 24, 156, 30)
		draw.draw_rect(pr, Color(0.45, 0.18, 0.03, 0.85), true)
		draw.draw_rect(pr, COL_WARN, false, 2.0)
		_txt(Vector2(cx - 44, warn_y - 2), "PULL UP", 20, COL_WARN)

func _draw_reticle_and_horizon(s: Vector2) -> void:
	var c := s * 0.5
	var b: Basis = data.b
	var roll := atan2(b.x.y, b.y.y)
	var pitch_deg := rad_to_deg(asin(clampf(-b.z.y, -1.0, 1.0)))

	# Subtle rotating artificial horizon line & pitch ladder
	var right := Vector2.from_angle(roll)
	var up := Vector2.from_angle(roll - PI * 0.5)
	var px_per_deg := 4.0
	for p_deg in [-20, -10, 0, 10, 20]:
		var off := (pitch_deg - float(p_deg)) * px_per_deg
		if absf(off) > 130.0:
			continue
		var mid := c + up * -off
		var w := 96.0 if p_deg == 0 else 44.0
		var gap := 28.0
		var col := Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, 0.42 if p_deg == 0 else 0.24)
		draw.draw_line(mid - right * w, mid - right * gap, col, 2.0 if p_deg == 0 else 1.4)
		draw.draw_line(mid + right * gap, mid + right * w, col, 2.0 if p_deg == 0 else 1.4)

	# Fixed gunsight reticle (aircraft nose marker)
	var rc := Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, 0.72)
	draw.draw_arc(c, 16, 0, TAU, 24, rc, 1.6)
	draw.draw_line(c + Vector2(-34, 0), c + Vector2(-18, 0), rc, 2.0)
	draw.draw_line(c + Vector2(18, 0), c + Vector2(34, 0), rc, 2.0)
	draw.draw_line(c + Vector2(0, -18), c + Vector2(0, -28), rc, 1.6)
	draw.draw_circle(c, 2.2, COL_HUD)

func _draw_target_markers(s: Vector2) -> void:
	var c := s * 0.5
	var pad := 52.0
	var max_rx := s.x * 0.5 - pad
	var max_ry := s.y * 0.5 - pad - 24.0
	for mk in data.markers:
		var pos: Vector2 = mk.pos
		var locked: bool = mk.locked
		var dist: float = mk.dist
		var dist_str := "%.1f km" % (dist / 1000.0) if dist >= 1000.0 else "%d m" % int(dist)
		var col := COL_DANGER if locked else COL_WARN

		if mk.on_screen:
			# Diamond marker
			var r := 16.0 if locked else 11.0
			var pts := PackedVector2Array([
				pos + Vector2(0, -r),
				pos + Vector2(r, 0),
				pos + Vector2(0, r),
				pos + Vector2(-r, 0),
				pos + Vector2(0, -r),
			])
			draw.draw_polyline(pts, col, 2.4 if locked else 1.6)
			if locked:
				var br := 24.0 + sin(pulse_t * 8.0) * 2.5
				for sx in [-1.0, 1.0]:
					for sy in [-1.0, 1.0]:
						var corner := pos + Vector2(sx * br, sy * br)
						draw.draw_line(corner, corner + Vector2(-sx * 8.0, 0), COL_DANGER, 2.4)
						draw.draw_line(corner, corner + Vector2(0, -sy * 8.0), COL_DANGER, 2.4)
				_txt(pos + Vector2(-20, -br - 8), "LOCK", 13, COL_DANGER)
			_txt(pos + Vector2(r + 6, 4), "%s %s" % [mk.label, dist_str], 12, col)
			if mk.max_hp > 1:
				var bw := 28.0
				var bx := pos.x - bw * 0.5
				var by := pos.y + r + 5
				draw.draw_rect(Rect2(bx, by, bw, 4), Color(0, 0, 0, 0.65), true)
				draw.draw_rect(Rect2(bx, by, bw * (float(mk.hp) / float(mk.max_hp)), 4), col, true)
		elif locked:
			# Off-screen directional arrow for locked target
			var dir := pos - c
			if mk.behind:
				dir = -dir
			if dir.length() < 0.001:
				dir = Vector2.UP
			dir = dir.normalized()
			var scale_x := max_rx / maxf(absf(dir.x), 0.001)
			var scale_y := max_ry / maxf(absf(dir.y), 0.001)
			var edge := c + dir * minf(scale_x, scale_y)
			var side := dir.orthogonal()
			draw.draw_colored_polygon(PackedVector2Array([
				edge + dir * 12.0,
				edge - dir * 8.0 + side * 9.0,
				edge - dir * 8.0 - side * 9.0,
			]), COL_DANGER)
			_txt(edge - Vector2(22, -22), dist_str, 12, COL_DANGER)

func _draw_radar(s: Vector2, m: Rect2) -> void:
	var r := 68.0
	var c := Vector2(s.x * 0.5, s.y - m.size.y - r - 6.0)
	draw.draw_circle(c, r, Color(0.02, 0.06, 0.08, 0.72))
	draw.draw_arc(c, r, 0, TAU, 40, Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, 0.6), 2.0)
	draw.draw_arc(c, r * 0.55, 0, TAU, 32, Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, 0.22), 1.0)
	draw.draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, 0.16), 1.0)
	draw.draw_line(c + Vector2(0, -r), c + Vector2(0, r), Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, 0.16), 1.0)

	# Rotating sweep line
	var ang := fmod(pulse_t * 2.1, TAU)
	var sweep := Vector2.from_angle(ang) * r
	draw.draw_line(c, c + sweep, Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, 0.35), 2.0)

	# Target blips
	for bl in data.blips:
		var bp: Vector2 = c + bl.pos * (r - 6.0)
		var col := COL_DANGER if bl.locked else COL_WARN
		draw.draw_circle(bp, 4.5 if bl.locked else 3.2, col)
		if bl.locked:
			draw.draw_arc(bp, 7.5, 0, TAU, 16, COL_DANGER, 1.5)

	# Own aircraft triangle
	draw.draw_colored_polygon(PackedVector2Array([
		c + Vector2(0, -7),
		c + Vector2(-5, 6),
		c + Vector2(5, 6),
	]), COL_HUD)

func _draw_touch_controls() -> void:
	var lc := _left_stick_center()
	var rc := _right_stick_center()
	var left_active := false
	var right_active := false
	var fire_active := false
	var boost_active := false

	for f in fingers.values():
		match f.role:
			"left":
				left_active = true
				_draw_stick(f.start, f.pos, "YAW / THR", true)
			"right":
				right_active = true
				_draw_stick(f.start, f.pos, "PITCH / ROLL", true)
			"fire":
				fire_active = true
			"boost":
				boost_active = true

	if not left_active:
		_draw_stick(lc, lc, "YAW / THR", false)
	if not right_active:
		_draw_stick(rc, rc, "PITCH / ROLL", false)

	# FIRE button (with ammo pips, cooldown arc, and reload progress)
	var fp := _fire_pos()
	var ready := (cd <= 0.0 and ammo > 0)
	var f_bg := Color(0.75, 0.14, 0.12, 0.85 if fire_active else (0.64 if ready else 0.30))
	draw.draw_circle(fp, 56, f_bg)
	draw.draw_arc(fp, 56, 0, TAU, 36, COL_DANGER if ready else Color(0.6, 0.3, 0.3, 0.5), 2.5)
	if cd > 0.0:
		draw.draw_arc(fp, 62, -PI / 2.0, -PI / 2.0 + TAU * (cd / cd_max), 32, Color.WHITE, 4.0)
	elif ammo < max_ammo and reload_ratio > 0.0:
		draw.draw_arc(fp, 62, -PI / 2.0, -PI / 2.0 + TAU * reload_ratio, 32, COL_WARN, 3.0)
	for i in max_ammo:
		var a := -PI * 0.5 + (float(i) / float(max_ammo)) * TAU
		var pip := fp + Vector2.from_angle(a) * 46.0
		draw.draw_circle(pip, 3.0, Color.WHITE if i < ammo else Color(1, 1, 1, 0.18))
	_txt(fp + Vector2(-24, -2), "FIRE", 19, Color.WHITE)
	_txt(fp + Vector2(-28, 22), "MSL %d" % ammo, 14, COL_WARN if ammo <= 2 else COL_TEXT)

	# BOOST (Afterburner) button
	var bp := _boost_pos()
	var b_bg := Color(0.88, 0.38, 0.08, 0.85 if boost_active or data.boost else 0.45)
	draw.draw_circle(bp, 48, b_bg)
	draw.draw_arc(bp, 48, 0, TAU, 32, COL_BOOST, 2.4)
	if boost_active or data.boost:
		draw.draw_arc(bp, 54 + sin(pulse_t * 16.0) * 2.5, 0, TAU, 32, Color(1.0, 0.78, 0.32, 0.8), 3.0)
	_txt(bp + Vector2(-30, 5), "BOOST", 16, Color.WHITE)
	_txt(bp + Vector2(-10, 22), "AB", 11, Color(1.0, 0.88, 0.65))

	# LOCK cycle button
	var lp := _lock_pos()
	draw.draw_circle(lp, 38, Color(0.05, 0.24, 0.26, 0.62))
	draw.draw_arc(lp, 38, 0, TAU, 28, COL_HUD, 2.0)
	_txt(lp + Vector2(-23, 6), "LOCK", 15, COL_HUD)

func _draw_stick(origin: Vector2, current: Vector2, caption: String, active: bool) -> void:
	var r := 82.0
	var alpha := 0.52 if active else 0.24
	var knob := origin + (current - origin).limit_length(r)
	draw.draw_circle(origin, r, Color(0.02, 0.06, 0.08, 0.38 if active else 0.24))
	draw.draw_arc(origin, r, 0, TAU, 36, Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, alpha), 2.0)
	draw.draw_line(origin + Vector2(-r + 12, 0), origin + Vector2(r - 12, 0), Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, alpha * 0.45), 1.0)
	draw.draw_line(origin + Vector2(0, -r + 12), origin + Vector2(0, r - 12), Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, alpha * 0.45), 1.0)
	draw.draw_circle(knob, 28.0 if active else 22.0, Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, 0.48 if active else 0.20))
	draw.draw_arc(knob, 28.0 if active else 22.0, 0, TAU, 24, Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, alpha + 0.15), 1.8)
	_txt(origin + Vector2(-40, r + 18), caption, 11, Color(COL_HUD.r, COL_HUD.g, COL_HUD.b, 0.72 if active else 0.48))
