extends Node3D

enum GameState { MENU, PLAYING, PAUSED, VICTORY, CRASHED }

@onready var hud = $HUD

var plane := Node3D.new()
var plane_visual := Node3D.new()
var cam := Camera3D.new()
var probe := ReflectionProbe.new()
var env := Environment.new()
var noise := FastNoiseLite.new()
var land := StandardMaterial3D.new()
var sea: MeshInstance3D
var mirror := SubViewport.new()
var mirror_cam := Camera3D.new()
var sun := DirectionalLight3D.new()

const SEA := 6.0
const CHUNK := 1600.0
const CELLS := 32
const MAX_AMMO := 8
const RELOAD_TIME := 2.6
const FIRE_COOLDOWN := 0.42
const RADAR_RANGE := 2600.0

const Trail = preload("res://trail.gd")
const Missile = preload("res://missile.tscn")
const GroundTarget = preload("res://ground_target.gd")
const AfterburnerShader = preload("res://afterburner.gdshader")

var chunks := {}  # Vector2i -> MeshInstance3D
var flames: Array = []  # {mesh, mat, nozzle, base_len, base_w, base_h, is_core}
var nozzle_glows: Array = []  # [MeshInstance3D, StandardMaterial3D]
var engine_light := OmniLight3D.new()
var ribbons: Array = []  # [trail, local_offset]
var burn := 0.0
var speed_ratio := 0.5
var puff := GradientTexture2D.new()

var state: int = GameState.MENU
var menu_time := 0.0
var shake := 0.0

var ammo := MAX_AMMO
var cooldown := 0.0
var reload := 0.0
var wing := 1.0
var vel := Vector3(0, 0, -140)
var throttle := 0.65

var wave := 1
var targets_total := 8
var kills := 0
var score := 0
var locked_target: Node3D = null
var active_targets: Array[Node3D] = []
var craters: Array[Node3D] = []

func _ready() -> void:
	randomize()
	_world()
	add_child(plane)
	plane.add_child(plane_visual)
	if ResourceLoader.exists("res://f22.glb"):
		plane_visual.add_child(load("res://f22.glb").instantiate())
	else:
		_low_poly()
	_effects()
	_polish(plane_visual)
	add_child(cam)
	cam.near = 1.0
	cam.far = 8500.0
	cam.current = true

	hud.toggled.connect(_toggle)
	hud.play_pressed.connect(_start_game)
	hud.resume_pressed.connect(_resume_game)
	hud.pause_pressed.connect(_pause_game)
	hud.restart_pressed.connect(_restart_game)
	hud.next_wave_pressed.connect(_next_wave)
	hud.menu_pressed.connect(_return_to_menu)
	hud.lock_pressed.connect(_cycle_lock)

	_toggle(0, false)
	_toggle(1, true)
	_setup_wave(1, true)
	_enter_menu()

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m

func _part(mesh: Mesh, pos: Vector3, parent: Node3D, c: Color) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = _mat(c)
	n.position = pos
	parent.add_child(n)
	return n

func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b

