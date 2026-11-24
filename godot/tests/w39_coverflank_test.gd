extends SceneTree
## W39 shared geometry, equation and execution contract; deliberately no balance claims.
const Mission = preload("res://scripts/combat_mission.gd")
const Shot = preload("res://scripts/shot.gd")
const Cover = preload("res://scripts/w29c_cover.gd")
const Tactics = preload("res://scripts/w33b_tile_tactics.gd")
const AI = preload("res://scripts/ai.gd")
const Risk = preload("res://scripts/w38ai_tactics.gd")
const Threat = preload("res://scripts/w24_threat_route.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("COVERFLANK %s: %s" % ["PASS" if ok else "FAIL", label])

func blank() -> RefCounted:
	var m = Mission.new(3901, "res://data/maps/taris.json")
	m.spec.width = 14; m.spec.height = 14; m.board.clear(); m.units.clear(); m.cover_hp.clear(); m.action_events.clear()
	for y in 14: m.board.append("..............")
	m._spawn("trooper", 3, 6, -1); m._spawn("soldier", 6, 6, -1)
	for u in m.units:
		u.aim = 60; u.crit = 7; u.range = 12; u.damage = [3, 6]; u.hp = 20; u.max_hp = 20
		u.defense = 0; u.armor = 1; u.ap = 2; u.ammo = 4; u.awake = true; u.spotted = true; u.concealed = false
	m.phase = "enemy"
	return m

func at(u: Dictionary, p: Vector2i) -> void: u.x = p.x; u.y = p.y

func shot(m: RefCounted, melee: bool = false, modifier: int = 0) -> Dictionary:
	return Shot.calculate(m, m.units[0], m.units[1], melee, modifier)

func amount(lines: Array, label: String) -> int:
	for item in lines:
		if str(item[0]) == label: return int(item[1])
	return 0

func total(lines: Array) -> int:
	var value := 0
	for item in lines: value += int(item[1])
	return value

func equation(info: Dictionary, label: String) -> void:
	check(info.has_all(["hit_lines", "crit_lines", "raw_hit", "raw_crit", "damage", "legal"]), label + " complete contract")
	check(info.lines == info.hit_lines and total(info.lines) == int(info.raw_hit) and int(info.hit) == clampi(total(info.lines), 5, 95), label + " hit equation")
	check(total(info.crit_lines) == int(info.raw_crit) and int(info.crit) == clampi(total(info.crit_lines), 0, 100), label + " crit equation")
	check(not info.lines.any(func(item): return str(item[0]).to_lower().contains("crit")), label + " crit never in hit lines")
	check(bool(info.legal) == (bool(info.los) and bool(info.range_ok)), label + " legal geometry")

func cardinal_and_corners() -> void:
	var center := Vector2i(6, 6)
	for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		for tile in ["c", "h", "k", "#"]:
			var m := blank()
			m.set_tile(center + d, tile); at(m.units[0], center + d * 3)
			var front := shot(m)
			var penalty := 40 if tile == "#" else 20
			check(bool(front.legal) and int(front.cover) == penalty and not bool(front.flanked) and int(front.raw_hit) == 60 - penalty, "%s %s protected side" % [d, tile])
			at(m.units[0], center - d * 3)
			var flank := shot(m)
			check(bool(flank.legal) and bool(flank.flanked) and int(flank.cover) == 0 and amount(flank.lines, "Flank aim") == 20 and int(flank.crit) == 57, "%s %s opposite side exposes" % [d, tile])
			check(int(flank.raw_hit) - int(front.raw_hit) == penalty + 20 and flank.damage == front.damage, "%s %s probability swing leaves damage unchanged" % [d, tile])
			equation(front, "front %s %s" % [d, tile]); equation(flank, "flank %s %s" % [d, tile])
	for diagonal in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		var m := blank()
		at(m.units[0], center + diagonal * 3)
		m.set_tile(center + Vector2i(diagonal.x, 0), "c")
		m.set_tile(center + Vector2i(0, diagonal.y), "#")
		check(int(shot(m).cover) == 40, "%s corner chooses strongest facing cover" % diagonal)
		m.set_tile(center + Vector2i(0, diagonal.y), ".")
		check(int(shot(m).cover) == 20, "%s single facing corner still protects" % diagonal)
		at(m.units[0], center - diagonal * 3)
		check(bool(shot(m).flanked), "%s opposite diagonal is exposed" % diagonal)
	var m := blank()
	m.set_tile(Vector2i(5, 6), "#"); at(m.units[0], Vector2i(5, 3))
	var before := shot(m)
	at(m.units[0], Vector2i(6, 3))
	var after := shot(m)
	check(int(before.cover) == 40 and int(after.cover) == 0 and bool(after.flanked) and int(after.raw_hit) - int(before.raw_hit) == 60, "one-tile side move crosses protected x side")
	at(m.units[0], Vector2i(3, 5)); m.set_tile(Vector2i(5, 6), "."); m.set_tile(Vector2i(6, 5), "#")
	before = shot(m); at(m.units[0], Vector2i(3, 6)); after = shot(m)
	check(int(before.cover) == 40 and int(after.cover) == 0 and bool(after.flanked), "one-tile side move crosses protected y side")

func heights_and_status() -> void:
	var m := blank()
	var open := shot(m)
	check(not Shot.in_cover(m, Shot.pos(m.units[1])) and bool(open.flanked) and int(open.hit) == 80 and int(open.crit) == 57, "never-covered open ground gets aim and crit exposure")
	check(open.damage.normal == [2, 5] and open.damage.critical == [4, 7] and int(open.damage.armor) == 1, "normal and crit damage subtract armor")
	m.units[1].hunkered = true
	var hunker := shot(m)
	check(bool(hunker.flanked) and amount(hunker.lines, "Flank aim") == 20 and amount(hunker.lines, "Defense") == -30 and int(hunker.crit) == 7, "hunker retains flank aim and base crit while adding defense")
	m.units[1].combo_tags = {"MARKED":0}
	hunker = shot(m)
	check(int(hunker.crit) == 17 and amount(hunker.crit_lines, "Hunker blocks flank critical") == -50, "hunker preserves marked crit bonus")
	equation(hunker, "hunker marked")
	m.units[1].hunkered = false; m.units[1].combo_tags = {}
	m.set_tile(Vector2i(5, 6), "c"); m.set_tile(Vector2i(3, 6), "^")
	var high := shot(m)
	check(int(high.cover) == 20 and amount(high.lines, "High ground aim") == 20 and int(high.height_delta) == 1, "one-tier advantage retains half cover")
	m.set_tile(Vector2i(3, 6), "M"); high = shot(m)
	check(int(high.cover) == 0 and bool(high.flanked) and amount(high.lines, "Flank aim") == 20, "two-tier advantage sees over half cover")
	m.set_tile(Vector2i(5, 6), "#"); high = shot(m)
	check(int(high.cover) == 20 and not bool(high.flanked), "two-tier advantage reduces full cover by one tier")
	m.set_tile(Vector2i(3, 6), "."); m.set_tile(Vector2i(5, 6), ".")
	for tier in ["^", "M"]:
		m.set_tile(Vector2i(6, 6), tier)
		var low := shot(m)
		check(amount(low.lines, "Target high ground defense") == (-10 if tier == "^" else -20), "%s elevated target defense" % tier)
		m.set_tile(Vector2i(6, 6), "."); m.set_tile(Vector2i(5, 6), tier)
		check(int(shot(m).cover) == (20 if tier == "^" else 40), "%s raised neighboring terrain grants cover" % tier)
		m.set_tile(Vector2i(5, 6), ".")
	m.set_tile(Vector2i(5, 6), "#")
	for tag in ["EXPOSED", "LIFTED"]:
		m.units[1].combo_tags = {tag:0}
		check(int(shot(m).cover) == 0 and bool(shot(m).flanked), tag + " removes effective cover")
	m.units[1].combo_tags = {}; m.set_tile(Vector2i(5, 6), ".")
	m.units[0].aim = 120; m.units[0].crit = 80
	var capped := shot(m)
	check(int(capped.hit) == 95 and int(capped.crit) == 100, "upper hit and crit caps")
	equation(capped, "upper cap")
	m.units[0].aim = -50; m.units[0].crit = -80
	capped = shot(m)
	check(int(capped.hit) == 5 and int(capped.crit) == 0, "lower hit and crit caps")
	equation(capped, "lower cap")
	m.units[0].aim = 60; m.units[0].buff_aim = 5; m.units[0].debuff_aim = -3
	m.units[1].marked_aim = 4; m.units[1].combo_tags = {"MARKED":0}
	var modified := shot(m, false, -7)
	check(amount(modified.lines, "Base aim") == 60 and amount(modified.lines, "Ability") == -7 and int(modified.raw_hit) == 99, "base aim and other modifiers remain independently explained")
	equation(modified, "modified")

func destruction() -> void:
	var m := blank()
	var p := Vector2i(5, 6)
	m.set_tile(p, "#")
	var full := shot(m)
	check(int(full.cover) == 40 and full.cover_after_shot.on_hit == "#", "intact full cover and chip preview")
	m.damage_cover(p, 3, {"kind":"test"})
	var before := shot(m)
	check(int(before.cover_after_shot.hp) == 5 and before.cover_after_shot.on_hit == "c", "preview predicts next shot cracking full cover")
	Cover.shot_chip(m, m.units[0], m.units[1], "shoot", "hits")
	var cracked := shot(m)
	check(m.tile(p) == "c" and int(cracked.cover) == 20 and int(cracked.raw_hit) == int(full.raw_hit) + 20, "actual shot chip cracks full to half")
	m.damage_cover(p, 3, {"kind":"test"})
	check(shot(m).cover_after_shot.on_miss == "r", "preview predicts next miss breaking weak half cover")
	Cover.shot_chip(m, m.units[0], m.units[1], "shoot", "misses")
	var rubble := shot(m)
	check(m.tile(p) == "r" and int(rubble.cover) == 0 and bool(rubble.flanked) and int(rubble.raw_hit) == int(full.raw_hit) + 60, "break immediately exposes target with sixty-point swing")
	check(full.damage == cracked.damage and cracked.damage == rubble.damage, "cover destruction never reduces weapon damage")
	check(rubble.cover_after_shot.is_empty() and m.action_events.any(func(e): return e.kind == "cover_break"), "destroyed cover preview clears and emits terrain event")

func legality_and_consumers() -> void:
	var m := blank()
	m.units[0].range = 2
	var info := shot(m)
	check(not bool(info.legal) and not bool(info.range_ok) and not bool(info.flanked) and amount(info.lines, "Flank aim") == 0 and int(info.crit) == 7, "out-of-range open target gets no flank bonus")
	check(not m.shot(int(m.units[0].id), int(m.units[1].id)), "execution rejects out-of-range shot")
	m.units[0].range = 12; at(m.units[0], Vector2i(2, 6)); m.set_tile(Vector2i(4, 6), "#")
	info = shot(m)
	check(not bool(info.los) and not bool(info.legal) and not bool(info.flanked) and amount(info.lines, "Flank aim") == 0, "blocked LOS gets no legal flank")
	check(not AI.can_attack_from(m, m.units[0], Shot.pos(m.units[0])) and not m.shot(int(m.units[0].id), int(m.units[1].id)), "AI and execution reject blocked shot")
	check(info.cover_after_shot.is_empty(), "illegal shot has no cover destruction prediction")
	m.set_tile(Vector2i(4, 6), "."); m.units[0].range = 5
	info = shot(m)
	check(amount(info.lines, "Range") == -3 and int(info.hit) == 77, "legal range penalty remains separate from flank aim")
	equation(info, "legal ranged")
	at(m.units[0], Vector2i(5, 6))
	var melee := shot(m, true)
	check(not bool(melee.flanked) and amount(melee.lines, "Flank aim") == 0 and int(melee.crit) == 7, "melee never gains ranged flank bonuses")
	at(m.units[0], Vector2i(3, 6)); m.units[0].range = 12
	m.defer_resolution = true; info = shot(m)
	check(AI.can_attack_from(m, m.units[0], Shot.pos(m.units[0])) and AI.choose_target(m, m.units[0]) == m.units[1], "AI accepts the shared legal exposed shot")
	check(m.shot(int(m.units[0].id), int(m.units[1].id)), "actual shot accepts shared result")
	var intents: Array = m.action_events.filter(func(e): return e.kind == "intent")
	check(intents.size() == 1 and intents[0].info == info, "execution stores exact preview equation and damage contract")
	var target_tile := Shot.pos(m.units[1])
	var occupied := Tactics.read(m, target_tile)
	at(m.units[1], Vector2i(12, 12))
	var empty := Tactics.read(m, target_tile)
	check(int(occupied.flanked_by) == 1 and int(empty.flanked_by) == 1, "empty and occupied open tile previews agree")
	m.set_tile(Vector2i(5, 6), "c")
	check(int(Tactics.read(m, target_tile).flanked_by) == 0 and Tactics.read(m, target_tile).cover.west == "half", "empty tile preview respects directional cover")
	m.set_tile(Vector2i(3, 6), "M")
	check(int(Tactics.read(m, target_tile).flanked_by) == 1, "empty tile preview shares effective elevation cover")
	m.units[0].range = 1
	check(int(Tactics.read(m, target_tile).flanked_by) == 0, "empty tile preview excludes illegal shots")
	m = blank(); at(m.units[0], Vector2i(2, 6)); m.set_tile(Vector2i(4, 6), "#")
	m.units[0].side = "player"; m.units[1].side = "enemy"
	m._spawn("soldier", 6, 3, -1); m.units[2].passives = ["spotter"]
	info = shot(m)
	check(not Shot.los(m, Shot.pos(m.units[0]), Shot.pos(m.units[1])) and bool(info.legal) and bool(info.flanked), "living spotter preserves legal indirect exposure bonus")
	m.units[2].hp = 0
	check(not bool(shot(m).legal) and not bool(shot(m).flanked), "dead spotter cannot legalize blocked shot")

func migrated_regressions() -> void:
	var m := blank()
	m.units[0].aim = 80
	var level := shot(m)
	m.set_tile(Shot.pos(m.units[1]), "^")
	var below := shot(m)
	check(int(below.raw_hit) == int(level.raw_hit) - 10 and int(below.hit) == clampi(int(below.raw_hit), 5, 95), "height penalty applies before hit cap")
	print("COVERFLANK MEASURE height: level raw=%d hit=%d; below raw=%d hit=%d" % [level.raw_hit, level.hit, below.raw_hit, below.hit])
	m = blank(); m.units.clear()
	m._spawn("soldier", 3, 6, -1); m._spawn("soldier", 3, 8, -1); m._spawn("heavy", 9, 6, -1)
	var first: Dictionary = m.units[0]; var second: Dictionary = m.units[1]; var mover: Dictionary = m.units[2]
	for watcher in [first, second]:
		watcher.range = 10.0; watcher.aim = 110; watcher.damage = [7, 7]; watcher.crit = 0; watcher.overwatch = true; watcher.ammo = 4
	mover.hp = 29; mover.max_hp = 41; mover.armor = 6; mover.mob = 1
	var destination := Vector2i(8, 6)
	var armor_before := int(mover.armor); var rng_before: int = m.rng.state
	var reach: Dictionary = m.paths(mover, 1)
	var risk: Dictionary = Risk.route_risks(m, mover, reach)[destination]
	var unshredded := 0.0
	for watcher in [first, second]: unshredded += Risk.expected_damage(watcher, mover, Threat.reaction_info(m, watcher, mover, destination))
	check(int(risk.volleys) == 2 and float(risk.damage) > unshredded + 0.5, "open-ground crit still accounts for second reaction armor shred")
	check(int(mover.armor) == armor_before and m.rng.state == rng_before, "reaction risk remains read-only")
	check(Risk.survivable(mover, {"damage":unshredded, "worst":risk.worst}) and not Risk.survivable(mover, risk), "29-HP fixture isolates armor-shred survival threshold under exposure rules")
	print("COVERFLANK MEASURE risk: unshredded=%.2f shredded=%.2f; remaining=%.2f%% versus %.2f%%" % [unshredded, risk.damage, (float(mover.hp) - unshredded) / mover.max_hp * 100.0, (float(mover.hp) - float(risk.damage)) / mover.max_hp * 100.0])

func run() -> void:
	cardinal_and_corners()
	heights_and_status()
	destruction()
	legality_and_consumers()
	migrated_regressions()
	print("W39 COVERFLANK TEST RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
