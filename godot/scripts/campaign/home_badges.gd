extends RefCounted
## Read-only Temple prompts, computed from the same campaign save as the pages.
const Data = preload("res://scripts/campaign/data.gd")
const Base = preload("res://scripts/campaign/strat_base.gd")
const Modules = preload("res://scripts/campaign/modules.gd")
const Roster = preload("res://scripts/campaign/strat_roster.gd")

static func nearest_mission_deadline_days(c) -> Variant:
	var nearest: Variant = null
	for option in c.state.options:
		if not option.has("deadline") or int(option.deadline) < 0: continue
		var days: int = maxi(0, int(option.deadline) - int(c.state.sith.day))
		if nearest == null or days < nearest: nearest = days
	return nearest

static func task_destination(c) -> String:
	var chosen: Dictionary = {}
	var nearest := 2147483647
	for option in c.state.options:
		if chosen.is_empty(): chosen = option
		if option.has("deadline") and int(option.deadline) >= 0:
			var days: int = maxi(0, int(option.deadline) - int(c.state.sith.day))
			if days < nearest:
				nearest = days
				chosen = option
	if chosen.is_empty(): return ""
	var place := str(chosen.get("location", chosen.get("planet", chosen.get("where", "")))).strip_edges()
	if place == "" and chosen.has("mission"):
		place = str(preload("res://scripts/campaign/galaxy_intel.gd").planet_for(c.story.mission(str(chosen.mission))))
	if place.length() > 18:
		place = place.substr(0, 18).strip_edges()
		if " " in place: place = place.substr(0, place.rfind(" ")).strip_edges()
	return place

static func collect(c) -> Dictionary:
	var result := {}
	var missions: int = c.state.options.size()
	if missions > 0: result["Galaxy"] = {"count":missions, "why":"Compare rewards and risks on the Galaxy map", "action":"Deploy"}
	if int(c.state.wings.get("archives", 0)) > 0 and str(c.state.research.cur) == "" and c.state.research.get("queue", []).is_empty():
		result["Research"] = {"count":1, "why":"Archives idle: inspect available projects", "action":"Research ready"}
	var ready := 0
	for wing in c.state.wings:
		if Modules.ready(c, str(wing)) and c.can_afford(Data.get_table("temple", "MOD_ACTS")[wing].cost): ready += 1
	var free := 0
	for slot in Data.get_table("temple", "SLOTS"):
		if int(slot.wing) == 1 and c.state.facility.clear.has(slot.id) and not c.state.slots.has(slot.id): free += 1
	if ready + free > 0:
		result["Build"] = {"count":ready + free, "why":"Inspect empty bays and module upgrades", "action":"Build"}
	var wounded := 0; var exhausted := 0; var promotions := 0
	for soldier in c.state.roster:
		if str(soldier.status) != "active": continue
		if int(soldier.wound) > 0: wounded += 1
		elif int(soldier.fatigue) >= 34: exhausted += 1
		if int(soldier.get("pick", 0)) > 0: promotions += 1
	var active := 0
	for soldier in c.state.roster:
		if str(soldier.status) == "active": active += 1
	var vacancy: bool = active < c.squad_capacity()
	var can_hire: bool = active < Roster.capacity(c.state) and not c.state.cands.is_empty()
	var recruit := 1 if vacancy or can_hire else 0
	var due_promotions := 0 if recruit else promotions
	if wounded + exhausted + recruit + due_promotions > 0:
		result["Roster"] = {"count":wounded + exhausted + recruit + due_promotions, "why":"%d wounded · %d tired · %d recruit · %d promotion" % [wounded, exhausted, recruit, due_promotions], "action":"Recruit" if recruit else "Promote" if due_promotions else "Recover"}
	var votes: Dictionary = Data.get_table("temple", "VOTES")
	var keys := votes.keys()
	if not keys.is_empty():
		var id: String = keys[(int(c.state.month) - 1) % keys.size()]
		if not c.state.strategy.votes.has("%d:%s" % [c.state.month, id]):
			result["Command"] = {"count":1, "why":"Council vote pending: %s" % votes[id].n, "action":"Vote"}
	for key in result:
		var count := int(result[key].count)
		var item: String = {"Galaxy":"mission", "Research":"research opportunity", "Roster":"squad update", "Build":"build opportunity", "Command":"strategy decision"}.get(key, "update")
		result[key]["label"] = "%d %s%s available" % [count, item, "s" if count != 1 else ""]
	return result
