extends RefCounted
const Data = preload("res://scripts/campaign/data.gd")
const Base = preload("res://scripts/campaign/strat_base.gd")
const Rules = preload("res://scripts/campaign/w40_research_rules.gd")

const MAX_QUEUE = 3
const RESOURCE_NAMES = {"credits": "Cr", "intel": "Intel", "kyber": "Kyber"}

static func ensure(state: Dictionary) -> void:
	if not state.has("research"): state.research = {}
	var research: Dictionary = state.research
	research.merge({"done": [], "cur": "", "prog": 0.0, "queue": [], "last": "", "legacy_queue_overflow": []})
	Rules.ensure(state)
	var projects: Dictionary = Data.get_table("research", "RESEARCH")
	var seen: Array = research.done.duplicate()
	if research.cur != "": seen.append(research.cur)
	var clean := []
	for id in research.queue:
		if not projects.has(id) or id in seen or Rules.has_unlock(state, str(id)): continue
		clean.append(id)
		seen.append(id)
	# Old saves could plan more than three studies. Retain the excess as
	# unpaid choices without exceeding the new active queue limit.
	var overflow := clean.slice(MAX_QUEUE)
	for id in research.legacy_queue_overflow:
		if projects.has(id) and id not in seen and not Rules.has_unlock(state, str(id)):
			overflow.append(id)
			seen.append(id)
	research.queue = clean.slice(0, MAX_QUEUE)
	research.legacy_queue_overflow = overflow

static func archive_blocker(state: Dictionary) -> String:
	if int(state.wings.get("archives", 0)) <= 0:
		if state.get("build", "") == "archives":
			return "Archives under construction (%d days left)" % ceili(float(state.facility.build_left))
		return "Build Archives: 250 Cr, 7 days"
	if not Base.operational(state, "archives"): return "Archives need power"
	return ""

static func cost_text(cost: Dictionary) -> String:
	var parts := []
	for key in cost:
		parts.append("%d %s" % [int(cost[key]), RESOURCE_NAMES.get(key, key)])
	return " + ".join(parts)

static func _prerequisite_blocker(c, id: String, ahead: Array = []) -> String:
	var projects: Dictionary = Data.get_table("research", "RESEARCH")
	var project: Dictionary = projects[id]
	var tier_reason := Rules.tier_blocker(c.state, id, ahead)
	if tier_reason != "": return tier_reason
	var missing := []
	for need in project.get("need", []):
		if not Rules.has_unlock(c.state, str(need), ahead): missing.append(str(projects[need].n))
	if not missing.is_empty(): return "Needs " + ", ".join(missing)
	return ""

static func _era_blocker(c, project: Dictionary) -> String:
	var era := int(project.get("era", 1))
	return "Needs Era %d (current Era %d)" % [era, int(c.state.era)] if era > int(c.state.era) else ""

static func resource_blocker(c, cost: Dictionary) -> String:
	var missing := {}
	for key in cost:
		var shortfall := int(cost[key]) - int(c.state.res.get(key, 0))
		if shortfall > 0: missing[key] = shortfall
	return "Short %s" % cost_text(missing) if not missing.is_empty() else ""

static func start_blocker(c, id: String) -> String:
	var project: Dictionary = Data.get_table("research", "RESEARCH").get(id, {})
	if project.is_empty(): return "Unknown project"
	if Rules.has_unlock(c.state, id): return "Complete"
	var archive := archive_blocker(c.state)
	if archive != "": return archive
	var era := _era_blocker(c, project)
	if era != "": return era
	var day := int(project.get("min_day", 0))
	var current_day := int(c.state.get("elapsed_days", 0))
	if current_day < day: return "Needs campaign day %d (day %d)" % [day, current_day]
	var need := _prerequisite_blocker(c, id)
	if need != "": return need
	return resource_blocker(c, project.cost)

static func queue_blocker(c, id: String) -> String:
	ensure(c.state)
	var project: Dictionary = Data.get_table("research", "RESEARCH").get(id, {})
	if project.is_empty(): return "Unknown project"
	if Rules.has_unlock(c.state, id): return "Complete"
	if c.state.research.cur == id: return "In progress"
	if id in c.state.research.queue: return "Queued"
	var era := _era_blocker(c, project)
	if era != "": return era
	var ahead: Array = c.state.research.queue.duplicate()
	if c.state.research.cur != "": ahead.append(c.state.research.cur)
	var need := _prerequisite_blocker(c, id, ahead)
	if need != "": return need
	if c.state.research.queue.size() >= MAX_QUEUE: return "Queue full (%d studies)" % MAX_QUEUE
	return ""

