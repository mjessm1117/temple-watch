extends RefCounted
## Campaign research rules and per-mission effect hooks. Tactical counters live on battle units.
const Data = preload("res://scripts/campaign/data.gd")

const RELIABLE_FIRE = "r2_reliable_fire"
const SURVIVAL_PACK = "r2_survival_pack"
const CLEAR_ORDERS = "r2_clear_orders"
const JEDI_DRILLS = "r2_jedi_drills"
const BLASTER_PACKAGE = "r2_blaster_package"
const ARMOR_PACKAGE = "r2_armor_package"
const RESCUE_NETWORK = "r2_rescue_network"
const SIGNAL_ANALYSIS = "r2_signal_analysis"
const PRECISION_LOGISTICS = "r2_precision_logistics"
const HARDENED_EVACUATION = "r2_hardened_evacuation"
const JEDI_COORDINATION = "r2_jedi_coordination"
const SUPPLY_AGREEMENTS = "r2_supply_agreements"

const LEGACY_EQUIVALENTS = {
	JEDI_DRILLS: ["ataru", "djemSo"],
	BLASTER_PACKAGE: ["gunMk2"],
	ARMOR_PACKAGE: ["armMk2"],
	RESCUE_NETWORK: ["fieldMed"],
	SIGNAL_ANALYSIS: ["holonet"],
	SUPPLY_AGREEMENTS: ["supply"],
}
const BASIC_UTILITIES = ["frag", "medpac"]
const HUYANG_TITLE = "Professor Huyang's workshop"
const HUYANG_DESCRIPTION = "Future lightsaber crafting and upgrades"

static func ensure(state: Dictionary) -> void:
	var research: Dictionary = state.research
	for id in LEGACY_EQUIVALENTS:
		if id not in research.done and _has_all(research.done, LEGACY_EQUIVALENTS[id]):
			research.done.append(id)
	if not research.has("mission_receipts"):
		research.mission_receipts = {}
	# W39 settlement records stable tactical IDs here, even on a loss. Import
	# any missing IDs without guessing victory, story status, or retroactive rewards.
	for receipt in state.get("sith", {}).get("processed_results", {}):
		if str(receipt).begins_with("deployment_") and not research.mission_receipts.has(receipt):
			research.mission_receipts[receipt] = {"legacy": true}
	if not research.has("refit_claimed"):
		research.refit_claimed = {}
		for soldier in state.get("roster", []):
			var marks: Dictionary = soldier.get("gear", {}).get("mk", {})
			for key in marks:
				if int(marks[key]) < 2: continue
				if key == "w": research.refit_claimed.w = true
				if str(key).begins_with("armor:"): research.refit_claimed.a = true
	if not research.has("utility_awards"): research.utility_awards = {}
	if not research.has("utility_inventory"): research.utility_inventory = {}
	if not research.has("survival_recipient"): research.survival_recipient = ""

static func _has_all(ids: Array, needed: Array) -> bool:
	for id in needed:
		if id not in ids: return false
	return true

static func has_unlock(state: Dictionary, id: String, planned: Array = []) -> bool:
	if id in ["", "0", "0.0"]: return true
	var done: Array = state.get("research", {}).get("done", [])
	if not planned.is_empty(): done = done + planned
	if id in done: return true
	if LEGACY_EQUIVALENTS.has(id): return _has_all(done, LEGACY_EQUIVALENTS[id])
	for project in LEGACY_EQUIVALENTS:
		if id in LEGACY_EQUIVALENTS[project]: return project in done
	return false

static func is_replaced_legacy(id: String) -> bool:
	for equivalents in LEGACY_EQUIVALENTS.values():
		if id in equivalents: return true
	return false

static func tier_index(id: String) -> int:
	var tiers: Array = Data.get_table("research", "R2_TIERS")
	for index in tiers.size():
		if id in tiers[index].ids: return index
	return -1

static func mission_count(state: Dictionary) -> int:
	return state.get("research", {}).get("mission_receipts", {}).size()

