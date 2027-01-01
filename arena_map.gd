class_name ArenaMap
extends Node3D

@export var size := 80                ## طول ضلع الساحة (زوجي)
@export var max_height := 20.0
@export var bumpiness := 0.4
@export var map_seed := 1
@export var add_lighting := true      ## أطفئه إن كان main.tscn فيه إضاءة

const LANES := [-20.0, 0.0, 20.0]     ## ممرات رؤية بلا غطاء

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _mats := {}

func _ready() -> void:
	_noise.seed = map_seed
	_noise.frequency = 0.06
	_rng.seed = map_seed
	_ground()
	_bounds()
	_cover()
	_spawns()
	if add_lighting:
		_lighting()

func height_at(x: float, z: float) -> float:
	return _noise.get_noise_2d(x, z) * bumpiness

func is_inside(p: Vector3) -> bool:
	var h := size / 2.0
	return absf(p.x) < h and absf(p.z) < h and p.y < max_height

func clamp_to_bounds(p: Vector3) -> Vector3:
	var h := size / 2.0 - 1.0
	return Vector3(clampf(p.x, -h, h), minf(p.y, max_height), clampf(p.z, -h, h))

func get_player_spawn() -> Marker3D:
	return $PlayerSpawn

func get_enemy_spawns() -> Array[Node]:
	return find_children("EnemySpawn*", "Marker3D", false, false)

func _mat(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		_mats[c] = m
	return _mats[c]

func _body(shape: Shape3D, mesh: Mesh, pos: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	if mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		body.add_child(mi)
	add_child(body)
	return body

func _box(s: Vector3, pos: Vector3, c: Color, visible_mesh := true) -> StaticBody3D:
	var shape := BoxShape3D.new()
	shape.size = s
	var mesh: BoxMesh = null
	if visible_mesh:
		mesh = BoxMesh.new()
		mesh.size = s
	return _body(shape, mesh, pos, _mat(c))

func _ground() -> void:
	var n := size + 1
	var h := size / 2.0
	var data := PackedFloat32Array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in n:
		for x in n:
			var y := height_at(x - h, z - h)
			data.append(y)
			st.add_vertex(Vector3(x - h, y, z - h))
	for z in size:
		for x in size:
			var a := z * n + x
			for i in [a, a + 1, a + n, a + 1, a + n + 1, a + n]:
				st.add_index(i)
	st.generate_normals()
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = data
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = abs(fract(w.xz / 4.0) - 0.5);
	float line = step(0.485, max(g.x, g.y));
	ALBEDO = mix(vec3(0.33, 0.30, 0.22), vec3(0.22, 0.20, 0.15), line);
	ROUGHNESS = 1.0;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_body(shape, st.commit(), Vector3.ZERO, mat)

func _bounds() -> void:
	var h := size / 2.0
	var c := Color(0.25, 0.25, 0.27)
	for side in [-1.0, 1.0]:
		_box(Vector3(size, 3, 1), Vector3(0, 1, side * (h + 0.5)), c)
		_box(Vector3(1, 3, size), Vector3(side * (h + 0.5), 1, 0), c)
		# حاجز غير مرئي حتى max_height
		_box(Vector3(size, max_height, 1), Vector3(0, max_height / 2, side * (h + 1.5)), c, false)
		_box(Vector3(1, max_height, size), Vector3(side * (h + 1.5), max_height / 2, 0), c, false)

func _cover() -> void:
	# متناظر بدوران 180 درجة لعدالة الطرفين
	for x in [10.0, 30.0]:
		for z in [-24.0, -12.0, 0.0, 12.0, 24.0]:
			var p := Vector2(x + _rng.randf_range(-2, 2), z + _rng.randf_range(-2, 2))
			var kind := _rng.randi_range(0, 3)
			_piece(kind, p)
			_piece(kind, -p)

func _piece(kind: int, p: Vector2) -> void:
	var y := height_at(p.x, p.y) - 0.15
	var at := Vector3(p.x, y, p.y)
	match kind:
		0: # جدار منخفض
			_box(Vector3(4, 1.2, 0.6), at + Vector3.UP * 0.6, Color(0.45, 0.35, 0.28))
		1: # حاجز خرساني
			_box(Vector3(3, 1.0, 1.0), at + Vector3.UP * 0.5, Color(0.6, 0.6, 0.58))
		2: # صناديق
			_box(Vector3(1.6, 1.6, 1.6), at + Vector3.UP * 0.8, Color(0.55, 0.38, 0.18))
			_box(Vector3(1.2, 1.2, 1.2), at + Vector3(1.4, 0.6, 0), Color(0.5, 0.33, 0.15))
		3: # عمود
			var shape := CylinderShape3D.new()
			shape.radius = 0.8
			shape.height = 5.0
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.8
			mesh.bottom_radius = 0.8
			mesh.height = 5.0
			mesh.radial_segments = 8
			_body(shape, mesh, at + Vector3.UP * 2.5, _mat(Color(0.4, 0.42, 0.45)))

func _marker(title: String, group: String, x: float, z: float, yaw: float) -> void:
	var m := Marker3D.new()
	m.name = title
	m.position = Vector3(x, height_at(x, z) + 1.0, z)
	m.rotation.y = yaw
	m.add_to_group(group)
	add_child(m)

func _spawns() -> void:
	var edge := size / 2.0 - 6.0
	_marker("PlayerSpawn", "player_spawn", 0, edge, 0)
	for i in LANES.size():
		_marker("EnemySpawn%d" % i, "enemy_spawn", LANES[i], -edge, PI)

func _lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_density = 0.006
	env.fog_light_color = Color(0.65, 0.72, 0.8)
	env.fog_sky_affect = 0.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
