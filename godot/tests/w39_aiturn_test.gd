extends SceneTree
const Mission = preload("res://scripts/combat_mission.gd")
const AI = preload("res://scripts/ai.gd")
const Plan = preload("res://scripts/w29c_ai_plan.gd")
const Tactics = preload("res://scripts/w38ai_tactics.gd")
const Special = preload("res://scripts/enemy11_tactics.gd")
const Shot = preload("res://scripts/shot.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("W39AITURN %s: %s" % ["PASS" if ok else "FAIL", label])
func blank() -> RefCounted:
	var m = Mission.new(3901, "res://data/maps/taris.json")
	m.spec.width = 16; m.spec.height = 14
	m.board.clear(); m.units.clear(); m.cover_hp.clear(); m.action_events.clear(); m.next_id = 0
	for y in 14: m.board.append("................")
	m.phase = "enemy"; m.defer_resolution = true
	return m
func spawn(m: RefCounted, kind: String, at: Vector2i) -> Dictionary:
	m._spawn(kind, at.x, at.y, -1)
	var u: Dictionary = m.units.back()
	u.awake = true; u.spotted = true; u.ap = 2; u.ammo = 4; u.crit = 0
	return u
func flank_board() -> RefCounted:
	var m := blank()
	var p := spawn(m, "soldier", Vector2i(5, 5)); p.hp = 30; p.max_hp = 30
	m.set_tile(Vector2i(6, 5), "c")
	var e := spawn(m, "trooper", Vector2i(9, 5)); e.mob = 5; e.range = 10.0; e.aim = 200; e.hp = 20; e.max_hp = 20
	return m
func ai_flanks() -> void:
	var m := flank_board(); var p: Dictionary = m.units[0]; var e: Dictionary = m.units[1]
	var before := Shot.calculate(m, e, p)
	var destination := AI._flank_route(m, e, p)
	var probe := e.duplicate(); probe.x = destination.x; probe.y = destination.y
	var after := Shot.calculate(m, probe, p)
	check(bool(before.los) and bool(before.range_ok) and not bool(before.flanked) and Tactics.legal_flank(after) and int(before.hit) == int(after.hit), "fixed board offers equivalent legal hit odds with a directional flank")
	var units_before: Array = m.units.duplicate(true); var rng_before: int = m.rng.state
	AI._flank_route(m, e, p)
	check(m.units == units_before and m.rng.state == rng_before and m.action_events.is_empty(), "flank preview does not mutate units, RNG or events")
	AI.act(m, e, {})
	print("W39AITURN FLANK destination=", destination, " actual=", Shot.pos(e))
	var moves: Array = m.action_events.filter(func(ev): return ev.kind == "move")
	var shots: Array = m.action_events.filter(func(ev): return ev.kind == "intent")
	check(Shot.pos(e) == destination and moves.size() == 1 and shots.size() == 1 and Tactics.legal_flank(shots[0].info), "enemy executes the canonical flank and queues its legal shot")
	check(moves.size() == 1 and int(moves[0].get("target", -1)) == int(p.id) and bool(moves[0].get("flanked", false)), "move warning metadata identifies the actual flanked shot target")
	var readout: Script = load("res://scripts/w27b_decision_preview.gd")
	if readout.has_method("incoming_at"):
		var incoming: Dictionary = readout.call("incoming_at", m, p, Shot.pos(p))
		check(str(e.name) in incoming.flanks, "READOUT incoming warning names the enemy at its actual chosen flank destination")
	else:
		print("W39AITURN PENDING INTEGRATION: READOUT incoming_at contract not present")
	check(int(e.ap) == 0 and int(e.ammo) == 4 and int(p.hp) == 30, "flank pays AP while ammo and damage remain deferred until shot resolution")
	var ammo_before := int(e.ammo)
	if not shots.is_empty(): m.resolve_intent(shots[0])
	check(int(e.ammo) == ammo_before - 1 and int(p.hp) < 30, "resolving the queued flank applies damage and consumes one round")
	# The raw geometry result cannot create a legal flank through a wall or beyond range.
	var raw := after.duplicate(); raw.los = false
	check(not Tactics.legal_flank(raw), "blocked geometry is not a legal flank")
	raw = after.duplicate(); raw.range_ok = false
	check(not Tactics.legal_flank(raw), "out-of-range geometry is not a legal flank")

func flank_target_contract() -> void:
	var m := flank_board(); var first: Dictionary = m.units[0]; var e: Dictionary = m.units[1]
	var second := spawn(m, "soldier", Vector2i(5, 8)); second.hp = 30; second.max_hp = 30
	m.set_tile(Vector2i(4, 8), "c")
	var protected := Shot.calculate(m, e, first); var exposed := Shot.calculate(m, e, second)
	check(int(protected.hit) == int(exposed.hit) and not Tactics.legal_flank(protected) and Tactics.legal_flank(exposed) and int(AI.choose_target(m, e).id) == int(second.id), "target selection prefers a legal flank over equal protected hit odds")
	var fired := {int(first.id):2}
	AI._move24(m, e, Vector2i(5, 4), "Flank route", {}, fired)
	var chosen := AI.choose_target(m, e, fired)
	var moves: Array = m.action_events.filter(func(ev): return ev.kind == "move")
	check(not chosen.is_empty() and int(chosen.id) == int(second.id) and moves.size() == 1 and int(moves[0].get("target", -1)) == int(chosen.id), "move warning respects the same target choice and repeat-fire brake as the following shot")

func lethal_flanks() -> void:
	var m := flank_board(); var p: Dictionary = m.units[0]; var e: Dictionary = m.units[1]
	p.overwatch = true; p.range = 20.0; p.aim = 200; p.damage = [30, 30]
	e.hp = 9; e.max_hp = 9
	var origin := Shot.pos(e)
	check(AI._flank_route(m, e, p) == origin and Plan.flank_destination(m, e, p, -1, true) == origin, "ordinary and pair flank planners reject a lethal overwatch crossing")
	AI.act(m, e, {})
	check(Shot.pos(e) == origin and not m.action_events.any(func(ev): return ev.kind == "move" or bool(ev.get("reaction", false))) and bool(p.overwatch), "actor keeps the protected shot instead of dying to reach a flank")

func escape_flank() -> void:
	var m := blank()
	var p := spawn(m, "soldier", Vector2i(3, 6)); p.range = 8.0; p.mob = 4; p.aim = 90; p.hp = 30; p.max_hp = 30
	var e := spawn(m, "trooper", Vector2i(8, 6)); e.hp = 9; e.max_hp = 9; e.mob = 4; e.range = 10.0; e.aim = 30
	m.set_tile(Vector2i(9, 6), "c"); m.set_tile(Vector2i(10, 6), "#"); m.set_tile(Vector2i(10, 7), "#")
	var origin := Shot.pos(e); var before := Tactics.safety(m, e, origin)
	check(Tactics.incoming_flank(m, e, origin), "retreat starts under a real legal player flank")
	AI.act(m, e, {})
	print("W39AI ESCAPE ", origin, " -> ", Shot.pos(e))
	check(Shot.pos(e) != origin and not Tactics.incoming_flank(m, e, Shot.pos(e)) and Tactics.safety(m, e, Shot.pos(e)) > before, "healthy enemy leaves the player flank for improved safety")
	check(m.action_events.any(func(ev): return ev.kind == "move" and ev.get("reason24", "") == "Escaping flank"), "retreat has a readable escaping-flank intent")
	var moves: Array = m.action_events.filter(func(ev): return ev.kind == "move")
	var shots: Array = m.action_events.filter(func(ev): return ev.kind == "intent" and int(ev.actor) == int(e.id))
	check(moves.size() == 1 and shots.size() == 1 and int(shots[0].info.hit) < 55 and shots[0].from == Shot.pos(e), "escape spends only one reposition and answers even a lower-odds shot from safety")
	check(int(e.ap) == 0 and int(e.hp) == 9, "escape preserves legal AP and does not invent HP buffs")

func assassin_geometry() -> void:
	var m := blank()
	var p := spawn(m, "soldier", Vector2i(5, 5)); p.hp = 30; p.max_hp = 30
	m.set_tile(Vector2i(6, 5), "c")
	var e := spawn(m, "trooper", Vector2i(8, 5)); e.range = 1.5; e.mob = 5; e.hp = 20; e.max_hp = 20
	var destination := Special.flank(m, e, p)
	var probe := e.duplicate(); probe.x = destination.x; probe.y = destination.y
	check(Shot.distance(destination, Shot.pos(p)) <= 1.5 and Tactics.legal_flank(Shot.calculate(m, probe, p)), "assassin approach uses Shot side geometry at a legal strike distance")
	p.overwatch = true; p.range = 20.0; p.damage = [30, 30]
	check(Special.flank(m, e, p) == Shot.pos(e), "assassin does not cross lethal overwatch for its flank")

func run() -> void:
	preload("res://scripts/settings.gd").difficulty = "normal"
	ai_flanks(); flank_target_contract(); lethal_flanks(); escape_flank(); assassin_geometry()
	await live_resolution()
	print("W39AITURN RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func live_resolution() -> void:
	root.size = Vector2i(844, 390)
	root.content_scale_size = root.size
	var game: Node3D = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.demo_mode = true; game.animate_headless = true; game.set_process(false)
	game.action_camera = true; game.villain_seen = true
	var m := blank()
	m.phase = "player"; m.defer_resolution = false
	var victim := spawn(m, "soldier", Vector2i(6, 5)); victim.hp = 1; victim.defense = -100
	var survivor := spawn(m, "soldier", Vector2i(3, 7)); survivor.hp = 100; survivor.max_hp = 100
	var enemy := spawn(m, "trooper", Vector2i(3, 5)); enemy.mob = 0; enemy.aim = 200; enemy.range = 10.0; enemy.damage = [4, 4]
	var second := spawn(m, "trooper", Vector2i(3, 4)); second.mob = 0; second.aim = 200; second.range = 10.0; second.damage = [2, 2]
	game.mission = m; game.selected_id = int(victim.id)
	game._build_terrain(); game._refresh_figures(); game._refresh()
	var observed := {"hits":0, "kills":0, "locked":true, "hit_times":[]}
	game.battle_event.connect(func(kind: String, _actor: String, _target: String, _payload: Dictionary) -> void:
		if kind in ["hit", "kill"]:
			observed[kind + "s"] += 1
			observed.locked = observed.locked and game.is_input_busy24() and game.playing_enemy_events and m.presentation_active)
	game.battle_event.connect(func(kind: String, _actor: String, _target: String, _payload: Dictionary) -> void:
		if kind == "hit": observed.hit_times.append(Time.get_ticks_msec()))
	var ammo_before := int(enemy.ammo) + int(second.ammo)
	game._end_turn()
	check(game.playing_enemy_events and game.is_input_busy24() and m.presentation_active, "committed End Turn locks actions before deferred enemy resolution")
	game._attack(int(enemy.id), "shoot")
	game._end_turn()
	check(int(enemy.ammo) + int(second.ammo) == ammo_before, "player attack and duplicate End Turn cannot resolve during enemy framing")
	var started := Time.get_ticks_msec()
	while game.playing_enemy_events or m.phase == "enemy" or game.is_input_busy24():
		if Time.get_ticks_msec() - started > 10000: break
		await process_frame
	check(not game.playing_enemy_events and not game.is_input_busy24() and m.phase == "player", "control returns only after enemy resolution and camera input lock finish")
	check(bool(observed.locked) and int(observed.hits) == 2 and int(observed.kills) == 1, "two real hits and selected player's death retain the input lock through their outcomes")
	check(observed.hit_times.size() == 2 and int(observed.hit_times[1]) - int(observed.hit_times[0]) >= 550, "decisive kill stays legible before the next enemy impact")
	check(int(victim.hp) == 0 and int(survivor.hp) < 100 and int(enemy.ammo) + int(second.ammo) == ammo_before - 2, "real damage, target death and one ammo per shot are preserved")
	check(m.action_events.is_empty() and not m.defer_resolution and not m.presentation_active, "handoff has no unresolved important events or deferred damage")
	check(game.selected_id == int(survivor.id) and int(survivor.ap) == 2, "handoff selects the surviving ready player")
	check(game.cam.trace.count("impact_%d" % int(enemy.id)) == 1 and game.cam.trace.count("impact_%d" % int(second.id)) == 1, "each armed enemy outcome is presented exactly once")
	game.queue_free()
	for i in 4: await process_frame
