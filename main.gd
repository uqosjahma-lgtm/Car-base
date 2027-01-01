extends Node3D

@onready var hud = $HUD
var plane := Node3D.new()
var cam := Camera3D.new()
var probe := ReflectionProbe.new()
var env := Environment.new()
var noise := FastNoiseLite.new()
var land := StandardMaterial3D.new()
var sea: MeshInstance3D
var mirror := SubViewport.new()
var mirror_cam := Camera3D.new()
const SEA := 6.0
var chunks := {}  # Vector2i -> MeshInstance3D
const CHUNK := 1600.0
const CELLS := 32
var sun := DirectionalLight3D.new()
const Trail = preload("res://trail.gd")
const Missile = preload("res://missile.tscn")
var flames: Array = []  # [MeshInstance3D, nozzle, base_length]
var ribbons: Array = []  # [trail, local_offset]
var burn := 0.0
var puff := GradientTexture2D.new()
var ammo := 8
var cooldown := 0.0
var reload := 0.0
var wing := 1.0
var vel := Vector3(0, 0, -120)
var throttle := 0.6

func _ready() -> void:
	_world()
	add_child(plane)
	if ResourceLoader.exists("res://f22.glb"):
		plane.add_child(load("res://f22.glb").instantiate())
	else:
		_low_poly()
	_effects()
	for i in 8:
		_spawn_target()
	_polish(plane)
	add_child(cam)
	cam.near = 1.0  # يمنع ارتعاش الماء مع الأرض
	cam.far = 8000.0
	cam.current = true
	_reset()
	hud.toggled.connect(_toggle)
	_toggle(0, false)
	_toggle(1, true)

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
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_density = 0.00025
	env.fog_light_color = Color(0.95, 0.58, 0.38)
	env.fog_sky_affect = 0.15
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.rotation_degrees = Vector3(-8, 160, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.light_color = Color(1.0, 0.66, 0.38)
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
		mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
		sea.material_override.set_shader_parameter("reflect_amount", 1.0 if on else 0.0)
	elif id == 1:
		env.fog_sun_scatter = 0.6 if on else 0.0

func _reset() -> void:
	plane.position = Vector3(0, 650, 0)
	plane.basis = Basis.IDENTITY
	vel = Vector3(0, 0, -120)
	_stream(25)
	for r in ribbons:
		r[0].pts.clear()

func _physics_process(delta: float) -> void:
	var i: Dictionary = hud.read_input()
	throttle = clampf(throttle + i.throttle * 0.6 * delta, 0.0, 1.0)
	var speed := vel.length()
	var fwd := -plane.basis.z
	var authority := clampf(speed / 100.0, 0.2, 1.0)
	var aoa := fwd.angle_to(vel.normalized())
	var stalled := speed < 55.0 or aoa > 0.45
	plane.rotate_object_local(Vector3.RIGHT, i.pitch * 1.1 * authority * delta)
	plane.rotate_object_local(Vector3.BACK, -i.roll * 2.2 * authority * delta)
	plane.rotate_object_local(Vector3.UP, -i.yaw * 0.5 * authority * delta)
	# البنك يولّد انعطافاً
	plane.rotate_y(plane.basis.x.y * 0.5 * authority * delta)
	var lift := clampf(speed / 90.0, 0.0, 1.0) * (0.35 if stalled else 1.0)
	vel = vel.lerp(fwd * speed, clampf(2.0 * lift * delta, 0.0, 1.0))
	var thrust: float = throttle * 40.0 * (1.8 if i.boost else 1.0)
	vel += (fwd * thrust + Vector3.DOWN * 9.8 * (1.0 - lift) + Vector3.DOWN * fwd.y * 9.8) * delta
	vel -= vel * vel.length() * 0.00064 * delta
	if stalled and fwd.y > -0.7:
		plane.rotate(fwd.cross(Vector3.DOWN).normalized(), 0.5 * delta)
	plane.position += vel * delta
	plane.basis = plane.basis.orthonormalized()
	if plane.position.y < _surface(plane.position.x, plane.position.z) + 3.0:
		_reset()
	_stream(1)
	sea.position = Vector3(plane.position.x, SEA, plane.position.z)
	_update_effects(i.boost, delta)
	_weapons(i.fire, delta)
	var target: Vector3 = plane.position - fwd * 30.0 + plane.basis.y * 8.0
	# المسافة تُحسب نسبةً للطائرة حتى لا تتأخر الكاميرا عند السرعة
	var offset := cam.position - (plane.position - vel * delta)
	cam.position = plane.position + offset.lerp(target - plane.position, 1.0 - exp(-6.0 * delta))
	cam.look_at(plane.position + fwd * 20.0, plane.basis.y)
	cam.fov = lerpf(cam.fov, 85.0 if i.boost else 70.0, 3.0 * delta)
	var far: Vector3 = cam.position + sun.basis.z * 1000.0
	var uv: Vector2 = cam.unproject_position(far) / get_viewport().get_visible_rect().size
	hud.set_sun(uv, not cam.is_position_behind(far))
	_mirror()
	hud.show_data(speed * 3.6, plane.position.y, plane.basis, throttle, stalled)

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
			# إطباق محيطي مخبوز: المنخفضات أغمق
			var around := (_height(p.x + 90, p.y) + _height(p.x - 90, p.y) + _height(p.x, p.y + 90) + _height(p.x, p.y - 90)) / 4.0
			var ao := clampf(1.0 - (around - h) * 0.03, 0.45, 1.0)
			c = c.lerp(Color(0.92, 0.9, 0.88), smoothstep(230.0, 300.0, h))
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
	add_child(m)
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
		r[0].push(plane.transform * r[1])

func _weapons(fire: bool, delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if ammo < 8:
		reload += delta
		if reload >= 3.0:
			ammo += 1
			reload = 0.0
	if fire and ammo > 0 and cooldown == 0.0:
		ammo -= 1
		cooldown = 0.5
		wing = -wing
		var m: Node3D = Missile.instantiate()
		m.height_fn = _surface
		m.vel = vel - plane.basis.z * 100.0
		m.transform = plane.transform.translated_local(Vector3(4.0 * wing, -1.4, -1.0))
		add_child(m)
	hud.set_weapon(ammo, cooldown)

func _spawn_target() -> void:
	var x := plane.position.x + randf_range(-900, 900)
	var z := plane.position.z - randf_range(700, 2500)
	for k in 30:
		if _height(x, z) > SEA + 4.0:
			break
		x = plane.position.x + randf_range(-900, 900)
		z = plane.position.z - randf_range(700, 2500)
	var t := _part(_box(Vector3(14, 10, 14)), Vector3(x, _surface(x, z) + 5.0, z), self, Color(0.85, 0.08, 0.05))
	t.add_to_group("targets")

func explode(at: Vector3) -> void:
	for t in get_tree().get_nodes_in_group("targets"):
		if t.global_position.distance_to(at) < 25.0:
			t.remove_from_group("targets")
			t.queue_free()
			_spawn_target()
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
	var wave := NoiseTexture2D.new()
	wave.noise = FastNoiseLite.new()
	wave.seamless = true
	wave.as_normal_map = true
	var m := ShaderMaterial.new()
	m.shader = load("res://water.gdshader")
	m.set_shader_parameter("waves", wave)
	sea.material_override = m
	sea.layers = 2  # لا يظهر الماء داخل انعكاسه
	mirror.size = Vector2i(640, 360)
	add_child(mirror)
	mirror.add_child(mirror_cam)
	mirror_cam.cull_mask = 0xFFFFF & ~2
	mirror_cam.far = 8000.0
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
		for s in mi.mesh.get_surface_count():
			var m = mi.get_active_material(s)
			if m is StandardMaterial3D:
				m.roughness = clampf(m.roughness, 0.25, 0.55)
