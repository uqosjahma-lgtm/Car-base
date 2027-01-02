extends Node

const Missile = preload("res://missile.tscn")
const Flare = preload("res://flare.gd")
const L = preload("res://loadout.gd")
var slots: Array = [0, 2, 3, 4]
var goal := 3
var sens := 1.0
var warned := false
var assist := true
var reload := 0.0
var keep := 0.0
var pylons: Array = []
var splash := 0.0
var stats: Array = []
var main: Node3D
var player: Node3D
var model: Node3D
var armory: Node
var jet := 0
var weapon := 0
var ammo: Array = []
var flares := 30
var hp := 100
var kills := 0
var cool := 0.0
var flare_cool := 0.0
var target: Node3D
var lock := 0.0
var wing := 1.0
var held := {}

func setup(m: Node3D) -> void:
	main = m
	player = m.plane
	armory = load("res://weapons.glb").instantiate()
	slots[0] = L.read("a2a", 0)
	sens = L.read("sens", 1.0)
	assist = L.read("aim", true)
	var m_id: int = L.read("mission", 0)
	goal = 3 + m_id * 3
	set_jet(L.read("jet", 0))
	for i in 2 + m_id:
		_enemy()
	for i in 6:
		_ground()

func _ground() -> void:
	var x := player.position.x + randf_range(-900, 900)
	var z := player.position.z - randf_range(900, 1800)
	var at_sea: bool = main._height(x, z) < main.SEA - 2.0
	var sam := not at_sea and randf() < 0.4
	var pos := Vector3(x, main._surface(x, z) + 5.0, z)
	var t: Node3D = main.World.sam(main, pos) if sam else main.World.target(main, pos, at_sea)
	if sam:
		t.set_meta("sam", randf_range(5.0, 9.0))
	t.add_to_group("ground")
	if at_sea:
		t.add_to_group("floating")
	# عمود أحمر يدل على مكان الهدف
	var beam: Node3D = main._part(main._box(Vector3(1.5, 90, 1.5)), Vector3(0, 60, 0), t, Color(1.0, 0.1, 0.05))
	beam.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

func _box(n: Node, x: Transform3D) -> AABB:
	var out := AABB()
	if n is MeshInstance3D:
		out = x * n.get_aabb()
	for c in n.get_children():
		var t: Transform3D = x * c.transform if c is Node3D else x
		var b := _box(c, t)
		if b.size != Vector3.ZERO:
			out = b if out.size == Vector3.ZERO else out.merge(b)
	return out

func _fit(n: Node3D, yaw: float, length: float) -> Vector3:
	var b := _box(n, Transform3D.IDENTITY)
	var s := length / maxf(b.size.x, b.size.z)
	n.basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s)
	n.position = -(n.basis * b.get_center())
	return b.size * s

func set_jet(i: int) -> void:
	jet = i
	var d: Array = L.JETS[i]
	stats = d[5]
	if model:
		model.queue_free()
	model = load("res://%s.glb" % d[1]).instantiate()
	player.add_child(model)
	var size := _fit(model, d[2], d[3])
	for k in main.flames.size():
		var side := -1.0 if k < 2 else 1.0
		main.flames[k][1] = Vector3(side * d[4], 0.66 if i == 0 else 0.1, d[3] * 0.37)
	var half := minf(size.x, size.z) * 0.48
	main.ribbons[-2][1] = Vector3(-half, 0.3, 3.0)
	main.ribbons[-1][1] = Vector3(half, 0.3, 3.0)
	rearm()
	_refresh_pylons()

func rearm() -> void:
	ammo = L.read("ammo", [6, 4, 2, 480]).duplicate()
	flares = 30
	hp = 100

func _enemy() -> void:
	var e := Node3D.new()
	var m: Node3D = load("res://su35.glb").instantiate()
	e.add_child(m)
	_fit(m, PI / 2, 21.9)
	var fwd := -player.basis.z
	e.position = player.position + Vector3(fwd.x, 0, fwd.z).normalized() * randf_range(1200, 2500) + Vector3(randf_range(-700, 700), 0, randf_range(-700, 700))
	e.position.y = randf_range(450, 800)
	e.set_meta("vel", Vector3(randf_range(-1, 1), 0, -1).normalized() * 130.0)
	e.set_meta("fire", randf_range(8, 14))
	e.set_meta("flare", 0.0)
	e.add_to_group("enemies")
	main.add_child(e)

func _launch(from: Node3D, pattern: String, at: Node3D, vel: Vector3, offset: Vector3) -> Node3D:
	var m: Node3D = Missile.instantiate()
	m.add_child(_weapon_mesh(pattern))
	m.game = self
	m.target = at
	m.vel = vel
	m.transform = from.transform.translated_local(offset)
	main.add_child(m)
	return m

func _flare(from: Node3D, vel: Vector3, hostile: bool) -> void:
	for s in [-1.0, 1.0]:
		var f := Flare.new()
		f.hostile = hostile
		f.position = from.position + from.basis.z * 8.0
		f.vel = vel * 0.6 + from.basis.x * s * 40.0 - from.basis.y * 20.0
		main.add_child(f)

