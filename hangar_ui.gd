extends "res://ui_base.gd"
const SLOTS := [["AIR-TO-AIR", [0, 1]], ["AIR-TO-GROUND", [2]], ["GUIDED BOMBS", [3]], ["20MM CANNON", [4]]]
var jet := 0
var a2a := 0
var ammo := [6, 4, 2, 480]

func _ready() -> void:
	build(true)
	jet = L.read("jet", 0)
	a2a = L.read("a2a", 0)
	ammo = L.read("ammo", ammo).duplicate()
	show_jet(jet)
	_draw_ui()

func _draw_ui() -> void:
	for c in ui.get_children():
		c.queue_free()
	var w := get_viewport().get_visible_rect().size.x
	label("HANGAR & LOADOUT", Vector2(220, 20), 40)
	button("< BACK", Vector2(30, 20), Vector2(160, 70), func(): get_tree().change_scene_to_file("res://menu_ui.tscn"))
	for i in L.JETS.size():
		button(L.JETS[i][0], Vector2(30, 110 + i * 80), Vector2(330, 72), _pick.bind(i), i == jet)
	var stats: Array = L.JETS[jet][5]
	for i in 4:
		label(["SPEED", "ARMOR", "AGILITY", "STEALTH"][i], Vector2(30, 450 + i * 55), 22)
		var bar := ProgressBar.new()
		bar.position = Vector2(160, 450 + i * 55)
		bar.size = Vector2(200, 32)
		bar.value = stats[i]
		ui.add_child(bar)
	var weight := 0.0
	for i in 4:
		var ids: Array = SLOTS[i][1]
		var id: int = ids[a2a] if i == 0 else ids[0]
		var info: Array = L.WEAPONS[id]
		var y := 110 + i * 115
		weight += info[9] * ammo[i]
		label(SLOTS[i][0], Vector2(w - 400, y), 20)
		button("%s  %d/%d" % [info[0], ammo[i], info[10]], Vector2(w - 400, y + 30), Vector2(280, 70), _cycle.bind(i))
		button("+", Vector2(w - 110, y + 30), Vector2(80, 70), _add.bind(i, info[10]))
	label("TOTAL WEIGHT: %d%%" % (weight / 1.0), Vector2(w - 400, 580), 24)
	button("DEPLOY >", Vector2(w - 400, 620), Vector2(370, 85), _deploy, true)

func _deploy() -> void:
	L.write("jet", jet)
	L.write("a2a", a2a)
	L.write("ammo", ammo)
	get_tree().change_scene_to_file("res://main.tscn")

func _pick(i: int) -> void:
	jet = i
	show_jet(i)
	_draw_ui()

func _cycle(slot: int) -> void:
	if slot == 0:
		a2a = 1 - a2a
	_draw_ui()

func _add(slot: int, most: int) -> void:
	ammo[slot] = 0 if ammo[slot] >= most else ammo[slot] + (60 if slot == 3 else 1)
	_draw_ui()
