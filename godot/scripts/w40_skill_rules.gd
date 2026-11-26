extends RefCounted
## Tactical state for the starter actions and learned S2 nodes.
const Shot = preload("res://scripts/shot.gd")
const Cover = preload("res://scripts/w29c_cover.gd")
const Chains = preload("res://scripts/ability_chains.gd")
const Research = preload("res://scripts/campaign/w40_research_rules.gd")
const INVALID_TILE := Vector2i(-1, -1)
const STARTER_EFFECT := "w40_class_action"
const TAG_TEXT := {
	"MARKED": "Next allied direct attack gains +15 aim, even if it misses.",
	"EXPOSED": "Next successful allied direct hit deals +2 damage after armor.",
}

static func is_starter(def: Dictionary) -> bool:
	return str(def.get("effect", "")) == STARTER_EFFECT

static func has_node(unit: Dictionary, node: String) -> bool:
	return node in unit.get("s2_nodes", [])

static func start_mission(actor: Dictionary, abilities: Dictionary, campaign_state: Dictionary = {}) -> void:
	if str(actor.get("side", "")) != "player" or bool(actor.get("w40_started", false)): return
	actor.w40_started = true
	actor.focus_left = int(actor.get("focus", 0))
	for id in actor.get("kit", []):
		var def: Dictionary = abilities.get(id, {})
		if is_starter(def) and def.has("charges"):
			var charges := int(def.get("charges_per_mission", 0))
			if id == "w40_bacta_spray": charges = Research.medic_healing_charges(campaign_state, "Medic", charges)
			actor[def.charges] = charges

static func _campaign_state(m: RefCounted) -> Dictionary:
	var identity: Variant = m.get("identity")
	return identity.state if identity != null else {}

static func _available_once(m: RefCounted, unit: Dictionary, key: String) -> bool:
	return int(unit.get("w40_turn_uses", {}).get(key, -1)) != int(m.turn)

static func _use_once(m: RefCounted, unit: Dictionary, key: String) -> bool:
	if not _available_once(m, unit, key): return false
	var used: Dictionary = unit.get("w40_turn_uses", {})
	used[key] = int(m.turn)
	unit.w40_turn_uses = used
	return true

static func _alive(unit: Dictionary) -> bool:
	return int(unit.get("hp", 0)) > 0 and str(unit.get("status", "ok")) != "down"

static func _allied(actor: Dictionary, target: Dictionary) -> bool:
	return str(actor.get("side", "")) == str(target.get("side", ""))

static func _recoverable(unit: Dictionary) -> bool:
	return str(unit.get("status", "")) == "down" and int(unit.get("hp", 0)) == 0 and int(unit.get("bleedout", 1)) > 0

static func _visible_enemy(m: RefCounted, target: Dictionary) -> bool:
	if bool(m.modern) and str(target.get("kind", "")) == "assassin11" and not bool(target.get("revealed11", false)):
		for ally in m.units:
			if not _alive(ally) or str(ally.side) != "player": continue
			var gap := Shot.distance(Shot.pos(ally), Shot.pos(target))
			if gap <= 1.5 or (gap <= 5.0 and "sense" in ally.get("passives", []) and Shot.los(m, Shot.pos(ally), Shot.pos(target))):
				return true
		return false
	return bool(target.get("awake", false)) or bool(target.get("spotted", false))

static func _has_revive(m: RefCounted, unit: Dictionary) -> bool:
	for id in unit.get("kit", []):
		var def: Dictionary = m.abilities.get(id, {})
		if id not in ["medpac", "revive"] and int(def.get("revive", 0)) > 0: return true
	return false

static func _support_action(def: Dictionary) -> bool:
	return str(def.get("target", "")).begins_with("ally") or str(def.get("action", "")) in ["bacta_spray", "shelter"]

static func _mastery_available(actor: Dictionary) -> bool:
	return bool(actor.get("w40_mastery_ready", false)) and not bool(actor.get("w40_mastery_spent", false))

static func _has_numeric_effect(def: Dictionary, option: String = "") -> bool:
	if str(def.get("action", "")) == "form_switch": return option == "shield"
	return def.has("attack") or def.has("damage") or def.has("heal") or def.has("shield") or def.has("revive") or def.has("shield_on_consume")

static func _return_ready(m: RefCounted, actor: Dictionary, def: Dictionary) -> bool:
	return _support_action(def) and int(actor.get("w40_return_turn", -1)) == int(m.turn)

static func ally_support_range_bonus(m: RefCounted, actor: Dictionary, def: Dictionary) -> int:
	return int(_return_ready(m, actor, def))

static func range_of(m: RefCounted, actor: Dictionary, def: Dictionary, option: String = "") -> float:
	var base := float(actor.get("range", 0)) if str(def.get("range")) == "weapon" else float(def.get("range", 0))
	if bool(def.get("setup", false)) and has_node(actor, "setup_1"): base += 1.0
	if _return_ready(m, actor, def): base += 1.0
	if _mastery_available(actor) and not _has_numeric_effect(def, option) and base > 0.0: base += 2.0
	return base

static func can_move(unit: Dictionary) -> bool:
	return _alive(unit) and not bool(unit.get("w40_pinned", false)) and not bool(unit.get("rooted", false)) and not Chains.has_tag(unit, "PINNED") and not Chains.has_tag(unit, "LIFTED")

static func movement_cost(m: RefCounted, actor: Dictionary, normal_cost: int) -> int:
	var discount := 1 if int(actor.get("w40_move_credit_turn", -1)) == int(m.turn) else 0
	return maxi(0, normal_cost - discount)

static func commit_movement(m: RefCounted, actor: Dictionary) -> void:
	if int(actor.get("w40_move_credit_turn", -1)) == int(m.turn): actor.erase("w40_move_credit_turn")

static func cost(m: RefCounted, actor: Dictionary, def: Dictionary) -> int:
	var ap := int(def.get("ap", 1))
	return movement_cost(m, actor, ap) if bool(def.get("movement", false)) and not def.has("attack") else ap

static func charges_remaining(actor: Dictionary, def: Dictionary) -> int:
	return int(actor.get(str(def.get("charges", "")), 0)) if def.has("charges") else -1

