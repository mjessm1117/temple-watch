extends SceneTree
const Settings = preload("res://scripts/settings.gd")
const Mission = preload("res://scripts/mission.gd")
const Combat = preload("res://scripts/combat_mission.gd")
const Bleed = preload("res://scripts/w48_bleed.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)

func run() -> void:
	Settings.difficulty = "normal"
	var m = Combat.adopt(Mission.new(1, "res://data/maps/rescue.json"))
	check(int(m.difficulty.enemy_aim) == -5, "Normal enemy aim softened")
	check(int(m.difficulty.extra_per_group) == 0, "Normal patrols have no extra foe")
	check(int(m.difficulty.bleedout_turns) == 8, "Normal rescue window is eight turns")
	check(int(m.spec.turn_limit) == 18, "Normal rescue clock is eighteen turns")
	check(int(m.prisoner.hp) == 11, "Normal Mira has an HP buffer")
	var archive = Mission.new(1, "res://data/maps/archive.json")
	check(int(archive.spec.turn_limit) == 9 and int(archive.spec.evac_turn_limit) == 9, "Normal archive gains extraction time")
	var players: Array = m.living("player")
	check(players.size() > 1, "rescue map has a squad")
	var soldier: Dictionary = players[0]
	m.apply_damage(soldier, int(soldier.hp))
	check(str(soldier.status) == "down" and int(soldier.bleedout) == 8, "zero HP starts bleedout")
	Bleed.player_turn(m)
	check(int(soldier.bleedout) == 7 and str(soldier.status) == "down", "first turn remains rescuable")
	soldier.stable = true
	Bleed.player_turn(m)
	check(int(soldier.bleedout) == 7, "stabilized soldier does not bleed")
	soldier.stable = false
	for turn in 7: Bleed.player_turn(m)
	check(str(soldier.status) == "dead", "unrescued soldier can die")
	Settings.difficulty = "hard"
	var hard = Combat.adopt(Mission.new(1, "res://data/maps/rescue.json"))
	check(int(hard.difficulty.get("bleedout_turns", 0)) == 0, "Hard rules unchanged")
	check(int(hard.difficulty.enemy_aim) == 20 and int(hard.difficulty.active_cap) == 7, "Hard campaign aim and cap retained")
	Settings.difficulty = "normal"
	print("W48 BALANCE RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
