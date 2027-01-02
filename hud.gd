extends CanvasLayer

signal toggled(id: int, on: bool)

const NAMES := ["REFLECT", "RAYS", "BLUR"]
var states := [false, true, false]
var fingers := {}  # finger -> {role, start, pos}
var data := {"spd": 0.0, "alt": 0.0, "b": Basis.IDENTITY, "thr": 0.0, "stall": false}
var draw := Control.new()
var ammo := 8
var radio := ""
var objective := ""
var way: Array = []
var flight := {}
var cd := 0.0
var info := {}
# مواقع الأزرار نسبةً لأسفل يمين الشاشة، ونصف قطرها
const EXTRA := {"flare": [Vector2(-370, -130), 54.0], "wpn": [Vector2(-335, -285), 54.0], "cam": [Vector2(-80, -640), 42.0]}
const BTN := {"fire": [Vector2(-175, -185), 78.0], "boost": [Vector2(-150, -370), 56.0]}
var flare_time := 0.0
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
	rect.visible = false  # لا معالجة شاشة: صورة حادة

func _size() -> Vector2:
	return draw.size

func _button_at(k: String) -> Array:
	var d: Array = BTN[k] if BTN.has(k) else EXTRA[k]
	return [_size() + d[0], d[1]]

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if not e.pressed:
			fingers.erase(e.index)
			return
		var role := "left" if e.position.x < _size().x / 2 else "right"
		for k in BTN.keys() + EXTRA.keys():
			var b := _button_at(k)
			if e.position.distance_to(b[0]) < b[1] + 14.0:
				role = k
		fingers[e.index] = {"role": role, "start": e.position, "pos": e.position}
	elif e is InputEventScreenDrag and fingers.has(e.index):
		fingers[e.index].pos = e.position

func _key(a: Key, b: Key) -> float:
	return float(Input.is_key_pressed(b)) - float(Input.is_key_pressed(a))

func read_input() -> Dictionary:
	var r := {"yaw": _key(KEY_A, KEY_D), "throttle": _key(KEY_S, KEY_W), "roll": _key(KEY_LEFT, KEY_RIGHT), "pitch": _key(KEY_UP, KEY_DOWN), "boost": Input.is_key_pressed(KEY_SPACE), "fire": Input.is_key_pressed(KEY_F), "cam": Input.is_key_pressed(KEY_C), "flare": Input.is_key_pressed(KEY_G), "wpn": Input.is_key_pressed(KEY_Q)}
	for f in fingers.values():
		var v: Vector2 = ((f.pos - f.start) / 100.0).limit_length(1.0)
		if f.role == "left":
			r.yaw = v.x
			r.throttle = -v.y
		elif f.role == "right":
			r.roll = v.x
			r.pitch = v.y
		else:
			r[f.role] = true
	if r.flare:
		flare_time = 2.0
	return r

func set_weapon(a: int, c: float) -> void:
	ammo = a
	cd = c

func show_data(spd: float, alt: float, b: Basis, thr: float, stall: bool) -> void:
	data = {"spd": spd, "alt": alt, "b": b, "thr": thr, "stall": stall}
	flare_time -= get_physics_process_delta_time()
	fx.set_shader_parameter("blur", clampf(spd / 1000.0, 0.0, 1.0) * 0.012 if states[2] else 0.0)
	draw.queue_redraw()

func _text(p: Vector2, s: String, c := Color.WHITE, fs := 22) -> void:
	var font := ThemeDB.fallback_font
	draw.draw_string(font, p + Vector2(2, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.6))
	draw.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)

func _center(y: float, s: String, c: Color, fs := 22) -> void:
	var w := ThemeDB.fallback_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := Vector2((_size().x - w) / 2.0, y)
	draw.draw_rect(Rect2(p + Vector2(-14, -fs - 4), Vector2(w + 28, fs + 16)), Color(0.06, 0.09, 0.14, 0.55))
	draw.draw_rect(Rect2(p + Vector2(-14, -fs - 4), Vector2(w + 28, fs + 16)), c, false, 1.5)
	_text(p, s, c, fs)

