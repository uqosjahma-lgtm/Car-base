extends Node
## أصوات مولّدة بالكود، بدون ملفات خارجية
const L = preload("res://loadout.gd")
var players := {}

func _ready() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(L.read("volume", 1.0)))
	_add("engine", 1.0, true, -10.0, func(_t, low): return low * 3.0)
	_add("warn", 0.4, true, -12.0, func(t, _low): return sin(TAU * 900.0 * t) * float(t < 0.2))
	_add("launch", 1.2, false, -4.0, func(t, low): return (randf_range(-0.4, 0.4) + low) * exp(-2.5 * t))
	_add("radio", 0.25, false, -8.0, func(t, _low): return randf_range(-0.5, 0.5) if t < 0.12 else sin(TAU * 1200.0 * t) * 0.4)
	_add("boom", 2.0, false, 0.0, func(t, low): return low * 5.0 * exp(-2.0 * t))

func _add(id: String, secs: float, loop: bool, db: float, fn: Callable) -> void:
	var count := int(22050 * secs)
	var data := PackedByteArray()
	data.resize(count * 2)
	var low := 0.0
	for i in count:
		low = lerpf(low, randf_range(-1.0, 1.0), 0.04)
		var v: float = fn.call(i / 22050.0, low)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = count
	var p := AudioStreamPlayer.new()
	p.stream = w
	p.volume_db = db
	add_child(p)
	players[id] = p

func play(id: String) -> void:
	players[id].play()

func update(throttle: float, boost: bool, warn: bool) -> void:
	var e: AudioStreamPlayer = players.engine
	if not e.playing:
		e.play()
	e.pitch_scale = 0.6 + throttle * 0.8 + (0.4 if boost else 0.0)
	var w: AudioStreamPlayer = players.warn
	if warn != w.playing:
		if warn:
			w.play()
		else:
			w.stop()