func _world() -> void:
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://sky.gdshader")
	var n3 := NoiseTexture3D.new()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.06
	n3.noise = fn
	n3.seamless = true
	sm.set_shader_parameter("noise", n3)
	sky.sky_material = sm
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_density = 0.00022
	env.fog_light_color = Color(0.95, 0.58, 0.38)
	env.fog_sky_affect = 0.14
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun.rotation_degrees = Vector3(-11, 158, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.light_color = Color(1.0, 0.69, 0.42)
	sun.light_energy = 1.45
	sun.directional_shadow_max_distance = 250.0
	add_child(sun)

	_init_terrain()
	_init_sea()
	probe.size = Vector3(60, 40, 60)
	probe.visible = false
	plane.add_child(probe)

func _low_poly() -> void:
	var grey := Color(0.42, 0.45, 0.50)
	_part(_box(Vector3(2, 1.2, 14)), Vector3.ZERO, plane_visual, grey)
	_part(_box(Vector3(13, 0.2, 3)), Vector3(0, 0, 2), plane_visual, grey)
	_part(_box(Vector3(6, 0.2, 2)), Vector3(0, 0, 7), plane_visual, grey)
	_part(_box(Vector3(0.2, 2.5, 2)), Vector3(0, 1.6, 6), plane_visual, grey)

func _toggle(id: int, on: bool) -> void:
	if id == 0 and sea and sea.material_override:
		mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
		sea.material_override.set_shader_parameter("reflect_amount", 1.0 if on else 0.0)
	elif id == 1:
		env.fog_sun_scatter = 0.6 if on else 0.0

func _enter_menu() -> void:
	state = GameState.MENU
	menu_time = 0.0
	plane_visual.visible = true
	_reset_plane(Vector3(0, 560, 0), 0.72, 145.0)
	hud.set_game_state(state, wave, _remaining_targets(), targets_total, kills, score)

func _start_game() -> void:
	plane_visual.visible = true
	_reset_plane(Vector3(0, 520, 0), 0.70, 140.0)
	if state == GameState.MENU:
		kills = 0
		score = 0
		_setup_wave(1, true)
	state = GameState.PLAYING
	ammo = MAX_AMMO
	cooldown = 0.0
	reload = 0.0
	shake = 0.0
	_select_best_target()
	hud.set_game_state(state, wave, _remaining_targets(), targets_total, kills, score)

func _pause_game() -> void:
	if state == GameState.PLAYING:
		state = GameState.PAUSED
		hud.set_game_state(state, wave, _remaining_targets(), targets_total, kills, score)

func _resume_game() -> void:
	if state == GameState.PAUSED:
		state = GameState.PLAYING
		hud.set_game_state(state, wave, _remaining_targets(), targets_total, kills, score)

func _restart_game() -> void:
	kills = 0
	score = 0
	plane_visual.visible = true
	_reset_plane(Vector3(0, 520, 0), 0.70, 140.0)
	_setup_wave(1, true)
	state = GameState.PLAYING
	ammo = MAX_AMMO
	cooldown = 0.0
	reload = 0.0
	shake = 0.0
	_select_best_target()
	hud.set_game_state(state, wave, _remaining_targets(), targets_total, kills, score)

func _next_wave() -> void:
	_setup_wave(wave + 1, false)
	state = GameState.PLAYING
	plane_visual.visible = true
	_reset_plane(Vector3(plane.position.x, maxf(plane.position.y, 480.0), plane.position.z), 0.72, 150.0)
	ammo = MAX_AMMO
	cooldown = 0.0
	reload = 0.0
	_select_best_target()
	hud.set_game_state(state, wave, _remaining_targets(), targets_total, kills, score)

func _return_to_menu() -> void:
	_setup_wave(1, true)
	_enter_menu()

func _reset_plane(pos: Vector3, thr: float, spd: float) -> void:
	plane.position = pos
	plane.basis = Basis.IDENTITY
	throttle = thr
	vel = Vector3(0, 0, -spd)
	_stream(25)
	for r in ribbons:
		r[0].clear_trail()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE or e.keycode == KEY_P:
			if state == GameState.PLAYING:
				_pause_game()
			elif state == GameState.PAUSED:
				_resume_game()
		elif e.keycode == KEY_T or e.keycode == KEY_TAB:
			if state == GameState.PLAYING:
				_cycle_lock()
		elif e.keycode == KEY_R:
			if state == GameState.PLAYING or state == GameState.CRASHED:
				_restart_game()

func _physics_process(delta: float) -> void:
	if state == GameState.PAUSED:
		return

	shake = maxf(shake - delta * 2.6, 0.0)

	if state == GameState.MENU:
		_tick_autopilot(delta, true)
	elif state == GameState.VICTORY:
		_tick_autopilot(delta, false)
	elif state == GameState.CRASHED:
		_tick_crashed(delta)
	elif state == GameState.PLAYING:
		_tick_playing(delta)

	_stream(1)
	sea.position = Vector3(plane.position.x, SEA, plane.position.z)
	_mirror()

	var far: Vector3 = cam.position + sun.basis.z * 1000.0
	var uv: Vector2 = cam.unproject_position(far) / get_viewport().get_visible_rect().size
	hud.set_sun(uv, not cam.is_position_behind(far))

func _tick_autopilot(delta: float, is_menu: bool) -> void:
	menu_time += delta
	var fwd := -plane.basis.z
	var bank_target := sin(menu_time * 0.25) * 0.28
	var yaw_rate := -bank_target * 0.35
	plane.rotate_y(yaw_rate * delta)
	plane.position += (-plane.basis.z * 135.0) * delta
	plane.position.y = lerpf(plane.position.y, 560.0 + sin(menu_time * 0.4) * 18.0, delta)
	vel = -plane.basis.z * 135.0
	throttle = 0.68 + 0.16 * sin(menu_time * 0.55)
	_update_effects(false, delta)

	var orbit_ang := menu_time * 0.22 + 0.55
	var offset_local := Vector3(sin(orbit_ang) * 24.0, 5.5 + sin(menu_time * 0.5) * 1.6, cos(orbit_ang) * 26.0 + 6.0)
	if not is_menu:
		offset_local = Vector3(12.0, 8.0, 34.0)
	var target_cam := plane.position + plane.basis * offset_local
	cam.position = cam.position.lerp(target_cam, 1.0 - exp(-4.0 * delta))
	cam.look_at(plane.position + fwd * 4.0, Vector3.UP)
	cam.fov = lerpf(cam.fov, 64.0 if is_menu else 72.0, 2.5 * delta)

func _tick_crashed(delta: float) -> void:
	menu_time += delta
	var angle := menu_time * 0.35
	var desired := plane.position + Vector3(sin(angle) * 58.0, 28.0, cos(angle) * 58.0)
	cam.position = cam.position.lerp(desired, 1.0 - exp(-2.5 * delta))
	cam.look_at(plane.position + Vector3(0, 6.0, 0), Vector3.UP)
	_update_effects(false, delta)

func _tick_playing(delta: float) -> void:
	var i: Dictionary = hud.read_input()
	throttle = clampf(throttle + i.throttle * 0.65 * delta, 0.10, 1.0)
	var speed := vel.length()
	var fwd := -plane.basis.z
	var authority := clampf(speed / 95.0, 0.25, 1.0)
	var aoa := fwd.angle_to(vel.normalized()) if speed > 0.1 else 0.0
	var stalled := speed < 58.0 or aoa > 0.48

	plane.rotate_object_local(Vector3.RIGHT, i.pitch * 1.15 * authority * delta)
	plane.rotate_object_local(Vector3.BACK, -i.roll * 2.35 * authority * delta)
	plane.rotate_object_local(Vector3.UP, -i.yaw * 0.58 * authority * delta)
	# Banking induces smooth coordinated turn
	plane.rotate_y(plane.basis.x.y * 0.58 * authority * delta)

	var lift := clampf(speed / 88.0, 0.0, 1.0) * (0.35 if stalled else 1.0)
	vel = vel.lerp(fwd * speed, clampf(2.1 * lift * delta, 0.0, 1.0))
	var boosting: bool = bool(i.boost)
	var thrust: float = throttle * 44.0 * (1.85 if boosting else 1.0)
	vel += (fwd * thrust + Vector3.DOWN * 9.8 * (1.0 - lift) + Vector3.DOWN * fwd.y * 9.8) * delta
	vel -= vel * vel.length() * 0.00060 * delta
	if stalled and fwd.y > -0.7:
		plane.rotate(fwd.cross(Vector3.DOWN).normalized(), 0.55 * delta)

	plane.position += vel * delta
	plane.basis = plane.basis.orthonormalized()

	var ground_y := _surface(plane.position.x, plane.position.z)
	var agl := maxf(plane.position.y - ground_y, 0.0)
	var pull_up := agl < 75.0 and fwd.y < -0.15

	if plane.position.y < ground_y + 3.5:
		_trigger_crash()
		return

	_update_effects(boosting, delta)
	_ensure_valid_lock()
	_weapons(bool(i.fire), delta)

	var target_cam: Vector3 = plane.position - fwd * (32.0 if boosting else 29.0) + plane.basis.y * 7.8
	var offset := cam.position - (plane.position - vel * delta)
	cam.position = plane.position + offset.lerp(target_cam - plane.position, 1.0 - exp(-6.5 * delta))
	if shake > 0.001:
		cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * 1.4
	cam.look_at(plane.position + fwd * 22.0, plane.basis.y)
	var target_fov := lerpf(68.0, 86.0, clampf(speed_ratio * 0.6 + (0.35 if boosting else 0.0), 0.0, 1.0))
	cam.fov = lerpf(cam.fov, target_fov, 3.5 * delta)

	var vp_size := get_viewport().get_visible_rect().size
	var markers: Array = _build_target_markers(vp_size)
	var blips: Array = _build_radar_blips()
	hud.show_data(
		speed * 3.6,
		plane.position.y,
		agl,
		plane.basis,
		throttle,
		boosting,
		stalled,
		pull_up,
		markers,
		blips,
		_remaining_targets(),
		targets_total,
		wave,
		score,
		kills
	)

func _trigger_crash() -> void:
	state = GameState.CRASHED
	menu_time = 0.0
	shake = 1.6
	plane_visual.visible = false
	explode(plane.position, null, true)
	hud.set_game_state(state, wave, _remaining_targets(), targets_total, kills, score)

func _init_terrain() -> void:
	noise.frequency = 0.0006
	noise.fractal_octaves = 4
	land.vertex_color_use_as_albedo = true
	land.vertex_color_is_srgb = true
	land.roughness = 0.85
	var grain := NoiseTexture2D.new()
	var gn := FastNoiseLite.new()
	gn.frequency = 0.03
	grain.noise = gn
	grain.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.65, 0.65, 0.65))
	ramp.set_color(1, Color.WHITE)
	grain.color_ramp = ramp
	land.albedo_texture = grain
	var bump := FastNoiseLite.new()
	var tex := NoiseTexture2D.new()
	tex.noise = bump
	tex.seamless = true
	tex.as_normal_map = true
	land.normal_enabled = true
	land.normal_texture = tex
	land.uv1_triplanar = true
	land.uv1_world_triplanar = true
	land.uv1_scale = Vector3.ONE * 0.01