static func tier_blocker(state: Dictionary, id: String, available_studies: Array = []) -> String:
	var index := tier_index(id)
	if index < 1: return ""
	var tiers: Array = Data.get_table("research", "R2_TIERS")
	var previous: Dictionary = tiers[index - 1]
	var tier: Dictionary = tiers[index]
	var completed := 0
	for prior in previous.ids:
		if has_unlock(state, str(prior), available_studies): completed += 1
	var remaining := []
	if completed < int(tier.projects):
		remaining.append("%s projects %d/%d" % [previous.n, completed, int(tier.projects)])
	if mission_count(state) < int(tier.missions):
		remaining.append("Tactical missions %d/%d" % [mission_count(state), int(tier.missions)])
	return "Needs " + " · ".join(remaining) if not remaining.is_empty() else ""

static func mission_receipt_seen(state: Dictionary, receipt_id: String) -> bool:
	return state.get("research", {}).get("mission_receipts", {}).has(receipt_id)

static func record_mission(c, receipt_id: String, won: bool, story_mission: bool) -> Dictionary:
	## Call before time advances, while the finished deployment still owns its receipt ID.
	ensure(c.state)
	if receipt_id.is_empty() or mission_receipt_seen(c.state, receipt_id): return {}
	var research: Dictionary = c.state.research
	var intel := int(won and has_unlock(c.state, SIGNAL_ANALYSIS))
	var utility := story_mission and has_unlock(c.state, SUPPLY_AGREEMENTS)
	var receipt := {"intel": intel, "utility": utility}
	research.mission_receipts[receipt_id] = receipt
	if intel > 0:
		c.gain("intel", intel)
		c.state.news.append("Signal Analysis: +1 Intel for tactical victory.")
	if utility: research.utility_awards[receipt_id] = ""
	return receipt.duplicate()

static func utility_choices(state: Dictionary, receipt_id: String) -> Array:
	var awards: Dictionary = state.get("research", {}).get("utility_awards", {})
	return BASIC_UTILITIES.duplicate() if awards.has(receipt_id) and awards[receipt_id] == "" else []

static func pending_utility_awards(state: Dictionary) -> Array:
	var pending := []
	for receipt in state.get("research", {}).get("utility_awards", {}):
		if not utility_choices(state, str(receipt)).is_empty(): pending.append(receipt)
	return pending

static func choose_utility(state: Dictionary, receipt_id: String, key: String) -> bool:
	if key not in utility_choices(state, receipt_id): return false
	state.research.utility_awards[receipt_id] = key
	var inventory: Dictionary = state.research.utility_inventory
	inventory[key] = int(inventory.get(key, 0)) + 1
	return true

static func utility_copies(state: Dictionary, key: String) -> int:
	return int(state.get("research", {}).get("utility_inventory", {}).get(key, 0))

static func consume_utility(state: Dictionary, key: String) -> bool:
	var copies := utility_copies(state, key)
	if copies <= 0: return false
	state.research.utility_inventory[key] = copies - 1
	return true

static func equip_awarded_utility(c, soldier_id: String, key: String) -> bool:
	var soldier: Dictionary = c.soldier(soldier_id)
	if key not in BASIC_UTILITIES or soldier.is_empty() or str(soldier.gear.get("util", "none")) == key: return false
	if str(soldier.get("status", "active")) != "active": return false
	if not consume_utility(c.state, key): return false
	soldier.gear.util = key
	return true

static func gear_discount(state: Dictionary) -> float:
	return 0.85 if has_unlock(state, SUPPLY_AGREEMENTS) else 1.0

static func refit_base_cost(state: Dictionary, kind: String) -> int:
	var project := BLASTER_PACKAGE if kind == "w" else ARMOR_PACKAGE
	if kind not in ["w", "a"] or not has_unlock(state, project): return -1
	return 25 if state.get("research", {}).get("refit_claimed", {}).get(kind, false) else 0

static func refit_price(c, soldier_id: String, kind: String) -> int:
	var cost := refit_base_cost(c.state, kind)
	if cost < 0: return -1
	var soldier: Dictionary = c.soldier(soldier_id)
	if soldier.is_empty() or str(soldier.get("status", "active")) != "active": return -1
	var gear: Dictionary = soldier.gear
	var key := kind
	if kind == "w" and int(gear.get("saber", 0)) > 0: return -1
	if kind == "a":
		var armor: Dictionary = Data.get_table("gear", "ARMOR").get(str(gear.armor), {})
		if not armor.has("mk"): return -1
		key = "armor:" + str(gear.armor)
	if int(gear.mk.get(key, 1)) != 1: return -1
	return roundi(float(cost) * gear_discount(c.state))

