extends CanvasLayer

signal toggled(id: int, on: bool)

const NAMES := ["REFLECT", "RAYS", "BLUR"]
var states := [false, true, true]
var fingers := {}  # finger -> {role, start, pos}
var data := {"spd": 0.0, "alt": 0.0, "b": Basis.IDENTITY, "thr": 0.0, "stall": false}
var draw := Control.new()
var ammo := 8
var cd := 0.0
var info := {}
var fx := ShaderMaterial.new()

func _ready() -> void:
	layer = 2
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

func _size() -> Vector2:
	return draw.size

func _scale() -> float:
	var s := _size()
	return clampf(minf(s.x / 1280.0, s.y / 720.0), 0.65, 1.4)

func _safe_bounds() -> Rect2:
	var s := _size()
	var margin := 20.0 * _scale()
	if OS.has_feature("mobile"):
		var screen := DisplayServer.screen_get_size()
		var safe := DisplayServer.get_display_safe_area()
		if screen.x > 0 and screen.y > 0 and safe.size.x > 0 and safe.size.y > 0:
			var scale_to_view := s / Vector2(screen)
			var mapped := Rect2(Vector2(safe.position) * scale_to_view, Vector2(safe.size) * scale_to_view)
			return Rect2(mapped.position + Vector2(margin, margin), mapped.size - Vector2(margin * 2.0, margin * 2.0))
	return Rect2(Vector2(margin, margin), s - Vector2(margin * 2.0, margin * 2.0))

func _boost_pos() -> Vector2:
	var safe := _safe_bounds()
	return Vector2(safe.end.x - 56.0 * _scale(), safe.end.y - 92.0 * _scale())

func _fire_pos() -> Vector2:
	var safe := _safe_bounds()
	return Vector2(safe.end.x - 168.0 * _scale(), safe.end.y - 92.0 * _scale())

func _extra_pos(key: String) -> Vector2:
	var safe := _safe_bounds()
	if key == "reload":
		return Vector2(maxf(safe.position.x + 52.0 * _scale(), _size().x / 2.0 - 178.0 * _scale()), safe.end.y - 92.0 * _scale())
	var offset := 280.0 if key == "wpn" else 392.0
	return Vector2(safe.end.x - offset * _scale(), safe.end.y - 92.0 * _scale())

func _pause_rect() -> Rect2:
	var safe := _safe_bounds()
	var scale := _scale()
	return Rect2(Vector2(safe.end.x - 72.0 * scale, safe.position.y + 8.0 * scale), Vector2(56.0, 48.0) * scale)

func set_weapon(a: int, c: float) -> void:
	ammo = a
	cd = c

func _toggle_rect(i: int) -> Rect2:
	var safe := _safe_bounds()
	var scale := _scale()
	return Rect2(Vector2(safe.end.x - 218.0 * scale, safe.position.y + 8.0 * scale + i * 48.0 * scale), Vector2(140.0, 42.0) * scale)

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if not e.pressed:
			fingers.erase(e.index)
			return
		if get_tree().paused or _pause_rect().has_point(e.position):
			return
		for i in 3:
			if _toggle_rect(i).has_point(e.position):
				states[i] = not states[i]
				toggled.emit(i, states[i])
				return
		var role := "left" if e.position.x < _size().x / 2 else "right"
		var radius := 52.0 * _scale()
		if e.position.distance_to(_boost_pos()) < radius:
			role = "boost"
		if e.position.distance_to(_fire_pos()) < radius:
			role = "fire"
		for k in ["flare", "wpn"]:
			if e.position.distance_to(_extra_pos(k)) < radius:
				role = k
		if e.position.distance_to(_extra_pos("reload")) < radius:
			role = "reload"
		fingers[e.index] = {"role": role, "start": e.position, "pos": e.position}
	elif e is InputEventScreenDrag and fingers.has(e.index):
		fingers[e.index].pos = e.position

func _key(a: Key, b: Key) -> float:
	return float(Input.is_key_pressed(b)) - float(Input.is_key_pressed(a))

func read_input() -> Dictionary:
	var r := {"yaw": _key(KEY_A, KEY_D), "throttle": _key(KEY_S, KEY_W), "roll": _key(KEY_LEFT, KEY_RIGHT), "pitch": _key(KEY_UP, KEY_DOWN), "boost": Input.is_key_pressed(KEY_SPACE), "fire": Input.is_key_pressed(KEY_F), "flare": Input.is_key_pressed(KEY_G), "wpn": Input.is_key_pressed(KEY_Q), "reload": Input.is_key_pressed(KEY_R), "jet": Input.is_key_pressed(KEY_J)}
	for f in fingers.values():
		var v: Vector2 = ((f.pos - f.start) / 100.0).limit_length(1.0)
		if f.role == "left":
			r.yaw = v.x
			r.throttle = -v.y
		elif f.role == "right":
			r.roll = v.x
			r.pitch = v.y  # اسحب للأسفل لرفع المقدمة
		elif f.role == "flare" or f.role == "wpn" or f.role == "reload":
			r[f.role] = true
		elif f.role == "fire":
			r.fire = true
		else:
			r.boost = true
	return r

func show_data(spd: float, alt: float, b: Basis, thr: float, stall: bool) -> void:
	data = {"spd": spd, "alt": alt, "b": b, "thr": thr, "stall": stall}
	fx.set_shader_parameter("blur", clampf(spd / 1000.0, 0.0, 1.0) * 0.03 if states[2] else 0.0)
	draw.queue_redraw()

func set_sun(uv: Vector2, ahead: bool) -> void:
	fx.set_shader_parameter("sun", uv)
	fx.set_shader_parameter("rays", 0.9 if ahead and states[1] else 0.0)