func _height(x: float, z: float) -> float:
	var v := noise.get_noise_2d(x, z) + 0.12
	return pow(maxf(v, 0.0), 2.0) * 650.0 + minf(v, 0.0) * 250.0 + 8.0

func _stream(budget: int) -> void:
	var here := Vector2i(floori(plane.position.x / CHUNK), floori(plane.position.z / CHUNK))
	for k in chunks.keys():
		if absi(k.x - here.x) > 2 or absi(k.y - here.y) > 2:
			chunks[k].queue_free()
			chunks.erase(k)
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var k := here + Vector2i(dx, dz)
			if budget > 0 and not chunks.has(k):
				chunks[k] = _chunk(k)
				budget -= 1

func _chunk(k: Vector2i) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := CHUNK / CELLS
	for z in CELLS + 1:
		for x in CELLS + 1:
			var p := Vector2(k.x * CHUNK + x * step, k.y * CHUNK + z * step)
			var h := _height(p.x, p.y)
			var c := Color(0.76, 0.66, 0.44).lerp(Color(0.25, 0.33, 0.13), smoothstep(10.0, 25.0, h))
			c = c.lerp(Color(0.45, 0.35, 0.26), smoothstep(40.0, 160.0, h))
			var around := (_height(p.x + 90, p.y) + _height(p.x - 90, p.y) + _height(p.x, p.y + 90) + _height(p.x, p.y - 90)) / 4.0
			var ao := clampf(1.0 - (around - h) * 0.03, 0.45, 1.0)
			c = c.lerp(Color(0.92, 0.9, 0.88), smoothstep(230.0, 300.0, h))
			st.set_color(Color(c.r * ao, c.g * ao, c.b * ao))
			st.add_vertex(Vector3(p.x, h, p.y))
	var n := CELLS + 1
	for z in CELLS:
		for x in CELLS:
			var a := z * n + x
			for idx in [a, a + 1, a + n, a + 1, a + n + 1, a + n]:
				st.add_index(idx)
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = land
	add_child(m)
	return m

