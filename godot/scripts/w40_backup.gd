extends RefCounted
## Mission-owned rotation. Reads never advance it; only a new player-turn boundary does.
const Shot = preload("res://scripts/shot.gd")
const Chains = preload("res://scripts/ability_chains.gd")
const Classes = preload("res://scripts/class_registry.gd")
const Rules = preload("res://scripts/rules12_actions.gd")
const NO_SHOT = "No ordinary shooting action; alternate backup trigger requires a product decision"

static func setup(m: RefCounted, campaign: Dictionary = {}) -> void:
	if not m.w40_backup_data.is_empty(): return
	var roster: Array = []
	var deployed: Array = campaign.get("pending_mission", {}).get("squad", [])
	if not deployed.is_empty():
		for rid in deployed:
			for u in m.units:
				if str(u.get("rid", "")) == str(rid) and int(u.id) not in roster:
					roster.append(int(u.id))
	else:
		for u in m.units:
			if bool(u.get("w40_deployed", false)) and int(u.id) not in roster: roster.append(int(u.id))
	m.w40_backup_data = {"roster":roster, "cursor":-1, "turn":-1, "caller_id":-1,
		"armed":false, "used":false, "helper_id":-1, "mode":"", "last_reason":""}
	begin_turn(m)

static func roster_reason(u: Dictionary) -> String:
	if u.is_empty(): return "Roster member missing"
	if str(u.get("side", "")) != "player": return "Not a player squad member"
	if not bool(u.get("controllable", true)): return "Not controllable"
	if bool(u.get("summon", false)) or bool(u.get("summoned", false)) or u.has("summoned_by"): return "Summons cannot call or provide backup"
	if bool(u.get("vip", false)) or bool(u.get("is_vip", false)) or str(u.get("kind", "")) in ["vip", "civilian11"]: return "VIPs cannot call or provide backup"
	if str(u.get("status", "ok")) in ["dead", "down", "downed", "captured"]: return "Roster member is " + str(u.status)
	if int(u.get("hp", 0)) <= 0: return "Roster member is downed"
	return ""

static func begin_turn(m: RefCounted) -> void:
	var s: Dictionary = m.w40_backup_data
	if s.is_empty() or m.phase != "player" or int(s.turn) == int(m.turn): return
	# Unresolved direct intents from a previous turn cannot replay into this slot.
	for token in m.w40_pending_intents: m.w40_resolved_intents[token] = true
	m.w40_pending_intents.clear()
	s.turn = int(m.turn)
	s.armed = false; s.used = false; s.helper_id = -1; s.mode = ""; s.last_reason = ""
	s.caller_id = -1
	var roster: Array = s.roster
	for offset in range(1, roster.size() + 1):
		var index := (int(s.cursor) + offset) % roster.size()
		if roster_reason(m.unit_by_id(int(roster[index]))) != "": continue
		s.cursor = index; s.caller_id = int(roster[index])
		break

static func actor_reason(u: Dictionary) -> String:
	var why := roster_reason(u)
	if why != "": return why
	if bool(u.get("stunned", false)): return "Stunned"
	if bool(u.get("skip_turn", false)): return "Unavailable this turn"
	if bool(u.get("panicked", false)): return "Panicked"
	if Chains.has_tag(u, "LIFTED"): return "Lifted"
	return ""

static func caller_reason(m: RefCounted, u: Dictionary, spent: bool = false) -> String:
	var why := actor_reason(u)
	if why != "": return why
	if "shoot" not in u.get("kit", []) or float(u.get("range", 0)) < 2.0: return NO_SHOT
	if bool(u.get("disarmed", false)): return "Caller is disarmed"
	if not spent and int(u.get("ammo", 0)) <= 0: return "Caller needs ammunition"
	if not spent and int(u.get("ap", 0)) < Rules.cost(m.abilities.shoot, u): return "Caller needs AP for ordinary shot"
	return ""

static func target_reason(m: RefCounted, caller: Dictionary, target: Dictionary) -> String:
	if target.is_empty() or str(target.get("side", "")) != "enemy" or int(target.get("hp", 0)) <= 0 or str(target.get("status", "ok")) == "captured": return "Choose a living enemy"
	if not bool(target.get("awake", false)) and not bool(target.get("spotted", false)): return "Enemy not spotted"
	# Eligibility reads must not reveal assassins (hidden() mutates mission state).
	if str(target.get("kind", "")) == "assassin11" and not bool(target.get("revealed11", false)): return "Enemy hidden"
	if Chains.has_tag(caller, "TAUNTED") and int(Chains.tags(caller).get("TAUNTED", -1)) != int(target.id): return "Caller is taunted toward another enemy"
	if not Shot.los(m, Shot.pos(caller), Shot.pos(target)): return "Caller has no line of sight"
	if Shot.distance(Shot.pos(caller), Shot.pos(target)) > float(caller.range): return "Enemy outside caller range"
	return ""

