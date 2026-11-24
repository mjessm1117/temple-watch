extends RefCounted
## One route calculation shared by the board, destination card, and phone HUD.
const Shot = preload("res://scripts/shot.gd")
const InputControls = preload("res://scripts/input_controls.gd")

static func incoming_at(m: RefCounted, actor: Dictionary, at: Vector2i) -> Dictionary:
	var probe := projected_actor(actor, at)
	var sources: Array[String] = []
	var exposed: Array[String] = []
	var flanks: Array[String] = []
	var weakest := 40
	for enemy in m.living("enemy" if str(actor.side) == "player" else "player"):
		if str(enemy.side) == "enemy" and not (bool(enemy.get("awake", false)) or bool(enemy.get("spotted", false)) or bool(enemy.get("detected", false))): continue
		var info: Dictionary = Shot.calculate(m, enemy, probe)
		if not bool(info.los) or not bool(info.range_ok): continue
		var name := str(enemy.name)
		var cover := int(info.cover)
		sources.append(name)
		weakest = mini(weakest, cover)
		if cover == 0: exposed.append(name)
		if bool(info.flanked): flanks.append(name)
	return {"sources":sources, "exposed":exposed, "flanks":flanks, "cover":weakest if not sources.is_empty() else 0}

static func projected_actor(actor: Dictionary, at: Vector2i) -> Dictionary:
	var probe := actor.duplicate()
	probe.x = at.x
	probe.y = at.y
	return probe

static func _entry_tiles(m: RefCounted) -> Array:
	if not m.has_method("wave_entry27"): return []
	var wave: Variant = m.call("wave_entry27", m)
	if not wave is Dictionary: return []
	var entries: Array = wave.get("entry_tiles", wave.get("tiles", []))
	var out := entries.duplicate()
	if wave.get("entry_tile") is Vector2i and wave.entry_tile not in out: out.append(wave.entry_tile)
	return out

static func build(m: RefCounted, actor_id: int, tile: Vector2i) -> Dictionary:
	var empty := {"path": [], "events": [], "cover": "none", "cover_value": 0, "height": 0, "flank": 0, "flank_exposed": false, "odds_delta": 0, "ap": 0, "incoming": {}, "incoming_exposed": 0, "outgoing_flank": "", "first_danger": {}}
	if not m.in_bounds(tile): return empty
	var actor: Dictionary = m.unit_by_id(actor_id)
	if actor.is_empty() or tile == Shot.pos(actor): return empty
	var reach: Dictionary = m.paths(actor, int(actor.mob) * 2)
	if not reach.costs.has(tile): return empty
	var ap_cost := 1 if int(reach.costs[tile]) <= int(actor.mob) else 2
	if int(actor.ap) < ap_cost: return empty
	var path: Array = []
	var cursor := tile
	while cursor != Shot.pos(actor) and reach.prev.has(cursor):
		path.push_front(cursor)
		cursor = reach.prev[cursor]
	if cursor != Shot.pos(actor): return empty
	var events: Array = []
	var risk: Dictionary = m.route_threat24(path, actor_id)
	var revealed: Dictionary = {}
	for entry in risk.get("reveal_tiles", []):
		var group := int(entry.get("group", -1))
		if not revealed.has(group):
			revealed[group] = entry.tile
	var entry_tiles: Array = _entry_tiles(m)
	var incoming := incoming_at(m, actor, Shot.pos(actor))
	var starting_flanks: Array = incoming.flanks
	var first_danger := {}
	for q in path:
		# The risk list preserves the real watcher order at each step.
		for entry in risk.get("overwatch_tiles", []):
			if entry.tile != q: continue
			for watcher_id in entry.watchers:
				var watcher: Dictionary = m.unit_by_id(int(watcher_id))
				var event := {"kind":"overwatch", "tile":q, "source":Shot.pos(watcher), "source_id":int(watcher_id), "source_name":str(watcher.name)}
				events.append(event)
				if first_danger.is_empty(): first_danger = event
		var previous_flanks: Array = incoming.flanks
		incoming = incoming_at(m, actor, q)
		if first_danger.is_empty() and not incoming.sources.is_empty():
			var exposed: bool = not incoming.exposed.is_empty()
			first_danger = {"kind":"exposure" if exposed else "sightline", "tile":q, "source_name":str(incoming.exposed[0] if exposed else incoming.sources[0])}
		for group in revealed:
			if revealed[group] != q: continue
			var event := {"kind":"reveal", "tile":q, "source":group}
			events.append(event)
			if first_danger.is_empty(): first_danger = event
		if q in entry_tiles:
			var event := {"kind":"wave_entry", "tile":q, "source":q}
			events.append(event)
			if first_danger.is_empty(): first_danger = event
		var flanks: Array = incoming.flanks
		for name in flanks:
			if name not in previous_flanks:
				events.append({"kind":"flank", "tile":q, "source":flanks.size(), "source_name":name})
				break
	var nearest: Dictionary = {}
	var nearest_distance := INF
	for enemy in m.living("enemy" if str(actor.side) == "player" else "player"):
		if str(enemy.side) == "enemy" and not bool(enemy.get("awake", false)): continue
		var distance := Shot.distance(tile, Shot.pos(enemy))
		if distance < nearest_distance: nearest_distance = distance; nearest = enemy
	var cover_value := 0
	var odds_delta := 0
	var probe := projected_actor(actor, tile)
	if not nearest.is_empty():
		cover_value = Shot.cover(m, tile, Shot.pos(nearest))
		var before: Dictionary = Shot.calculate(m, actor, nearest)
		var after: Dictionary = Shot.calculate(m, probe, nearest)
		if bool(after.los) and bool(after.range_ok): odds_delta = int(after.hit) - (int(before.hit) if bool(before.los) and bool(before.range_ok) else 0)
	else:
		for direction in Shot.DIRS: cover_value = maxi(cover_value, Shot.cover(m, tile, tile + direction * 2))
	var outgoing_flank := ""
	probe.ap = int(probe.ap) - ap_cost
	for enemy in InputControls.valid_targets(m, probe, "shoot"):
		var shot := Shot.calculate(m, probe, enemy)
		if int(shot.cover) != 0: continue
		if outgoing_flank.is_empty(): outgoing_flank = str(enemy.name)
		if bool(shot.flanked):
			outgoing_flank = str(enemy.name)
			break
	var flank_delta: int = incoming.flanks.size() - starting_flanks.size()
	return {"path":path, "events":events, "cover":"full" if cover_value >= 40 else "half" if cover_value >= 20 else "none", "cover_value":cover_value, "height":Shot.elevation(m, tile) - Shot.elevation(m, Shot.pos(actor)), "flank":flank_delta, "flank_exposed":not incoming.flanks.is_empty(), "odds_delta":odds_delta, "ap":ap_cost, "incoming":incoming, "incoming_exposed":incoming.exposed.size(), "outgoing_flank":outgoing_flank, "first_danger":first_danger}
