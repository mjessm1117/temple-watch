extends SceneTree
## Stock Normal durability contract against the real unit and difficulty catalogs.
const Mission = preload("res://scripts/mission.gd")
const Settings = preload("res://scripts/settings.gd")
const Shot = preload("res://scripts/shot.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("W39 TOUGH FAIL: ", label)

func run() -> void:
	Settings.difficulty = "normal"
	var m = Mission.new(1, "res://data/rescue.json")
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/units.json"))
	var difficulties: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/difficulty.json"))
	var normal_hp := int(units.trooper.hp) + int(difficulties.normal.enemy_hp)
	var heavy_hp := int(units.heavy.hp) + int(difficulties.normal.enemy_hp)
	var trooper_min := int(units.soldier.damage[0])
	var scout_min := int(units.scout.damage[0])
	check(normal_hp > trooper_min and normal_hp <= 2 * trooper_min, "standard trooper dies within two minimum Trooper basic hits")
	check(normal_hp <= 2 * scout_min, "standard trooper dies within two minimum Scout basic hits")
	for kind in ["soldier", "scout"]:
		m._spawn(kind, 2, 2, 0)
		var attacker: Dictionary = m.units[-1]
		m._spawn("trooper", 3, 2, 0)
		var target: Dictionary = m.units[-1]
		var minimum := int(units[kind].damage[0])
		attacker.damage = [minimum, minimum]
		m._apply_attack(attacker, target, {"hit": 100, "crit": 0}, "shoot")
		m._apply_attack(attacker, target, {"hit": 100, "crit": 0}, "shoot")
		check(int(target.hp) <= 0, "%s kills real Normal trooper in two minimum landed basic hits" % kind)
	check(heavy_hp > normal_hp, "Heavy has more HP than standard trooper")
	var heavy: Dictionary = units.heavy.duplicate(true)
	heavy.hp = heavy_hp
	var soldier: Dictionary = units.soldier.duplicate(true)
	var preview: Dictionary = Shot.damage_preview(soldier, heavy)
	check(int(preview.normal[0]) == trooper_min - int(heavy.armor), "Heavy armor reduces first normal hit")
	check(int(preview.shred) == 1, "first damaging hit shreds one Heavy armor")
	m._spawn("soldier", 2, 2, 0)
	var armor_attacker: Dictionary = m.units[-1]
	armor_attacker.damage = [trooper_min, trooper_min]
	m._spawn("heavy", 3, 2, 0)
	var armor_target: Dictionary = m.units[-1]
	var before_hp := int(armor_target.hp)
	m._apply_attack(armor_attacker, armor_target, {"hit": 100, "crit": 0}, "shoot")
	check(before_hp - int(armor_target.hp) == trooper_min - int(units.heavy.armor), "real first Heavy hit loses one damage to armor")
	check(int(armor_target.armor) == 0, "real first Heavy hit shreds armor once")
	check(int(Shot.damage_preview(armor_attacker, armor_target).normal[0]) == trooper_min, "second normal hit is unarmored")
	check(int(units.acolyte.hp) + int(difficulties.normal.enemy_hp) > normal_hp, "named elite remains tougher")
	check(int(units.lord11.hp) + int(difficulties.normal.enemy_hp) > normal_hp, "boss remains tougher")
	check(m.difficulty.name == "Normal", "mission loads Normal difficulty")
	print("W39 TOUGH RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