func _effects() -> void:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.add_point(0.45, Color(1.0, 1.0, 1.0, 0.55))
	g.set_color(1, Color(1, 1, 1, 0))
	puff.gradient = g
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(0.5, 0.0)

	# Exact F-22 nozzle exit centers extracted from f22.glb paddles (Object_43 & Object_106)
	var nozzle_positions := [Vector3(-0.63, 0.60, 6.55), Vector3(0.63, 0.60, 6.55)]
	for idx in nozzle_positions.size():
		var nozzle: Vector3 = nozzle_positions[idx]
		var phase_offset := float(idx) * 2.1

		# Outer soft amber-blue plume + inner blue-white Mach diamond core
		var configs := [
			{"r": 0.44, "len": 1.0, "sx": 1.06, "sz": 0.72, "core": Color(0.56, 0.74, 1.0), "outer": Color(1.0, 0.36, 0.05), "is_core": 0.0},
			{"r": 0.25, "len": 0.72, "sx": 0.90, "sz": 0.62, "core": Color(0.80, 0.93, 1.0), "outer": Color(0.42, 0.66, 1.0), "is_core": 1.0},
		]
		for cfg in configs:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.03
			cyl.bottom_radius = cfg.r
			cyl.height = 1.0
			cyl.radial_segments = 18
			cyl.rings = 6
			cyl.cap_top = false
			cyl.cap_bottom = false
			var sm := ShaderMaterial.new()
			sm.shader = AfterburnerShader
			sm.set_shader_parameter("core_color", cfg.core)
			sm.set_shader_parameter("outer_color", cfg.outer)
			sm.set_shader_parameter("is_core", cfg.is_core)
			sm.set_shader_parameter("phase", phase_offset)
			var mi := MeshInstance3D.new()
			mi.mesh = cyl
			mi.material_override = sm
			mi.rotation.x = PI / 2.0
			mi.position = nozzle + Vector3(0, 0, 1.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			plane_visual.add_child(mi)
			flames.append({
				"mesh": mi,
				"mat": sm,
				"nozzle": nozzle,
				"base_len": cfg.len,
				"base_sx": cfg.sx,
				"base_sz": cfg.sz,
				"is_core": cfg.is_core,
			})

		# Soft glowing ember/plasma disc nested inside nozzle opening (smooth from dead-behind!)
		var q := QuadMesh.new()
		q.size = Vector2(0.88, 0.66)
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		gm.cull_mode = BaseMaterial3D.CULL_DISABLED
		gm.albedo_texture = puff
		gm.albedo_color = Color(0.95, 0.72, 0.45, 0.85)
		var disc := MeshInstance3D.new()
		disc.mesh = q
		disc.material_override = gm
		disc.position = nozzle + Vector3(0, 0, 0.08)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plane_visual.add_child(disc)
		nozzle_glows.append([disc, gm])

		_ribbon(nozzle + Vector3(0, 0, 3.6), 0.42, Color(0.42, 0.40, 0.38, 0.16))

	# Dynamic shadow-free exhaust bounce light on tail stabilizers
	engine_light.position = Vector3(0, 0.60, 7.6)
	engine_light.omni_range = 15.0
	engine_light.light_color = Color(1.0, 0.56, 0.28)
	engine_light.light_energy = 0.8
	plane_visual.add_child(engine_light)

	for wx in [-6.6, 6.6]:
		_ribbon(Vector3(wx, 0.55, 3.5), 0.16, Color(0.95, 0.97, 1.0, 0.32))

func _ribbon(offset: Vector3, width: float, c: Color) -> void:
	var r := Trail.new()
	r.width = width
	r.color = c
	r.length = 24
	add_child(r)
	ribbons.append([r, offset])

func _update_effects(boost: bool, delta: float) -> void:
	var spd := vel.length()
	speed_ratio = clampf(spd / 220.0, 0.0, 1.65)
	var target_burn := throttle * (1.72 if boost else 1.0)
	burn = lerpf(burn, target_burn, 1.0 - exp(-6.0 * delta))
	var boost_mix := clampf((burn - 0.85) / 0.85, 0.0, 1.0)

	for f in flames:
		# Flame reacts smoothly to BOTH thrust/boost AND aircraft speed
		var ln: float = (0.55 + burn * 3.8 + speed_ratio * 1.15) * f.base_len
		var width_mul := lerpf(0.76, 1.18, clampf(burn / 1.6, 0.0, 1.0)) * lerpf(0.94, 1.06, boost_mix)
		var mi: MeshInstance3D = f.mesh
		mi.scale = Vector3(f.base_sx * width_mul, ln, f.base_sz * width_mul)
		mi.position = f.nozzle + Vector3(0, 0, ln * 0.5)
		var sm: ShaderMaterial = f.mat
		sm.set_shader_parameter("power", clampf(0.28 + burn * 0.95 + speed_ratio * 0.22, 0.25, 2.2))
		sm.set_shader_parameter("speed_ratio", speed_ratio)
		sm.set_shader_parameter("boost_mix", boost_mix)

	for ng in nozzle_glows:
		var gm: StandardMaterial3D = ng[1]
		var col := Color(1.0, 0.54, 0.22).lerp(Color(0.72, 0.88, 1.0), boost_mix * 0.65)
		gm.albedo_color = Color(col.r, col.g, col.b, clampf(0.35 + burn * 0.45, 0.3, 1.0))
		var s := lerpf(0.75, 1.25, clampf(burn / 1.6, 0.0, 1.0))
		ng[0].scale = Vector3(s, s, 1.0)

	engine_light.light_color = Color(1.0, 0.55, 0.22).lerp(Color(0.55, 0.78, 1.0), boost_mix * 0.55)
	engine_light.light_energy = 0.35 + burn * 1.45 + speed_ratio * 0.35

	for r in ribbons:
		r[0].push(plane.transform * r[1])

func _weapons(fire: bool, delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if ammo < MAX_AMMO:
		reload += delta
		if reload >= RELOAD_TIME:
			ammo += 1
			reload = 0.0
	else:
		reload = 0.0

	if fire and ammo > 0 and cooldown == 0.0:
		fire_missile()

	hud.set_weapon(ammo, MAX_AMMO, cooldown, FIRE_COOLDOWN, reload / RELOAD_TIME if ammo < MAX_AMMO else 0.0)

func fire_missile() -> Node3D:
	if ammo <= 0 or cooldown > 0.0:
		return null
	ammo -= 1
	cooldown = FIRE_COOLDOWN
	wing = -wing
	var m: Node3D = Missile.instantiate()
	m.height_fn = _surface
	m.target = locked_target if is_instance_valid(locked_target) and locked_target.is_in_group("targets") else null
	m.vel = vel - plane.basis.z * 95.0
	m.transform = plane.transform.translated_local(Vector3(3.6 * wing, -1.25, -0.8))
	add_child(m)
	shake = maxf(shake, 0.28)
	return m

func _clear_targets() -> void:
	for t in active_targets:
		if is_instance_valid(t):
			t.queue_free()
	active_targets.clear()
	locked_target = null
	for c in craters:
		if is_instance_valid(c):
			c.queue_free()
	craters.clear()

func _setup_wave(wave_num: int, clear_old: bool) -> void:
	wave = wave_num
	if clear_old:
		_clear_targets()
	else:
		active_targets = active_targets.filter(func(t): return is_instance_valid(t) and t.is_in_group("targets"))
	targets_total = mini(8 + (wave - 1) * 2, 16)
	for i in targets_total:
		var kind := i % 3
		_spawn_target(kind)
	_select_best_target()

func _spawn_target(kind_id: int) -> Node3D:
	var fwd := -plane.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3(0, 0, -1)
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()

	var x := plane.position.x
	var z := plane.position.z
	var found := false
	for attempt in 40:
		var dist := randf_range(750.0, 2250.0)
		var spread := randf_range(-950.0, 950.0)
		var pos := plane.position + fwd * dist + right * spread
		if _height(pos.x, pos.z) > SEA + 6.0:
			x = pos.x
			z = pos.z
			found = true
			break
	if not found:
		var fallback := plane.position + fwd * randf_range(900.0, 2000.0) + right * randf_range(-800.0, 800.0)
		x = fallback.x
		z = fallback.z

	var t: Node3D = GroundTarget.new()
	add_child(t)
	t.setup(kind_id, puff)
	t.position = Vector3(x, _surface(x, z), z)
	t.rotation.y = randf() * TAU
	active_targets.append(t)
	return t

func _remaining_targets() -> int:
	var count := 0
	for t in get_tree().get_nodes_in_group("targets"):
		if is_instance_valid(t):
			count += 1
	return count

func _select_best_target() -> void:
	var best: Node3D = null
	var best_score := 99999.0
	var fwd := -plane.basis.z
	for t in get_tree().get_nodes_in_group("targets"):
		if not is_instance_valid(t):
			continue
		var tgt := t as Node3D
		if tgt == null:
			continue
		var to_t: Vector3 = tgt.global_position - plane.position
		var dist: float = to_t.length()
		var ang: float = fwd.angle_to(to_t)
		var metric: float = ang * 1800.0 + dist * 0.25
		if metric < best_score:
			best_score = metric
			best = tgt
	locked_target = best

func _ensure_valid_lock() -> void:
	if not is_instance_valid(locked_target) or not locked_target.is_in_group("targets"):
		_select_best_target()

func _cycle_lock() -> void:
	var valid: Array[Node3D] = []
	for t in get_tree().get_nodes_in_group("targets"):
		if is_instance_valid(t) and t is Node3D:
			valid.append(t as Node3D)
	if valid.is_empty():
		locked_target = null
		return
	valid.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(plane.position) < b.global_position.distance_squared_to(plane.position)
	)
	var idx := valid.find(locked_target)
	locked_target = valid[(idx + 1) % valid.size()]

func _build_target_markers(vp_size: Vector2) -> Array:
	var list: Array = []
	for t in get_tree().get_nodes_in_group("targets"):
		if not is_instance_valid(t):
			continue
		var tgt := t as Node3D
		if tgt == null:
			continue
		var aim_pos: Vector3 = tgt.global_position + Vector3(0, 7.0, 0)
		var behind := cam.is_position_behind(aim_pos)
		var screen_pos := cam.unproject_position(aim_pos)
		var on_screen := (not behind) and Rect2(Vector2.ZERO, vp_size).has_point(screen_pos)
		var dist: float = plane.position.distance_to(tgt.global_position)
		list.append({
			"pos": screen_pos,
			"behind": behind,
			"on_screen": on_screen,
			"dist": dist,
			"label": tgt.label if "label" in tgt else "TGT",
			"hp": tgt.hp if "hp" in tgt else 1,
			"max_hp": tgt.max_hp if "max_hp" in tgt else 1,
			"locked": tgt == locked_target,
		})
	return list

func _build_radar_blips() -> Array:
	var blips: Array = []
	var fwd := -plane.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3(0, 0, -1)
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	for t in get_tree().get_nodes_in_group("targets"):
		if not is_instance_valid(t):
			continue
		var tgt := t as Node3D
		if tgt == null:
			continue
		var rel: Vector3 = tgt.global_position - plane.position
		rel.y = 0.0
		var rx: float = rel.dot(right) / RADAR_RANGE
		var rz: float = rel.dot(fwd) / RADAR_RANGE
		var v := Vector2(rx, -rz)
		var clamped := v.length() > 1.0
		if clamped:
			v = v.normalized()
		blips.append({"pos": v, "locked": tgt == locked_target, "edge": clamped})
	return blips

func explode(at: Vector3, direct_target: Node3D = null, is_crash := false) -> void:
	if not is_crash:
		var damaged_set := {}
		if is_instance_valid(direct_target) and direct_target.is_in_group("targets"):
			damaged_set[direct_target] = true
			_damage_target(direct_target)
		for t in get_tree().get_nodes_in_group("targets"):
			if not is_instance_valid(t) or damaged_set.has(t):
				continue
			if (t.global_position + Vector3(0, 5.0, 0)).distance_to(at) < 30.0:
				_damage_target(t)

	# Distance-based camera shake
	var cam_dist := cam.global_position.distance_to(at)
	if cam_dist < 400.0:
		shake = maxf(shake, clampf(1.0 - cam_dist / 400.0, 0.15, 0.9))

	# 1. Fireball + dark smoke cloud particles (soft radial puff texture)
	var q := QuadMesh.new()
	q.size = Vector2(11, 11)
	var m := _mat(Color.WHITE)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = puff
	q.material = m
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.92, 0.45, 1.0))
	ramp.add_point(0.28, Color(1.0, 0.34, 0.06, 0.92))
	ramp.add_point(0.62, Color(0.22, 0.18, 0.16, 0.72))
	ramp.set_color(1, Color(0.10, 0.09, 0.09, 0.0))
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	var pm := ParticleProcessMaterial.new()
	pm.spread = 180.0
	pm.gravity = Vector3(0, 6.5, 0)
	pm.initial_velocity_min = 10.0
	pm.initial_velocity_max = 46.0
	pm.scale_min = 0.7
	pm.scale_max = 2.6
	pm.color_ramp = tex
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.position = at
	p.one_shot = true
	p.explosiveness = 0.96
	p.amount = 90 if not is_crash else 110
	p.lifetime = 1.6
	p.visibility_aabb = AABB(Vector3(-90, -90, -90), Vector3(180, 180, 180))
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.2).timeout.connect(p.queue_free)

	# 2. Expanding additive shockwave ring
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 2.2
	ring_mesh.outer_radius = 3.2
	ring_mesh.rings = 16
	ring_mesh.ring_segments = 8
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ring_mat.albedo_color = Color(1.0, 0.65, 0.28, 0.85)
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.material_override = ring_mat
	ring.position = at + Vector3(0, 1.5, 0)
	ring.scale = Vector3(1.0, 0.35, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(14.0, 1.4, 14.0), 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.55)
	tw.chain().tween_callback(ring.queue_free)

	# 3. Brief flash light
	var flash := OmniLight3D.new()
	flash.position = at + Vector3(0, 6.0, 0)
	flash.light_color = Color(1.0, 0.62, 0.24)
	flash.light_energy = 7.0
	flash.omni_range = 85.0
	add_child(flash)
	var fl_tw := create_tween()
	fl_tw.tween_property(flash, "light_energy", 0.0, 0.28)
	fl_tw.chain().tween_callback(flash.queue_free)

	# 4. Scorched ground crater mark when near surface
	var ground_h := _surface(at.x, at.z)
	if absf(at.y - ground_h) < 18.0 and not is_crash:
		var cm := CylinderMesh.new()
		cm.top_radius = 12.0
		cm.bottom_radius = 12.0
		cm.height = 0.25
		cm.radial_segments = 14
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.08, 0.07, 0.06, 0.72)
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cmat.roughness = 1.0
		var crater := MeshInstance3D.new()
		crater.mesh = cm
		crater.material_override = cmat
		crater.position = Vector3(at.x, ground_h + 0.18, at.z)
		crater.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(crater)
		craters.append(crater)
		get_tree().create_timer(16.0).timeout.connect(func():
			if is_instance_valid(crater):
				crater.queue_free()
		)