func hit(v: Node3D) -> void:
	if v == target:
		target = null
	if v == player:
		hp -= int(70 - stats[1] * 0.5)
		if hp <= 0:
			main.menu.open("SHOT DOWN", false)
	elif v.is_in_group("enemies"):
		v.remove_from_group("enemies")
		v.queue_free()
		_score()
		_enemy()
	elif v.is_in_group("ground"):
		v.remove_from_group("ground")
		v.queue_free()
		_score()
		_ground()

func _score() -> void:
	kills += 1
	splash = 2.5
	L.write("credits", L.read("credits", 0) + 500)
	if kills == goal:
		main.menu.open("VICTORY", false)

func _gun() -> void:
	var fwd := -player.basis.z
	var tracer: Node3D = main._part(main._box(Vector3(0.25, 0.25, 12)), player.position + fwd * 15.0, main, Color(1.0, 0.8, 0.2))
	tracer.basis = player.basis
	var tw := tracer.create_tween()
	tw.tween_property(tracer, "position", tracer.position + fwd * 900.0, 0.6)
	tw.tween_callback(tracer.queue_free)
	for v in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("ground"):
		var to: Vector3 = v.position - player.position
		if to.length() < 1200.0 and fwd.angle_to(to) < (0.15 if assist else 0.04):
			var left: int = v.get_meta("hp", 100) - 8
			v.set_meta("hp", left)
			if left <= 0:
				hit(v)
			return

func _pressed(i: Dictionary, key: String) -> bool:
	var was: bool = held.get(key, false)
	held[key] = i[key]
	return i[key] and not was

func tick(i: Dictionary, delta: float) -> void:
	cool -= delta
	flare_cool -= delta
	splash -= delta
	for p in pylons:
		p.visible = not main.cockpit
	if _pressed(i, "cam"):
		main.cockpit = not main.cockpit
	if _pressed(i, "wpn"):
		weapon = (weapon + 1) % 4
		keep = 10.0  # احترم اختيارك اليدوي
		lock = 0.0
		_refresh_pylons()
	var w: Array = L.WEAPONS[slots[weapon]]
	var fwd := -player.basis.z
	var best: Node3D = null
	var angle := 0.45
	var marks: Array = []
	var warn := false
	for e in get_tree().get_nodes_in_group("enemies"):
		var to: Vector3 = player.position - e.position
		var v: Vector3 = e.get_meta("vel")
		# العدو يلاحقك، ويبتعد إن اقترب كثيراً
		var aim := to.normalized() if to.length() > 600.0 else -to.normalized()
		aim.y = clampf((player.position.y - e.position.y) / 600.0, -0.25, 0.25)
		if e.position.y < main._surface(e.position.x, e.position.z) + 200.0:
			aim.y = 0.6
		v = v.normalized().slerp(aim.normalized(), 0.35 * delta).normalized() * 130.0
		e.set_meta("vel", v)
		e.position += v * delta
		e.look_at(e.position + v)
		var wait: float = e.get_meta("fire") - delta
		if wait <= 0.0 and to.length() < 2500.0 * (1.3 - stats[3] / 100.0) and v.angle_to(to) < 0.5:
			wait = 12.0
			var m := _launch(e, "R-27_*", player, v, Vector3(0, -3, -12))
			m.hostile = true
			m.turn = 0.9
			m.top = 420.0
		e.set_meta("fire", wait)
		var ft: float = e.get_meta("flare") - delta
		for ms in get_tree().get_nodes_in_group("missiles"):
			if ft <= 0.0 and is_instance_valid(ms.target) and ms.target == e and ms.position.distance_to(e.position) < 500.0:
				ft = 5.0
				_flare(e, v, true)
		e.set_meta("flare", ft)
		if not w[7] and fwd.angle_to(-to) < angle and to.length() < w[2]:
			angle = fwd.angle_to(-to)
			best = e
		if not main.cam.is_position_behind(e.position):
			marks.append([main.cam.unproject_position(e.position), int(to.length()), e])
	if w[7]:
		angle = 0.7
	for g in get_tree().get_nodes_in_group("ground"):
		var d: Vector3 = g.position - player.position
		if w[7] and fwd.angle_to(d) < angle and d.length() < 3500.0:
			angle = fwd.angle_to(d)
			best = g
		if not main.cam.is_position_behind(g.position):
			marks.append([main.cam.unproject_position(g.position), int(d.length()), g])
	# الدفاعات الجوية تطلق عليك صواريخ حرارية: استخدم الفلير
	for g in get_tree().get_nodes_in_group("ground"):
		if not g.has_meta("sam"):
			continue
		var wait: float = g.get_meta("sam") - delta
		var to: Vector3 = player.position - g.position
		if wait <= 0.0 and to.length() < 1800.0:
			wait = 12.0
			var m := _launch(g, "R-27_*", player, to.normalized() * 110.0, Vector3(0, 10, 0))
			m.hostile = true
			m.turn = 0.8
			m.top = 330.0
		g.set_meta("sam", wait)
	# إعادة تعبئة السلاح الفارغ تلقائياً
	reload = reload + delta if ammo[weapon] == 0 else 0.0
	if reload > 6.0:
		ammo[weapon] = L.read("ammo", [6, 4, 2, 480])[weapon]
		_refresh_pylons()
	# التصويب المساعد: يقفل على أهداف نوع سلاحك الحالي (جو أو أرض)
	keep -= delta
	if assist:
		var pick := _nearest(w[7], fwd)
		# إن لم يوجد هدف من هذا النوع أمامك يبدّل السلاح
		if pick == null and keep <= 0.0:
			var other := _nearest(not w[7], fwd)
			if other:
				for slot in ([0, 3] if w[7] else [1, 2]):
					if ammo[slot] > 0:
						weapon = slot
						w = L.WEAPONS[slots[slot]]
						_refresh_pylons()
						keep = 3.0
						pick = other
						break
		best = pick
	if best != target:
		target = best
		lock = 0.0
	elif target:
		lock += delta
	var locked: bool = target != null and lock >= w[3] * (0.25 if assist else 1.0)
	for ms in get_tree().get_nodes_in_group("missiles"):
		if ms.hostile and is_instance_valid(ms.target) and ms.target == player:
			warn = true
	if i.flare and flares > 0 and flare_cool <= 0.0:
		flares -= 2
		flare_cool = 0.5
		_flare(player, main.vel, false)
	if i.fire and ammo[weapon] > 0 and cool <= 0.0:
		ammo[weapon] -= 1
		cool = w[8]
		wing = -wing
		if w[1] != "":
			main.sfx.play("launch")
		if w[1] == "":
			_gun()
			_info(marks, w, locked, warn)
			return
		var m := _launch(player, w[1], target if locked else null, main.vel + fwd * 15.0, pylons.back().position if pylons else Vector3(3.5 * wing, -1.8, -1.0))
		if pylons:
			pylons.pop_back().queue_free()
		m.turn = w[4] * (3.0 if assist else 1.0)
		m.top = w[5]
		m.ir = w[6]
		m.bomb = slots[weapon] == 3
	# إعادة تسليح تلقائية بعد نفاد كل الصواريخ
	_info(marks, w, locked, warn)

