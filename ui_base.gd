extends Node3D
const L = preload("res://loadout.gd")
var ui := Control.new()
var model: Node3D
var holder := Node3D.new()

func build(hangar: bool) -> void:
	get_tree().paused = false
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.11, 0.14) if hangar else Color(0.75, 0.55, 0.4)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.65)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 40, 0)
	sun.light_color = Color(1.0, 0.85, 0.65)
	sun.shadow_enabled = true
	add_child(sun)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 9, 30), Vector3(0, -1, 0))
	add_child(holder)
	_mesh(Vector3(300, 1, 300), Vector3(0, -6, 0), Color(0.2, 0.2, 0.22) if hangar else Color(0.55, 0.3, 0.18))
	if not hangar:
		for i in 60:
			var h := randf_range(4, 22)
			_mesh(Vector3(randf_range(8, 20), h, 10), Vector3(randf_range(-110, 110), h / 2 - 6, randf_range(-130, -35)), Color(0.5, 0.25, 0.15).lightened(randf() * 0.2))
	add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _mesh(s: Vector3, p: Vector3, c: Color) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = s
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	m.mesh = b
	m.material_override = mat
	m.position = p
	add_child(m)

func show_jet(i: int) -> void:
	if model:
		model.queue_free()
	var d: Array = L.JETS[i]
	model = load("res://%s.glb" % d[1]).instantiate()
	holder.add_child(model)
	var c = load("res://combat.gd").new()
	c._fit(model, d[2] + PI * 0.8, 19.0)
	c.free()

func button(text: String, pos: Vector2, size: Vector2, action: Callable, on := false, parent: Control = null) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = size
	b.add_theme_font_size_override("font_size", 28)
	if on:
		b.modulate = Color(1.0, 0.75, 0.3)
	b.pressed.connect(action)
	(parent if parent else ui).add_child(b)
	return b

func label(text: String, pos: Vector2, fs := 28, parent: Control = null) -> void:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", fs)
	(parent if parent else ui).add_child(l)