static func reason(m: RefCounted, actor: Dictionary, id: String) -> String:
	var blocked := _resource_reason(m, actor, id)
	if blocked != "": return blocked
	var def: Dictionary = m.abilities[id]
	var kind := str(def.target)
	if (kind.begins_with("enemy") or kind.begins_with("ally")) and targets(m, actor, id).is_empty(): return "No valid target"
	if kind.begins_with("tile") and tiles(m, actor, id).is_empty(): return "No target tile"
	if str(def.action) == "self_repair" and int(actor.hp) >= int(actor.max_hp): return "HP full"
	return ""

static func _resource_reason(m: RefCounted, actor: Dictionary, id: String) -> String:
	var def: Dictionary = m.abilities.get(id, {})
	if actor.is_empty() or not is_starter(def) or id not in actor.get("kit", []): return "Unavailable"
	if not _alive(actor): return "Downed"
	if m.result != "" or m.phase != "player" or str(actor.get("side", "")) != "player": return "Mission inactive"
	if Chains.has_tag(actor, "LIFTED"): return "Lifted"
	if bool(def.get("movement", false)) and not can_move(actor): return "Movement blocked"
	if int(actor.get("ap", 0)) < cost(m, actor, def): return "Need %d AP" % cost(m, actor, def)
	if int(actor.get("focus_left", 0)) < int(def.focus): return "Need %d Focus" % int(def.focus)
	if def.has("charges") and charges_remaining(actor, def) <= 0: return "No charges"
	if bool(def.get("once_turn", false)) and not _available_once(m, actor, id): return "Used this turn"
	var remaining := int(actor.get("cooldowns", {}).get(id, 0)) - int(m.turn)
	if remaining > 0: return "Cooldown %d" % remaining
	if int(def.get("ammo_cost", 0)) > 0:
		if bool(actor.get("disarmed", false)): return "Disarmed"
		if int(actor.get("ammo", 0)) < int(def.ammo_cost): return "Reload first"
	return ""

