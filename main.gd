extends Node3D

@onready var hud = $HUD
var plane := Node3D.new()
var cam := Camera3D.new()
var probe := ReflectionProbe.new()
var env := Environment.new()
var noise := FastNoiseLite.new()
var land := StandardMaterial3D.new()
var sea: MeshInstance3D
var water_mat := ShaderMaterial.new()
var wtime := 0.0
const Water = preload("res://water_fx.gd")
var mirror := SubViewport.new()
var mirror_cam := Camera3D.new()
const SEA := 6.0
var chunks := {}  # Vector2i -> MeshInstance3D
const CHUNK := 1600.0
const CELLS := 56
var maps := {}  # خرائط ضجيج مشتركة
var sun := DirectionalLight3D.new()
const Trail = preload("res://trail.gd")
const Missile = preload("res://missile.tscn")
var flames: Array = []  # [MeshInstance3D, nozzle, base_length]
var ribbons: Array = []  # [trail, local_offset]
var burn := 0.0
var rates := Vector3.ZERO
var gload := 1.0
var cockpit := false
var missions = preload("res://missions.gd").new()
var cockpit_node: Node3D
var easy := true
const World = preload("res://world.gd")
var sfx = preload("res://sfx.gd").new()
var puff := GradientTexture2D.new()
var combat = preload("res://combat.gd").new()
var menu = preload("res://pause.gd").new()
var ammo := 8
var cooldown := 0.0
var reload := 0.0
var wing := 1.0
var vel := Vector3(0, 0, -120)
var throttle := 0.6

func _ready() -> void:
	_world()
	add_child(plane)
	_effects()
	add_child(cam)
	cam.near = 2.0  # يمنع ارتعاش الماء مع الأرض
	cam.far = 8000.0
	cam.current = true
	_reset()
	hud.toggled.connect(_toggle)
	add_child(menu)
	add_child(sfx)
	easy = combat.L.read("easy", true)
	World.airfield(self)
	hud.states = [combat.L.read("water_fx", true), combat.L.read("rays", true), combat.L.read("blur2", false)]
	_toggle(0, hud.states[0])
	_toggle(1, hud.states[1])
	sun.shadow_enabled = combat.L.read("shadows2", false)
	add_child(combat)
	combat.setup(self)
	add_child(missions)
	missions.setup(self)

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

