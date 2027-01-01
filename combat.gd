extends Node

const Missile = preload("res://missile.tscn")
const Flare = preload("res://flare.gd")
const GroundTarget = preload("res://ground_target.gd")
const L = preload("res://loadout.gd")
var slots: Array = [0, 2, 3, 4]
var goal := 3
var sens := 1.0
var stats: Array = []
var main: Node3D
var player: Node3D
var model: Node3D
var mounted_root: Node3D
var mounted_missiles: Array[Dictionary] = []
var model_size := Vector3.ONE
var jet := 0
var weapon := 0
var ammo: Array = []
var flares := 30
var hp := 100
var kills := 0
var cool := 0.0
var reload_time := 0.0
var flare_cool := 0.0
var target: Node3D
var lock := 0.0
var wing := 1.0
var held := {}
var ground_serial := 0
var starting_ammo: Array = []

func setup(m: Node3D) -> void:
	main = m
	player = m.plane
	slots[0] = L.read("a2a", 0)
	sens = L.read("sens", 1.0)
	var m_id: int = L.read("mission", 0)
	goal = 3 + m_id * 3
	set_jet(L.read("jet", 0))
	for i in 2 + m_id:
		_enemy()
	for i in 5:
		_ground()

func _ground() -> void:
	var x := player.position.x + randf_range(-900, 900)
	var z := player.position.z - randf_range(900, 2800)
	for k in 30:
		if main._height(x, z) > main.SEA + 4.0:
			break
		x = player.position.x + randf_range(-900, 900)
		z = player.position.z - randf_range(900, 2800)
	var t = GroundTarget.new()
	t.setup(ground_serial % 3, main.puff)
	ground_serial += 1
	t.position = Vector3(x, main._surface(x, z), z)
	main.add_child(t)

func _box(n: Node, x: Transform3D) -> AABB:
	var out := AABB()
	if n is MeshInstance3D and n.mesh:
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
	model_size = _fit(model, d[2], d[3])
	mounted_root = Node3D.new()
	mounted_root.name = "MountedMissiles"
	model.add_child(mounted_root)
	for k in main.flames.size():
		var side := -1.0 if k < 2 else 1.0
		main.flames[k][1] = Vector3(side * d[4], 0.66 if i == 0 else 0.1, d[3] * 0.37)
	var half := minf(model_size.x, model_size.z) * 0.48
	main.ribbons[-2][1] = Vector3(-half, 0.3, 3.0)
	main.ribbons[-1][1] = Vector3(half, 0.3, 3.0)
	rearm()

func rearm() -> void:
	ammo = L.read("ammo", [6, 4, 2, 480]).duplicate()
	starting_ammo = ammo.duplicate()
	flares = 30
	hp = 100
	reload_time = 0.0
	_sync_mounted_missiles()

func _missile_mesh() -> Node3D:
	var missile := Node3D.new()
	var body_mat: StandardMaterial3D = main._mat(Color(0.68, 0.70, 0.68))
	var fin_mat: StandardMaterial3D = main._mat(Color(0.35, 0.38, 0.39))
	var band_mat: StandardMaterial3D = main._mat(Color(0.85, 0.36, 0.11))
	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = 0.16
	body_mesh.bottom_radius = 0.16
	body_mesh.height = 2.7
	body_mesh.radial_segments = 10
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.material_override = body_mat
	body.rotation.x = PI / 2.0
	missile.add_child(body)
	var nose_mesh := CylinderMesh.new()
	nose_mesh.top_radius = 0.015
	nose_mesh.bottom_radius = 0.16
	nose_mesh.height = 0.5
	nose_mesh.radial_segments = 10
	var nose := MeshInstance3D.new()
	nose.mesh = nose_mesh
	nose.material_override = body_mat
	nose.rotation.x = PI / 2.0
	nose.position.z = -1.6
	missile.add_child(nose)
	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = 0.166
	band_mesh.bottom_radius = 0.166
	band_mesh.height = 0.14
	band_mesh.radial_segments = 10
	var band := MeshInstance3D.new()
	band.mesh = band_mesh
	band.material_override = band_mat
	band.rotation.x = PI / 2.0
	band.position.z = -0.95
	missile.add_child(band)
	for side in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		var fin_mesh := BoxMesh.new()
		fin_mesh.size = Vector3(0.55, 0.06, 0.5)
		fin.mesh = fin_mesh
		fin.material_override = fin_mat
		fin.position = Vector3(side * 0.31, 0.0, 0.88)
		missile.add_child(fin)
		var vertical_fin := MeshInstance3D.new()
		var vertical_mesh := BoxMesh.new()
		vertical_mesh.size = Vector3(0.06, 0.55, 0.5)
		vertical_fin.mesh = vertical_mesh
		vertical_fin.material_override = fin_mat
		vertical_fin.position = Vector3(0.0, side * 0.31, 0.88)
		missile.add_child(vertical_fin)
	return missile