func _damage_target(t: Node3D) -> void:
	if not t.has_method("take_damage"):
		return
	var destroyed: bool = t.take_damage(1)
	if destroyed:
		kills += 1
		score += t.score_value if "score_value" in t else 150
		if t == locked_target:
			locked_target = null
		var rem := _remaining_targets()
		if rem == 0 and state == GameState.PLAYING:
			state = GameState.VICTORY
			menu_time = 0.0
		hud.set_game_state(state, wave, rem, targets_total, kills, score)
	else:
		score += 50

func _surface(x: float, z: float) -> float:
	return maxf(_height(x, z), SEA)

func _init_sea() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(16000, 16000)
	sea = _part(pm, Vector3(0, SEA, 0), self, Color.WHITE)
	var wave := NoiseTexture2D.new()
	wave.noise = FastNoiseLite.new()
	wave.seamless = true
	wave.as_normal_map = true
	var m := ShaderMaterial.new()
	m.shader = load("res://water.gdshader")
	m.set_shader_parameter("waves", wave)
	sea.material_override = m
	sea.layers = 2
	mirror.size = Vector2i(640, 360)
	add_child(mirror)
	mirror.add_child(mirror_cam)
	mirror_cam.cull_mask = 0xFFFFF & ~2
	mirror_cam.far = 8500.0
	m.set_shader_parameter("mirror", mirror.get_texture())

func _mirror() -> void:
	var flip := Basis.from_scale(Vector3(1, -1, 1))
	var b := cam.global_basis
	var p := cam.global_position
	p.y = 2.0 * SEA - p.y
	mirror_cam.global_transform = Transform3D(Basis(flip * b.x, -(flip * b.y), flip * b.z), p)
	mirror_cam.fov = cam.fov

func _polish(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh:
			continue
		for s in mi.mesh.get_surface_count():
			var m = mi.get_active_material(s)
			if m is StandardMaterial3D:
				m.roughness = clampf(m.roughness, 0.25, 0.55)

func get_engine_state() -> Dictionary:
	var primary: Dictionary = flames[0] if not flames.is_empty() else {}
	return {
		"burn": burn,
		"speed_ratio": speed_ratio,
		"flame_length": primary.mesh.scale.y if not primary.is_empty() else 0.0,
		"light_energy": engine_light.light_energy,
	}