func _low_poly() -> void:
	var grey := Color(0.4, 0.43, 0.47)
	_part(_box(Vector3(2, 1.2, 14)), Vector3.ZERO, plane, grey)
	_part(_box(Vector3(13, 0.2, 3)), Vector3(0, 0, 2), plane, grey)
	_part(_box(Vector3(6, 0.2, 2)), Vector3(0, 0, 7), plane, grey)
	_part(_box(Vector3(0.2, 2.5, 2)), Vector3(0, 1.6, 6), plane, grey)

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
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.9
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_density = 0.00005
	env.fog_light_color = Color(0.62, 0.72, 0.86)
	env.fog_sky_affect = 0.15
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.rotation_degrees = Vector3(-38, 150, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.4
	sun.directional_shadow_max_distance = 250.0
	add_child(sun)
	_init_terrain()
	_init_sea()
	probe.size = Vector3(60, 40, 60)
	probe.visible = false
	plane.add_child(probe)

func _toggle(id: int, on: bool) -> void:
	if id == 0:
		water_mat.set_shader_parameter("reflect_amount", 1.0 if on else 0.0)

func _reset() -> void:
	plane.position = Vector3(0, 650, 0)
	plane.basis = Basis.IDENTITY
	vel = Vector3(0, 0, -120)
	_stream(25)
	for r in ribbons:
		r[0].pts.clear()

func _physics_process(delta: float) -> void:
	var i: Dictionary = hud.read_input()
	# طفو السفن بنفس معادلة الموج
	wtime += delta
	water_mat.set_shader_parameter("t", wtime)
	for boat in get_tree().get_nodes_in_group("floating"):
		var x: float = boat.position.x
		var z: float = boat.position.z
		boat.position.y = SEA + 5.0 + Water.height(x, z, wtime)
		boat.rotation.x = clampf((Water.height(x, z - 30.0, wtime) - Water.height(x, z + 30.0, wtime)) / 60.0, -0.03, 0.03)
	var agility: float = combat.stats[2] / 88.0 * combat.sens
	i.pitch *= agility
	i.roll *= agility
	throttle = clampf(throttle + i.throttle * 0.6 * delta, 0.0, 1.0)
	var speed := vel.length()
	var fwd := -plane.basis.z
	var stalled := false
	if easy:
		# تحكم سهل: اسحب نحو الاتجاه الذي تريده، واترك العصا ليستوي الطيران
		var x: float = clampf(i.roll + i.yaw, -1.0, 1.0)
		var climb: float = clampf(i.throttle - i.pitch, -1.0, 1.0)
		if plane.position.y - _surface(plane.position.x, plane.position.z) < 110.0:
			climb = maxf(climb, 0.6)  # مساعد تفادي الارتطام
		var e := plane.basis.get_euler()
		var k := 1.0 - exp(-4.0 * delta)
		var tilt := lerpf(e.x, climb * 0.6, k)
		var turn := e.y - x * 0.9 * delta
		plane.basis = Basis.from_euler(Vector3(tilt, turn, lerpf(e.z, -x * 0.9, k)))
		speed = lerpf(speed, 230.0 if i.boost else 125.0, 1.0 - exp(-delta))
		vel = -plane.basis.z * speed
		throttle = 1.0 if i.boost else 0.6
		gload = 1.0
		hud.flight = {"g": gload, "aoa": 0.0, "mach": speed / 340.0}
	else:
		# ديناميكا هوائية: زاوية هجوم، رفع، سحب، كثافة الهواء
		var local := plane.basis.inverse() * vel
		var aoa := atan2(-local.y, -local.z)
		var rho := exp(-maxf(plane.position.y, 0.0) / 8500.0)
		var q := rho * speed * speed
		var cl := clampf(aoa * 4.5, -1.2, 1.6)
		if absf(aoa) > 0.4:
			cl *= 0.5
		stalled = speed < 60.0 or absf(aoa) > 0.4
		var lift := clampf(0.0021 * q * cl, -30.0, 88.0)  # محدد 9G
		var vdir := vel / maxf(speed, 1.0)
		var authority := clampf(speed / 110.0, 0.2, 1.0)
		var stick: float = i.pitch
		if stick > 0.0 and aoa > 0.36:
			stick = 0.0
		# ضبط تلقائي يحافظ على مسار الطيران عند ترك العصا
		var trim := clampf(9.8 * plane.basis.y.y / maxf(0.0021 * q * 4.5, 1.0), -0.1, 0.25)
		var wanted := Vector3(stick * 1.1 + (trim - aoa) * 2.5 * (1.0 - absf(stick)), -i.yaw * 0.4, -i.roll * 2.8) * authority
		rates = rates.lerp(wanted, 1.0 - exp(-6.0 * delta))
		plane.rotate_object_local(Vector3.RIGHT, rates.x * delta)
		plane.rotate_object_local(Vector3.UP, rates.y * delta)
		plane.rotate_object_local(Vector3.BACK, rates.z * delta)
		var thrust: float = throttle * 28.0 * (1.5 if i.boost else 1.0) * sqrt(rho) * combat.stats[0] / 82.0
		var drag := q * (0.00045 + 0.0009 * cl * cl)
		var lift_dir := plane.basis.x.cross(vdir).normalized()
		vel += (-plane.basis.z * thrust + lift_dir * lift - vdir * drag + Vector3.DOWN * 9.8) * delta
		vel -= plane.basis.x * vel.dot(plane.basis.x) * minf(1.0, 2.0 * delta)
		var axis := (-plane.basis.z).cross(Vector3.DOWN)
		if speed < 60.0 and axis.length() > 0.1:
			plane.rotate(axis.normalized(), 0.6 * delta)
		gload = lift / 9.8
		hud.flight = {"g": gload, "aoa": rad_to_deg(aoa), "mach": speed / 340.0}
	plane.position += vel * delta
	plane.basis = plane.basis.orthonormalized()
	if plane.position.y < _surface(plane.position.x, plane.position.z) + 3.0:
		menu.open("CRASHED", false)
	_stream(1)
	sea.position = Vector3(plane.position.x, SEA - 2.5, plane.position.z)  # البحر البعيد
	_update_effects(i.boost, delta)
	combat.tick(i, delta)
	missions.tick(delta)
	var target: Vector3 = plane.position - fwd * 30.0 + plane.basis.y * 8.0
	# المسافة تُحسب نسبةً للطائرة حتى لا تتأخر الكاميرا عند السرعة
	var offset := cam.position - (plane.position - vel * delta)
	cam.position = plane.position + offset.lerp(target - plane.position, 1.0 - exp(-6.0 * delta))
	cam.look_at(plane.position + fwd * 20.0, plane.basis.y)
	if cockpit:
		cam.position = plane.position - plane.basis.z * 4.0 + plane.basis.y * 1.8
		cam.basis = plane.basis
	combat.model.visible = not cockpit
	if cockpit_node == null:
		_build_cockpit()
	cockpit_node.visible = cockpit
	# اهتزاز الكاميرا عند السرعة العالية
	var shake := 0.06 if i.boost else 0.0
	cam.h_offset = randf_range(-shake, shake)
	cam.v_offset = randf_range(-shake, shake)
	sfx.update(throttle, i.boost, combat.warned)
	cam.fov = lerpf(cam.fov, 85.0 if i.boost else 70.0, 3.0 * delta)
	var far: Vector3 = cam.position + sun.basis.z * 1000.0
	var uv: Vector2 = cam.unproject_position(far) / get_viewport().get_visible_rect().size
	hud.set_sun(uv, not cam.is_position_behind(far))
	hud.show_data(speed * 3.6, plane.position.y, plane.basis, throttle, stalled)

func _init_terrain() -> void:
	noise.frequency = 0.0006
	noise.fractal_octaves = 4
	land.vertex_color_use_as_albedo = true
	land.vertex_color_is_srgb = true
	land.roughness = 1.0
	land.metallic_specular = 0.0
	# حبيبات للصخر والعشب تزيل المظهر الضبابي
	land.albedo_texture = _noise_map(0.03, false, 0.55)
	land.uv1_triplanar = true
	land.uv1_world_triplanar = true
	land.uv1_scale = Vector3.ONE / 220.0
	land.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

func _height(x: float, z: float) -> float:
	var v := noise.get_noise_2d(x, z) + 0.12
	var flat := smoothstep(150.0, 450.0, absf(x)) + smoothstep(850.0, 1200.0, absf(z))
	return lerpf(12.0, pow(maxf(v, 0.0), 2.0) * 650.0 + minf(v, 0.0) * 600.0 + 8.0, minf(flat, 1.0))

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
			var e := _height(p.x + step, p.y)
			var w := _height(p.x - step, p.y)
			var s := _height(p.x, p.y + step)
			var n2 := _height(p.x, p.y - step)
			var slope := Vector2(e - w, s - n2).length() / (2.0 * step)
			var c := Color(0.80, 0.72, 0.52).lerp(Color(0.30, 0.47, 0.20), smoothstep(10.0, 22.0, h))
			c = c.lerp(Color(0.50, 0.44, 0.36), maxf(smoothstep(0.45, 0.8, slope), smoothstep(170.0, 240.0, h)))
			c = c.lerp(Color(0.93, 0.94, 0.96), smoothstep(285.0, 310.0, h))
			var ao := clampf(1.0 - ((e + w + s + n2) / 4.0 - h) * 0.03, 0.6, 1.0)
			st.set_color(Color(c.r * ao, c.g * ao, c.b * ao))
			st.add_vertex(Vector3(p.x, h, p.y))
	var n := CELLS + 1
	for z in CELLS:
		for x in CELLS:
			var a := z * n + x
			for i in [a, a + 1, a + n, a + 1, a + n + 1, a + n]:
				st.add_index(i)
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = land
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # يمنع خطوط الظل المتحركة
	add_child(m)
	World.decorate(m, k, CHUNK, self)
	Water.add_to(m, k, CHUNK, self)
	return m

func _effects() -> void:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	puff.gradient = g
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(0.5, 0.0)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec3 tint : source_color;
uniform float power = 1.0;
varying float t;
void vertex() { t = VERTEX.y + 0.5; }
void fragment() {
	float soft = pow(abs(dot(normalize(NORMAL), VIEW)), 0.8);
	ALBEDO = mix(vec3(1.0, 0.95, 0.8), tint, smoothstep(0.0, 0.35, t));
	ALPHA = soft * pow(1.0 - clamp(t, 0.0, 1.0), 1.3) * power * 1.3 * (0.9 + 0.1 * sin(TIME * 60.0 + t * 20.0));
}"""
	for x in [-0.6, 0.6]:
		var nozzle := Vector3(x, 0.66, 6.9)
		for cfg in [[0.6, 1.0, Color(1.0, 0.3, 0.02)], [0.38, 0.55, Color(0.45, 0.65, 1.0)]]:
			var m := CylinderMesh.new()
			m.top_radius = 0.02
			m.bottom_radius = cfg[0]
			m.height = 1.0
			m.radial_segments = 12
			m.cap_top = false
			m.cap_bottom = false
			var mat := ShaderMaterial.new()
			mat.shader = sh
			mat.set_shader_parameter("tint", cfg[2])
			var mi := _part(m, nozzle, plane, Color.WHITE)
			mi.material_override = mat
			mi.rotation.x = PI / 2
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flames.append([mi, nozzle, cfg[1]])
		_ribbon(nozzle + Vector3(0, 0, 3), 0.5, Color(0.35, 0.32, 0.3, 0.22))
	for x in [-6.6, 6.6]:
		_ribbon(Vector3(x, 0.6, 3.5), 0.15, Color(1, 1, 1, 0.3))

func _ribbon(offset: Vector3, width: float, c: Color) -> void:
	var r := Trail.new()
	r.width = width
	r.color = c
	add_child(r)
	r.length = 22
	ribbons.append([r, offset])

func _update_effects(boost: bool, delta: float) -> void:
	burn = lerpf(burn, throttle * (1.6 if boost else 1.0), 1.0 - exp(-5.0 * delta))
	for f in flames:
		var ln: float = (0.4 + burn * 4.5) * f[2]
		f[0].scale = Vector3(1, ln, 1)
		f[0].position = f[1] + Vector3(0, 0, ln / 2.0)
		f[0].material_override.set_shader_parameter("power", clampf(0.15 + burn, 0.0, 1.3))
	for r in ribbons:
		# خطوط الأجنحة تظهر فقط في المناورات الحادة
		if absf(r[1].x) < 2.0 or absf(gload) > 3.0:
			r[0].push(plane.transform * r[1])
		else:
			r[0].pts.clear()
			r[0].mesh.clear_surfaces()

func explode(at: Vector3) -> void:
	if at.distance_to(plane.position) < 2500.0:
		sfx.play("boom")
	var q := QuadMesh.new()
	q.size = Vector2(9, 9)
	var m := _mat(Color.WHITE)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = puff
	q.material = m
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.8, 0.3))
	ramp.set_color(1, Color(0.15, 0.12, 0.1, 0.0))
	ramp.add_point(0.35, Color(1.0, 0.3, 0.05, 0.9))
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	var pm := ParticleProcessMaterial.new()
	pm.spread = 180.0
	pm.gravity = Vector3(0, 6, 0)
	pm.initial_velocity_min = 8.0
	pm.initial_velocity_max = 40.0
	pm.scale_min = 0.6
	pm.scale_max = 2.2
	pm.color_ramp = tex
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.position = at
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 80
	p.lifetime = 1.4
	p.visibility_aabb = AABB(Vector3(-80, -80, -80), Vector3(160, 160, 160))
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)

func _surface(x: float, z: float) -> float:
	return maxf(_height(x, z), SEA)

func _init_sea() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(16000, 16000)
	sea = _part(pm, Vector3(0, SEA, 0), self, Color.WHITE)
	water_mat.shader = load("res://water.gdshader")
	sea.material_override = water_mat
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.layers = 2  # لا يظهر الماء داخل انعكاسه
	mirror.size = Vector2i(64, 64)
	mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(mirror)
	mirror.add_child(mirror_cam)
	mirror_cam.cull_mask = 0xFFFFF & ~2
	mirror_cam.far = 8000.0

func _mirror() -> void:
	var flip := Basis.from_scale(Vector3(1, -1, 1))
	var b := cam.global_basis
	var p := cam.global_position
	p.y = 2.0 * SEA - p.y
	mirror_cam.global_transform = Transform3D(Basis(flip * b.x, -(flip * b.y), flip * b.z), p)
	mirror_cam.fov = cam.fov

func _polish(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m = mi.get_active_material(s)
			if m is StandardMaterial3D:
				m.roughness = clampf(m.roughness, 0.25, 0.55)

func _noise_map(freq: float, normal: bool, low := 0.0) -> NoiseTexture2D:
	var key := [freq, normal, low]
	if maps.has(key):
		return maps[key]
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.noise = n
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.as_normal_map = normal
	if low > 0.0:
		var ramp := Gradient.new()
		ramp.set_color(0, Color(low, low, low))
		ramp.set_color(1, Color.WHITE)
		tex.color_ramp = ramp
	maps[key] = tex
	return tex

func _pbr(m: StandardMaterial3D, scale: float) -> void:
	# خامة PBR إجرائية: لون وخشونة ونتوءات
	m.albedo_texture = _noise_map(0.03, false, 0.7)
	m.roughness = 0.9
	m.roughness_texture = _noise_map(0.05, false, 0.65)
	m.normal_enabled = true
	m.normal_texture = _noise_map(0.08, true)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale

func _build_cockpit() -> void:
	cockpit_node = Node3D.new()
	cam.add_child(cockpit_node)
	# إن أضفت cockpit.glb يُستخدم بدل القمرة البسيطة
	if ResourceLoader.exists("res://cockpit.glb"):
		cockpit_node.add_child(load("res://cockpit.glb").instantiate())
		return
	var dark := Color(0.07, 0.08, 0.09)
	_panel(Vector3(13, 1.4, 0.4), Vector3(0, -2.9, -4), 0.0, dark)
	_panel(Vector3(3.6, 0.9, 0.4), Vector3(0, -2.15, -4), 0.0, dark)
	for x in [-1.1, 0.0, 1.1]:
		_panel(Vector3(0.9, 0.6, 0.05), Vector3(x, -2.25, -3.75), 0.0, Color(0.05, 0.35, 0.2))
	for side in [-1.0, 1.0]:
		_panel(Vector3(0.28, 5.5, 0.2), Vector3(side * 5.2, -0.4, -4), side * 0.45, dark)
		_panel(Vector3(2.5, 0.35, 0.3), Vector3(side * 5.0, -2.1, -4), side * -0.2, dark)

func _panel(size: Vector3, pos: Vector3, tilt: float, c: Color) -> void:
	var p := _part(_box(size), pos, cockpit_node, c)
	p.rotation.z = tilt
	p.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
