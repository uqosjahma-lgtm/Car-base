extends Node
## أوامر القيادة بالصوت والمهام
const L = preload("res://loadout.gd")
# النوع، العدد، المنطقة، عربي، إنجليزي
const LIST := [
	["air", 2, Vector2.ZERO, "رابتور، هنا القيادة. طائرات معادية في الأجواء. أسقط اثنتين.", "Raptor, this is Command. Bandits inbound. Splash two."],
	["tank", 3, Vector2(700, -2600), "رابتور، دبابات في المنطقة ألفا. دمرها. عندك إذن بالضرب.", "Raptor, armor at zone Alpha. Destroy it. Cleared hot."],
	["sam", 2, Vector2(-1900, -3300), "رابتور، دفاعات جوية في المنطقة برافو. استخدم الفلير ودمرها.", "Raptor, air defenses at zone Bravo. Use flares and take them out."],
	["home", 0, Vector2.ZERO, "عمل ممتاز. عد إلى القاعدة.", "Good work. Return to base."]]

var main: Node3D
var index := 0
var targets: Array = []
var start_kills := 0
var wait := 3.0
var started := false
var warn_cool := 0.0
var sub_time := 0.0

func setup(m: Node3D) -> void:
	main = m
	index = L.read("mission", 0)

func say(ar: String, en: String) -> void:
	main.sfx.play("radio")
	var arabic := DisplayServer.tts_get_voices_for_language("ar")
	var voices := arabic if arabic.size() > 0 else DisplayServer.tts_get_voices_for_language("en")
	if voices.size() > 0:
		DisplayServer.tts_stop()
		DisplayServer.tts_speak(ar if arabic.size() > 0 else en, voices[0], 100, 0.9, 1.15)
	main.hud.radio = ar
	sub_time = 6.0

func _spawn(kind: String, at: Vector2, n: int) -> void:
	targets.clear()
	for i in n:
		var p: Vector2 = main.World.land(main, at + Vector2(i * 70.0, (i % 2) * 60.0))
		var pos := Vector3(p.x, main._surface(p.x, p.y) + 5.0, p.y)
		var t: Node3D = main.World.sam(main, pos) if kind == "sam" else main.World.target(main, pos, false)
		t.add_to_group("ground")
		if kind == "sam":
			t.set_meta("sam", 8.0)
		var beam: Node3D = main._part(main._box(Vector3(2, 220, 2)), Vector3(0, 125, 0), t, Color(1.0, 0.85, 0.1))
		beam.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		targets.append(t)

func _begin() -> void:
	started = true
	var m: Array = LIST[index]
	start_kills = main.combat.kills
	if m[0] == "tank" or m[0] == "sam":
		_spawn(m[0], m[2], m[1])
	say(m[3], m[4])

func tick(delta: float) -> void:
	sub_time -= delta
	warn_cool -= delta
	if sub_time <= 0.0:
		main.hud.radio = ""
	if main.combat.warned and warn_cool <= 0.0:
		warn_cool = 15.0
		say("صاروخ! أطلق الفلير!", "Missile! Flare, flare!")
	if not started:
		wait -= delta
		if wait <= 0.0:
			_begin()
		return
	var m: Array = LIST[index]
	var left := 0
	var goal := Vector3.ZERO
	var done := false
	match m[0]:
		"air":
			left = m[1] - (main.combat.kills - start_kills)
			done = left <= 0
		"tank", "sam":
			for t in targets:
				if is_instance_valid(t) and t.is_in_group("ground"):
					left += 1
					goal = t.position
			done = left == 0
		"home":
			goal = Vector3(0, 100, 0)
			done = Vector2(main.plane.position.x, main.plane.position.z).length() < 500.0
	var names := {"air": "أسقط الطائرات", "tank": "دمر الدبابات", "sam": "دمر الدفاعات", "home": "عد إلى القاعدة"}
	main.hud.objective = "%s %s" % [names[m[0]], str(left) if left > 0 else ""]
	main.hud.way = []
	if goal != Vector3.ZERO:
		var local: Vector3 = main.plane.basis.inverse() * (goal - main.plane.position)
		var spot := Vector2(-1, -1)
		if not main.cam.is_position_behind(goal):
			spot = main.cam.unproject_position(goal)
		main.hud.way = [spot, int(local.length()), Vector2(local.x, -local.z).normalized()]
	if done:
		index += 1
		started = false
		wait = 4.0
		if index >= LIST.size():
			index = LIST.size() - 1
			L.write("credits", L.read("credits", 0) + 5000)
			main.menu.open("MISSION COMPLETE", false)
		else:
			say("إصابة مؤكدة. انتظر الأمر التالي.", "Good hit. Stand by for orders.")
