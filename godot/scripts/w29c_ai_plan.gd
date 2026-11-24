extends RefCounted
const Shot = preload("res://scripts/shot.gd")
const Tactics = preload("res://scripts/w38ai_tactics.gd")
const Chains = preload("res://scripts/ability_chains.gd")

static func setup(m: RefCounted, e: Dictionary) -> Dictionary:
	if not bool(m.modern) or str(m.spec.get("family","")) == "sith_lord_duel": return {}
	if float(e.range) < 2.0 or not Tactics.ready(e): return {}
	var pending: Dictionary = e.get("w38_flank", {})
	e.erase("w38_flank")
	if int(pending.get("turn", -1)) == m.turn:
		var watcher: Dictionary = m.unit_by_id(int(pending.watcher))
		var target: Dictionary = m.unit_by_id(int(pending.target))
		if not target.is_empty() and int(target.hp) > 0 and not bool(watcher.get("overwatch", false)):
			var at := flank_destination(m, e, target, -1, true)
			if at != Shot.pos(e): return {"role":"exploit", "target":int(target.id), "destination":at}
	var team: Array[Dictionary] = []
	for ally in m.living("enemy"):
		if int(ally.group) == int(e.group) and bool(ally.awake) and float(ally.range) >= 2.0 and int(ally.hp) > 0: team.append(ally)
	if team.size() < 2: return {}
	team.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.id) < int(b.id))
	if e.id != team[0].id and e.id != team[1].id: return {}
	var target: Dictionary = {}
	for p in m.living("player"):
		if bool(p.get("concealed",false)): continue
		if Shot.distance(Shot.pos(e),Shot.pos(p)) > float(e.range) + float(e.mob): continue
		if Shot.cover(m, Shot.pos(p), Shot.pos(e)) > 0:
			target = p
			break
	if target.is_empty(): return {}
	if e.id == team[0].id:
		if not Shot.los(m,Shot.pos(e),Shot.pos(target)): return {}
		var bait := bait_setup(m, e, team[1], target)
		if not bait.is_empty(): return bait
		if bool(e.get("setup29_done",false)): return {}
		return {"role":"overwatch", "target":int(target.id)}
	if bool(e.get("setup29_done",false)): return {}
	var destination := flank_destination(m,e,target)
	if destination == Shot.pos(e): return {}
	return {"role":"flank", "target":int(target.id), "destination":destination}

static func flank_destination(m: RefCounted, e: Dictionary, target: Dictionary, ignored_watcher: int = -1, require_flank: bool = false) -> Vector2i:
	var origin := Shot.pos(e)
	var reach: Dictionary = m.paths(e,int(e.mob))
	var risks := Tactics.route_risks(m, e, reach, ignored_watcher)
	var best := origin
	var best_score := -9999.0
	for q in reach.costs:
		if q == origin or float(risks.get(q, {}).get("worst", 0.0)) >= float(e.hp): continue
		var probe := e.duplicate(); probe.x = q.x; probe.y = q.y
		var info: Dictionary = Shot.calculate(m,probe,target)
		var legal_flank := Tactics.legal_flank(info)
		if require_flank and not legal_flank: continue
		var score := float(info.hit) * 0.35 + (28.0 if legal_flank else 0.0)
		score += float(Shot.cover(m,q,Shot.pos(target))) * 0.3
		score -= Shot.distance(q,Shot.pos(target)) * 1.2
		score -= Tactics.penalty(risks, q)
		if not bool(info.los) or not bool(info.range_ok): score -= 15.0
		if score > best_score: best_score = score; best = q
	return best

static func bait_setup(m: RefCounted, e: Dictionary, ally: Dictionary, target: Dictionary) -> Dictionary:
	if not Tactics.ready(e) or not Tactics.ready(ally): return {}
	var watching := Tactics.watchers(m, e)
	if watching.is_empty(): return {}
	var reach: Dictionary = m.paths(e, int(e.mob))
	var risks := Tactics.route_risks(m, e, reach)
	var ally_reach: Dictionary = m.paths(ally, int(ally.mob))
	var ally_risks := Tactics.route_risks(m, ally, ally_reach)
	for watcher in watching:
		# Repeat-fire stances cannot be spent by a single bait unit.
		if not bool(watcher.get("overwatch", false)) or bool(watcher.get("hold_line", false)) or Chains.has_tag(watcher, "READY"): continue
		var flank := flank_destination(m, ally, target, int(watcher.id), true)
		if flank == Shot.pos(ally) or not ally_risks.get(flank, {}).get("shots", {}).has(int(watcher.id)): continue
		if ally_risks[flank].shots.size() != 1: continue
		var ally_path := Tactics.route(ally_reach, Shot.pos(ally), flank)
		var best := Shot.pos(e)
		var best_score := -INF
		for q in reach.costs:
			var risk: Dictionary = risks.get(q, {})
			if q == Shot.pos(e) or q in ally_path: continue
			if not risk.get("shots", {}).has(int(watcher.id)) or not Tactics.survivable(e, risk): continue
			var score := Tactics.safety(m, e, q) - Shot.distance(Shot.pos(e), q) * 0.5
			if score > best_score: best = q; best_score = score
		if best != Shot.pos(e):
			return {"role":"bait", "ally":int(ally.id), "target":int(target.id), "watcher":int(watcher.id), "destination":best}
	return {}