static func modes(m: RefCounted, helper: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in m.abilities.get("backup", {}).get("modes", {}):
		var def: Dictionary = m.abilities.backup.modes[key]
		var classes: Array = def.get("helper_classes", [])
		if classes.is_empty() or Classes.class_id(str(helper.get("class_name", ""))) in classes: out[key] = def
	return out

static func pair_reason(m: RefCounted, caller: Dictionary, helper: Dictionary, mode: String, target: Dictionary, spent: bool = false) -> String:
	var why := caller_reason(m, caller, spent)
	if why != "": return why
	if int(helper.get("id", -1)) == int(caller.get("id", -2)): return "Caller cannot back itself"
	if int(helper.get("id", -1)) not in m.w40_backup_data.get("roster", []): return "Helper is not in deployed squad"
	why = actor_reason(helper)
	if why != "": return "Helper: " + why
	var offered := modes(m, helper)
	if not offered.has(mode): return "Helper does not offer this support mode"
	var def: Dictionary = offered[mode]
	if str(def.get("effect", "")) == "shot":
		if "shoot" not in helper.get("kit", []) or float(helper.get("range", 0)) < 2.0: return "Helper has no usable ranged attack"
		if bool(helper.get("disarmed", false)): return "Helper is disarmed"
		if int(helper.get("ammo", 0)) < int(def.get("ammo_cost", 1)): return "Helper needs ammunition"
	why = target_reason(m, caller, target)
	if why != "": return why
	if not Shot.los(m, Shot.pos(helper), Shot.pos(target)): return "Helper has no line of sight"
	if str(def.get("effect", "")) == "shot":
		if Shot.distance(Shot.pos(helper), Shot.pos(target)) > float(helper.range): return "Enemy outside helper range"
		if Chains.has_tag(helper, "TAUNTED") and int(Chains.tags(helper).get("TAUNTED", -1)) != int(target.id): return "Helper is taunted toward another enemy"
	return ""

static func common_reason(m: RefCounted, caller: Dictionary, helper: Dictionary, mode: String, target_id: int = -1) -> String:
	if target_id >= 0: return pair_reason(m, caller, helper, mode, m.unit_by_id(target_id))
	var why := "No common legal enemy target"
	for target in m.units:
		if str(target.get("side", "")) != "enemy" or int(target.get("hp", 0)) <= 0: continue
		why = pair_reason(m, caller, helper, mode, target)
		if why == "": return ""
	return why

static func state(m: RefCounted) -> Dictionary:
	var s: Dictionary = m.w40_backup_data
	var out := {"caller_id":int(s.get("caller_id", -1)), "turn":int(s.get("turn", m.turn)),
		"available":false, "armed":bool(s.get("armed", false)), "used":bool(s.get("used", false)),
		"helper_id":int(s.get("helper_id", -1)), "mode":str(s.get("mode", "")), "reason":"", "last_reason":str(s.get("last_reason", ""))}
	if out.caller_id < 0: out.reason = "No eligible deployed squad member"
	elif out.used: out.reason = "Backup used this player turn"
	elif m.phase != "player" or m.result != "": out.reason = "Not an active player turn"
	elif not m.w40_pending_intents.is_empty(): out.reason = "Shot resolution pending"
	else:
		var caller: Dictionary = m.unit_by_id(out.caller_id)
		out.reason = caller_reason(m, caller)
		if out.reason == "" and out.armed:
			out.reason = common_reason(m, caller, m.unit_by_id(out.helper_id), out.mode)
		elif out.reason == "":
			var legal := false
			for target in m.units:
				if target_reason(m, caller, target) == "": legal = true; break
			if not legal: out.reason = "No enemy in ordinary shooting range and line of sight"
			else:
				var helper_available := false
				for helper_id in s.get("roster", []):
					if int(helper_id) == int(out.caller_id): continue
					var helper: Dictionary = m.unit_by_id(int(helper_id))
					for mode in modes(m, helper):
						if common_reason(m, caller, helper, mode) == "": helper_available = true; break
					if helper_available: break
				if not helper_available: out.reason = "No available helper with a common legal enemy target"
	out.available = out.reason == ""
	return out

static func helpers(m: RefCounted, caller_id: int, target_id: int) -> Array:
	var out: Array = []
	var current := state(m)
	for helper_id in m.w40_backup_data.get("roster", []):
		if int(helper_id) == caller_id: continue
		var helper: Dictionary = m.unit_by_id(int(helper_id))
		if helper.is_empty(): continue
		var row := {"helper_id":int(helper_id), "name":str(helper.get("name", "Ally")), "modes":[]}
		for mode in modes(m, helper):
			var def: Dictionary = modes(m, helper)[mode]
			var why := "Not the scheduled caller" if caller_id != int(current.caller_id) else ""
			if why == "" and (current.used or m.phase != "player" or m.result != "" or not m.w40_pending_intents.is_empty()): why = str(current.reason)
			if why == "": why = common_reason(m, m.unit_by_id(caller_id), helper, mode, target_id)
			row.modes.append({"mode":mode, "label":str(def.label), "enabled":why == "", "reason":why,
				"ammo_cost":int(def.get("ammo_cost", 0)), "damage_bonus":int(def.get("damage_bonus", 0))})
		out.append(row)
	return out

static func arm(m: RefCounted, caller_id: int, helper_id: int, mode: String, target_id: int = -1) -> Dictionary:
	var s: Dictionary = m.w40_backup_data
	if caller_id != int(s.get("caller_id", -1)) or caller_id < 0: return {"ok":false, "reason":"Not the scheduled caller"}
	if bool(s.used): return {"ok":false, "reason":"Backup used this player turn"}
	if m.phase != "player" or m.result != "": return {"ok":false, "reason":"Not an active player turn"}
	if not m.w40_pending_intents.is_empty(): return {"ok":false, "reason":"Shot resolution pending"}
	var why := common_reason(m, m.unit_by_id(caller_id), m.unit_by_id(helper_id), mode, target_id)
	if why != "": return {"ok":false, "reason":why}
	s.armed = true; s.helper_id = helper_id; s.mode = mode; s.last_reason = ""
	return {"ok":true, "reason":""}

static func cancel(m: RefCounted, caller_id: int) -> Dictionary:
	var s: Dictionary = m.w40_backup_data
	if caller_id != int(s.get("caller_id", -1)) or caller_id < 0: return {"ok":false, "reason":"Not the scheduled caller"}
	if bool(s.used): return {"ok":false, "reason":"Backup used this player turn"}
	if not m.w40_pending_intents.is_empty(): return {"ok":false, "reason":"Shot resolution pending"}
	s.armed = false; s.helper_id = -1; s.mode = ""; s.last_reason = ""
	return {"ok":true, "reason":""}

static func commit(m: RefCounted, caller: Dictionary, target: Dictionary, info: Dictionary, mode: String) -> Dictionary:
	var s: Dictionary = m.w40_backup_data
	if s.is_empty() or mode != "shoot" or not bool(info.get("w40_direct_shot", false)) or bool(info.get("w40_followup", false)) or m.resolving_reaction: return {}
	if m.phase != "player" or int(s.caller_id) != int(caller.id) or not bool(s.armed) or bool(s.used): return {}
	# Consume before any attack/effect can re-enter resolution. Invalidated support is spent, never redirected.
	s.used = true; s.armed = false
	var helper: Dictionary = m.unit_by_id(int(s.helper_id))
	var why := pair_reason(m, caller, helper, str(s.mode), target, true)
	if why != "":
		s.last_reason = why
		m.message("Backup unavailable: " + why)
		return {}
	var def: Dictionary = modes(m, helper)[s.mode]
	return {"helper_id":int(helper.id), "mode":str(s.mode), "effect":str(def.effect), "damage_bonus":int(def.get("damage_bonus", 0))}

static func follow_up(m: RefCounted, caller: Dictionary, target: Dictionary, call: Dictionary) -> void:
	if call.is_empty(): return
	var helper: Dictionary = m.unit_by_id(int(call.helper_id))
	if str(call.effect) == "damage_bonus":
		m.message("%s backs %s: +%d damage on this shot (proposed support balance)." % [helper.name, caller.name, int(call.damage_bonus)])
		return
	if int(target.get("hp", 0)) <= 0:
		m.w40_backup_data.last_reason = "Caller killed target; no helper round spent"
		return
	var why := pair_reason(m, caller, helper, str(call.mode), target, true)
	if why != "": m.w40_backup_data.last_reason = why; return
	var info := Shot.calculate(m, helper, target)
	info.w40_guaranteed_hit = true; info.w40_followup = true
	info.hit = 100; info.graze = 0
	# No ordinary-action dispatch: no AP spend, turn advancement, recursive call or overwatch reaction.
	m._apply_attack(helper, target, info, "shoot")
