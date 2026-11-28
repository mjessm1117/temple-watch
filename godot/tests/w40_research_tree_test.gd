extends SceneTree

const Classes = preload("res://scripts/class_registry.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
const Battle = preload("res://scripts/campaign/battle_bridge.gd")
const Data = preload("res://scripts/campaign/data.gd")
const Queue = preload("res://scripts/campaign/research_queue.gd")
const Rules = preload("res://scripts/campaign/w40_research_rules.gd")
const Maps = preload("res://scripts/map_catalog.gd")
const Base = preload("res://scripts/campaign/strat_base.gd")
const Objectives = preload("res://scripts/mission_objectives.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const StratRoster = preload("res://scripts/campaign/strat_roster.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("W40 R2: " + description)

func run() -> void:
	_catalog()
	_opening_economy()
	_queue()
	_milestones()
	_legacy()
	_effects()
	_respec_campaign_guards()
	_legacy_retrain()
	await _screen()
	print("W40 RESEARCH TEST RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _catalog() -> void:
	var projects: Dictionary = Data.get_table("research", "RESEARCH")
	var tiers: Array = Data.get_table("research", "R2_TIERS")
	var expectations := [
		[Rules.RELIABLE_FIRE, 25, 3, "", Rules.SURVIVAL_PACK, 25, 3, "", Rules.CLEAR_ORDERS, 20, 2, "", Rules.JEDI_DRILLS, 25, 3, ""],
		[Rules.BLASTER_PACKAGE, 60, 6, "", Rules.ARMOR_PACKAGE, 60, 6, "", Rules.RESCUE_NETWORK, 50, 5, "", Rules.SIGNAL_ANALYSIS, 50, 5, ""],
		[Rules.PRECISION_LOGISTICS, 100, 10, "intel", Rules.HARDENED_EVACUATION, 90, 8, "", Rules.JEDI_COORDINATION, 100, 10, "kyber", Rules.SUPPLY_AGREEMENTS, 90, 8, "intel"]
	]
	var seen := []
	check(tiers.size() == 3, "three tier sections")
	for index in tiers.size():
		var tier: Dictionary = tiers[index]
		check(tier.ids.size() == 4, "four nodes in tier " + str(index))
		check(int(tier.projects) == [0, 2, 2][index] and int(tier.missions) == [0, 2, 5][index], "tier DAG gate matches design")
		for offset in tier.ids.size():
			var id := str(tier.ids[offset])
			check(id not in seen and projects.has(id), "unique project " + id)
			seen.append(id)
			var entry: Dictionary = projects[id]
			var spec: Array = expectations[index].slice(4 * offset, 4 * offset + 4)
			var cost := {"credits": spec[1]}
			if spec[3] != "": cost[spec[3]] = 1
			var actual: Dictionary = entry.cost
			var same_cost := actual.size() == cost.size()
			for key in cost:
				same_cost = same_cost and int(actual.get(key, -1)) == int(cost[key])
			check(id == spec[0] and same_cost and int(entry.days) == spec[2], "exact cost and duration for " + id)
			check(not entry.has("min_day") and not entry.has("era") and not entry.has("need"), "core eligibility references no legacy gate: " + id)
	check(projects.size() == 48, "12 core and all 36 legacy project definitions")
	check(seen.size() == 12 and not projects.has("huyang"), "workshop carries no project")
	var c = Campaign.new()
	check(not Queue.enqueue(c, "huyang") and not Queue.start(c, "huyang"), "workshop cannot queue or activate")

func _opening_economy() -> void:
	var c = Campaign.new()
	check(int(c.state.res.credits) == 500 and int(c.state.res.intel) == 0 and int(c.state.res.kyber) == 1, "starting economy")
	check(Queue.archive_blocker(c.state) == "Build Archives: 250 Cr, 7 days", "unbuilt Archives status")
	check(c.build_wing("archives"), "fresh campaign can fund Archives")
	check(int(c.state.res.credits) == 250 and int(c.state.facility.build_left) == 7, "unchanged Archive cost and timeline")
	check(Queue.enqueue(c, Rules.SURVIVAL_PACK) and Queue.enqueue(c, Rules.CLEAR_ORDERS), "queue the two budget studies during construction")
	check(int(c.state.res.credits) == 250 and c.state.research.cur == "", "pending projects cost nothing")
	check(not Rules.has_unlock(c.state, Rules.SURVIVAL_PACK), "queued effects are inactive")
	var selected: Dictionary = c.select_mission(0)
	check(not selected.is_empty(), "first campaign mission deploys before research")
	if selected.is_empty(): return
	var mission = Battle.create(c, 17)
	check(mission != null and mission.living("player").size() == 5, "first tactical mission spawns the full available squad")
	if mission == null: return
	check(not Rules.show_orders(c.state), "no Clear Orders on an unresearched launch")
	check(Rules.orders_brief(c.state, mission).is_empty(), "no remote objective data before Clear Orders")
	_complete_opening(mission)
	check(mission.result == "win", "opening %s objective can resolve to victory without research (%s)" % [str(mission.spec.family), str(mission.objective_state)])
	var result := Battle.result(c, mission)
	var old_day := int(c.state.elapsed_days)
	var summary: Dictionary = c.apply_mission_result(result)
	check(int(c.state.elapsed_days) - old_day == 15, "real opening mission settlement advances fifteen days")
	check(Rules.mission_count(c.state) == 1 and Rules.mission_receipt_seen(c.state, str(selected.result_id)), "opening mission counts once using its real deployment ID")
	check(Base.operational(c.state, "archives"), "Archives come online during mission days")
	check(Rules.has_unlock(c.state, Rules.SURVIVAL_PACK) and Rules.show_orders(c.state), "both early studies finish in that same real interval")
	check(c.state.research.queue.is_empty() and c.state.research.cur == "", "queue drains automatically")
	var credits := int(summary.get("rewards", {}).get("credits", 0))
	check(int(c.state.res.credits) - credits == 205, "post research balance before mission reward is 205 Cr")
	print("OPENING R2: day %d, credits %d, mission Cr %d, pre-reward funds %d" % [int(c.state.elapsed_days), int(c.state.res.credits), credits, int(c.state.res.credits) - credits])
	mission.result = ""
	var brief := Rules.orders_brief(c.state, mission)
	check(not str(brief.conditions).is_empty() and Maps.point(mission.spec.objective.points[0]) in brief.locations, "Clear Orders returns real hold conditions and gate location")

func _complete_opening(mission) -> void:
	# Exercise the first campaign map's real hold and victory checks with a
	# secure gate fixture. Tactical balance is covered by the combat suites.
	if mission.spec.family != "defend": return
	var gate: Vector2i = Maps.point(mission.spec.objective.points[0])
	mission.units = mission.units.filter(func(unit): return unit.side == "player")
	mission.units[0].x = gate.x
	mission.units[0].y = gate.y
	for _hold_turn in int(mission.spec.objective.hold_turns):
		Objectives.enemy_end(mission)

func _queue() -> void:
	var c = _powered()
	check(Queue.enqueue(c, Rules.RELIABLE_FIRE), "powered Archive charges and starts head study")
	check(int(c.state.res.credits) == 475, "active study charged once")
	check(Queue.enqueue(c, Rules.SURVIVAL_PACK), "queue first waiting project")
	check(Queue.enqueue(c, Rules.CLEAR_ORDERS), "queue second waiting project")
	check(Queue.enqueue(c, Rules.JEDI_DRILLS), "queue third waiting project")
	check(not Queue.enqueue(c, "eliteMods"), "fourth waiting project rejected")
	check(not Queue.enqueue(c, Rules.RELIABLE_FIRE), "duplicate active study rejected")
	check(Queue.reorder(c, Rules.CLEAR_ORDERS, -1), "reorder pending study")
	check(c.state.research.queue[0] == Rules.CLEAR_ORDERS and int(c.state.res.credits) == 475, "reorder leaves balance and active work intact")
	check(Queue.eta(c, Rules.RELIABLE_FIRE) == 3, "unassisted ETA on three-day study")
	c.state.wings.archives = 2
	c.state.staff.archives = "u1"
	check(Queue.eta(c, Rules.RELIABLE_FIRE) == 2, "Archives upgrade and archivist agree with campaign rate")
	c._tick_research(1)
	var work := float(c.state.research.prog)
	c.state.facility.relay = 0
	c.state.wings.armory = 1
	c.state.wings.forge = 1
	check(Queue.archive_blocker(c.state) == "Archives need power", "powered building with insufficient capacity reports power")
	c.advance_mission()
	check(float(c.state.research.prog) == work and c.state.research.cur == Rules.RELIABLE_FIRE, "real 15-day mission interval cannot advance paused work")
	check(int(c.state.res.credits) == 475, "paused active project stays paid")
	c.state.facility.relay = 4
	check(Queue.eta(c, Rules.RELIABLE_FIRE) == 1, "resume uses stored work instead of starting over")
	var control = Campaign.new()
	control.state = c.state.duplicate(true)
	control.state.research.cur = ""
	control.state.research.queue = []
	control._migrate()
	control.advance_mission()
	var before := int(c.state.elapsed_days)
	c.advance_mission()
	check(int(c.state.elapsed_days) - before == 15 and c.state.research.cur == "", "power restored and another real mission interval finishes queue")
	check(c.state.research.done.size() == 4, "all four distinct Tier A effects unlocked")
	check(int(c.state.res.credits) == int(control.state.res.credits) - 70, "reordered studies each charge exactly once, with regular monthly ledger")
	var credits := int(c.state.res.credits)
	Queue.complete(c, Rules.RELIABLE_FIRE)
	check(int(c.state.res.credits) == credits and c.state.research.done.count(Rules.RELIABLE_FIRE) == 1, "duplicate completion cannot pay or grant again")

	var paused = _powered()
	paused.state.research.done = ["eliteMods"]
	paused.state.res.credits = 0
	check(Queue.enqueue(paused, "gunMk2"), "old day-gated project can wait in queue")
	check("campaign day 75" in Queue.start_blocker(paused, "gunMk2"), "Advanced gate reports day requirement")
	paused.state.elapsed_days = 75
	check(Queue.start_blocker(paused, "gunMk2") == "Short 80 Cr", "day threshold exposes actual resource shortfall")
	paused.state.res.credits = 80
	Queue.activate(paused)
	check(paused.state.research.cur == "gunMk2" and int(paused.state.res.credits) == 0, "waiting Advanced project spends only when eligible")

func _milestones() -> void:
	var c = _powered()
	c.state.research.done = [Rules.SURVIVAL_PACK, Rules.CLEAR_ORDERS]
	c.state.elapsed_days = 210
	check(not Queue.start(c, Rules.BLASTER_PACKAGE), "late calendar alone cannot unlock Tier B")
	check(not Queue.can_queue(c, Rules.BLASTER_PACKAGE) and "0/2" in Queue.queue_blocker(c, Rules.BLASTER_PACKAGE), "actual missing mission count")
	check(Rules.record_mission(c, "", true, true).is_empty(), "empty receipt cannot count a restart")
	var first := Rules.record_mission(c, "deployment_1", true, true)
	check(not first.is_empty() and Rules.mission_count(c.state) == 1, "first result counted")
	check(Rules.record_mission(c, "deployment_1", true, true).is_empty() and Rules.mission_count(c.state) == 1, "duplicate result cannot count again")
	Rules.record_mission(c, "deployment_2", false, true)
	check(Rules.mission_count(c.state) == 2 and Queue.can_queue(c, Rules.BLASTER_PACKAGE), "two completions include a tactical loss")
	# Keep projects waiting to exercise cancellation and reordered dependencies.
	c.state.wings.archives = 0
	c.state.research.done = [Rules.SURVIVAL_PACK]
	check(Queue.enqueue(c, Rules.CLEAR_ORDERS) and Queue.enqueue(c, Rules.BLASTER_PACKAGE), "Tier B can wait behind a planned second A project")
	check(Queue.reorder(c, Rules.BLASTER_PACKAGE, -1), "move dependent before predecessor")
	c.state.wings.archives = 1
	Queue.activate(c)
	check(c.state.research.cur == "" and "Tier A projects 1/2" in Queue.start_blocker(c, Rules.BLASTER_PACKAGE), "out-of-order head states missing tier prerequisite")
	check(Queue.dequeue(c, Rules.CLEAR_ORDERS) and c.state.research.queue.is_empty(), "removing queued prerequisite cleans up stranded dependent")
	c.state.research.done = [Rules.SURVIVAL_PACK, Rules.CLEAR_ORDERS]
	check(Queue.start(c, Rules.BLASTER_PACKAGE), "direct Tier B study follows the same gate")
	c._tick_research(6)
	check(Queue.start(c, Rules.ARMOR_PACKAGE), "Tier choices remain nonexclusive")
	c._tick_research(6)
	check(not Queue.start(c, Rules.HARDENED_EVACUATION), "two Tier B projects alone cannot unlock C")
	check(Queue.start(c, Rules.RESCUE_NETWORK), "third Tier B project remains available")
	c._tick_research(5)
	check(Queue.start(c, Rules.SIGNAL_ANALYSIS), "fourth Tier B project remains available")
	c._tick_research(5)
	for index in range(3, 6):
		Rules.record_mission(c, "deployment_%d" % index, true, false)
	check(Rules.mission_count(c.state) == 5 and Queue.can_queue(c, Rules.HARDENED_EVACUATION), "five distinct tactical receipts unlock C")
	c.state.res.intel = 0
	check(Queue.start_blocker(c, Rules.PRECISION_LOGISTICS) == "Short 1 Intel", "explicit rare-resource shortfall")
	c.state.res.intel = 10
	c.state.res.credits = 500
	for id in Data.get_table("research", "R2_TIERS")[2].ids:
		check(Queue.start(c, str(id)), "Tier C study reachable: " + str(id))
		c._tick_research(10)
		check(Rules.has_unlock(c.state, str(id)), "Tier C study completes: " + str(id))

func _legacy() -> void:
	var path := "user://w40-research-tree-test.json"
	var before = _powered()
	before.state.research = {"done": ["ataru", "djemSo", "fieldMed", "holonet", "supply", "gunMk2", "armMk2", "saberMk2"], "cur": "visors", "prog": 2.0, "queue": ["shields"]}
	before.state.sith.processed_results = {"deployment_1": true, "deployment_2": true, "fixture": true}
	before.soldier("u3").gear.mk.w = 2
	var balance := int(before.state.res.credits)
	check(before.save(path), "save legacy-format campaign data")
	var after = Campaign.new()
	check(after.load_save(path), "reload old campaign through real migration path")
	check(Rules.mission_count(after.state) == 2, "legacy tactical receipts imported once")
	check(after.state.research.cur == "visors" and float(after.state.research.prog) == 2.0 and after.state.research.queue == ["shields"], "active paid legacy study and queue preserved")
	check(int(after.state.res.credits) == balance and int(after.soldier("u3").gear.mk.w) == 2, "migration preserves paid balance and owned refit")
	for id in Rules.LEGACY_EQUIVALENTS:
		check(Rules.has_unlock(after.state, str(id)) and after.state.research.done.count(id) == 1, "legacy mapped once: " + str(id))
		for old in Rules.LEGACY_EQUIVALENTS[id]:
			check(old in after.state.research.done, "raw legacy unlock retained: " + str(old))
	Queue.ensure(after.state)
	check(after.state.research.done.size() == 14 and "saberMk2" in after.state.research.done, "migration repeats safely and preserves unmatched Advanced unlock")
	check(Rules.extra_focus(after.state, true) == 1 and Rules.medic_healing_charges(after.state, "Medic", 2) == 3 and is_equal_approx(Rules.gear_discount(after.state), 0.85), "old and new IDs share one passive per mapped effect")
	check(Rules.refit_base_cost(after.state, "w") == 25, "owned legacy refit consumes the included first refit")
	var partial = _powered()
	partial.state.research.done = ["ataru"]
	Queue.ensure(partial.state)
	check(Rules.has_unlock(partial.state, "ataru") and not Rules.has_unlock(partial.state, Rules.JEDI_DRILLS), "one legacy form preserves access without granting entire project")
	partial.state.research.queue = ["eliteMods", "visors", "fields", "curriculum", "kyberLore"]
	Queue.ensure(partial.state)
	check(partial.state.research.queue == ["eliteMods", "visors", "curriculum"] and partial.state.research.legacy_queue_overflow == ["kyberLore"], "oversized legacy plans preserve intent within the active three-project cap")
	Queue.dequeue(partial, "visors")
	check(Queue.enqueue(partial, "kyberLore") and partial.state.research.legacy_queue_overflow.is_empty(), "saved plan can return to a free slot")
	check(not Rules.record_mission(after, "deployment_1", true, true).has("intel"), "legacy settled receipts never gain retroactive Intel")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _effects() -> void:
	var c = _powered()
	for tier in Data.get_table("research", "R2_TIERS"):
		c.state.research.done.append_array(tier.ids)
	var troop := {"id": 11, "side": "player", "focus": 0, "hp": 6}
	var helper := {"id": 12, "side": "player", "focus": 0, "hp": 6}
	var jedi := {"id": 13, "side": "player", "focus": 4, "focus_left": 2, "hp": 6}
	var enemy := {"id": 14, "side": "enemy", "armor": 2, "hp": 8}
	check(Rules.ordinary_aim(c.state, troop, 1, true) == 5, "A1 adds 5 aim to ordinary troop shot")
	check(Rules.ordinary_aim(c.state, troop, 1, true) == 5 and Rules.ordinary_aim(c.state, jedi, 1, true) == 0, "preview is free and Jedi receive no shot bonus")
	Rules.spend_ordinary_aim(c.state, troop, 1, false)
	check(Rules.ordinary_aim(c.state, troop, 1, true) == 5, "backup or special shot does not spend Reliable Fire")
	Rules.spend_ordinary_aim(c.state, troop, 1, true)
	check(Rules.ordinary_aim(c.state, troop, 1, true) == 0 and Rules.ordinary_aim(c.state, troop, 2, true) == 5, "confirmed ordinary shot spends bonus even on a miss and next turn resets")
	troop.hp = 0
	check(Rules.ordinary_aim(c.state, troop, 2, true) == 0, "downed troops cannot receive aim bonuses")
	troop.hp = 6
	check(Rules.basic_medkit_heal(c.state, 3) == 4 and Rules.assign_survival_pack(c, "u3"), "A2 grants extra heal and one recipient")
	check(Rules.extra_basic_medkit(c.state, "u3") == 1 and Rules.extra_basic_medkit(c.state, "u4") == 0, "only assigned troop gets shared charge")
	check(not Rules.assign_survival_pack(c, "u1") and Rules.assign_survival_pack(c, "u4") and Rules.extra_basic_medkit(c.state, "u3") == 0, "assignment moves without granting another charge")
	check(Rules.show_orders(c.state), "A3 enables objective-route presentation")
	check(Rules.extra_focus(c.state, true) == 1 and Rules.extra_focus(c.state, false) == 0 and Rules.form_available(c.state, "djemSo") and Rules.form_available(c.state, "ataru"), "A4 unlocks exactly two forms and one Jedi Focus")
	check(Rules.set_drill_form(c, "u1", "ataru") and str(c.soldier("u1").gear.form) == "ataru" and not Rules.set_drill_form(c, "u3", "ataru"), "A4 outcome equips the form on a Jedi")
	_refits(c)
	check(Rules.medic_healing_charges(c.state, "Medic", 2) == 3 and Rules.medic_healing_charges(c.state, "Scout", 2) == 2 and Rules.bleed_out_turns(c.state, 3) == 4, "B3 adds one class charge and one turn per downing")
	_receipt_rewards(c)
	check(Rules.armor_bypass(c.state, troop, enemy, 1) == 0, "C1 needs prior allied damage")
	Rules.record_damage(enemy, troop, 1, 3)
	check(Rules.armor_bypass(c.state, troop, enemy, 1) == 0 and Rules.armor_bypass(c.state, helper, enemy, 1) == 1, "C1 requires a different ally")
	check(Rules.spend_armor_bypass(c.state, helper, enemy, 1) == 1 and Rules.spend_armor_bypass(c.state, helper, enemy, 1) == 0, "C1 consumes on one confirmed qualifying hit")
	check(Rules.armor_bypass(c.state, helper, enemy, 2) == 0 and int(enemy.armor) == 2, "C1 old damage expires and bypass does not shred")
	enemy.hp = 0
	check(Rules.armor_bypass(c.state, helper, enemy, 1) == 0, "C1 cannot apply to a dead target")
	var protected := {"side": "player", "hp": 5, "max_hp": 10, "shield": 0}
	check(not Rules.grant_evacuation_shield(c.state, protected, 9, 1), "C2 threshold needs strictly below half")
	protected.hp = 4
	check(Rules.grant_evacuation_shield(c.state, protected, 5, 1) and int(protected.shield) == 3 and int(protected.hp) == 4, "C2 grants 3 shield after resolving hit")
	check(int(protected.w40_shield_turn) == 1 and int(protected.w40_shield_base) == 0, "C2 shares temporary shield expiry")
	protected.shield = 0
	check(not Rules.grant_evacuation_shield(c.state, protected, 5, 2), "C2 only once per unit per mission")
	var lethal := {"side": "player", "hp": 0, "max_hp": 10, "shield": 0}
	check(not Rules.grant_evacuation_shield(c.state, lethal, 7, 2), "C2 never retroactively blocks a lethal hit")
	check(not Rules.recover_focus(c.state, jedi, 13, 1) and Rules.recover_focus(c.state, jedi, 11, 1) and int(jedi.focus_left) == 3, "C3 takes an ally tag, never self, and restores one Focus")
	check(not Rules.recover_focus(c.state, jedi, 12, 1) and Rules.recover_focus(c.state, jedi, 12, 2) and int(jedi.focus_left) == 4, "C3 consumes at most once per turn")
	check(Rules.recover_focus(c.state, jedi, 11, 3) and int(jedi.focus_left) == 4, "C3 caps Focus at maximum")
	jedi.hp = 0
	check(not Rules.recover_focus(c.state, jedi, 11, 4), "C3 cannot grant Focus to a fallen Jedi")

func _refits(c) -> void:
	var credits := int(c.state.res.credits)
	var soldier: Dictionary = c.soldier("u3")
	soldier.wound = 5
	check(Rules.refit_price(c, "u1", "w") == -1, "B1 is limited to troop weapons")
	check(Rules.refit_price(c, "u3", "w") == 0 and Rules.apply_refit(c, "u3", "w"), "B1 first troop refit is free")
	check(Rules.refit_mod(soldier.gear, "w", {"aim": 3, "dmg": 1}) == {"dmg": 1}, "B1 final stat is exactly +1 damage")
	check(not Rules.apply_refit(c, "u3", "w") and int(c.state.res.credits) == credits, "same refit cannot be bought twice")
	check(Rules.refit_base_cost(c.state, "w") == 25 and Rules.refit_price(c, "u4", "w") == 21 and Rules.apply_refit(c, "u4", "w"), "further refits cost 25 before the 15 percent discount")
	check(int(c.state.res.credits) == credits - 21, "second refit pays discounted price once")
	check(Rules.refit_price(c, "u3", "a") == 0 and Rules.apply_refit(c, "u3", "a"), "B2 has separate included first refit")
	var key := "armor:" + str(soldier.gear.armor)
	check(Rules.refit_mod(soldier.gear, key, {"hp": 1}) == {"hp": 2} and int(soldier.wound) == 5, "B2 adds +2 HP and retains wounds")

func _receipt_rewards(c) -> void:
	var intel := int(c.state.res.intel)
	check(Rules.record_mission(c, "deployment_1", true, true) == {"intel": 1, "utility": true}, "B4 and C4 produce one visible story victory receipt")
	check(int(c.state.res.intel) == intel + 1 and Rules.record_mission(c, "deployment_1", true, true).is_empty(), "B4 adds one Intel, with no repeat grant")
	check(Rules.utility_choices(c.state, "deployment_1") == ["frag", "medpac"], "C4 choice uses exact basic utility items")
	check(not Rules.choose_utility(c.state, "deployment_1", "visor"), "C4 cannot claim advanced gear")
	check(Rules.choose_utility(c.state, "deployment_1", "medpac") and not Rules.choose_utility(c.state, "deployment_1", "frag"), "C4 award chosen at most once")
	check(Rules.utility_copies(c.state, "medpac") == 1 and Rules.equip_awarded_utility(c, "u3", "medpac") and Rules.utility_copies(c.state, "medpac") == 0, "C4 award equips for free and consumes one inventory copy")
	check(Rules.record_mission(c, "deployment_2", false, true) == {"intel": 0, "utility": true}, "completed story defeat grants no Intel and allows deferred choice")
	check(Rules.record_mission(c, "deployment_3", true, false) == {"intel": 1, "utility": false}, "non-story victory still earns Intel and grants no utility")
	check(Rules.pending_utility_awards(c.state) == ["deployment_2"], "story awards await a choice without blocking mission settlement")

func _respec_campaign_guards() -> void:
	var c = Campaign.new()
	var soldier: Dictionary = c.soldier("u3")
	soldier.rank = 4
	var extras := StratRoster.extra_options(soldier)
	check(not extras.is_empty() and extras.all(func(id): return Classes.ability_catalog().has(id) and not Progression.nodes().has(id)), "legacy Training Centre offers rank abilities but cannot sell S2 upgrades")
	check(Progression.learn(soldier, "setup_1"), "respec campaign fixture learns an upgrade")
	var credits := int(c.state.res.credits)
	var day := int(c.state.elapsed_days)
	c.state.flow_stage = "battle"
	var battle := Progression.respec(soldier, c)
	check(not battle.ok and battle.reason == "Respec is only available between missions", "actual battle stage rejects respec")
	check(int(c.state.res.credits) == credits and int(c.state.elapsed_days) == day and soldier.s2_nodes == ["setup_1"], "battle rejection preserves costs and learned upgrades")
	c.state.flow_stage = "temple"
	c.state.sith.defeated = true
	var defeated := Progression.respec(soldier, c)
	check(not defeated.ok and int(defeated.days) == 0, "finished campaign rejects a paid respec if time cannot advance")
	check(int(c.state.res.credits) == credits and int(c.state.elapsed_days) == day and soldier.s2_nodes == ["setup_1"], "finished campaign rejection preserves costs and learned upgrades")

func _legacy_retrain() -> void:
	var path := "user://w40-legacy-retrain-test.json"
	var old = Campaign.new()
	old.state.wings.training = 1
	var veteran: Dictionary = old.soldier("u1")
	veteran.erase("s2_version")
	veteran.rank = 8
	veteran.picks = ["saberThrow", "gWarden", "reflectM", "guardian_grand_aegis"]
	veteran.extra_picks = ["gWarden"]
	check(StratRoster.train(old, "u1", "retrain"), "legacy Training Centre starts a real prepaid retrain")
	check(old.save(path), "save the in-progress legacy retrain")
	var c = Campaign.new()
	check(c.load_save(path), "load the in-progress retrain into W40")
	veteran = c.soldier("u1")
	var expected := Progression.battle_stats(veteran)
	var control := veteran.duplicate(true)
	control.s2_legacy_picks = []
	control.picks = []
	control.extra_picks = []
	check(int(expected.deflect) - int(Progression.battle_stats(control).deflect) == 15, "archived and extra copy of the same stat perk apply only once")
	check(Progression.battle_abilities(veteran).count("guardian_grand_aegis") == 1, "migrated capstone is assembled only once before retrain completion")
	var credits := int(c.state.res.credits)
	c.advance_days(5)
	check(int(c.state.elapsed_days) == 5 and c.state.strategy.training.is_empty() and veteran.assign == "", "prepaid legacy retrain completes through strategy advancement")
	check(veteran.picks.is_empty() and veteran.extra_picks.is_empty() and int(c.state.res.credits) == credits, "legacy completion clears its old fields without a new charge")
	check(Progression.battle_stats(veteran) == expected, "archived stat bonus survives the completed retrain")
	var tactical := {"kit": [], "passives": [], "focus": 4}
	Progression.apply_to_battle_unit(tactical, veteran)
	check(tactical.kit.count("guardian_grand_aegis") == 1 and tactical.passives.count("reflectM") == 1, "archived capstone and tactical passive survive the completed retrain")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _screen() -> void:
	root.size = Vector2i(844, 390)
	var flow = root.get_node("CampaignFlow")
	flow.campaign = Campaign.new()
	flow.story = flow.campaign.story
	flow.active = true
	flow.save_path = "user://w40-research-screen-test.json"
	var temple: Node = load("res://scenes/temple.tscn").instantiate()
	root.add_child(temple)
	current_scene = temple
	await process_frame
	await process_frame
	flow.campaign.state.research.done.append(Rules.RELIABLE_FIRE)
	temple._change_page("Research", "archives")
	await process_frame
	await process_frame
	var requirements := [
		"Powered Archives",
		"Powered Archives · any 2 Tier A projects · 2 tactical missions",
		"Powered Archives · any 2 Tier B projects · 5 tactical missions"
	]
	var tiers: Array = Data.get_table("research", "R2_TIERS")
	for tier in range(1, 4):
		var grid := temple.find_child("ResearchTier" + str(tier), true, false) as GridContainer
		check(grid != null and grid.columns == 2 and grid.get_child_count() == 4, "rendered Tier %d is a 2×2 grid" % tier)
		var list := temple.find_child("ResearchProjectList", true, false)
		var rows := 0
		for id in tiers[tier - 1].ids:
			var row := list.find_child(str(id), true, false) as Button
			if row == null: continue
			rows += 1
			check(row.size.y >= 44, "touch-sized project " + str(id))
			row.pressed.emit()
			for frame in 2: await process_frame
			var label := temple.find_child("StudyRequirements", true, false) as Label
			check(label != null and label.text == requirements[tier - 1], "exact prerequisites on " + str(id))
			check(flow.campaign.state.research.queue.is_empty() and int(flow.campaign.state.res.credits) == 500, "project preview never queues or spends")
			list = temple.find_child("ResearchProjectList", true, false)
		check(rows == 4, "rendered Tier %d retains all four projects in the W41 list" % tier)
	var workshop := temple.find_child("HuyangWorkshop", true, false) as PanelContainer
	check(workshop != null and workshop.find_children("*", "BaseButton", true, false).is_empty(), "workshop card has no interactive control")
	var first := temple.find_child("FirstStudyButton", true, false) as Button
	check(first != null and not first.disabled and first.get_global_rect().size.y >= 44, "first affordable study has a touch-sized review control")
	if first != null: first.pressed.emit()
	await process_frame
	var details := temple.find_child("ResearchDetails", true, false)
	check(details != null and flow.campaign.state.research.queue.is_empty(), "research review displays details without queuing")
	if details != null:
		var confirm := temple.find_child("PrimaryAction", true, false) as Button
		check(confirm != null and not confirm.disabled and confirm.size.y >= 52, "fixed research confirmation is available and touch-sized")
		if confirm != null and not confirm.disabled: confirm.pressed.emit()
	await process_frame
	check(flow.campaign.state.research.queue == [Rules.CLEAR_ORDERS] and int(flow.campaign.state.res.credits) == 500, "screen confirmation queues a real unpaid study while Archives is unbuilt")
	temple.queue_free()
	current_scene = null
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(flow.save_path))

func _powered():
	var c = Campaign.new()
	c.state.wings.archives = 1
	c.state.facility.relay = 4
	return c