func _info(marks: Array, w: Array, locked: bool, warn: bool) -> void:
	warned = warn
	for mk in marks:
		if mk[2] == target:
			mk[2] = 2 if locked else 1
		else:
			mk[2] = 3 if mk[2].is_in_group("ground") else 0
	var arrow := Vector2.ZERO
	var nearest := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		var local: Vector3 = player.basis.inverse() * (e.position - player.position)
		if local.length() < nearest:
			nearest = local.length()
			var ahead := local.z < 0.0 and Vector2(local.x, local.y).length() < -local.z * 0.6
			arrow = Vector2.ZERO if ahead else Vector2(local.x, -local.y).normalized()
	main.hud.info = {"arrow": arrow, "splash": splash > 0.0, "marks": marks, "jet": L.JETS[jet][0], "wpn": w[0], "ammo": ammo[weapon], "fl": flares, "hp": hp, "kills": "%d/%d" % [kills, goal], "warn": warn}

func _weapon_mesh(pattern: String) -> Node3D:
	var holder := Node3D.new()
	var src: Node3D = armory.find_child(pattern, true, false)
	if src == null:
		push_warning("weapon mesh not found: " + pattern)
		var fb: Node3D = main._part(main._box(Vector3(0.35, 0.35, 3.0)), Vector3.ZERO, holder, Color(0.8, 0.8, 0.82))
		return holder
	var x := src.transform
	var p := src.get_parent()
	while p and p != armory:
		if p is Node3D:
			x = p.transform * x
		p = p.get_parent()
	var copy: Node3D = src.duplicate()
	copy.transform = x
	copy.position -= _box(copy, x).get_center()
	holder.add_child(copy)
	holder.scale = Vector3.ONE * 1.35
	# معدن مطلي بدل المظهر البلاستيكي
	for mi in copy.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat = mi.mesh.surface_get_material(s)
			if mat is StandardMaterial3D:
				mat.metallic = 0.55
				mat.roughness = 0.32
				mat.rim_enabled = true
				mat.rim = 0.35
	return holder

func _refresh_pylons() -> void:
	for p in pylons:
		p.queue_free()
	pylons.clear()
	var pattern: String = L.WEAPONS[slots[weapon]][1]
	if pattern == "":
		return
	for k in mini(ammo[weapon], 6):
		var side := 1.0 if k % 2 == 0 else -1.0
		var m := _weapon_mesh(pattern)
		m.position = Vector3(side * (2.6 + floorf(k / 2.0) * 1.3), -1.1, 2.0)
		player.add_child(m)
		pylons.append(m)

func _nearest(ground: bool, fwd: Vector3) -> Node3D:
	var pick: Node3D = null
	var score := 1.5 if ground else 1.2
	for n in get_tree().get_nodes_in_group("ground" if ground else "enemies"):
		var off: Vector3 = n.position - player.position
		var a := fwd.angle_to(off)
		if off.length() < 3500.0 and a < score:
			if n == target:
				return n
			score = a
			pick = n
	return pick
