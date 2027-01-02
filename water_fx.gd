extends RefCounted
const CELLS := 40

static func height(x: float, z: float, t: float) -> float:
	var p := Vector2(x, z)
	return sin(p.dot(Vector2(0.021, 0.009)) + t * 1.1) * 0.55 + sin(p.dot(Vector2(-0.012, 0.026)) + t * 1.5) * 0.35

static func add_to(chunk: Node3D, k: Vector2i, size: float, main: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := size / CELLS
	var wet := false
	for z in CELLS + 1:
		for x in CELLS + 1:
			var px := k.x * size + x * step
			var pz := k.y * size + z * step
			var depth: float = main.SEA - main._height(px, pz)
			if depth > 0.0:
				wet = true
			st.set_color(Color(clampf(depth / 40.0, 0.0, 1.0), 0, 0))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(px, main.SEA, pz))
	if not wet:
		return
	var n := CELLS + 1
	for z in CELLS:
		for x in CELLS:
			var a := z * n + x
			for i in [a, a + 1, a + n, a + 1, a + n + 1, a + n]:
				st.add_index(i)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = main.water_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(m)
