extends RefCounted
## بيانات الطائرات والأسلحة مع الحفظ
const PATH := "user://loadout.cfg"
# اسم، ملف، دوران، طول، تباعد المحركين، [سرعة، درع، رشاقة، تخفّي]
const JETS := [["F-22 RAPTOR", "f22", 0.0, 18.9, 0.6, [82, 54, 88, 94]], ["F-16 FALCON", "f16", PI, 15.0, 0.0, [78, 48, 92, 35]], ["SU-57 FELON", "su35", PI / 2, 21.0, 0.9, [86, 62, 90, 75]], ["F-35A", "f35", PI, 15.7, 0.0, [70, 60, 72, 90]]]
# اسم، مجسم، مدى، قفل، دوران، سرعة، حراري، أرضي، تبريد، وزن، أقصى ذخيرة
const WEAPONS := [["AIM-120", "*Sparrow*", 6000.0, 1.5, 1.4, 800.0, false, false, 0.8, 5, 6], ["AIM-9X", "*Sidewinder*", 2500.0, 0.7, 2.6, 650.0, true, false, 0.6, 3, 6], ["AGM-65", "*Maverick*", 3000.0, 1.0, 1.6, 420.0, false, true, 1.2, 8, 4], ["GBU-12", "*Paveway*", 2500.0, 1.0, 0.8, 300.0, false, true, 1.5, 10, 2], ["M61A2", "", 1200.0, 0.0, 0.0, 0.0, false, false, 0.08, 0.02, 480]]

static func read(key: String, fallback: Variant) -> Variant:
	var c := ConfigFile.new()
	c.load(PATH)
	return c.get_value("game", key, fallback)

static func write(key: String, value: Variant) -> void:
	var c := ConfigFile.new()
	c.load(PATH)
	c.set_value("game", key, value)
	c.save(PATH)