static func apply_refit(c, soldier_id: String, kind: String) -> bool:
	ensure(c.state)
	var price := refit_price(c, soldier_id, kind)
	if price < 0 or not c.spend({"credits": price}): return false
	var gear: Dictionary = c.soldier(soldier_id).gear
	var key := kind if kind == "w" else "armor:" + str(gear.armor)
	gear.mk[key] = 2
	if not gear.has("r2_refits"): gear.r2_refits = {}
	gear.r2_refits[key] = true
	c.state.research.refit_claimed[kind] = true
	return true

static func refit_mod(gear: Dictionary, key: String, legacy_mod: Dictionary) -> Dictionary:
	if not gear.get("r2_refits", {}).get(key, false): return legacy_mod
	var mark := int(gear.get("mk", {}).get(key, 1))
	if mark == 2:
		return {"dmg": 1} if key == "w" else {"hp": 2}
	if mark == 3 and key.begins_with("armor:"):
		var upgraded := legacy_mod.duplicate()
		upgraded.hp = maxi(2, int(upgraded.get("hp", 0)))
		return upgraded
	return legacy_mod

static func extra_focus(state: Dictionary, is_jedi: bool) -> int:
	return int(is_jedi and has_unlock(state, JEDI_DRILLS))

static func form_available(state: Dictionary, key: String) -> bool:
	return key in ["ataru", "djemSo"] and has_unlock(state, JEDI_DRILLS)

static func set_drill_form(c, soldier_id: String, key: String) -> bool:
	if not form_available(c.state, key): return false
	var soldier: Dictionary = c.soldier(soldier_id)
	if soldier.is_empty() or str(soldier.get("status", "active")) != "active" or int(soldier.gear.get("saber", 0)) <= 0: return false
	soldier.gear.form = key
	return true

static func assign_survival_pack(c, soldier_id: String) -> bool:
	if not has_unlock(c.state, SURVIVAL_PACK): return false
	if soldier_id != "":
		var soldier: Dictionary = c.soldier(soldier_id)
		if soldier.is_empty() or str(soldier.get("status", "active")) != "active" or int(soldier.gear.get("saber", 0)) > 0: return false
	c.state.research.survival_recipient = soldier_id
	return true

static func extra_basic_medkit(state: Dictionary, soldier_id: String) -> int:
	return int(has_unlock(state, SURVIVAL_PACK) and not soldier_id.is_empty() and soldier_id == state.get("research", {}).get("survival_recipient", ""))

static func basic_medkit_heal(state: Dictionary, base_heal: int) -> int:
	return base_heal + int(has_unlock(state, SURVIVAL_PACK))

static func medic_healing_charges(state: Dictionary, unit_class: String, base_charges: int) -> int:
	return base_charges + int(unit_class.to_lower() == "medic" and has_unlock(state, RESCUE_NETWORK))

static func bleed_out_turns(state: Dictionary, base_turns: int) -> int:
	return base_turns + int(has_unlock(state, RESCUE_NETWORK))

static func show_orders(state: Dictionary) -> bool:
	return has_unlock(state, CLEAR_ORDERS)

static func orders_brief(state: Dictionary, mission: RefCounted) -> Dictionary:
	if not show_orders(state) or mission.result != "": return {}
	var objective: Dictionary = mission.spec.get("objective", {})
	var remaining: Array = mission.interactables()
	var done: Dictionary = mission.objective_state.get("done", {})
	var phase := str(mission.objective_state.get("phase", "primary"))
	var family := str(mission.spec.get("family", ""))
	if phase == "primary":
		if family in ["hack_terminal", "sabotage", "destroy_relay", "defend"]:
			for point in objective.get("points", []): _append_order_point(remaining, done, point)
		for pocket in objective.get("pockets", []):
			_append_order_point(remaining, done, pocket.at)
		if family == "operation":
			for step in mission.spec.get("operation", []).slice(int(mission.objective_state.get("step", 0))):
				if step.has("at"): _append_order_point(remaining, done, step.at)
	var extraction: Array[Vector2i] = []
	if family != "defend" or int(objective.get("hold_turns", 0)) <= 0:
		for point in mission.spec.get("evac", []):
			_append_order_point(extraction, {}, point)
	return {"conditions": str(mission.objective_status().get("label", "")), "locations": remaining, "extraction": extraction}