func _sync_mounted_missiles() -> void:
	if not is_instance_valid(mounted_root):
		return
	for child in mounted_root.get_children():
		child.queue_free()
	mounted_missiles.clear()
	if ammo.is_empty() or weapon >= ammo.size() or L.WEAPONS[slots[weapon]][1] == "":
		return
	var count: int = mini(maxi(ammo[weapon], 0), 8)
	var per_wing := [0, 0]
	for i in count:
		var side_index := i % 2
		var side := -1.0 if side_index == 0 else 1.0
		var mounted := _missile_mesh()
		mounted.position = Vector3(side * (model_size.x * 0.27 + 0.2), model_size.y * 0.16 + 0.18, 0.9 + per_wing[side_index] * 1.55)
		per_wing[side_index] += 1
		mounted_root.add_child(mounted)
		mounted_missiles.append({"node": mounted, "wing": side})

func _hide_mounted_missile(side: float) -> void:
	for entry in mounted_missiles:
		if is_instance_valid(entry.node) and entry.wing == side and entry.node.visible:
			entry.node.visible = false
			return

func _reload() -> void:
	if reload_time > 0.0 or weapon >= starting_ammo.size() or starting_ammo[weapon] <= 0:
		return
	reload_time = 2.0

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
	if v == player:
		hp -= int(70 - stats[1] * 0.5)
		if hp <= 0:
			main.menu.open("SHOT DOWN", false)
	elif v.is_in_group("enemies"):
		v.remove_from_group("enemies")
		v.queue_free()
		_score()
		_enemy()
	elif v.is_in_group("ground") and v.has_method("take_damage"):
		if v.take_damage(1):
			_score()
			var respawn_target: WeakRef = weakref(v)
			get_tree().create_timer(2.5).timeout.connect(func():
				var target_ref: Variant = respawn_target.get_ref()
				if target_ref is Node3D and is_instance_valid(target_ref):
					_place_ground_target(target_ref)
			)

func _place_ground_target(target_node: Node3D) -> void:
	var x := player.position.x + randf_range(-900, 900)
	var z := player.position.z - randf_range(900, 2800)
	for _attempt in 30:
		if main._height(x, z) > main.SEA + 4.0:
			break
		x = player.position.x + randf_range(-900, 900)
		z = player.position.z - randf_range(900, 2800)
	target_node.position = Vector3(x, main._surface(x, z), z)
	target_node.reset_target()
	target_node.add_to_group("ground")

func _score() -> void:
	kills += 1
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
		if to.length() < 1200.0 and fwd.angle_to(to) < 0.04:
			if v.has_method("take_damage"):
				hit(v)
			else:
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
	if reload_time > 0.0:
		reload_time = maxf(reload_time - delta, 0.0)
		if reload_time == 0.0:
			ammo[weapon] = starting_ammo[weapon]
			_sync_mounted_missiles()
	if _pressed(i, "wpn"):
		weapon = (weapon + 1) % 4
		_sync_mounted_missiles()
		lock = 0.0
	if _pressed(i, "reload"):
		_reload()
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
			if ms is Node3D and ft <= 0.0 and ms.get("target") == e and ms.global_position.distance_to(e.global_position) < 500.0:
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
			if fwd.angle_to(d) < angle and d.length() < w[2]:
				angle = fwd.angle_to(d)
				best = g
			if not main.cam.is_position_behind(g.position):
				marks.append([main.cam.unproject_position(g.position), int(d.length()), g])
	if best != target:
		target = best
		lock = 0.0
	elif target:
		lock += delta
	var locked: bool = target != null and lock >= w[3]
	for ms in get_tree().get_nodes_in_group("missiles"):
		if ms.get("hostile") == true and ms.get("target") == player:
			warn = true
	if i.flare and flares > 0 and flare_cool <= 0.0:
		flares -= 2
		flare_cool = 0.5
		_flare(player, main.vel, false)
	if i.fire and ammo[weapon] > 0 and cool <= 0.0:
		ammo[weapon] -= 1
		cool = w[8]
		wing = -wing
		if w[1] == "":
			_gun()
			_info(marks, w, locked, warn)
			return
		_hide_mounted_missile(wing)
		var m := _launch(player, w[1], target if locked else null, main.vel + fwd * 80.0, Vector3(4.4 * wing, -2.4, -4.0))
		m.turn = w[4]
		m.top = w[5]
		m.ir = w[6]
		m.bomb = slots[weapon] == 3
	# إعادة تسليح تلقائية بعد نفاد كل الصواريخ
	_info(marks, w, locked, warn)

func _info(marks: Array, w: Array, locked: bool, warn: bool) -> void:
	for mk in marks:
		mk[2] = 0 if mk[2] != target else (2 if locked else 1)
	main.hud.set_weapon(ammo[weapon], maxf(cool, 0.0))
	main.hud.info = {"marks": marks, "jet": L.JETS[jet][0], "wpn": w[0], "ammo": ammo[weapon], "fl": flares, "hp": hp, "kills": "%d/%d" % [kills, goal], "warn": warn, "reload": reload_time}
