extends MeshInstance3D
## شريط دخان ناعم الحواف في إحداثيات العالم

var width := 1.0
var color := Color(1, 1, 1, 0.4)
var length := 40
var done := false
var pts: Array[Vector3] = []

func _init() -> void:
	mesh = ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = m

func push(p: Vector3) -> void:
	pts.push_front(p)
	if pts.size() > length:
		pts.pop_back()
	_build()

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
	# شريطان متقاطعان، ولكل منهما حافتان شفافتان
	for axis in [Vector3.RIGHT, Vector3.UP]:
		for side in [-1.0, 1.0]:
			im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for i in pts.size():
				var t := float(i) / (pts.size() - 1)
				var w := width * (0.4 + t)
				im.surface_set_color(Color(color, color.a * (1.0 - t)))
				im.surface_add_vertex(pts[i])
				im.surface_set_color(Color(color, 0.0))
				im.surface_add_vertex(pts[i] + axis * side * w)
			im.surface_end()