static func _append_order_point(points: Array, done: Dictionary, location) -> void:
	var tile := Vector2i(int(location[0]), int(location[1]))
	if not done.has(tile) and tile not in points: points.append(tile)

static func ordinary_aim(state: Dictionary, actor: Dictionary, turn: int, ordinary: bool) -> int:
	return 5 if has_unlock(state, RELIABLE_FIRE) and ordinary and _troop(actor) and int(actor.get("r2_shot_turn", -1)) != turn else 0

static func spend_ordinary_aim(state: Dictionary, actor: Dictionary, turn: int, ordinary: bool) -> void:
	if ordinary_aim(state, actor, turn, ordinary) > 0: actor.r2_shot_turn = turn

static func _troop(actor: Dictionary) -> bool:
	return _active_ally(actor) and int(actor.get("focus", 0)) <= 0

static func _active_ally(actor: Dictionary) -> bool:
	return actor.get("side", "") == "player" and int(actor.get("hp", 0)) > 0 and actor.get("status", "ok") == "ok"

static func record_damage(target: Dictionary, source: Dictionary, turn: int, damage: int) -> void:
	if damage <= 0 or source.get("side", "") != "player" or target.get("side", "") != "enemy" or not source.has("id"): return
	if int(target.get("r2_damage_turn", -1)) != turn:
		target.r2_damage_turn = turn
		target.r2_damage_sources = []
	if source.id not in target.r2_damage_sources: target.r2_damage_sources.append(source.id)

static func armor_bypass(state: Dictionary, actor: Dictionary, target: Dictionary, turn: int) -> int:
	if not has_unlock(state, PRECISION_LOGISTICS) or not _troop(actor) or target.get("side", "") != "enemy": return 0
	if int(target.get("hp", 0)) <= 0: return 0
	if int(actor.get("r2_precision_turn", -1)) == turn or int(target.get("r2_damage_turn", -1)) != turn: return 0
	for source in target.get("r2_damage_sources", []):
		if source != actor.get("id"): return 1
	return 0

static func spend_armor_bypass(state: Dictionary, actor: Dictionary, target: Dictionary, turn: int) -> int:
	var bypass := armor_bypass(state, actor, target, turn)
	if bypass > 0: actor.r2_precision_turn = turn
	return bypass

static func grant_evacuation_shield(state: Dictionary, unit: Dictionary, hp_before: int, turn: int) -> bool:
	if not has_unlock(state, HARDENED_EVACUATION) or unit.get("side", "") != "player" or bool(unit.get("r2_evacuation_used", false)): return false
	var hp := int(unit.hp)
	var maximum := int(unit.max_hp)
	if hp <= 0 or 2 * hp >= maximum or 2 * hp_before < maximum: return false
	unit.r2_evacuation_used = true
	# Share the end-of-enemy-turn cleanup used by starter shields.
	if not unit.has("w40_shield_base"): unit.w40_shield_base = int(unit.get("shield", 0))
	unit.w40_shield_turn = turn
	unit.shield = maxi(int(unit.get("shield", 0)), 3)
	return true

static func recover_focus(state: Dictionary, actor: Dictionary, tag_source_id: int, turn: int) -> bool:
	if not has_unlock(state, JEDI_COORDINATION) or not _active_ally(actor) or tag_source_id < 0 or tag_source_id == int(actor.get("id", -1)): return false
	if int(actor.get("focus", 0)) <= 0 or int(actor.get("r2_focus_turn", -1)) == turn: return false
	actor.focus_left = mini(int(actor.focus), int(actor.get("focus_left", 0)) + 1)
	actor.r2_focus_turn = turn
	return true