static func targets(m: RefCounted, actor: Dictionary, id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var def: Dictionary = m.abilities.get(id, {})
	if actor.is_empty() or not is_starter(def): return out
	var reach := range_of(m, actor, def)
	var paths: Dictionary = m.paths(actor, int(reach)) if str(def.action) == "lunge" else {}
	for target in m.units:
		if _target_valid(m, actor, target, def, reach, paths): out.append(target)
	return out

static func _target_valid(m: RefCounted, actor: Dictionary, target: Dictionary, def: Dictionary, reach: float, paths: Dictionary = {}) -> bool:
	if target.is_empty(): return false
	var origin := Shot.pos(actor)
	var destination := Shot.pos(target)
	var kind := str(def.target)
	if kind.begins_with("enemy"):
		if _allied(actor, target) or not _alive(target): return false
		if Chains.has_tag(actor, "TAUNTED") and int(Chains.tags(actor).get("TAUNTED", -1)) != int(target.id): return false
		if not _visible_enemy(m, target): return false
		if str(def.action) == "lunge": return bool(_lunge(m, actor, target, paths).get("valid", false))
		if bool(def.get("melee", false)):
			# Longer setup reach does not allow lightsaber attacks through walls.
			if maxi(absi(origin.x - destination.x), absi(origin.y - destination.y)) > reach: return false
		elif Shot.distance(origin, destination) > reach: return false
	elif kind.begins_with("ally"):
		if not _allied(actor, target) or Shot.distance(origin, destination) > reach: return false
		if kind == "ally_other" and int(target.id) == int(actor.id): return false
		if kind == "ally_down": return _recoverable(target) and Shot.los(m, origin, destination)
		if kind == "ally_injured":
			if not _recoverable(target) and (not _alive(target) or int(target.hp) >= int(target.max_hp)): return false
		elif not _alive(target): return false
	else:
		return false
	return Shot.los(m, origin, destination)

static func tiles(m: RefCounted, actor: Dictionary, id: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var def: Dictionary = m.abilities.get(id, {})
	if actor.is_empty() or not is_starter(def): return out
	var origin := Shot.pos(actor)
	var reach := range_of(m, actor, def)
	if bool(def.get("movement", false)) and str(def.target) == "tile":
		var paths: Dictionary = m.paths(actor, int(reach))
		for tile in paths.costs:
			if tile != origin: out.append(tile)
		return out
	if str(def.target) != "tile_area": return out
	for y in range(maxi(0, origin.y - ceili(reach)), mini(int(m.spec.height), origin.y + ceili(reach) + 1)):
		for x in range(maxi(0, origin.x - ceili(reach)), mini(int(m.spec.width), origin.x + ceili(reach) + 1)):
			var tile := Vector2i(x, y)
			if Shot.distance(origin, tile) <= reach and m.tile(tile) != "#" and Shot.los(m, origin, tile):
				out.append(tile)
	return out

static func _route(origin: Vector2i, landing: Vector2i, paths: Dictionary) -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	var cursor := landing
	while cursor != origin and paths.prev.has(cursor):
		route.push_front(cursor)
		cursor = paths.prev[cursor]
	return route

static func _lunge(m: RefCounted, actor: Dictionary, target: Dictionary, paths: Dictionary) -> Dictionary:
	var origin := Shot.pos(actor)
	var destination := Shot.pos(target)
	var best := INVALID_TILE
	var best_cost := 999
	for y in range(destination.y - 1, destination.y + 2):
		for x in range(destination.x - 1, destination.x + 2):
			var tile := Vector2i(x, y)
			if tile == destination or not paths.costs.has(tile) or not Shot.los(m, tile, destination): continue
			if int(paths.costs[tile]) >= best_cost: continue
			best = tile
			best_cost = int(paths.costs[tile])
	if best == INVALID_TILE: return {}
	return {"valid": true, "landing": best, "route": _route(origin, best, paths)}

static func _push_destination(m: RefCounted, actor: Dictionary, target: Dictionary, distance: int) -> Vector2i:
	var landing := Shot.pos(target)
	var delta := landing - Shot.pos(actor)
	var step := Vector2i(signi(delta.x), signi(delta.y))
	if step == Vector2i.ZERO: return landing
	for i in range(distance):
		var next := landing + step
		if not m.passable(next) or m.occupied(next, int(target.id)): break
		if step.x != 0 and step.y != 0 and not m.passable(landing + Vector2i(step.x, 0)) and not m.passable(landing + Vector2i(0, step.y)): break
		landing = next
	return landing

static func tag_status(m: RefCounted, target: Dictionary) -> Dictionary:
	var out := {}
	if m.phase != "player": return out
	for name in TAG_TEXT:
		var tag: Variant = Chains.tags(target).get(name)
		if tag is Dictionary and int(tag.get("turn", -1)) == int(m.turn): out[name] = tag.duplicate()
	return out

static func apply_tag(m: RefCounted, source: Dictionary, target: Dictionary, name: String, shield_on_consume: int = 0) -> bool:
	if not TAG_TEXT.has(name) or m.phase != "player" or not _alive(target) or _allied(source, target): return false
	if name == "MARKED": _clear_legacy_mark(target)
	var held := Chains.tags(target)
	var serial := int(target.get("w40_tag_serial", 0)) + 1
	target.w40_tag_serial = serial
	held[name] = {
		"source": int(source.get("id", -1)), "side": str(source.get("side", "")),
		"turn": int(m.turn), "serial": serial, "text": TAG_TEXT[name],
		"shield_on_consume": shield_on_consume,
	}
	target.combo_tags = held
	return true

static func direct_preview(m: RefCounted, actor: Dictionary, target: Dictionary) -> Dictionary:
	return _direct_context(m, actor, target, Shot.pos(actor)) if _alive(actor) else {}

static func _direct_context(m: RefCounted, actor: Dictionary, target: Dictionary, origin: Vector2i) -> Dictionary:
	var context := {"valid": false, "aim_bonus": 0, "damage_bonus": 0, "aim_lines": [], "mark": {}, "exposure": {}}
	if not _alive(actor) or not _alive(target) or _allied(actor, target) or not Shot.los(m, origin, Shot.pos(target)): return context
	context.valid = true
	context.actor_id = int(actor.id)
	context.target_id = int(target.id)
	context.turn = int(m.turn)
	context.origin = origin
	context.strike_at = Shot.pos(target)
	if str(actor.side) != "player": return context
	if int(actor.get("w40_form_aim_turn", -1)) == int(m.turn): _aim_line(context, "Form Switch", 10)
	if m.phase != "player": return context
	var tags := tag_status(m, target)
	context.mark = tags.get("MARKED", {})
	context.exposure = tags.get("EXPOSED", {})
	if str(context.mark.get("side", "")) != str(actor.side): context.mark = {}
	if str(context.exposure.get("side", "")) != str(actor.side): context.exposure = {}
	if not context.mark.is_empty(): _aim_line(context, "Marked", 15)
	if not context.exposure.is_empty(): context.damage_bonus = 2
	if has_node(actor, "finish_1") and _available_once(m, actor, "exploit") and (not context.mark.is_empty() or not context.exposure.is_empty()):
		context.exploit = true
		context.damage_bonus += 1
	if int(actor.get("w40_meditation_turn", -1)) == int(m.turn): _aim_line(context, "Battle Meditation", 15)
	if int(actor.get("w40_rally_turn", -1)) == int(m.turn):
		context.rally = true
		_aim_line(context, "Rally", 15)
	if int(actor.get("w40_follow_turn", -1)) == int(m.turn):
		context.follow = true
		_aim_line(context, "Follow Through", 10)
	return context

static func _aim_line(context: Dictionary, label: String, aim: int) -> void:
	context.aim_lines.append([label, aim])
	context.aim_bonus += aim

static func apply_direct_preview(info: Dictionary, context: Dictionary) -> void:
	# Use on an existing ordinary shot calculation. Preserve the engine's hit cap.
	if not bool(context.get("valid", false)): return
	var bonus := int(context.get("aim_bonus", 0))
	if bonus != 0:
		info.hit_lines = info.get("hit_lines", info.get("lines", [])).duplicate()
		var raw := int(info.get("raw_hit", info.get("hit", 0)))
		if not context.get("mark", {}).is_empty():
			for index in range(info.hit_lines.size() - 1, -1, -1):
				var line: Array = info.hit_lines[index]
				if str(line[0]) != "Target marked aim": continue
				raw -= int(line[1])
				info.hit_lines.remove_at(index)
		info.hit_lines.append_array(context.get("aim_lines", []))
		info.lines = info.hit_lines
		info.raw_hit = raw + bonus
		info.hit = clampi(int(info.raw_hit), 5, 95)
		if int(info.get("graze", 0)) > 0: info.graze = mini(Shot.GRAZE, 100 - int(info.hit))
	var damage_bonus := int(context.get("damage_bonus", 0))
	if damage_bonus > 0 and not info.get("damage", {}).is_empty():
		info.damage = info.damage.duplicate(true)
		for band in ["normal", "critical"]:
			info.damage[band] = [int(info.damage[band][0]) + damage_bonus, int(info.damage[band][1]) + damage_bonus]

static func direct_damage(amount: int, context: Dictionary, hit: bool) -> int:
	return amount + int(context.get("damage_bonus", 0)) if hit and bool(context.get("valid", false)) else amount

static func commit_direct(m: RefCounted, actor: Dictionary, target: Dictionary, context: Dictionary, hit: bool, killed: bool = false) -> bool:
	if m.phase != "player" or str(actor.get("side", "")) != "player" or not _alive(actor): return false
	if not bool(context.get("valid", false)) or bool(context.get("committed", false)) or int(context.get("turn", -1)) != int(m.turn): return false
	if int(actor.get("id", -1)) != int(context.get("actor_id", -2)) or int(target.get("id", -1)) != int(context.get("target_id", -2)): return false
	if Shot.pos(actor) != context.get("origin") or Shot.pos(target) != context.get("strike_at"): return false
	if not Shot.los(m, Shot.pos(actor), Shot.pos(target)): return false
	if killed == _alive(target): return false
	context.committed = true
	if bool(context.get("rally", false)): actor.erase("w40_rally_turn")
	if bool(context.get("follow", false)): actor.erase("w40_follow_turn")
	var consumed_mark := _consume_tag(target, "MARKED", context.get("mark", {}))
	if hit and consumed_mark:
		var mark: Dictionary = context.mark
		Research.recover_focus(_campaign_state(m), actor, int(mark.source), int(m.turn))
		if int(mark.source) != int(actor.id) and int(mark.get("shield_on_consume", 0)) > 0 and _use_once(m, actor, "designate_shield"):
			grant_shield(m, actor, int(mark.shield_on_consume))
		_consumed_successfully(m, actor, mark, true)
	if hit:
		var consumed_exposure := _consume_tag(target, "EXPOSED", context.get("exposure", {}))
		if bool(context.get("exploit", false)) and (consumed_mark or consumed_exposure):
			_use_once(m, actor, "exploit")
		if consumed_exposure:
			Research.recover_focus(_campaign_state(m), actor, int(context.exposure.source), int(m.turn))
			_consumed_successfully(m, actor, context.exposure, false)
		_opening_hit(m, actor, target)
	if killed: on_kill(m, actor)
	return true

static func _consume_tag(target: Dictionary, name: String, expected: Dictionary) -> bool:
	if expected.is_empty(): return false
	var held := Chains.tags(target)
	var tag: Variant = held.get(name)
	if not tag is Dictionary or int(tag.get("serial", -1)) != int(expected.serial): return false
	held.erase(name)
	if name == "MARKED": _clear_legacy_mark(target)
	return true

static func _clear_legacy_mark(unit: Dictionary) -> void:
	for key in ["marked", "marked_by", "marked_aim", "marked_until"]:
		unit.erase(key)

static func _consumed_successfully(m: RefCounted, actor: Dictionary, tag: Dictionary, marked: bool) -> void:
	var source: Dictionary = m.unit_by_id(int(tag.source))
	if not _alive(source) or not _allied(source, actor) or int(source.id) == int(actor.id): return
	if marked and has_node(source, "setup_3") and _use_once(m, source, "pass_opening"):
		if int(source.get("focus", 0)) > 0: source.focus_left = mini(int(source.focus), int(source.get("focus_left", 0)) + 1)
		else: grant_shield(m, source, 2)
	if has_node(source, "finish_3") and _use_once(m, source, "follow_through"):
		source.w40_follow_turn = int(m.turn)
	if has_node(source, "partner_mastery") and not bool(source.get("w40_mastery_spent", false)):
		source.w40_mastery_ready = true

static func on_kill(m: RefCounted, actor: Dictionary) -> void:
	if m.phase == "player" and _alive(actor) and str(actor.side) == "player" and has_node(actor, "finish_2") and _use_once(m, actor, "clean_finish"):
		actor.w40_move_credit_turn = int(m.turn)

static func _opening_hit(m: RefCounted, actor: Dictionary, target: Dictionary) -> void:
	if not _alive(target): return
	for source_id in actor.get("w40_opening_sources", []):
		var source: Dictionary = m.unit_by_id(int(source_id))
		if _alive(source) and _use_once(m, source, "opening_trigger"):
			apply_tag(m, source, target, "MARKED")
			break

static func _opening(m: RefCounted, actor: Dictionary, def: Dictionary, recipients: Array) -> void:
	if not bool(def.get("setup", false)) or not has_node(actor, "setup_2") or recipients.is_empty(): return
	if not _use_once(m, actor, "opening"): return
	for unit in recipients:
		if not _alive(unit): continue
		if not _allied(actor, unit):
			if int(tag_status(m, unit).get("MARKED", {}).get("source", -1)) != int(actor.id):
				apply_tag(m, actor, unit, "MARKED")
			break
		var sources: Array = unit.get("w40_opening_sources", [])
		if int(actor.id) not in sources: sources.append(int(actor.id))
		unit.w40_opening_sources = sources

static func grant_shield(m: RefCounted, target: Dictionary, amount: int) -> int:
	var before := int(target.get("shield", 0))
	if amount <= 0 or not _alive(target): return 0
	if not target.has("w40_shield_base"): target.w40_shield_base = before
	target.w40_shield_turn = int(m.turn)
	target.shield = maxi(amount, before)
	return int(target.shield) - before

static func support_preview(m: RefCounted, actor: Dictionary, target: Dictionary, heal: int, shield: int, revive: int = 0, basic_medkit: bool = false) -> Dictionary:
	if target.is_empty() or not _allied(actor, target):
		return {"heal": 0, "revive": false, "shield": 0, "cover_friend": false, "safe_recovery": false, "medkit_shield": false}
	var restoring := revive > 0 and _recoverable(target)
	var restored := mini(int(target.max_hp), revive) if restoring else mini(maxi(0, int(target.max_hp) - int(target.hp)), heal) if _alive(target) else 0
	var another := int(actor.id) != int(target.id)
	var cover_friend := another and (restored > 0 or shield > 0) and has_node(actor, "rescue_1") and _available_once(m, actor, "cover_friend")
	if cover_friend: shield += 1
	var safe_recovery := restoring and has_node(actor, "rescue_2") and _available_once(m, actor, "safe_recovery") and (not basic_medkit or _has_revive(m, actor))
	if safe_recovery: shield += 3
	var medkit_shield := basic_medkit and has_node(actor, "rescue_2") and not _has_revive(m, actor) and _available_once(m, actor, "safe_recovery")
	return {"heal": restored, "revive": restoring, "shield": shield, "cover_friend": cover_friend, "safe_recovery": safe_recovery, "medkit_shield": medkit_shield}

static func apply_support(m: RefCounted, actor: Dictionary, target: Dictionary, heal: int, shield: int, revive: int = 0, basic_medkit: bool = false) -> Dictionary:
	var effect := support_preview(m, actor, target, heal, shield, revive, basic_medkit)
	if bool(effect.cover_friend): _use_once(m, actor, "cover_friend")
	if bool(effect.safe_recovery) or bool(effect.medkit_shield): _use_once(m, actor, "safe_recovery")
	if bool(effect.revive):
		target.status = "ok"
		target.hp = int(effect.heal)
		target.ap = 0
		target.wounded = true
		target.erase("stable")
		if target.has("rid") and actor.has("rid"): m.saved_by[str(target.rid)] = str(actor.rid)
	elif int(effect.heal) > 0:
		target.hp = int(target.hp) + int(effect.heal)
	if int(effect.heal) > 0:
		m.action_events.append({"kind": "heal", "actor": int(actor.id), "target": int(target.id), "amount": int(effect.heal), "revived": bool(effect.revive)})
	var shield_gain := grant_shield(m, target, int(effect.shield))
	if shield_gain > 0:
		m.action_events.append({"kind": "shield", "actor": int(actor.id), "target": int(target.id), "amount": shield_gain, "total": int(target.shield)})
	if bool(effect.medkit_shield): grant_shield(m, actor, 2)
	if int(effect.heal) > 0 or shield_gain > 0: on_allied_support(m, actor, target)
	return effect

static func apply_ally_heal(m: RefCounted, actor: Dictionary, target: Dictionary, def: Dictionary, basic_medkit: bool = false) -> Dictionary:
	var bonus := ally_support_range_bonus(m, actor, def)
	var heal := int(def.get("heal", 0))
	var revive := int(def.get("revive", 2))
	if basic_medkit: heal = Research.basic_medkit_heal(_campaign_state(m), heal)
	if bonus > 0 and int(actor.id) != int(target.id):
		if heal > 0: heal += bonus
		revive += bonus
		actor.erase("w40_return_turn")
	return apply_support(m, actor, target, heal, 0, revive, basic_medkit)

static func on_allied_support(m: RefCounted, actor: Dictionary, target: Dictionary) -> void:
	if m.phase == "player" and _allied(actor, target) and int(actor.id) != int(target.id) and _alive(target) and has_node(target, "rescue_3") and _use_once(m, target, "return_favor"):
		target.w40_return_turn = int(m.turn)

static func end_player_turn(m: RefCounted) -> void:
	for unit in m.units:
		var held := Chains.tags(unit)
		for name in TAG_TEXT:
			if held.get(name) is Dictionary:
				held.erase(name)
				if name == "MARKED": _clear_legacy_mark(unit)
		for key in ["w40_opening_sources", "w40_meditation_turn", "w40_rally_turn", "w40_follow_turn", "w40_return_turn", "w40_move_credit_turn"]:
			unit.erase(key)

static func end_enemy_turn(m: RefCounted) -> void:
	for unit in m.units:
		if unit.has("w40_shield_turn"):
			unit.shield = mini(int(unit.get("shield", 0)), int(unit.get("w40_shield_base", 0)))
		if unit.has("w40_slow_delta"): unit.mob = int(unit.mob) + int(unit.w40_slow_delta)
		if unit.has("w40_suppressed"):
			var previous: Dictionary = unit.w40_suppressed
			if int(previous.until) > int(m.turn):
				unit.debuff_aim = int(previous.aim)
				unit.debuff_until = int(previous.until)
			else:
				unit.erase("debuff_aim")
				unit.erase("debuff_until")
		for key in ["w40_shield_turn", "w40_shield_base", "w40_slow_delta", "w40_pinned", "w40_form_aim_turn", "w40_suppressed"]:
			unit.erase(key)

static func preview(m: RefCounted, actor: Dictionary, id: String, target: Dictionary = {}, tile: Vector2i = INVALID_TILE, option: String = "") -> Dictionary:
	var def: Dictionary = m.abilities.get(id, {})
	var blocked := _resource_reason(m, actor, id)
	if blocked != "": return {"valid": false, "reason": blocked}
	var reach := range_of(m, actor, def, option)
	var origin := Shot.pos(actor)
	var kind := str(def.target)
	var plan := {
		"valid": true, "reason": "", "id": id, "name": str(def.name),
		"ap": cost(m, actor, def), "focus": int(def.focus), "range": reach,
		"charges": charges_remaining(actor, def), "cooldown": int(def.cooldown),
		"target_id": int(target.get("id", -1)), "tile": tile, "landing": origin,
		"route": [], "affected": [], "friendly_fire": false, "requires_confirmation": false,
		"aim_bonus": 0, "damage_bonus": 0, "option": option,
		"options": def.get("options", []), "cover_tiles": [],
	}
	var paths: Dictionary = m.paths(actor, int(reach)) if bool(def.get("movement", false)) else {}
	if kind.begins_with("ally") or kind.begins_with("enemy"):
		if not _target_valid(m, actor, target, def, reach, paths): return {"valid": false, "reason": "Invalid target or blocked line of sight"}
		plan.tile = Shot.pos(target)
	elif kind.begins_with("tile") and tile not in tiles(m, actor, id):
		return {"valid": false, "reason": "Invalid target tile"}
	elif str(def.action) == "self_repair" and int(actor.hp) >= int(actor.max_hp):
		return {"valid": false, "reason": "HP full"}
	if not plan.options.is_empty() and option not in plan.options:
		plan.valid = false
		plan.reason = "Choose aim or shield"
		return plan
	if str(def.action) == "lunge":
		var lunge := _lunge(m, actor, target, paths)
		plan.landing = lunge.landing
		plan.route = lunge.route
	elif bool(def.get("movement", false)):
		plan.landing = tile
		plan.route = _route(origin, tile, paths)
	elif str(def.action) == "force_push":
		plan.landing = _push_destination(m, actor, target, int(def.distance))
	var numeric := _has_numeric_effect(def, option)
	plan.mastery = _mastery_available(actor) and (numeric or reach > 0.0)
	plan.mastery_bonus = 2 if plan.mastery and numeric else 0
	plan.mastery_range = 2 if plan.mastery and not numeric else 0
	plan.return_favor = _return_ready(m, actor, def)
	if def.has("attack"): _attack_preview(m, actor, target, def, plan)
	_preview_recipients(m, actor, target, def, plan)
	return plan

static func _attack_preview(m: RefCounted, actor: Dictionary, target: Dictionary, def: Dictionary, plan: Dictionary) -> void:
	var probe := actor.duplicate()
	probe.x = plan.landing.x
	probe.y = plan.landing.y
	probe.range = plan.range
	var melee := bool(def.get("melee", false))
	var info := Shot.calculate(m, probe, target, melee, int(def.get("aim_mod", 0)) + (int(actor.get("leap_aim", 0)) if melee else 0))
	var context := _direct_context(m, actor, target, plan.landing)
	apply_direct_preview(info, context)
	plan.guaranteed = str(def.attack) == "guaranteed"
	plan.chance = 100 if plan.guaranteed else int(info.hit)
	plan.crit = 0 if plan.guaranteed else int(info.crit)
	plan.graze = 0 if plan.guaranteed or melee else int(info.graze)
	plan.aim_lines = info.hit_lines
	plan.aim_bonus = int(context.get("aim_bonus", 0)) + int(def.get("aim_mod", 0))
	plan.context = context
	var modifier := int(def.get("damage_mod", 0)) + int(plan.mastery_bonus)
	if not context.get("exposure", {}).is_empty(): modifier += int(def.get("exposed_bonus", 0))
	if int(target.hp) * 2 <= int(target.max_hp): modifier += int(def.get("wounded_bonus", 0))
	plan.weapon_modifier = modifier
	plan.damage_bonus = int(context.get("damage_bonus", 0)) + modifier
	plan.armor = int(target.get("armor", 0))
	plan.damage_min = _after_armor(_weapon_end(actor, target, def, false) + modifier, plan.armor, not plan.guaranteed) + int(context.get("damage_bonus", 0))
	plan.damage_max = _after_armor(_weapon_end(actor, target, def, true) + modifier, plan.armor, not plan.guaranteed) + int(context.get("damage_bonus", 0))

static func _after_armor(damage: int, armor: int, weapon: bool = false) -> int:
	return maxi(1 if weapon else 0, damage - armor)

static func _weapon_end(actor: Dictionary, target: Dictionary, def: Dictionary, maximum: bool) -> int:
	if str(def.attack) == "guaranteed":
		return int(def.get("droid_damage", def.damage)) if bool(target.get("droid", false)) or "droid" in target.get("tags", []) else int(def.damage)
	return int(actor.damage[1 if maximum else 0])

static func _near(center: Vector2i, point: Vector2i, radius: int) -> bool:
	return maxi(absi(center.x - point.x), absi(center.y - point.y)) <= radius

static func _affected(plan: Dictionary, unit: Dictionary, effect: Dictionary) -> void:
	for entry in plan.affected:
		if int(entry.id) == int(unit.id):
			entry.merge(effect, true)
			return
	var entry := {"id": int(unit.id), "name": str(unit.name), "side": str(unit.side)}
	entry.merge(effect, true)
	plan.affected.append(entry)

static func _preview_support(m: RefCounted, actor: Dictionary, target: Dictionary, def: Dictionary, plan: Dictionary, individual: bool = false) -> void:
	var bonus := int(plan.mastery_bonus) + (1 if plan.return_favor and (not individual or int(target.id) != int(actor.id)) else 0)
	var heal := int(def.heal) + bonus if def.has("heal") else 0
	var shield := int(def.shield) + bonus if def.has("shield") else 0
	var revive := int(def.revive) + bonus if def.has("revive") else 0
	var effects := support_preview(m, actor, target, heal, shield, revive)
	if bool(effects.cover_friend):
		for entry in plan.affected:
			if bool(entry.get("cover_friend", false)):
				effects.cover_friend = false
				effects.shield -= 1
				break
	if int(effects.heal) == 0 and int(effects.shield) == 0: return
	effects.base_heal = heal
	effects.base_shield = shield
	effects.base_revive = revive
	_affected(plan, target, effects)

static func _preview_recipients(m: RefCounted, actor: Dictionary, target: Dictionary, def: Dictionary, plan: Dictionary) -> void:
	var action := str(def.action)
	var radius := int(def.get("radius", 0))
	var mastery := int(plan.mastery_bonus)
	if def.has("attack"): _affected(plan, target, {"damage_min": plan.damage_min, "damage_max": plan.damage_max})
	match action:
		"protect":
			_preview_support(m, actor, target, def, plan, true)
			_preview_support(m, actor, actor, def, plan, true)
		"force_push":
			_affected(plan, target, {"damage": _after_armor(int(def.damage) + mastery, int(target.get("armor", 0))), "exposed": true, "landing": plan.landing})
		"force_mend", "rescue_stim", "shield_drone", "rally":
			_preview_support(m, actor, target, def, plan)
			if action == "rally": _affected(plan, target, {"aim": int(def.aim)})
		"battle_meditation":
			for ally in m.units:
				if _alive(ally) and _allied(actor, ally) and int(actor.id) != int(ally.id) and Shot.distance(Shot.pos(actor), Shot.pos(ally)) <= float(plan.range) and Shot.los(m, Shot.pos(actor), Shot.pos(ally)):
					_affected(plan, ally, {"aim": int(def.aim)})
			_preview_support(m, actor, actor, def, plan)
		"bacta_spray":
			for ally in m.units:
				if _alive(ally) and _allied(actor, ally) and Shot.distance(Shot.pos(actor), Shot.pos(ally)) <= float(plan.range) and Shot.los(m, Shot.pos(actor), Shot.pos(ally)):
					_preview_support(m, actor, ally, def, plan)
		"self_repair", "cloak":
			_preview_support(m, actor, actor, def, plan)
		"shelter":
			for ally in m.units:
				if _alive(ally) and _allied(actor, ally) and Shot.distance(plan.tile, Shot.pos(ally)) <= radius and Shot.los(m, plan.tile, Shot.pos(ally)):
					_preview_support(m, actor, ally, def, plan)
		"form_switch":
			if str(plan.option) == "aim": _affected(plan, actor, {"aim": int(def.aim)})
			else: _preview_support(m, actor, actor, def, plan)
		"covering_fire":
			var ally := _closest_ally(m, actor, int(def.shield_range))
			if not ally.is_empty(): _preview_support(m, actor, ally, def, plan)
		"breach_grenade", "rocket", "tremor":
			_preview_blast(m, actor, def, plan)
		"sweeping_strike":
			for enemy in m.units:
				if _alive(enemy) and not _allied(actor, enemy) and int(enemy.id) != int(target.id) and _near(Shot.pos(target), Shot.pos(enemy), 1):
					_affected(plan, enemy, {"damage": _after_armor(int(def.splash_damage) + mastery, int(enemy.get("armor", 0)))})
		"suppress":
			_affected(plan, target, {"enemy_aim": int(def.enemy_aim), "cancel_overwatch": true})
		"pinning_fire":
			_affected(plan, target, {"pin_on_hit": true})
		"lift", "spot", "designate":
			_affected(plan, target, {"marked": true, "cancel_overwatch": action == "lift", "shield_on_consume": int(def.get("shield_on_consume", 0)) + mastery})
		"ion_pulse":
			_affected(plan, target, {"cancel_overwatch": true})
		"spotter_shot":
			_affected(plan, target, {"mark_on_hit": true})

static func _closest_ally(m: RefCounted, actor: Dictionary, reach: int) -> Dictionary:
	var best := {}
	var distance := INF
	for ally in m.units:
		if not _alive(ally) or not _allied(actor, ally) or int(ally.id) == int(actor.id): continue
		var current := Shot.distance(Shot.pos(actor), Shot.pos(ally))
		if current <= reach and current < distance:
			best = ally
			distance = current
	return best

static func _preview_blast(m: RefCounted, actor: Dictionary, def: Dictionary, plan: Dictionary) -> void:
	var radius := int(def.radius)
	var tile: Vector2i = plan.tile
	var destructive := int(def.get("cover_damage", 0)) > 0
	var friendly_fire := str(def.action) in ["rocket", "breach_grenade"]
	for unit in m.units:
		if not _alive(unit) or not _near(tile, Shot.pos(unit), radius) or (_allied(actor, unit) and not friendly_fire): continue
		var armor := int(unit.get("armor", 0))
		var explosive_shred := int(unit.get("counter", {}).get("explosive_shred", 0))
		var damage := _after_armor(int(def.damage) + int(plan.mastery_bonus), maxi(0, armor - explosive_shred), true)
		var shred := mini(armor, int(def.get("armor_shred", 0)) + explosive_shred)
		var effect := {"damage": damage, "armor_shred": shred, "blast": true, "slow": int(def.get("slow", 0))}
		_affected(plan, unit, effect)
		if _allied(actor, unit):
			plan.friendly_fire = true
			plan.requires_confirmation = true
	if not destructive: return
	for y in range(tile.y - radius, tile.y + radius + 1):
		for x in range(tile.x - radius, tile.x + radius + 1):
			var point := Vector2i(x, y)
			if m._destructible(point): plan.cover_tiles.append(point)
	_preview_barrels(m, actor, plan, int(def.cover_damage))

static func _preview_barrels(m: RefCounted, actor: Dictionary, plan: Dictionary, damage: int) -> void:
	var props: Dictionary = m.spec.get("prop_overrides", {})
	var pending: Array = []
	var remaining := {}
	for point in props:
		if props[point] != "barrel" or not m._destructible(point): continue
		remaining[point] = int(m.cover_hp.get(point, 8 if m.tile(point) == "#" else 4))
		if point in plan.cover_tiles: remaining[point] -= damage
		if int(remaining[point]) <= 0: pending.append(point)
	var affected := {}
	while not pending.is_empty():
		var point: Vector2i = pending.pop_front()
		if affected.has(point): continue
		affected[point] = true
		for other in remaining:
			if affected.has(other) or not _near(point, other, 1): continue
			remaining[other] -= 8 if bool(m.modern) else 3
			if int(remaining[other]) <= 0: pending.append(other)
		for unit in m.units:
			if not _alive(unit) or not _near(point, Shot.pos(unit), 1): continue
			var added := 3
			for entry in plan.affected:
				if int(entry.id) == int(unit.id):
					added += int(entry.get("barrel_damage", 0))
					break
			_affected(plan, unit, {"barrel_damage": added})
			if _allied(actor, unit):
				plan.friendly_fire = true
				plan.requires_confirmation = true

static func use(m: RefCounted, actor_id: int, id: String, target_id: int = -1, tile: Vector2i = INVALID_TILE, option: String = "", confirm_friendly_fire: bool = false) -> bool:
	var actor: Dictionary = m.unit_by_id(actor_id)
	var target: Dictionary = m.unit_by_id(target_id) if target_id >= 0 else {}
	var plan := preview(m, actor, id, target, tile, option)
	if not bool(plan.get("valid", false)) or (bool(plan.requires_confirmation) and not confirm_friendly_fire): return false
	var def: Dictionary = m.abilities[id]
	_spend(m, actor, id, def, plan)
	actor.active_ability = id
	_resolve(m, actor, target, def, plan)
	actor.erase("active_ability")
	m.message("%s uses %s." % [actor.name, def.name])
	m.ability_uses[id] = int(m.ability_uses.get(id, 0)) + 1
	m._check_lose()
	if m.result == "" and not plan.route.is_empty(): m._check_win()
	return true

static func _spend(m: RefCounted, actor: Dictionary, id: String, def: Dictionary, plan: Dictionary) -> void:
	actor.ap = int(actor.ap) - int(plan.ap)
	actor.focus_left = int(actor.get("focus_left", 0)) - int(plan.focus)
	if def.has("charges"): actor[def.charges] = int(actor[def.charges]) - 1
	if int(def.get("ammo_cost", 0)) > 0: actor.ammo = int(actor.ammo) - int(def.ammo_cost)
	if int(def.cooldown) > 0:
		var cooldowns: Dictionary = actor.get("cooldowns", {})
		cooldowns[id] = int(m.turn) + int(def.cooldown) + 1
		actor.cooldowns = cooldowns
	if bool(def.get("once_turn", false)): _use_once(m, actor, id)
	if bool(def.get("movement", false)) and not def.has("attack"): commit_movement(m, actor)
	if bool(plan.return_favor): actor.erase("w40_return_turn")
	if bool(plan.mastery):
		actor.w40_mastery_spent = true
		actor.erase("w40_mastery_ready")

static func _resolve(m: RefCounted, actor: Dictionary, target: Dictionary, def: Dictionary, plan: Dictionary) -> void:
	var action := str(def.action)
	var opening: Array = []
	var hit := false
	if bool(def.get("movement", false)):
		_move(m, actor, plan, bool(def.get("ignore_overwatch", false)))
		if not _alive(actor): return
	if def.has("attack") and _alive(target) and Shot.los(m, Shot.pos(actor), Shot.pos(target)):
		# Movement can uncover a target or change the attack during reactions.
		if action == "lunge": _attack_preview(m, actor, target, def, plan)
		hit = _attack(m, actor, target, def, plan)
		if hit and _alive(target): opening.append(target)
	for entry in plan.affected:
		if not entry.has("base_heal"): continue
		var recipient: Dictionary = m.unit_by_id(int(entry.id))
		var effects := apply_support(m, actor, recipient, int(entry.base_heal), int(entry.base_shield), int(entry.base_revive))
		if int(effects.heal) > 0 or int(effects.shield) > 0: opening.append(recipient)
	match action:
		"force_push":
			var before := Shot.pos(target)
			target.x = plan.landing.x
			target.y = plan.landing.y
			var damage := _after_armor(int(def.damage) + int(plan.mastery_bonus), int(target.get("armor", 0)))
			var dealt := _damage(m, actor, target, damage)
			apply_tag(m, actor, target, "EXPOSED")
			m.action_events.append({"kind": "push", "actor": int(actor.id), "target": int(target.id), "from": Shot.pos(actor), "to": before, "destination": plan.landing, "damage": dealt, "killed": not _alive(target)})
			opening = [target] if _alive(target) else []
		"battle_meditation":
			opening.clear()
			for entry in plan.affected:
				if not entry.has("aim"): continue
				var ally: Dictionary = m.unit_by_id(int(entry.id))
				ally.w40_meditation_turn = int(m.turn)
				opening.append(ally)
		"suppress":
			if _alive(target):
				_suppress(m, target, int(def.enemy_aim))
				opening = [target]
		"breach_grenade", "rocket", "tremor":
			opening = _blast(m, actor, def, plan)
		"spot", "designate", "lift":
			apply_tag(m, actor, target, "MARKED", int(def.get("shield_on_consume", 0)) + int(plan.mastery_bonus))
			if action == "lift": target.overwatch = false
			opening = [target]
		"pinning_fire":
			if hit and _alive(target): target.w40_pinned = true
		"form_switch":
			if str(plan.option) == "aim": actor.w40_form_aim_turn = int(m.turn)
		"sweeping_strike":
			for entry in plan.affected:
				if not entry.has("damage"): continue
				var adjacent: Dictionary = m.unit_by_id(int(entry.id))
				_damage(m, actor, adjacent, int(entry.damage))
				if _alive(adjacent): opening.append(adjacent)
		"finish":
			if hit and not _alive(target) and _use_once(m, actor, "duelist_finish"): actor.ap = int(actor.ap) + 1
		"spotter_shot":
			if hit: apply_tag(m, actor, target, "MARKED")
		"ion_pulse":
			target.overwatch = false
			if _alive(target): opening = [target]
		"covering_fire":
			# Opening follows the beneficiary if there is one.
			if opening.size() > int(hit and _alive(target)):
				opening = [opening.back()]
		"rally":
			target.w40_rally_turn = int(m.turn)
	_opening(m, actor, def, opening)

static func _suppress(m: RefCounted, target: Dictionary, aim: int) -> void:
	if not target.has("w40_suppressed"):
		target.w40_suppressed = {"aim": int(target.get("debuff_aim", 0)), "until": int(target.get("debuff_until", -1))}
	target.debuff_aim = mini(aim, int(target.get("debuff_aim", 0)))
	target.debuff_until = maxi(int(target.get("debuff_until", 0)), int(m.turn) + 1)
	target.overwatch = false

static func _attack(m: RefCounted, actor: Dictionary, target: Dictionary, def: Dictionary, plan: Dictionary) -> bool:
	var guaranteed := bool(plan.guaranteed)
	var roll := 0.0 if guaranteed else float(m.rng.randf_range(0.0, 100.0))
	var hit := guaranteed or roll < int(plan.chance)
	var graze := not hit and roll < int(plan.chance) + int(plan.graze)
	var critical := hit and not guaranteed and float(m.rng.randf_range(0.0, 100.0)) < int(plan.crit)
	var outcome := "crits" if critical else "hits" if hit else "grazes" if graze else "misses"
	var mode := "strike" if bool(def.get("melee", false)) else "shoot"
	var dealt := 0
	if hit or graze:
		var raw := _weapon_end(actor, target, def, false)
		if not guaranteed:
			raw = int(m.rng.randi_range(raw, _weapon_end(actor, target, def, true)))
			if graze: raw = ceili(raw * 0.5)
		raw += int(plan.weapon_modifier) if hit else int(def.get("damage_mod", 0))
		if critical: raw += 2
		var normal := _after_armor(raw, int(target.get("armor", 0)), not guaranteed)
		var final := direct_damage(normal, plan.context, hit)
		if final > 0:
			dealt = int(m.apply_damage(target, final, actor))
			if not guaranteed and int(target.get("armor", 0)) > 0: target.armor = int(target.armor) - 1
		if dealt > 0 and mode == "strike" and bool(target.get("counter", {}).get("melee_interrupts_siphon", false)):
			target.siphon_stopped = int(m.turn) + 1
	commit_direct(m, actor, target, plan.context, hit, not _alive(target))
	if mode == "strike": actor.leap_aim = 0
	elif not guaranteed:
		m._activate_opening_contact26("shot")
		Cover.shot_chip(m, actor, target, mode, outcome)
	m.action_events.append({
		"kind": "attack", "actor": int(actor.id), "target": int(target.id),
		"from": Shot.pos(actor), "to": Shot.pos(target), "mode": mode, "enemy": false,
		"outcome": outcome, "damage": dealt, "killed": not _alive(target), "ability": str(plan.id),
	})
	return hit

static func _damage(m: RefCounted, actor: Dictionary, target: Dictionary, damage: int) -> int:
	if damage <= 0 or not _alive(target): return 0
	var dealt: int = m.apply_damage(target, damage, actor)
	if not _alive(target) and not _allied(actor, target): on_kill(m, actor)
	return dealt

static func _blast(m: RefCounted, actor: Dictionary, def: Dictionary, plan: Dictionary) -> Array:
	var survivors: Array = []
	for entry in plan.affected:
		if not bool(entry.get("blast", false)): continue
		var target: Dictionary = m.unit_by_id(int(entry.id))
		_damage(m, actor, target, int(entry.damage))
		target.armor = maxi(0, int(target.get("armor", 0)) - int(entry.armor_shred))
		if _alive(target) and not _allied(actor, target):
			survivors.append(target)
			if int(entry.slow) > 0 and not target.has("w40_slow_delta"):
				var reduction := mini(int(entry.slow), int(target.get("mob", 0)))
				target.w40_slow_delta = reduction
				target.mob = int(target.get("mob", 0)) - reduction
	for point in plan.cover_tiles:
		m.damage_cover(point, int(def.cover_damage), {"kind": str(plan.id), "actor": int(actor.id)})
	return survivors

static func _move(m: RefCounted, actor: Dictionary, plan: Dictionary, ignore_overwatch: bool) -> void:
	var path: Array = plan.route
	if path.is_empty(): return
	var origin := Shot.pos(actor)
	var landing: Vector2i = plan.landing
	actor.x = landing.x
	actor.y = landing.y
	if bool(m.modern):
		var predecessors := {}
		var previous := origin
		for point in path:
			predecessors[point] = previous
			previous = point
		preload("res://scripts/mission_metrics.gd").travel(m, actor, landing, predecessors)
	if int(m.turn) == 1 and m._opening_sight26(landing): m._activate_opening_contact26("sight")
	m.action_events.append({"kind": "move", "actor": int(actor.id), "from": origin, "to": landing, "path": path, "ability": str(plan.id), "ignore_overwatch": ignore_overwatch})
	if bool(m.prisoner.freed):
		var escort: Dictionary = m.unit_by_id(int(m.prisoner.get("escort_id", -1)))
		if not _alive(escort) and Shot.distance(origin, Shot.pos(m.prisoner)) <= 3.0: m.prisoner.escort_id = int(actor.id)
		if int(m.prisoner.get("escort_id", -1)) == int(actor.id): m._follow_prisoner(origin, landing)
	m._wake_groups()
	if not ignore_overwatch:
		actor.combat_route = path
		m._enemy_reaction_fire(actor)
		actor.erase("combat_route")