static func can_queue(c, id: String) -> bool:
	return queue_blocker(c, id) == ""

static func enqueue(c, id: String) -> bool:
	if not can_queue(c, id): return false
	c.state.research.queue.append(id)
	c.state.research.legacy_queue_overflow.erase(id)
	activate(c)
	return true

static func discard_legacy_plan(c, id: String) -> bool:
	ensure(c.state)
	if id not in c.state.research.legacy_queue_overflow: return false
	c.state.research.legacy_queue_overflow.erase(id)
	return true

static func dequeue(c, id: String) -> bool:
	ensure(c.state)
	if id not in c.state.research.queue: return false
	var removed := [id]
	c.state.research.queue.erase(id)
	# Reordering may deliberately put prerequisites behind a study. Only remove
	# studies that lost a prerequisite because of this cancellation.
	var projects: Dictionary = Data.get_table("research", "RESEARCH")
	var changed := true
	while changed:
		changed = false
		for queued in c.state.research.queue.duplicate():
			var remaining: Array = c.state.research.queue + [c.state.research.cur]
			var before := remaining + removed
			var depends_on_removed := false
			for need in projects[queued].get("need", []):
				if Rules.has_unlock(c.state, str(need), before) and not Rules.has_unlock(c.state, str(need), remaining): depends_on_removed = true
			var tier := Rules.tier_index(str(queued))
			if tier > 0:
				var tiers: Array = Data.get_table("research", "R2_TIERS")
				depends_on_removed = _tier_projects(c.state, tiers[tier - 1].ids, before) >= int(tiers[tier].projects) and _tier_projects(c.state, tiers[tier - 1].ids, remaining) < int(tiers[tier].projects)
			if not depends_on_removed: continue
			c.state.research.queue.erase(queued)
			removed.append(queued)
			changed = true
	activate(c)
	return true

static func _tier_projects(state: Dictionary, ids: Array, ahead: Array) -> int:
	var count := 0
	for id in ids:
		if Rules.has_unlock(state, str(id), ahead): count += 1
	return count

static func reorder(c, id: String, offset: int) -> bool:
	ensure(c.state)
	var queue: Array = c.state.research.queue
	var from := queue.find(id)
	var to := from + offset
	if from < 0 or to < 0 or to >= queue.size() or to == from: return false
	queue.remove_at(from)
	queue.insert(to, id)
	activate(c)
	return true

static func start(c, id: String) -> bool:
	ensure(c.state)
	if c.state.research.cur != "" or not c.state.research.queue.is_empty(): return false
	return _start_available(c, id)

static func _start_available(c, id: String) -> bool:
	if start_blocker(c, id) != "": return false
	var project: Dictionary = Data.get_table("research", "RESEARCH")[id]
	if not c.spend(project.cost): return false
	c.state.research.cur = id
	c.state.research.prog = 0.0
	return true

static func activate(c) -> void:
	ensure(c.state)
	var queue: Array = c.state.research.queue
	if c.state.research.cur == "" and not queue.is_empty() and _start_available(c, str(queue[0])):
		queue.pop_front()

static func speed(c) -> float:
	var rate := (1.5 if int(c.state.wings.archives) >= 2 else 1.0) * (1.0 + 0.5 * Base.staff_count(c.state, "archives"))
	if "scholarship" in c.state.strategy.edict: rate *= 1.5
	return rate

static func eta(c, id: String) -> int:
	var project: Dictionary = Data.get_table("research", "RESEARCH").get(id, {})
	if project.is_empty(): return 0
	var worked := float(c.state.research.prog) if c.state.research.cur == id else 0.0
	return maxi(0, ceili((float(project.days) - worked) / speed(c)))

static func complete(c, id: String) -> void:
	var research: Dictionary = c.state.research
	var project: Dictionary = Data.get_table("research", "RESEARCH").get(id, {})
	if project.is_empty() or research.cur != id or id in research.done: return
	research.done.append(id)
	research.cur = ""
	research.prog = 0.0
	research.last = id
	c.state.news.append("Unlocked: %s — %s" % [project.n, project.desc])
	if id == "kyberLore": c.gain("kyber", 1)
	if project.has("dark"): c.gain("orderDark", int(project.dark))
	activate(c)