func _pressed(k: String) -> bool:
	for f in fingers.values():
		if f.role == k:
			return true
	return false

func _round(k: String, rim: Color, caption: String) -> void:
	var b := _button_at(k)
	var c: Vector2 = b[0]
	var down := _pressed(k)
	var r: float = b[1] * (0.92 if down else 1.0)
	draw.draw_circle(c, r, Color(0.5, 0.6, 0.7, 0.45) if down else Color(0.06, 0.09, 0.14, 0.4))
	draw.draw_arc(c, r, 0, TAU, 48, rim, 2.0, true)
	var w := Color(1, 1, 1, 0.92)
	var i := c + Vector2(0, -r * 0.22)
	match k:
		"fire", "wpn":  # صاروخ
			draw.draw_line(i + Vector2(-14, 14), i + Vector2(12, -12), w, 7.0, true)
			draw.draw_colored_polygon(PackedVector2Array([i + Vector2(9, -15), i + Vector2(19, -19), i + Vector2(15, -9)]), w)
			draw.draw_line(i + Vector2(-16, 6), i + Vector2(-6, 16), w, 4.0, true)
		"boost":  # لهب
			draw.draw_colored_polygon(PackedVector2Array([i + Vector2(0, -20), i + Vector2(13, 2), i + Vector2(8, 15), i + Vector2(-8, 15), i + Vector2(-13, 2), i + Vector2(-4, -4)]), w)
		"flare":
			draw.draw_circle(i + Vector2(-7, 8), 7, w)
			for end in [Vector2(6, -16), Vector2(14, -8), Vector2(16, 3)]:
				draw.draw_line(i + end * 0.2, i + end, w, 3.0, true)
		"cam":
			draw.draw_rect(Rect2(i + Vector2(-15, -8), Vector2(20, 17)), w)
			draw.draw_colored_polygon(PackedVector2Array([i + Vector2(7, 0), i + Vector2(17, -9), i + Vector2(17, 10)]), w)
	var tw := ThemeDB.fallback_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_text(c + Vector2(-tw / 2.0, r * 0.62), caption, w, 17)

