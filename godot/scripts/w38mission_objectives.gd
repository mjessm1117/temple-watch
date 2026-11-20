extends RefCounted
## Temple objectives share the existing marker, status and reinforcement presentation.
const Shot = preload("res://scripts/shot.gd")
const Maps = preload("res://scripts/map_catalog.gd")
const Pressure = preload("res://scripts/mission_pressure.gd")

static func applies(m: RefCounted) -> bool:
	return str(m.spec.family) in ["temple_sweep", "squad_extract"]

static func setup(m: RefCounted) -> void:
	if m.spec.family == "temple_sweep":
		m.objective_state.pockets = []
		for _pocket in m.spec.objective.pockets:
			m.objective_state.pockets.append({"revealed":false, "clear":false})
	else:
		# A fixed quota: casualties never turn three survivors into a success.
		m.objective_state.clock_start = 1
		# Existing blue-zone markers and the route cue use the evac phase.
		m.objective_state.phase = "evac"; m.objective_state.evac_start = 1
		m.message("Reach the blue zone by turn %d. At least %d must survive; casualties do not reduce the quota." % [int(m.spec.turn_limit), int(m.spec.objective.required)])

static func deployed(m: RefCounted) -> Array:
	# BattleBridge replaces the authored squad with roster units after setup.
	# Use roster identity when present; allied summons and hacked enemies do not count.
	var campaign: bool = m.units.any(func(u): return str(u.side) == "player" and u.has("rid"))
	return m.units.filter(func(u): return str(u.side) == "player" and (u.has("rid") if campaign else int(u.id) < m.spec.squad.size()))

static func evac_count(m: RefCounted) -> int:
	var count := 0
	for u in deployed(m):
		if int(u.hp) <= 0 or str(u.get("status", "ok")) != "ok": continue
		if m.spec.evac.any(func(at): return Maps.point(at) == Shot.pos(u)): count += 1
	return count

static func check(m: RefCounted) -> void:
	if m.result != "": return
	if m.living("player").is_empty():
		m.result = "loss"; m.message("The squad is lost. Mission failed."); return
	if m.spec.family == "squad_extract":
		check_extract(m); return
	if m.objective_state.phase != "primary": return
	for i in m.spec.objective.pockets.size():
		var pocket: Dictionary = m.spec.objective.pockets[i]
		var state: Dictionary = m.objective_state.pockets[i]
		var at := Maps.point(pocket.at)
		if not bool(state.revealed):
			var seen: bool = m.units.any(func(u): return str(u.side) == "enemy" and int(u.group) == int(pocket.group) and bool(u.get("spotted", false)))
			seen = seen or m.living("player").any(func(u): return Shot.distance(Shot.pos(u), at) <= 4.0 and Shot.los(m, Shot.pos(u), at))
			if not seen: continue
			state.revealed = true
			m.message("Pocket revealed: %s. Clear its hostiles and incoming reinforcements." % pocket.name)
			Pressure.queue(m, pocket.get("reinforcements", []), 1, str(pocket.name), i)
		var alive: bool = m.living("enemy").any(func(u): return int(u.group) == int(pocket.group) or int(u.get("sweep_pocket", -1)) == i)
		var pending: bool = m.pressure_state.pending.any(func(w): return int(w.get("sweep_pocket", -1)) == i and not w.kinds.is_empty())
		var cleared := not alive and not pending
		if cleared and not bool(state.clear): m.message("Pocket cleared: %s." % pocket.name)
		state.clear = cleared
		if cleared: m.objective_state.done[at] = true
		else: m.objective_state.done.erase(at)

static func sweep_ready(m: RefCounted) -> bool:
	return m.objective_state.phase == "primary" and not m.objective_state.pockets.is_empty() and m.objective_state.pockets.all(func(p): return bool(p.revealed) and bool(p.clear))

static func check_extract(m: RefCounted) -> void:
	# Expiry precedes success even if a caller checks without player_start().
	if m.turn > int(m.spec.turn_limit):
		m.result = "loss"; m.message("The Temple corridor closed. Extraction deadline missed."); return
	var required := int(m.spec.objective.required)
	var survivors: int = deployed(m).filter(func(u): return int(u.hp) > 0).size()
	if survivors < required:
		m.result = "loss"; m.message("Extraction impossible: %d survivors; %d required. Casualties do not reduce the quota." % [survivors, required]); return
	if evac_count(m) >= required:
		m.objective_state.phase = "evac"
		m.metrics.objective_turn = m.turn; m.metrics.evac_turn = m.turn
		m.result = "win"; m.message("%d squad members extracted before the corridor closed." % evac_count(m))

static func status(m: RefCounted) -> Dictionary:
	var label := ""
	var left := -1
	var extra := {}
	if m.spec.family == "temple_sweep":
		var cleared: int = m.objective_state.pockets.filter(func(p): return bool(p.clear)).size()
		label = "SWEEP %d/2 · %s" % [cleared, "Evac squad" if m.objective_state.phase == "evac" else "Scout marked pockets"]
		extra = {"pockets_cleared":cleared, "pockets_total":m.objective_state.pockets.size()}
	else:
		left = maxi(0, int(m.spec.turn_limit) - m.turn + 1)
		var count := evac_count(m)
		label = "%s %d/%d · %d %s left" % ["EXTRACTED" if m.result == "win" else "EXTRACT FAILED" if m.result == "loss" else "EXTRACT", count, int(m.spec.objective.required), left, "turn" if left == 1 else "turns"]
		extra = {"at_evac":count, "required":int(m.spec.objective.required), "deployed":deployed(m).size(), "casualty_rule":"fixed_quota", "deadline":int(m.spec.turn_limit)}
	var result := {"label":label, "phase":m.objective_state.phase, "clock_trigger":m.spec.clock_trigger, "turns_left":left, "held":0}
	result.merge(extra)
	return result
