extends CanvasLayer

signal toggled(id: int, on: bool)

const NAMES := ["REFLECT", "RAYS", "BLUR"]
var states := [false, true, true]
var fingers := {}  # finger -> {role, start, pos}
var data := {"spd": 0.0, "alt": 0.0, "b": Basis.IDENTITY, "thr": 0.0, "stall": false}
var draw := Control.new()
var ammo := 8
var flight := {}
var cd := 0.0
var info := {}
const EXTRA := {"cam": Vector2(-470, -540), "flare": Vector2(-470, -370), "wpn": Vector2(-290, -540)}
var fx := ShaderMaterial.new()

func _ready() -> void:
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
	// وهج خفيف حول المناطق الساطعة
	vec3 glow = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		float an = float(i) * 0.785;
		glow += max(texture(screen, SCREEN_UV + vec2(cos(an) * 0.006, sin(an) * 0.011)).rgb - 0.8, vec3(0.0));
	}
	c += glow * 0.35;
	if (rays > 0.0) {
		vec2 step_uv = (sun - SCREEN_UV) / 16.0;
		float light = 0.0;
		for (int i = 1; i <= 16; i++) {
			vec2 p = SCREEN_UV + step_uv * float(i);
			float near = max(0.0, 1.0 - distance(p, sun) * 4.0);
			light += smoothstep(0.8, 1.0, texture(screen, p).r) * near;
		}
		c += vec3(1.0, 0.85, 0.6) * light / 16.0 * rays;
	}
	c = (c - 0.5) * 1.08 + 0.5;
	c = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, 1.12);
	float vig = 1.0 - smoothstep(0.35, 0.85, distance(SCREEN_UV, vec2(0.5))) * 0.35;
	COLOR = vec4(c * vec3(1.06, 1.0, 0.92) * vig, 1.0);
}"""
	fx.shader = sh
	rect.material = fx
	for n in [rect, draw]:
		add_child(n)
		n.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw.draw.connect(_paint)

func _size() -> Vector2:
	return draw.size

func _boost_pos() -> Vector2:
	return Vector2(_size().x - 110, _size().y - 370)

func _fire_pos() -> Vector2:
	return Vector2(_size().x - 290, _size().y - 370)

func set_weapon(a: int, c: float) -> void:
	ammo = a
	cd = c

func _toggle_rect(i: int) -> Rect2:
	return Rect2(_size().x - 190, 20 + i * 70, 170, 58)

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if not e.pressed:
			fingers.erase(e.index)
			return
		for i in 3:
			if _toggle_rect(i).has_point(e.position):
				states[i] = not states[i]
				toggled.emit(i, states[i])
				return
		var role := "left" if e.position.x < _size().x / 2 else "right"
		if e.position.distance_to(_boost_pos()) < 80:
			role = "boost"
		if e.position.distance_to(_fire_pos()) < 80:
			role = "fire"
		for k in EXTRA:
			if e.position.distance_to(_size() + EXTRA[k]) < 80:
				role = k
		fingers[e.index] = {"role": role, "start": e.position, "pos": e.position}
	elif e is InputEventScreenDrag and fingers.has(e.index):
		fingers[e.index].pos = e.position

func _key(a: Key, b: Key) -> float:
	return float(Input.is_key_pressed(b)) - float(Input.is_key_pressed(a))

func read_input() -> Dictionary:
	var r := {"yaw": _key(KEY_A, KEY_D), "throttle": _key(KEY_S, KEY_W), "roll": _key(KEY_LEFT, KEY_RIGHT), "pitch": _key(KEY_UP, KEY_DOWN), "boost": Input.is_key_pressed(KEY_SPACE), "fire": Input.is_key_pressed(KEY_F), "cam": Input.is_key_pressed(KEY_C), "flare": Input.is_key_pressed(KEY_G), "wpn": Input.is_key_pressed(KEY_Q), "jet": Input.is_key_pressed(KEY_J)}
	for f in fingers.values():
		var v: Vector2 = ((f.pos - f.start) / 100.0).limit_length(1.0)
		if f.role == "left":
			r.yaw = v.x
			r.throttle = -v.y
		elif f.role == "right":
			r.roll = v.x
			r.pitch = v.y  # اسحب للأسفل لرفع المقدمة
		elif EXTRA.has(f.role):
			r[f.role] = true
		elif f.role == "fire":
			r.fire = true
		else:
			r.boost = true
	return r

func show_data(spd: float, alt: float, b: Basis, thr: float, stall: bool) -> void:
	data = {"spd": spd, "alt": alt, "b": b, "thr": thr, "stall": stall}
	fx.set_shader_parameter("blur", clampf(spd / 1000.0, 0.0, 1.0) * 0.012 if states[2] else 0.0)
	draw.queue_redraw()

func set_sun(uv: Vector2, ahead: bool) -> void:
	fx.set_shader_parameter("sun", uv)
	fx.set_shader_parameter("rays", 0.3 if ahead and states[1] else 0.0)

func _text(p: Vector2, s: String, c := Color.WHITE) -> void:
	draw.draw_string(ThemeDB.fallback_font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, c)

func _paint() -> void:
	var s := _size()
	_text(Vector2(24, 50), "SPD %d km/h" % data.spd)
	_text(Vector2(24, 90), "ALT %d m" % data.alt)
	_text(Vector2(24, 130), "THR %d%%" % (data.thr * 100))
	if data.stall:
		_text(Vector2(s.x / 2 - 50, 60), "STALL", Color.RED)
	_flight_hud(s, data.b)
	for f in fingers.values():
		if f.role == "left" or f.role == "right":
			draw.draw_arc(f.start, 100, 0, TAU, 32, Color(1, 1, 1, 0.5), 3)
			draw.draw_circle(f.start + (f.pos - f.start).limit_length(100), 34, Color(1, 1, 1, 0.5))
	draw.draw_circle(_boost_pos(), 60, Color(1, 0.4, 0.1, 0.3))
	_text(_boost_pos() + Vector2(-50, 10), "BOOST")
	draw.draw_circle(_fire_pos(), 60, Color(0.8, 0.05, 0.05, 0.4 if cd <= 0.0 else 0.2))
	_text(_fire_pos() + Vector2(-42, -4), "FIRE")
	if info:
		_text(_fire_pos() + Vector2(-42, 30), "x %d" % info.ammo)
		_text(Vector2(24, 170), "%s | %s" % [info.jet, info.wpn])
		_text(Vector2(24, 210), "HP %d   KILLS %s" % [info.hp, info.kills])
		for k in EXTRA:
			draw.draw_circle(s + EXTRA[k], 52, Color(0, 0, 0, 0.22))
			draw.draw_arc(s + EXTRA[k], 52, 0, TAU, 32, Color(1, 1, 1, 0.35), 2)
			var label: String = {"flare": "FLARE %d" % info.fl, "wpn": "WPN", "cam": "CAM"}[k]
			_text(s + EXTRA[k] + Vector2(-55, 10), label)
		for m in info.marks:
			var col: Color = [Color.WHITE, Color.YELLOW, Color.RED, Color.ORANGE][m[2]]
			draw.draw_rect(Rect2(m[0] - Vector2(28, 28), Vector2(56, 56)), col, false, 3)
			_text(m[0] + Vector2(-28, 60), "%d m" % m[1], col)
			if m[2] == 2:
				_text(m[0] + Vector2(-40, -38), "LOCK", col)
		if info.arrow != Vector2.ZERO:
			var tip: Vector2 = s / 2.0 + info.arrow * 250.0
			draw.draw_colored_polygon(PackedVector2Array([tip + info.arrow * 30.0, tip + info.arrow.orthogonal() * 14.0, tip - info.arrow.orthogonal() * 14.0]), Color.ORANGE_RED)
		if info.splash:
			_text(Vector2(s.x / 2 - 80, 215), "SPLASH ONE!", Color.YELLOW)
		if info.warn:
			_text(Vector2(s.x / 2 - 120, 165), "MISSILE! USE FLARE", Color.RED)
	if cd > 0.0:
		draw.draw_arc(_fire_pos(), 78, -PI / 2, -PI / 2 + TAU * cd / 0.5, 32, Color.WHITE, 5)
	for i in 3:
		draw.draw_rect(_toggle_rect(i), Color(0.1, 0.6, 0.2, 0.35) if states[i] else Color(0, 0, 0, 0.2))
		_text(_toggle_rect(i).position + Vector2(12, 40), NAMES[i])

func _flight_hud(s: Vector2, b: Basis) -> void:
	var green := Color(0.3, 1.0, 0.45, 0.85)
	var c := s / 2.0
	var roll := atan2(b.x.y, b.y.y)
	var pitch := rad_to_deg(asin(clampf(-b.z.y, -1.0, 1.0)))
	var heading := fposmod(rad_to_deg(atan2(-b.z.x, b.z.z)), 360.0)
	var right := Vector2.from_angle(roll)
	var down := Vector2(-right.y, right.x)
	# سلم الميلان
	for deg in range(-80, 90, 10):
		var off: float = (pitch - deg) * 10.0
		if absf(off) < 190.0:
			var mid := c + down * off
			var gap := 40.0 if deg != 0 else 25.0
			var wide := 110.0 if deg != 0 else 220.0
			draw.draw_line(mid - right * wide, mid - right * gap, green, 2)
			draw.draw_line(mid + right * gap, mid + right * wide, green, 2)
			if deg != 0:
				_text(mid + right * (wide + 8.0), str(deg), green)
	draw.draw_arc(c, 9, 0, TAU, 16, green, 2)
	draw.draw_line(c + Vector2(9, 0), c + Vector2(28, 0), green, 2)
	draw.draw_line(c - Vector2(9, 0), c - Vector2(28, 0), green, 2)
	_text(Vector2(c.x - 40, 110), "%03d" % int(heading), green)
	if flight:
		_text(Vector2(24, s.y - 120), "G %.1f   AOA %.0f" % [flight.g, flight.aoa], green)
		_text(Vector2(24, s.y - 80), "MACH %.2f" % flight.mach, green)