func _paint() -> void:
	var s := _size()
	var green := Color(0.5, 1.0, 0.7, 0.92)
	var dark := Color(0.06, 0.09, 0.14, 0.42)
	draw.draw_rect(Rect2(28, 22, 300, 192), dark)
	_text(Vector2(44, 52), "SPD  %d km/h" % data.spd, green)
	_text(Vector2(44, 80), "ALT  %d m" % data.alt, green)
	_text(Vector2(44, 108), "THR  %d%%" % (data.thr * 100), green)
	if info:
		draw.draw_line(Vector2(44, 122), Vector2(312, 122), Color(1, 1, 1, 0.25), 1)
		_text(Vector2(44, 150), "%s | %s" % [info.jet, info.wpn], green, 20)
		_text(Vector2(44, 178), "HP %d" % info.hp, green if info.hp > 40 else Color.ORANGE_RED, 20)
		_text(Vector2(160, 178), "KILLS %s" % info.kills, green, 20)
	if flight:
		draw.draw_rect(Rect2(28, s.y - 96, 230, 72), dark)
		_text(Vector2(44, s.y - 66), "G %.1f   AOA %.0f" % [flight.g, flight.aoa], green, 20)
		_text(Vector2(44, s.y - 38), "MACH %.2f" % flight.mach, green, 20)
	_flight_hud(s, data.b)
	if objective != "":
		_center(52, objective, Color(1.0, 0.85, 0.3), 24)
	if radio != "":
		_center(s.y - 30, radio, Color(0.6, 1.0, 0.75), 22)
	if way:
		var p: Vector2 = way[0]
		if p.x > 0.0 and p.x < s.x and p.y > 0.0 and p.y < s.y:
			draw.draw_arc(p, 18, 0, TAU, 4, Color.GOLD, 3)
			_text(p + Vector2(-28, 44), "%d m" % way[1], Color.GOLD, 18)
		else:
			var tip: Vector2 = s / 2.0 + way[2] * 200.0
			var d: Vector2 = way[2]
			draw.draw_colored_polygon(PackedVector2Array([tip + d * 24.0, tip + d.orthogonal() * 12.0, tip - d.orthogonal() * 12.0]), Color.GOLD)
	# التحذيرات: كل واحد في سطر مستقل
	if info and info.warn and Time.get_ticks_msec() % 600 < 400:
		_center(120, "MISSILE WARNING", Color(1.0, 0.3, 0.3), 30)
	if flare_time > 0.0:
		_center(172, "FLARE ACTIVE", Color(1.0, 0.75, 0.3))
	if data.stall:
		_center(224, "STALL", Color.RED)
	if info and info.splash:
		_center(276, "SPLASH ONE!", Color.YELLOW)
	for f in fingers.values():
		if f.role == "left" or f.role == "right":
			draw.draw_arc(f.start, 100, 0, TAU, 48, Color(1, 1, 1, 0.35), 2, true)
			draw.draw_circle(f.start + (f.pos - f.start).limit_length(100), 34, Color(1, 1, 1, 0.3))
	_round("fire", Color(1.0, 0.3, 0.3, 0.95), "FIRE x%d" % (info.ammo if info else 0))
	_round("boost", Color(1.0, 0.6, 0.2, 0.9), "BOOST")
	_round("flare", Color(1, 1, 1, 0.35), "FLARE %d" % (info.fl if info else 0))
	_round("wpn", Color(1, 1, 1, 0.35), "WPN")
	_round("cam", Color(1, 1, 1, 0.35), "CAM")
	if info:
		for m in info.marks:
			var col: Color = [Color.WHITE, Color.YELLOW, Color.RED, Color.ORANGE][m[2]]
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var corner: Vector2 = m[0] + Vector2(sx, sy) * 26.0
					draw.draw_line(corner, corner - Vector2(sx * 12.0, 0), col, 2)
					draw.draw_line(corner, corner - Vector2(0, sy * 12.0), col, 2)
			_text(m[0] + Vector2(-28, 50), "%d m" % m[1], col, 18)
			if m[2] == 2:
				_text(m[0] + Vector2(-28, -36), "LOCK", col, 18)
		if info.arrow != Vector2.ZERO:
			var tip: Vector2 = s / 2.0 + info.arrow * 250.0
			draw.draw_colored_polygon(PackedVector2Array([tip + info.arrow * 30.0, tip + info.arrow.orthogonal() * 14.0, tip - info.arrow.orthogonal() * 14.0]), Color.ORANGE_RED)

func _flight_hud(s: Vector2, b: Basis) -> void:
	var green := Color(0.5, 1.0, 0.7, 0.65)
	var c := s / 2.0
	var roll := atan2(b.x.y, b.y.y)
	var pitch := rad_to_deg(asin(clampf(-b.z.y, -1.0, 1.0)))
	var right := Vector2.from_angle(roll)
	var down := Vector2(-right.y, right.x)
	for deg in range(-80, 90, 10):
		var off: float = (pitch - deg) * 10.0
		if absf(off) < 130.0:
			var mid := c + down * off
			draw.draw_line(mid - right * 90.0, mid - right * 40.0, green, 1.5)
			draw.draw_line(mid + right * 40.0, mid + right * 90.0, green, 1.5)
			_text(mid + right * 96.0, str(deg), green, 16)
	draw.draw_arc(c, 8, 0, TAU, 16, green, 2)

func set_sun(uv: Vector2, ahead: bool) -> void:
	fx.set_shader_parameter("sun", uv)
	fx.set_shader_parameter("rays", 0.18 if ahead and states[1] else 0.0)