func _text(p: Vector2, s: String, c := Color.WHITE, font_size := 30) -> void:
	draw.draw_string(ThemeDB.fallback_font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(font_size * _scale()), c)

func _paint() -> void:
	var s := _size()
	var safe := _safe_bounds()
	var scale := _scale()
	_text(safe.position + Vector2(4, 30 * scale), "SPD %d km/h" % data.spd)
	_text(safe.position + Vector2(4, 66 * scale), "ALT %d m" % data.alt)
	_text(safe.position + Vector2(4, 102 * scale), "THR %d%%" % (data.thr * 100))
	if data.stall:
		_draw_banner(Vector2(s.x / 2.0, safe.position.y + 178.0 * scale), "STALL", Color.RED)
	# الأفق الصناعي
	var b: Basis = data.b
	var c := Vector2(s.x / 2, safe.end.y - 105 * scale)
	var roll := atan2(b.x.y, b.y.y)
	var off := clampf(asin(clampf(-b.z.y, -1.0, 1.0)) * 90.0, -70.0, 70.0)
	var dir := Vector2.from_angle(roll)
	var mid := c + dir.orthogonal() * -off
	var half := sqrt(8100.0 - off * off)
	draw.draw_circle(c, 90, Color(0, 0, 0, 0.45))
	draw.draw_line(mid - dir * half, mid + dir * half, Color.GREEN, 4)
	draw.draw_line(c - Vector2(30, 0), c + Vector2(30, 0), Color.YELLOW, 4)
	for f in fingers.values():
		if f.role == "left" or f.role == "right":
			draw.draw_arc(f.start, 72 * scale, 0, TAU, 32, Color(1, 1, 1, 0.5), 3 * scale)
			draw.draw_circle(f.start + (f.pos - f.start).limit_length(72 * scale), 25 * scale, Color(1, 1, 1, 0.5))
	_draw_action(_boost_pos(), "BOOST", Color(1, 0.4, 0.1, 0.6))
	_draw_action(_fire_pos(), "FIRE", Color(0.8, 0.05, 0.05, 0.7 if cd == 0.0 and ammo > 0 else 0.3))
	if info:
		_text(_fire_pos() + Vector2(-30, 30) * scale, "x %d" % info.ammo, Color.WHITE, 20)
		_text(safe.position + Vector2(4, 142 * scale), "%s | %s" % [info.jet, info.wpn], Color.WHITE, 24)
		_text(safe.position + Vector2(4, 178 * scale), "HP %d   KILLS %s" % [info.hp, info.kills], Color.WHITE, 24)
		_draw_action(_extra_pos("flare"), "FLARE %d" % info.fl, Color(0.9, 0.7, 0.1, 0.6))
		_draw_action(_extra_pos("wpn"), "WPN", Color(0.2, 0.45, 0.8, 0.6))
		_draw_action(_extra_pos("reload"), "LOAD", Color(0.25, 0.35, 0.45, 0.65))
		for m in info.marks:
			var col: Color = [Color.WHITE, Color.YELLOW, Color.RED][m[2]]
			var pos: Vector2 = m[0]
			if absf(pos.x - s.x / 2.0) < 150 * scale and pos.y < safe.position.y + 255 * scale:
				pos.y = safe.position.y + 280 * scale
			pos.x = clampf(pos.x, safe.position.x + 32 * scale, safe.end.x - 32 * scale)
			pos.y = clampf(pos.y, safe.position.y + 280 * scale, safe.end.y - 150 * scale)
			draw.draw_rect(Rect2(pos - Vector2(24, 24) * scale, Vector2(48, 48) * scale), col, false, 3 * scale)
			_text(pos + Vector2(-24, 54) * scale, "%d m" % m[1], col, 22)
			if m[2] == 2:
				_text(pos + Vector2(-36, -34) * scale, "LOCK", col, 22)
		if info.warn:
			_draw_banner(Vector2(s.x / 2.0, safe.position.y + 224.0 * scale), "MISSILE! FLARE", Color.RED)
		elif info.reload > 0.0:
			_draw_banner(Vector2(s.x / 2.0, safe.position.y + 224.0 * scale), "RELOADING", Color.YELLOW)
	if cd > 0.0:
		draw.draw_arc(_fire_pos(), 56 * scale, -PI / 2, -PI / 2 + TAU * cd / 0.5, 32, Color.WHITE, 4 * scale)
	for i in 3:
		var rect := _toggle_rect(i)
		draw.draw_rect(rect, Color(0.1, 0.6, 0.2, 0.7) if states[i] else Color(0, 0, 0, 0.5))
		_text(rect.position + Vector2(10, 29) * scale, NAMES[i], Color.WHITE, 20)
	draw.draw_rect(_pause_rect(), Color(0, 0, 0, 0.55))
	_text(_pause_rect().position + Vector2(13, 33) * scale, "II", Color.WHITE, 22)

func _draw_action(pos: Vector2, label: String, color: Color) -> void:
	var radius := 42.0 * _scale()
	draw.draw_circle(pos, radius, color)
	_text(pos + Vector2(-radius * 0.75, 7 * _scale()), label, Color.WHITE, 17)

func _draw_banner(center: Vector2, label: String, color: Color) -> void:
	var scale := _scale()
	var width := float(label.length()) * 14.0 * scale + 28.0 * scale
	var rect := Rect2(center - Vector2(width / 2.0, 23.0 * scale), Vector2(width, 36.0 * scale))
	draw.draw_rect(rect, Color(0.02, 0.02, 0.02, 0.72))
	_text(Vector2(rect.position.x + 14 * scale, rect.position.y + 26 * scale), label, color, 24)
