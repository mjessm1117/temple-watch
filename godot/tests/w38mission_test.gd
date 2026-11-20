extends SceneTree

const Mission = preload("res://scripts/mission.gd")
const Maps = preload("res://scripts/map_catalog.gd")
const Validator = preload("res://scripts/map_validator.gd")
const Shot = preload("res://scripts/shot.gd")
const Objectives = preload("res://scripts/mission_objectives.gd")
const Pressure = preload("res://scripts/mission_pressure.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
const Battle = preload("res://scripts/campaign/battle_bridge.gd")
const Integration = preload("res://scripts/campaign/integration.gd")
const Route = preload("res://scripts/w36route_objective.gd")
const Settings = preload("res://scripts/settings.gd")

const SWEEP := "temple_sweep"
const EXTRACT := "temple_extract"
const SEED := 17
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures += 1
	print("PASS: " if ok else "FAIL: ", label)
	return ok

func run() -> void:
	Settings.difficulty = "normal"
	var maps_ok := true
	for id in [SWEEP, EXTRACT]:
		var path := Maps.resolve(id)
		if check(path == "res://data/maps/%s.json" % id and FileAccess.file_exists(path), "%s resolves to its own authored map" % id):
			check_map(mission(id))
		else:
			maps_ok = false
	if maps_ok:
		sweep_order([0, 1])
		sweep_order([1, 0])
		sweep_reveal_and_loss()
		extract_quota()
		extract_clock()
		extract_route()
		campaign_progression()
	print("W38MISSION RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func mission(id: String) -> RefCounted:
	return Mission.new(SEED, Maps.resolve(id))

func check_map(m: RefCounted) -> void:
	var id := str(m.spec.id)
	var report := Validator.validate(m)
	check(report.ok, "%s validates two wide paths and its anchors (%s)" % [id, report.errors])
	var start := Maps.point(m.spec.route_validation.start)
	var positions := {}
	for u in m.units:
		var at := Shot.pos(u)
		check(m.passable(at) and not positions.has(at) and not Validator.path(m.board, start, at).is_empty(),
			"%s %s spawn %s has an unblocked, unique, reachable tile" % [id, u.side, at])
		positions[at] = true
	for anchor in m.spec.entries + m.spec.evac:
		var at := Maps.point(anchor)
		check(m.passable(at) and not Validator.path(m.board, start, at).is_empty(), "%s entry/evac %s is reachable" % [id, at])
	for anchor in m.spec.evac:
		check(m.tile(Maps.point(anchor)) == "E", "%s evacuation tile %s is marked" % [id, anchor])
	if id == SWEEP:
		var pockets: Array = m.spec.objective.pockets
		if not check(m.spec.family == SWEEP and pockets.size() == 2, "sweep defines its family and two pockets"): return
		check(int(pockets[0].group) != int(pockets[1].group), "sweep assigns separate hostile groups")
		for pocket in pockets:
			var at := Maps.point(pocket.at)
			check(pocket.at in m.spec.objective.points and m.passable(at) and not Validator.path(m.board, start, at).is_empty(),
				"sweep pocket %s is marked and reachable" % pocket.name)
			check(int(pocket.entry) >= 0 and int(pocket.entry) < m.spec.entries.size() and has_hostiles(m, int(pocket.group)),
				"sweep pocket %s assigns hostiles and a landing entry" % pocket.name)
	else:
		check(m.spec.family == "squad_extract" and m.living("player").size() == 6 and m.spec.evac.size() >= 4,
			"extract authors six deployed squad members and space for the quota")

func has_hostiles(m: RefCounted, group: int) -> bool:
	return m.living("enemy").any(func(u): return int(u.group) == group)

func sweep_status(m: RefCounted, count: int, phase: String, context: String) -> void:
	var status: Dictionary = m.objective_status()
	check(str(status.label).contains("%d/2" % count) and int(status.get("pockets_cleared", -1)) == count
		and str(status.phase) == phase and int(status.turns_left) == -1 and m.objective_state.done.size() == count,
		"%s shows %d/2 in %s without a deadline" % [context, count, phase])

func sweep_order(order: Array) -> void:
	var m := mission(SWEEP)
	var label := "sweep %d then %d" % order
	var squad: Array = m.living("player")
	sweep_status(m, 0, "primary", label)
	check(m.result == "" and m.pressure_state.pending.is_empty(), "%s starts without revealed pockets or incoming waves" % label)
	for step in order.size():
		var pocket_index: int = order[step]
		var pocket: Dictionary = m.spec.objective.pockets[pocket_index]
		var guards: Array = m.living("enemy").filter(func(u): return int(u.group) == int(pocket.group))
		if not check(not guards.is_empty(), "%s pocket %d has live assigned hostiles" % [label, pocket_index]): return
		guards[0].spotted = true
		m._check_win()
		sweep_status(m, step, "primary", label)
		check(bool(m.objective_state.pockets[pocket_index].revealed) and bool(m.objective_state.pockets[1 - pocket_index].revealed) == (step == 1),
			"%s keeps the two reveals independent" % label)
		m._check_win()
		var waves: Array = m.pressure_state.pending
		if not check(waves.size() == 1, "%s reveals pocket %d and queues a single wave" % [label, pocket_index]): return
		var wave: Dictionary = waves[0]
		var entry := Maps.point(m.spec.entries[int(pocket.entry)])
		check(int(wave.get("sweep_pocket", -1)) == pocket_index and int(wave.turn) == m.turn + 1 and Maps.point(wave.at) == entry,
			"%s wave is tagged and announced at the pocket's entry one turn early" % label)
		for guard in guards: m.apply_damage(guard, 99, squad[0])
		check(m.result == "" and not bool(m.objective_state.pockets[pocket_index].clear),
			"%s pending reinforcement prevents clear after original hostiles fall" % label)
		m.turn += 1
		if step == 1: block_wave(m, wave, pocket_index, label)
		Pressure.player_start(m)
		m._check_win()
		var troops: Array = m.living("enemy").filter(func(u): return int(u.get("sweep_pocket", -1)) == pocket_index)
		if not check(troops.size() == 1 and m.pressure_state.pending.is_empty(), "%s one tagged reinforcement lands" % label): return
		check(m.result == "" and not bool(m.objective_state.pockets[pocket_index].clear),
			"%s living reinforcement prevents clear after landing" % label)
		m.apply_damage(troops[0], 99, squad[0])
		sweep_status(m, step + 1, "primary" if step == 0 else "evac", label)
		check(m.result == "", "%s still requires evacuation after %d pocket(s)" % [label, step + 1])
	if not check(m.spec.evac.size() >= squad.size(), "%s evac fits the full surviving squad" % label): return
	place_at_evac(m, squad, squad.size() - 1)
	m._check_win()
	check(m.result == "", "%s waits for the last surviving squad member" % label)
	var last: Dictionary = squad[-1]
	var goal := Maps.point(m.spec.evac[squad.size() - 1])
	for _step in 3:
		if m.result != "": break
		if not walk_toward(m, last, goal): break
		if m.result == "": m.end_turn()
	check(m.result == "win" and int(m.metrics.objective_turn) > 0 and int(m.metrics.evac_turn) >= int(m.metrics.objective_turn),
		"%s wins when the last survivor legally moves into evac" % label)

func block_wave(m: RefCounted, wave: Dictionary, pocket_index: int, label: String) -> void:
	var at := Maps.point(wave.at)
	var original := {}
	for y in range(at.y - 4, at.y + 5):
		for x in range(at.x - 4, at.x + 5):
			var tile := Vector2i(x, y)
			if not m.passable(tile): continue
			original[tile] = m.tile(tile)
			m.set_tile(tile, "#")
	Pressure.player_start(m)
	m._check_win()
	check(m.result == "" and not bool(m.objective_state.pockets[pocket_index].clear)
		and m.pressure_state.pending.size() == 1 and int(wave.turn) == m.turn + 1,
		"%s blocked landing stays pending and prevents pocket clear" % label)
	for tile in original: m.set_tile(tile, original[tile])
	m.turn += 1

func sweep_reveal_and_loss() -> void:
	var m := mission(SWEEP)
	remove_hostiles(m)
	m._check_win()
	sweep_status(m, 0, "primary", "unscouted empty sweep")
	check(m.pressure_state.pending.is_empty(), "dead unseen groups cannot reveal their pockets")
	var scout: Dictionary = m.living("player")[3]
	var at := Maps.point(m.spec.objective.pockets[0].at)
	var other := Maps.point(m.spec.objective.pockets[1].at)
	var cue := Route.target(m, scout)
	check(at in m.interactables() and other in m.interactables()
		and str(cue.get("title", "")) == "OBJECTIVE" and cue.get("tile") in [at, other],
		"existing route cue points to a marked sweep pocket at deployment")
	for _step in 4:
		if not walk_toward(m, scout, at): break
		if bool(m.objective_state.pockets[0].revealed): break
		m.end_turn()
	check(bool(m.objective_state.pockets[0].revealed) and Shot.distance(Shot.pos(scout), at) <= 4.0
		and Shot.los(m, Shot.pos(scout), at) and m.pressure_state.pending.size() == 1,
		"legal scout movement reveals the pocket marker in sight without an interaction")
	cue = Route.target(m, scout)
	check(at not in m.interactables() and cue.get("tile") == other,
		"revealing the first pocket moves the route cue to the other pocket")
	for u in m.living("player"): m.apply_damage(u, 99)
	check(m.result == "loss", "sweep loses on squad wipe even with an incoming reinforcement")

func extract_status(m: RefCounted, count: int, turns: int, phase: String, label: String) -> void:
	var status: Dictionary = m.objective_status()
	var state := "EXTRACTED" if m.result == "win" else "EXTRACT FAILED" if m.result == "loss" else "EXTRACT"
	var countdown := "1 turn left" if turns == 1 else "%d turns left" % turns
	check(str(status.label).begins_with("%s %d/4" % [state, count]) and str(status.label).contains(countdown)
		and int(status.get("at_evac", -1)) == count and int(status.get("required", -1)) == 4
		and int(status.turns_left) == turns and str(status.phase) == phase,
		"%s HUD agrees with quota, phase, and clock" % label)

func extract_quota() -> void:
	var m := mission(EXTRACT)
	var squad: Array = m.living("player")
	if not check(squad.size() == 6, "extraction starts with six authored squad members"): return
	check(int(m.objective_state.clock_start) == 1 and int(m.spec.turn_limit) == 5 and str(m.spec.clock_trigger) == "start",
		"extraction starts its five-turn clock on deployment")
	var cue := Route.target(m, squad[0])
	check(str(cue.get("title", "")) == "EVAC" and int(cue.get("distance", 0)) > 0
		and m.spec.evac.any(func(at): return Maps.point(at) == cue.get("tile")),
		"existing route cue points to the blue evac zone from turn one")
	extract_status(m, 0, 5, "evac", "deployment")
	place_at_evac(m, squad, 3)
	m._check_win()
	extract_status(m, 3, 5, "evac", "three in evac")
	check(m.result == "", "three of six cannot extract")
	var fourth_tile := Maps.point(m.spec.evac[3])
	m._spawn("soldier", fourth_tile.x, fourth_tile.y, -1)
	m._check_win()
	check(m.result == "" and int(m.objective_status().get("at_evac", 0)) == 3,
		"an allied unit added after deployment cannot fill the fourth extraction slot")
	m.units.pop_back()
	for member in squad.slice(4): m.apply_damage(member, 99)
	check(m.result == "" and str(m.objective_status().get("casualty_rule", "")) == "fixed_quota",
		"two casualties leave extraction possible with declared fixed quota")
	extract_status(m, 3, 5, "evac", "three in evac after two casualties")
	place_at_evac(m, squad, 4)
	m._check_win()
	check(m.result == "win" and m.living("player").size() == 4, "four survivors can still extract after two casualties")
	extract_status(m, 4, 5, "evac", "four survivors extracted")
	m = mission(EXTRACT)
	squad = m.living("player")
	place_at_evac(m, squad, 3)
	for member in squad.slice(3): m.apply_damage(member, 99)
	check(m.result == "loss", "three casualties make the four-person quota impossible")

func extract_clock() -> void:
	var m := mission(EXTRACT)
	var squad: Array = m.living("player")
	m.turn = 5
	place_at_evac(m, squad, 3)
	Objectives.player_start(m)
	extract_status(m, 3, 1, "evac", "last legal turn")
	check(m.result == "", "last legal turn remains playable")
	place_at_evac(m, squad, 4)
	m._check_win()
	check(m.result == "win" and int(m.metrics.evac_turn) == 5, "four in evac on turn five wins")
	m = mission(EXTRACT)
	m.turn = 6
	place_at_evac(m, m.living("player"), 4)
	m._check_win()
	check(m.result == "loss", "four in evac cannot win once turn six begins")
	extract_status(m, 4, 0, "evac", "first expired turn")
	m = mission(EXTRACT)
	remove_hostiles(m)
	place_at_evac(m, m.living("player"), 3)
	for turn in range(1, 6):
		check(m.result == "" and m.turn == turn and int(m.objective_status().turns_left) == 6 - turn,
			"natural turn %d stays playable with the correct countdown" % turn)
		m.end_turn()
	check(m.result == "loss" and m.turn == 6, "end of turn five runs player-start expiry on turn six")
	extract_status(m, 3, 0, "evac", "natural expiry")

func extract_route() -> void:
	var m := mission(EXTRACT)
	# Remove combat variance while keeping the authored terrain, move budgets, and turn clock.
	remove_hostiles(m)
	var squad: Array = m.living("player").slice(0, 4)
	for _turn in range(1, 6):
		for i in squad.size():
			var goal := Maps.point(m.spec.evac[i])
			if Shot.pos(squad[i]) != goal: walk_toward(m, squad[i], goal)
		if m.result != "": break
		m.end_turn()
	check(m.result == "win" and int(m.metrics.evac_turn) <= 5, "four deployed units can legally cross the authored corridor before expiry")

func campaign_progression() -> void:
	var c := Campaign.new("normal")
	var opening: Dictionary = c.select_mission(0)
	if not check(str(opening.get("mission_id", "")) == "relay", "new campaign still opens at the Temple Outer Gate"): return
	var gate := Battle.create(c, SEED)
	if not check(gate != null, "campaign deploys the opening gate battle"): return
	remove_hostiles(gate)
	for _round in 6: Objectives.enemy_end(gate)
	if not check(gate.result == "win", "holding the gate completes the original opening mission"): return
	c.apply_mission_result(Battle.result(c, gate))
	var offered: Array = c.state.options.map(func(o): return str(o.get("mission", "")))
	check(int(c.state.step) == 1 and offered.slice(0, 2) == ["rescue", "archive"],
		"gate win retains the original rescue and archive choices")
	var after_gate: Dictionary = c.state.duplicate(true)
	for id in [SWEEP, EXTRACT]:
		restore_campaign(c, after_gate)
		var index: int = c.state.options.find_custom(func(o): return str(o.get("mission", "")) == id)
		if not check(index >= 2, "%s is an optional choice after the gate" % id): continue
		var selected: Dictionary = c.select_mission(index)
		check(str(selected.get("mission_id", "")) == id, "%s is selectable through the campaign" % id)
		if selected.is_empty(): continue
		var battle := Battle.create(c, SEED)
		if not check(battle != null and str(battle.spec.id) == id, "%s launches its own map through BattleBridge" % id): continue
		if id == EXTRACT:
			check(battle.living("player").size() == 5 and int(battle.objective_status().get("required", 0)) == 4,
				"opening campaign cap deploys five and preserves the fixed four-person quota")
		battle.result = "win"
		c.apply_mission_result(Battle.result(c, battle))
		check(c.state.options.any(func(o): return str(o.get("mission", "")) == "envoy" and bool(o.get("story", false))),
			"%s resolution preserves the next canonical story mission" % id)
	restore_campaign(c, after_gate)
	# Exercise a roster with the existing first squad-cap upgrade applied.
	c.state.strategy.squad_upgrades = 1
	var extract_index: int = c.state.options.find_custom(func(o): return str(o.get("mission", "")) == EXTRACT)
	var upgraded: Dictionary = c.select_mission(extract_index)
	if not check(upgraded.get("squad", []).size() == 6, "the first squad-cap upgrade selects six roster members for extract"): return
	var battle := Battle.create(c, SEED)
	if not check(battle != null and battle.living("player").size() == 6 and int(battle.objective_status().get("deployed", 0)) == 6,
		"BattleBridge deploys all six selected roster members in extraction"): return
	var squad: Array = battle.living("player")
	place_at_evac(battle, squad, 3)
	battle._check_win()
	check(battle.result == "" and int(battle.objective_status().get("at_evac", 0)) == 3,
		"three of six campaign roster members cannot extract")
	place_at_evac(battle, squad, 4)
	battle._check_win()
	check(battle.result == "win", "four of six campaign roster members can extract")
	restore_campaign(c, after_gate)
	extract_index = c.state.options.find_custom(func(o): return str(o.get("mission", "")) == EXTRACT)
	var short_squad: Array = c.default_squad().slice(0, 3)
	var short_deployment: Dictionary = c.select_mission(extract_index, short_squad)
	if not check(short_deployment.get("squad", []).size() == 3, "campaign permits selecting a three-person deployment"): return
	battle = Battle.create(c, SEED)
	if not check(battle != null and battle.living("player").size() == 3, "BattleBridge deploys the selected three roster members"): return
	battle._check_win()
	check(battle.result == "loss", "a three-person deployment loses on its first objective check")

func restore_campaign(c: RefCounted, source: Dictionary) -> void:
	c.state = source.duplicate(true)
	c.story.state = c.state
	Integration.bind(c)
	c.refresh_options()

func remove_hostiles(m: RefCounted) -> void:
	for hostile in m.living("enemy"): hostile.hp = 0

func place_at_evac(m: RefCounted, squad: Array, count: int) -> void:
	for i in count:
		var at := Maps.point(m.spec.evac[i])
		squad[i].x = at.x
		squad[i].y = at.y

func walk_toward(m: RefCounted, unit: Dictionary, goal: Vector2i) -> bool:
	var start := Shot.pos(unit)
	var paths: Dictionary = m.paths(unit, int(m.spec.width) * int(m.spec.height) * 2)
	if goal == start or not paths.costs.has(goal): return false
	var tile := goal
	var budget := int(unit.mob) * int(unit.ap)
	while int(paths.costs[tile]) > budget: tile = paths.prev[tile]
	return tile != start and m.move(int(unit.id), tile)
