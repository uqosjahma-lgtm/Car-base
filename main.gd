extends Node3D

@onready var hud = $HUD
var plane := Node3D.new()
var cam := Camera3D.new()
var probe := ReflectionProbe.new()
var env := Environment.new()
var noise := FastNoiseLite.new()
var land := StandardMaterial3D.new()
var chunks := {}  # Vector2i -> MeshInstance3D
const CHUNK := 1600.0
const CELLS := 32
var sun := DirectionalLight3D.new()
var trails: Array[CPUParticles3D] = []
var vel := Vector3(0, 0, -120)
var throttle := 0.6

func _ready() -> void:
	_world()
	add_child(plane)
	if ResourceLoader.exists("res://f22.glb"):
		plane.add_child(load("res://f22.glb").instantiate())
	else:
		_low_poly()
	for x in [-6.6, 6.6]:
		_trail(Vector3(x, 0.6, 3.5), Color(1, 1, 1, 0.5), 0.25, 1.2)
	for x in [-0.6, 0.6]:
		_trail(Vector3(x, 0.3, 8.6), Color(1, 0.5, 0.15, 0.8), 0.6, 0.15)
	add_child(cam)
	cam.far = 8000.0
	cam.current = true
	_reset()
	hud.toggled.connect(_toggle)
	_toggle(0, true)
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
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://sky.hdr")
	sky.sky_material = pano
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
	sun.light_color = Color(1.0, 0.66, 0.38)
	sun.light_energy = 1.4
	sun.directional_shadow_max_distance = 250.0
	add_child(sun)
	_init_terrain()
	probe.size = Vector3(60, 40, 60)
	probe.visible = false
	plane.add_child(probe)

func _trail(pos: Vector3, c: Color, size: float, life: float) -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := _mat(c)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	p.mesh = q
	p.position = pos
	p.amount = 40
	p.lifetime = life
	p.local_coords = false
	p.gravity = Vector3.ZERO
	p.spread = 3.0
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 2.0
	plane.add_child(p)
	trails.append(p)

func _toggle(id: int, on: bool) -> void:
	if id == 0:
		probe.visible = on
	elif id == 1:
		env.fog_sun_scatter = 0.6 if on else 0.0

func _reset() -> void:
	plane.position = Vector3(0, 650, 0)
	plane.basis = Basis.IDENTITY
	vel = Vector3(0, 0, -120)
	_stream(25)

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
	if plane.position.y < _height(plane.position.x, plane.position.z) + 3.0:
		_reset()
	_stream(1)
	for n in [2, 3]:
		trails[n].emitting = throttle > 0.05
		trails[n].scale_amount_max = 2.0 if i.boost else 1.0
	var target: Vector3 = plane.position - fwd * 30.0 + plane.basis.y * 8.0
	# المسافة تُحسب نسبةً للطائرة حتى لا تتأخر الكاميرا عند السرعة
	var offset := cam.position - (plane.position - vel * delta)
	cam.position = plane.position + offset.lerp(target - plane.position, 1.0 - exp(-6.0 * delta))
	cam.look_at(plane.position + fwd * 20.0, plane.basis.y)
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
	land.roughness = 0.85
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
	return pow(maxf(noise.get_noise_2d(x, z) + 0.2, 0.0), 2.0) * 550.0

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
			var c := Color(0.25, 0.33, 0.13).lerp(Color(0.45, 0.35, 0.26), smoothstep(40.0, 160.0, h))
			st.set_color(c.lerp(Color(0.92, 0.9, 0.88), smoothstep(230.0, 300.0, h)))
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
