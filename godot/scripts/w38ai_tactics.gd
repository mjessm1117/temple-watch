extends RefCounted
## Score the canonical movement tree, not a route the movement engine cannot take.
const Shot = preload("res://scripts/shot.gd")
const Threat = preload("res://scripts/w24_threat_route.gd")
const Chains = preload("res://scripts/ability_chains.gd")
const BAIT_SURVIVAL := 0.60

# All flank consumers use the shot contract, including its legal-shot gates.
# Geometry and cover exceptions belong to Shot, never an AI-only side heuristic.
static func legal_flank(info: Dictionary) -> bool:
	return bool(info.get("los", false)) and bool(info.get("range_ok", false)) and bool(info.get("flanked", false))

static func incoming_flank(m: RefCounted, e: Dictionary, q: Vector2i) -> bool:
	var probe := e.duplicate(); probe.x = q.x; probe.y = q.y
	for p in m.living("player"):
		if float(p.range) < 2.0 or Shot.distance(Shot.pos(p), q) > float(p.range) or not credible(m, p, q): continue
		if legal_flank(Shot.calculate(m, p, probe)): return true
	return false

static func marked(p: Dictionary) -> bool:
	return bool(p.get("marked", false)) or int(p.get("marked_aim", 0)) > 0 or Chains.has_tag(p, "MARKED")

static func focus_target(e: Dictionary, p: Dictionary, cover_value: int) -> bool:
	if cover_value > 0: return false
	return int(p.hp) <= int(e.damage[1]) or marked(p) or (str(p.class_name) in ["Medic", "Consular"] and int(p.get("medpacs", 0)) > 0)

static func watchers(m: RefCounted, e: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in m.living("player"):
		if bool(p.get("overwatch", false)) or bool(p.get("hold_line", false)) or int(e.get("suppressed_by", -1)) == int(p.id): out.append(p)
	return out

static func route(reach: Dictionary, origin: Vector2i, destination: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var q := destination
	while q != origin and reach.prev.has(q):
		out.push_front(q)
		q = reach.prev[q]
	return out

static func expected_damage(watcher: Dictionary, mover: Dictionary, info: Dictionary) -> float:
	var bands := Shot.damage_preview(watcher, mover)
	var normal := (float(bands.normal[0]) + float(bands.normal[1])) * 0.5
	var critical := (float(bands.critical[0]) + float(bands.critical[1])) * 0.5
	var graze := (float(bands.graze[0]) + float(bands.graze[1])) * 0.5
	var crit := clampf(float(info.crit) / 100.0, 0.0, 1.0)
	return float(info.hit) * 0.01 * lerpf(normal, critical, crit) + float(info.graze) * 0.01 * graze

static func route_risks(m: RefCounted, e: Dictionary, reach: Dictionary, ignored: int = -1) -> Dictionary:
	var watching := watchers(m, e)
	if watching.is_empty(): return {}
	var origin := Shot.pos(e)
	var facts: Dictionary = {origin: {"damage":0.0, "worst":0.0, "shots":{}, "volleys":0}}
	# One pass over a shared path tree; each tile/watcher is evaluated once.
	var tiles: Array = reach.costs.keys()
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return int(reach.costs[a]) < int(reach.costs[b]))
	for q in tiles:
		if q == origin: continue
		var fact: Dictionary = facts[reach.prev[q]].duplicate(true)
		var probe := e.duplicate()
		probe.armor = maxi(0, int(e.get("armor", 0)) - int(fact.volleys))
		for p in watching:
			var id := int(p.id)
			if id == ignored: continue
			var limit := 2 if Chains.has_tag(p, "READY") else 1
			if int(fact.shots.get(id, 0)) >= mini(limit, int(p.get("ammo", 1))): continue
			var info := Threat.reaction_info(m, p, e, q)
			if info.is_empty(): continue
			fact.shots[id] = int(fact.shots.get(id, 0)) + 1
			fact.damage += expected_damage(p, probe, info)
			# Conservatively assume each earlier reaction hit and shredded armor.
			fact.volleys += 1
			probe.armor = maxi(0, int(probe.armor) - 1)
			# Armor can be shredded by an earlier reaction in the same volley.
			fact.worst += float(p.damage[1]) + 2.0
		facts[q] = fact
	return facts

static func penalty(risks: Dictionary, q: Vector2i) -> float:
	return float(risks.get(q, {}).get("damage", 0.0)) * 10.0

static func credible(m: RefCounted, p: Dictionary, q: Vector2i) -> bool:
	if bool(p.get("concealed", false)) or bool(p.get("stunned", false)) or Chains.has_tag(p, "LIFTED"): return false
	if bool(p.get("disarmed", false)) or (float(p.range) >= 2.0 and int(p.get("ammo", 1)) <= 0): return false
	return Shot.distance(Shot.pos(p), q) <= float(p.range) + float(p.mob) and Shot.los(m, Shot.pos(p), q)

static func safety(m: RefCounted, e: Dictionary, q: Vector2i) -> float:
	var danger := 0.0
	var nearest := 30.0
	for p in m.living("player"):
		if not credible(m, p, q): continue
		var d := Shot.distance(q, Shot.pos(p))
		nearest = minf(nearest, d)
		var probe := e.duplicate(); probe.x = q.x; probe.y = q.y
		var info := Shot.calculate(m, p, probe, float(p.range) < 2.0)
		# Threats outside current range can move then fire, but exert less pressure.
		danger += expected_damage(p, probe, info) * (1.0 if d <= float(p.range) else 0.5)
	return nearest * 0.5 - danger * 12.0

static func ready(e: Dictionary) -> bool:
	return int(e.hp) > 0 and bool(e.awake) and int(e.ap) >= 2 and int(e.hp) * 3 > int(e.max_hp) and not bool(e.get("disarmed", false)) and not bool(e.get("stunned", false)) and not bool(e.get("skip_turn", false)) and not bool(e.get("tricked", false)) and not bool(e.get("rooted", false)) and not Chains.has_tag(e, "PINNED") and not Chains.has_tag(e, "LIFTED") and int(e.get("ammo", 1)) > 0

static func survivable(e: Dictionary, risk: Dictionary) -> bool:
	# Expected remaining HP must exceed 60%; also reject a worst-case lethal volley.
	return (float(e.hp) - float(risk.get("damage", 0.0))) / float(e.max_hp) > BAIT_SURVIVAL and float(e.hp) > float(risk.get("worst", 0.0))

static func defensive_overwatch(m: RefCounted, e: Dictionary) -> bool:
	if int(e.hp) <= 0 or int(e.ap) <= 0 or float(e.range) < 2.0 or bool(e.get("disarmed", false)) or int(e.get("ammo", 1)) <= 0: return false
	e.ap = 0; e.overwatch = true
	m.action_events.append({"kind":"overwatch", "actor":int(e.id), "at":Shot.pos(e), "reason24":"Low health", "reason27":"Low health: covering retreat"})
	m.message("%s covers the retreat on Overwatch." % e.name)
	return true
