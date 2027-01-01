extends SceneTree

const GroundTarget = preload("res://ground_target.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var target: Node3D = GroundTarget.new()
	target.setup(GroundTarget.Kind.BUNKER, null)
	root.add_child(target)
	assert(target.hp == 2)
	assert(target.is_in_group("ground"))
	assert(target.take_damage(2))
	assert(target.destroyed)
	assert(target.get_node("TargetHitArea").collision_layer == 0)
	for mesh in target.find_children("*", "MeshInstance3D", true, false):
		assert(not mesh.visible)
	target.reset_target()
	assert(target.hp == target.max_hp)
	assert(not target.destroyed)
	assert(target.get_node("TargetHitArea").collision_layer == 2)
	assert(target.get_node("TargetHitArea").monitoring)
	assert(target.is_in_group("targets"))
	for mesh in target.find_children("*", "MeshInstance3D", true, false):
		assert(mesh.visible)
	target.queue_free()

	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var combat: Node = main.get("combat")
	assert(combat.ammo.size() == 4)
	assert(combat.mounted_missiles.size() == combat.ammo[combat.weapon])
	combat._hide_mounted_missile(-1.0)
	var has_hidden_missile := false
	for entry in combat.mounted_missiles:
		if not entry.node.visible:
			has_hidden_missile = true
	assert(has_hidden_missile)
	combat.rearm()
	assert(combat.mounted_missiles.size() == combat.ammo[combat.weapon])
	for entry in combat.mounted_missiles:
		assert(entry.node.visible)
	print("gameplay smoke assertions passed")
	quit()
