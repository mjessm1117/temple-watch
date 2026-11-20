extends SceneTree
## Fixed boards exercise decisions and emitted events, not only score helpers.
const Mission = preload("res://scripts/combat_mission.gd")
const AI = preload("res://scripts/ai.gd")
const Plan = preload("res://scripts/w29c_ai_plan.gd")
const Tactics = preload("res://scripts/w38ai_tactics.gd")
const Shot = preload("res://scripts/shot.gd")
const Threat = preload("res://scripts/w24_threat_route.gd")
const Settings = preload("res://scripts/settings.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("W38AI %s: %s" % ["PASS" if ok else "FAIL", label])

func blank(seed_value: int = 3801) -> RefCounted:
	var m = Mission.new(seed_value, "res://data/maps/taris.json")
	m.spec.width = 16; m.spec.height = 14
	m.board.clear(); m.units.clear(); m.cover_hp.clear(); m.action_events.clear(); m.next_id = 0
	for y in 14: m.board.append("................")
	m.phase = "enemy"
	return m

func spawn(m: RefCounted, kind: String, at: Vector2i, group: int = -1) -> Dictionary:
	m._spawn(kind, at.x, at.y, group)
	var u: Dictionary = m.units.back()
	u.awake = true; u.spotted = true; u.ap = 2; u.ammo = 4; u.crit = 0
	return u

func events(m: RefCounted, actor: Dictionary, kind: String) -> Array:
	return m.action_events.filter(func(event): return int(event.get("actor", -1)) == int(actor.id) and str(event.get("kind", "")) == kind)

func attacks(m: RefCounted, actor: Dictionary) -> Array:
	return m.action_events.filter(func(event): return int(event.get("actor", -1)) == int(actor.id) and str(event.get("kind", "")) in ["attack", "intent"])

func focus_board() -> RefCounted:
	var m := blank()
	var weak := spawn(m, "soldier", Vector2i(3, 5))
	weak.hp = 4; weak.max_hp = 20; weak.marked_aim = 10
	var alternative := spawn(m, "medic", Vector2i(3, 9))
	alternative.hp = 20; alternative.max_hp = 20; alternative.medpacs = 2
	m.set_tile(Vector2i(2, 9), "c") # Flanked high-threat alternative is within 18 points.
	for i in 2:
		var e := spawn(m, "trooper", Vector2i(9, 5 + i), 0)
		e.aim = 75; e.damage = [2, 4]; e.range = 10.0; e.mob = 0
	var covered := spawn(m, "soldier", Vector2i(3, 11))
	covered.hp = 20; covered.max_hp = 20
	m.set_tile(Vector2i(4, 11), "c") # Existing pair setup has a tempting covered target.
	m.defer_resolution = true
	return m

func focus() -> void:
	var m := focus_board()
	var weak: Dictionary = m.units[0]
	var first: Dictionary = m.units[2]
	var second: Dictionary = m.units[3]
	check(str(Plan.setup(m, first).get("role", "")) == "overwatch", "focus fixture includes a covered distraction for the existing pair planner")
	var fired := {}
	AI.act(m, first, fired); AI.act(m, second, fired)
	var a := attacks(m, first); var b := attacks(m, second)
	check(a.size() == 1 and b.size() == 1 and int(a[0].target) == int(weak.id) and int(b[0].target) == int(weak.id), "two enemies actually keep focus on the marked exposed weak target")
	check(int(fired.get(int(weak.id), 0)) == 2, "focus counts both legal attack intents")
	check(int(first.ap) == 0 and int(second.ap) == 0, "focused shots obey the attack AP cost")
	for covered in [true, false]:
		m = focus_board(); weak = m.units[0]; first = m.units[2]
		if covered: m.set_tile(Vector2i(4, 5), "#")
		else: weak.hp = 0; weak.status = "down"
		AI.act(m, first, {int(weak.id):1})
		a = attacks(m, first)
		check(a.size() == 1 and int(a[0].target) == int(m.units[1].id), "actual target changes when the weak target %s" % ("gains full cover" if covered else "goes down"))
	m = focus_board(); first = m.units[2]; weak = m.units[0]
	AI.act(m, first, {int(weak.id):2})
	a = attacks(m, first)
	check(a.size() == 1 and int(a[0].target) == int(m.units[1].id), "after two shots the existing spread protection favors a sound alternative")
	m = focus_board(); first = m.units[2]; weak = m.units[0]
	m.difficulty = Settings.all().story
	m.units[1].hp = 0; m.units[4].hp = 0
	var capped_fired := {int(weak.id):2}
	AI.act(m, first, capped_fired)
	check(attacks(m, first).is_empty() and int(capped_fired[int(weak.id)]) == 2, "Story third attacker respects the two-shot cap even with only one exposed target")
	check(int(m.difficulty.active_cap) == 4, "Story active-enemy limit remains unchanged")
	var repeat := focus_board()
	var repeat_fired := {}
	AI.act(repeat, repeat.units[2], repeat_fired); AI.act(repeat, repeat.units[3], repeat_fired)
	var original := focus_board(); var original_fired := {}
	AI.act(original, original.units[2], original_fired); AI.act(original, original.units[3], original_fired)
	check(repeat.action_events == original.action_events, "fixed seed and board produce identical decisions and events")

func route_board() -> RefCounted:
	var m := blank(3802)
	var watcher := spawn(m, "soldier", Vector2i(8, 6))
	watcher.range = 5.0; watcher.overwatch = true; watcher.damage = [3, 3]; watcher.aim = 90
	var e := spawn(m, "trooper", Vector2i(2, 6))
	e.mob = 4; e.range = 8.0; e.aim = 110; e.hp = 20; e.max_hp = 20; e.disarmed = true
	m.set_tile(Vector2i(4, 7), "#")
	m.set_tile(Vector2i(3, 8), "#")
	return m

func ordinary_target_spread() -> void:
	var m := blank(3808)
	var first_target := spawn(m, "soldier", Vector2i(3, 5))
	var second_target := spawn(m, "soldier", Vector2i(3, 8))
	for p in [first_target, second_target]: p.hp = 20; p.max_hp = 20
	var first := spawn(m, "trooper", Vector2i(9, 5), 0)
	var second := spawn(m, "trooper", Vector2i(9, 6), 0)
	for e in [first, second]: e.mob = 0; e.range = 10.0; e.aim = 75; e.damage = [2, 4]
	m.defer_resolution = true
	check(int(AI.choose_target(m, first).id) == int(first_target.id) and int(AI.choose_target(m, second).id) == int(first_target.id), "ordinary-target fixture gives both shooters the same slightly better initial shot")
	var fired := {}
	AI.act(m, first, fired); AI.act(m, second, fired)
	var a := attacks(m, first); var b := attacks(m, second)
	check(a.size() == 1 and b.size() == 1 and int(a[0].target) == int(first_target.id) and int(b[0].target) == int(second_target.id), "actual second shooter spreads fire between healthy unmarked ordinary targets")
	check(int(fired.get(int(first_target.id), 0)) == 1 and int(fired.get(int(second_target.id), 0)) == 1 and int(first.ap) == 0 and int(second.ap) == 0, "ordinary spread records one legal shot per target without changing AP limits")

func finishing_shot_spread() -> void:
	for variant in ["two_unmarked_finishes", "marked_repeat", "healthy_alternative"]:
		var m := blank(3809)
		var priority := spawn(m, "medic", Vector2i(3, 5))
		priority.hp = 4; priority.max_hp = 20; priority.medpacs = 2
		var alternative := spawn(m, "guardian", Vector2i(3, 8))
		alternative.hp = 20 if variant == "healthy_alternative" else 4
		alternative.max_hp = 20
		var first := spawn(m, "trooper", Vector2i(9, 5), 0)
		var second := spawn(m, "trooper", Vector2i(9, 6), 0)
		for e in [first, second]: e.mob = 0; e.range = 10.0; e.aim = 65; e.damage = [2, 4]
		m.defer_resolution = true
		var fired := {}
		AI.act(m, first, fired)
		var a := attacks(m, first)
		check(a.size() == 1 and int(a[0].target) == int(priority.id) and int(fired.get(int(priority.id), 0)) == 1, "first shooter takes the exposed weak high-threat target: " + variant)
		if variant == "marked_repeat": priority.marked = true # Intent marker, no aim bonus.
		AI.act(m, second, fired)
		var b := attacks(m, second)
		var expected_id := int(alternative.id) if variant == "two_unmarked_finishes" else int(priority.id)
		check(b.size() == 1 and int(b[0].target) == expected_id, "actual finishing-shot choice respects marked focus and fresh exposed alternatives: " + variant)
		check(int(first.ap) == 0 and int(second.ap) == 0 and int(fired.get(expected_id, 0)) == (1 if variant == "two_unmarked_finishes" else 2), "finishing-shot choice records the correct target count and legal AP: " + variant)

func routes() -> void:
	var m := route_board()
	var watcher: Dictionary = m.units[0]; var e: Dictionary = m.units[1]
	var reach: Dictionary = m.paths(e, int(e.mob))
	var safe := Vector2i(3, 9); var exposed := Vector2i(3, 7)
	var rng_before: int = m.rng.state
	var units_before: Array = m.units.duplicate(true)
	var events_before: Array = m.action_events.duplicate(true)
	var risks := Tactics.route_risks(m, e, reach)
	check(m.rng.state == rng_before and m.units == units_before and m.action_events == events_before, "path risk evaluation leaves units, events, and RNG unchanged")
	check(reach.costs.has(safe) and reach.costs.has(exposed) and int(reach.costs[safe]) <= int(e.mob) and int(reach.costs[exposed]) <= int(e.mob), "two candidate routes each cost one AP")
	var safe_probe := e.duplicate(); safe_probe.x = safe.x; safe_probe.y = safe.y
	var exposed_probe := e.duplicate(); exposed_probe.x = exposed.x; exposed_probe.y = exposed.y
	var safe_shot := Shot.calculate(m, safe_probe, watcher)
	var exposed_shot := Shot.calculate(m, exposed_probe, watcher)
	check(bool(safe_shot.los) and bool(safe_shot.range_ok) and bool(exposed_shot.los) and bool(exposed_shot.range_ok) and safe_shot.hit == exposed_shot.hit, "candidate endpoints offer legal shots of equal offensive hit value")
	check(Threat.reaction_info(m, watcher, e, exposed).is_empty() and float(risks.get(exposed, {}).get("damage", 0.0)) > 0.0, "safe endpoint still carries danger from an earlier watched tile")
	check(float(risks.get(safe, {}).get("damage", -1.0)) == 0.0, "alternate cover route never enters the overwatch lane")
	var endpoint_only := Shot.pos(e)
	var endpoint_score := AI.destination_score(m, e, endpoint_only)
	for q in reach.costs:
		var score := AI.destination_score(m, e, q)
		if score > endpoint_score + 0.01: endpoint_only = q; endpoint_score = score
	var endpoint_path := Tactics.route(reach, Shot.pos(e), endpoint_only)
	check(endpoint_only == exposed and endpoint_path.any(func(q): return not Threat.reaction_info(m, watcher, e, q).is_empty()), "endpoint-only ranking chooses the covered destination whose canonical route crosses overwatch")
	var chosen := AI.choose_destination(m, e, int(e.mob))
	var chosen_path := Tactics.route(reach, Shot.pos(e), chosen)
	print("W38AI ROUTE chosen=", chosen, " safe=", safe, " exposed=", exposed, " path=", chosen_path)
	check(chosen == safe and chosen != endpoint_only and not chosen_path.is_empty() and chosen_path.all(func(q): return Threat.reaction_info(m, watcher, e, q).is_empty()), "route danger changes the actual destination to the equal-offense safe cover route")
	AI.act(m, e, {})
	var moves := events(m, e, "move")
	check(Shot.pos(e) == chosen and moves.size() == 1 and moves[0].path == chosen_path and bool(watcher.overwatch), "AI actor executes the scored path without consuming enemy overwatch")
	check(not m.action_events.any(func(event): return bool(event.get("reaction", false))), "safe route emits no reaction attack")

func bait_board() -> RefCounted:
	var m := blank(3803)
	var watcher := spawn(m, "soldier", Vector2i(5, 5))
	watcher.hp = 30; watcher.max_hp = 30; watcher.overwatch = true; watcher.range = 10.0
	watcher.damage = [2, 3]; watcher.aim = 80; watcher.mob = 0
	m.set_tile(Vector2i(6, 5), "c")
	var bait := spawn(m, "trooper", Vector2i(10, 5), 0)
	var flanker := spawn(m, "trooper", Vector2i(9, 8), 0)
	for e in [bait, flanker]: e.hp = 20; e.max_hp = 20; e.mob = 5; e.range = 10.0; e.aim = 80
	return m

func baiting() -> void:
	var m := bait_board()
	var watcher: Dictionary = m.units[0]; var bait: Dictionary = m.units[1]; var flanker: Dictionary = m.units[2]
	var plan: Dictionary = Plan.setup(m, bait)
	print("W38AI BAIT plan=", plan)
	check(str(plan.get("role", "")) == "bait", "healthy paired unit plans to draw the watcher for a reachable flank")
	if str(plan.get("role", "")) == "bait":
		var reach: Dictionary = m.paths(bait, int(bait.mob))
		var risk: Dictionary = Tactics.route_risks(m, bait, reach).get(plan.destination, {})
		var survival := (float(bait.hp) - float(risk.get("damage", 0.0))) / float(bait.max_hp)
		check(survival > Tactics.BAIT_SURVIVAL and float(bait.hp) > float(risk.get("worst", INF)), "chosen bait exceeds 60% expected remaining health and survives worst volley")
		var fired := {}
		AI.act(m, bait, fired)
		var reactions: Array = m.action_events.filter(func(event): return bool(event.get("reaction", false)) and int(event.get("target", -1)) == int(bait.id))
		check(reactions.size() == 1 and not bool(watcher.overwatch) and int(bait.hp) > 0, "actual bait movement draws and survives the overwatch shot")
		AI.act(m, flanker, fired)
		var followup := attacks(m, flanker)
		check(not events(m, flanker, "move").is_empty() and followup.size() == 1 and int(followup[0].target) == int(watcher.id), "ready ally actually moves and fires after bait clears the lane")
		check(bool(Shot.calculate(m, flanker, watcher).flanked), "follow-up shot comes from a real flank")
		check(int(bait.ap) >= 0 and int(flanker.ap) == 0, "bait and follow-up remain within legal AP")
	for variant in ["hurt", "lethal", "ally_spent", "ally_down", "ally_stunned", "ally_disarmed", "ally_rooted", "no_flank", "ready_watcher", "hold_line"]:
		m = bait_board(); watcher = m.units[0]; bait = m.units[1]; flanker = m.units[2]
		match variant:
			"hurt": bait.hp = 8
			"lethal": watcher.damage = [20, 20]
			"ally_spent": flanker.ap = 0
			"ally_down": flanker.hp = 0
			"ally_stunned": flanker.stunned = true
			"ally_disarmed": flanker.disarmed = true
			"ally_rooted": flanker.rooted = true
			"no_flank": flanker.mob = 0
			"ready_watcher": watcher.combo_tags = {"READY":-1}
			"hold_line": watcher.hold_line = true
		plan = Plan.setup(m, bait)
		check(str(plan.get("role", "")) != "bait", "bait rejected: " + variant)
		AI.act(m, bait, {})
		check(not m.action_events.any(func(event): return str(event.get("reason24", "")) == "Drawing Overwatch for ally") and not flanker.has("w38_flank"), "actual actor does not execute coordinated bait: " + variant)

func retreat_board(hurt: bool = true) -> RefCounted:
	var m := blank(3804)
	var player := spawn(m, "soldier", Vector2i(3, 6))
	player.hp = 30; player.max_hp = 30; player.range = 8.0; player.mob = 4; player.aim = 90
	var e := spawn(m, "trooper", Vector2i(8, 6))
	e.hp = 2 if hurt else 9; e.max_hp = 9; e.mob = 4; e.range = 10.0; e.aim = 90
	m.set_tile(Vector2i(10, 6), "#"); m.set_tile(Vector2i(10, 7), "#")
	return m

func retreat() -> void:
	var m := retreat_board()
	var e: Dictionary = m.units[1]; var player: Dictionary = m.units[0]
	var origin := Shot.pos(e)
	var original_cover := Shot.cover(m, origin, Shot.pos(player))
	var original_distance := Shot.distance(origin, Shot.pos(player))
	var original_safety := Tactics.safety(m, e, origin)
	AI.act(m, e, {})
	var destination := Shot.pos(e)
	var moves := events(m, e, "move")
	check(destination != origin and (Shot.cover(m, destination, Shot.pos(player)) > original_cover or Shot.distance(destination, Shot.pos(player)) > original_distance), "low-health actor ends in better cover or farther from credible fire")
	check(Tactics.safety(m, e, destination) > original_safety, "retreat improves survival against the same credible attacker")
	check(moves.size() == 1 and not str(moves[0].get("reason24", "")).is_empty() and not str(moves[0].get("reason27", "")).is_empty(), "retreat emits both existing intent-reason fields")
	check(attacks(m, e).is_empty() and events(m, e, "overwatch").size() == 1 and bool(e.overwatch), "hurt actor finishes on defensive overwatch instead of falling through to a shot")
	check(int(e.ap) == 0 and int(e.ammo) == 4, "move plus defensive overwatch spends legal AP and no ammunition")
	m = retreat_board(false); e = m.units[1]
	AI.act(m, e, {})
	check(attacks(m, e).size() == 1 and int(e.ap) == 0 and not bool(e.overwatch), "high-health control remains aggressive")
	for variant in ["no_ap", "disarmed", "rooted", "empty"]:
		m = retreat_board(); e = m.units[1]; origin = Shot.pos(e)
		match variant:
			"no_ap": e.ap = 0
			"disarmed": e.disarmed = true
			"rooted": e.rooted = true
			"empty": e.ammo = 0; e.ap = 1
		AI.act(m, e, {})
		check(int(e.ap) >= 0 and attacks(m, e).is_empty(), "retreat does not attack or overspend when " + variant)
		if variant in ["no_ap", "rooted"]: check(Shot.pos(e) == origin, variant + " actor does not move illegally")
		if variant in ["no_ap", "disarmed", "empty"]: check(not bool(e.overwatch), variant + " actor cannot claim an illegal overwatch")
	for variant in ["legal", "no_focus", "no_ap", "target_disarmed"]:
		m = blank(3805)
		player = spawn(m, "soldier", Vector2i(6, 6))
		player.hp = 30; player.max_hp = 30
		e = spawn(m, "acolyte", Vector2i(8, 6))
		e.hp = 2; e.max_hp = 9; e.mob = 0
		e.focus_left = int(m.abilities.push.focus)
		if variant == "no_focus": e.focus_left = 0
		if variant == "no_ap": e.ap = 0
		if variant == "target_disarmed": player.disarmed = true
		var ap_before := int(e.ap); var focus_before := int(e.focus_left)
		var gap_before := Shot.distance(Shot.pos(e), Shot.pos(player))
		AI.act(m, e, {})
		var pushes := events(m, e, "push")
		if variant == "legal":
			check(pushes.size() == 1 and Shot.distance(Shot.pos(e), Shot.pos(player)) > gap_before, "hurt Sith uses its existing Push to create distance")
			var expected_ap := 0 if bool(m.abilities.push.ends_turn) else ap_before - int(m.abilities.push.ap)
			check(int(e.ap) == expected_ap and int(e.focus_left) == focus_before - int(m.abilities.push.focus), "defensive class ability pays exactly its legal AP and Focus")
			check(not pushes.is_empty() and not str(pushes[0].get("reason24", "")).is_empty() and not str(pushes[0].get("reason27", "")).is_empty(), "defensive class ability emits both intent-reason fields")
		else:
			check(pushes.is_empty() and int(e.ap) == ap_before and int(e.focus_left) == focus_before, "hurt Sith preserves AP and Focus when Push cannot help: " + variant)
		check(attacks(m, e).is_empty(), "hurt Sith never falls through into a melee attack: " + variant)

func survival_regressions() -> void:
	var m := blank(3806)
	m.board.clear()
	for y in 14: m.board.append("################")
	for x in range(3, 9): m.set_tile(Vector2i(x, 6), ".")
	for q in [Vector2i(8, 5), Vector2i(8, 4), Vector2i(9, 4)]: m.set_tile(q, ".")
	var watcher := spawn(m, "soldier", Vector2i(3, 6))
	watcher.range = 8.0; watcher.aim = 90; watcher.damage = [3, 3]; watcher.overwatch = true
	var e := spawn(m, "trooper", Vector2i(7, 6))
	e.hp = 2; e.max_hp = 9; e.mob = 4; e.armor = 0
	var origin := Shot.pos(e); var hidden := Vector2i(9, 4)
	var reach: Dictionary = m.paths(e, int(e.mob))
	var risks := Tactics.route_risks(m, e, reach)
	var endpoint_score := Tactics.safety(m, e, hidden) - Tactics.penalty(risks, hidden) - Shot.distance(origin, hidden) * 0.2
	check(reach.costs.has(hidden) and endpoint_score > Tactics.safety(m, e, origin) and float(risks[hidden].worst) >= float(e.hp), "regression board tempts retreat toward hidden safety through a lethal watched corridor")
	AI.act(m, e, {})
	check(Shot.pos(e) == origin and events(m, e, "move").is_empty() and bool(e.overwatch), "hurt actor holds defensive overwatch when every retreat path risks a lethal crossing")
	check(int(e.hp) == 2 and bool(watcher.overwatch) and not m.action_events.any(func(event): return bool(event.get("reaction", false))), "rejecting the suicidal route preserves health and does not trigger the watcher")

	m = blank(3807)
	var first := spawn(m, "soldier", Vector2i(3, 6))
	var second := spawn(m, "soldier", Vector2i(3, 8))
	for p in [first, second]: p.range = 10.0; p.aim = 110; p.damage = [7, 7]; p.overwatch = true
	e = spawn(m, "heavy", Vector2i(9, 6))
	e.hp = 27; e.max_hp = 41; e.armor = 6; e.mob = 1
	var destination := Vector2i(8, 6)
	var armor_before := int(e.armor); var rng_before: int = m.rng.state
	reach = m.paths(e, 1); risks = Tactics.route_risks(m, e, reach)
	var risk: Dictionary = risks[destination]
	var unshredded := 0.0
	for p in [first, second]: unshredded += Tactics.expected_damage(p, e, Threat.reaction_info(m, p, e, destination))
	check(int(risk.volleys) == 2 and float(risk.damage) > unshredded + 0.5, "two-reaction estimate accounts for armor lost before the second shot")
	check(int(e.armor) == armor_before and m.rng.state == rng_before, "conservative volley estimate leaves real armor and RNG unchanged")
	check(Tactics.survivable(e, {"damage":unshredded, "worst":risk.worst}) and not Tactics.survivable(e, risk), "armor-shred risk rejects bait that would falsely exceed the 60% survival threshold")

	m = bait_board(); m.turn = 2
	var bait: Dictionary = m.units[1]; var flanker: Dictionary = m.units[2]
	bait.setup29_done = true; flanker.setup29_done = true
	var fired := {}
	AI.act(m, bait, fired); AI.act(m, flanker, fired)
	check(m.action_events.any(func(event): return str(event.get("reason24", "")) == "Drawing Overwatch for ally"), "a pair that completed legacy setup can actually bait a new watcher on a later turn")
	check(attacks(m, flanker).size() == 1 and bool(Shot.calculate(m, flanker, m.units[0]).flanked), "previous setup does not prevent the later ally flank and shot")

func run() -> void:
	Settings.difficulty = "normal"
	focus()
	ordinary_target_spread()
	finishing_shot_spread()
	routes()
	baiting()
	retreat()
	survival_regressions()
	print("W38AI RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
