extends MeshInstance3D
## Smooth dual-plane smoke/condensation ribbon in world coordinates

var width := 1.0
var color := Color(1, 1, 1, 0.4)
var length := 40
var done := false
var pts: Array[Vector3] = []

func _init() -> void:
	mesh = ImmediateMesh.new()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = m

func push(p: Vector3) -> void:
	if pts.size() > 0 and pts[0].distance_squared_to(p) < 0.04:
		return
	pts.push_front(p)
	if pts.size() > length:
		pts.pop_back()
	_build()

func clear_trail() -> void:
	pts.clear()
	var im: ImmediateMesh = mesh
	im.clear_surfaces()

func _physics_process(_d: float) -> void:
	if done:
		if pts.size() < 2:
			queue_free()
			return
		pts.pop_back()
		_build()

func _build() -> void:
	var im: ImmediateMesh = mesh
	im.clear_surfaces()
	if pts.size() < 2:
		return
	for axis in [Vector3.RIGHT, Vector3.UP]:
		for side in [-1.0, 1.0]:
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for i in pts.size():
				var t := float(i) / float(pts.size() - 1)
				var w := width * (0.35 + t * 1.15)
				var a := color.a * pow(1.0 - t, 1.3)
				im.surface_set_color(Color(color.r, color.g, color.b, a))
				im.surface_add_vertex(pts[i])
				im.surface_set_color(Color(color.r, color.g, color.b, 0.0))
				im.surface_add_vertex(pts[i] + axis * side * w)
			im.surface_end()
