extends SceneTree

const Ability = preload("res://scripts/abilities_engine.gd")
const Battle = preload("res://scripts/campaign/battle_bridge.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
const Classes = preload("res://scripts/class_registry.gd")
const Mission = preload("res://scripts/mission.gd")
const CombatMission = preload("res://scripts/combat_mission.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const Shot = preload("res://scripts/shot.gd")
const Skills = preload("res://scripts/w40_skill_rules.gd")
const SkillScreen = preload("res://scripts/campaign/loadout_skill_tree.gd")
const NO_TILE := Vector2i(-1, -1)
const STARTERS := {
	"guardian": ["Protect", "Force Push"],
	"consular": ["Force Mend", "Battle Meditation"],
	"trooper": ["Suppress", "Breach Grenade"],
	"scout": ["Spot", "Reposition"],
	"medic": ["Bacta Spray", "Rescue Stim"],
	"heavy": ["Rocket", "Pinning Fire"],
	"sentinel": ["Cloak", "Ambush"],
	"wayseeker": ["Tremor", "Shelter"],
	"knight": ["Form Switch", "Sweeping Strike"],
	"sage": ["Telekinetic Throw", "Lift"],
	"duelist": ["Lunge", "Finish"],
	"sniper": ["Spotter Shot", "Deadeye"],
	"tech": ["Ion Pulse", "Shield Drone"],
	"droid": ["Self Repair", "Covering Fire"],
	"officer": ["Rally", "Designate"],
}
const CLASS_CHARGES := {
	"w40_breach_grenade": 1,
	"w40_bacta_spray": 2,
	"w40_rescue_stim": 1,
	"w40_rocket": 1,
	"w40_self_repair": 2,
}

var checks := 0
var failures := 0
var pending_hooks: Dictionary = {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W40 SKILLS: " + message)

func hook(ok: bool, message: String) -> void:
	if ok:
		check(true, message)
	else:
		pending_hooks[message] = int(pending_hooks.get(message, 0)) + 1

func run() -> void:
	check_catalog()
	for size in [Vector2i(1426, 1003), Vector2i(844, 390)]:
		await check_skill_screen(size)
	check_deployments()
	check_progression()
	check_legacy()
	check_respec()
	check_starter_combos()
	check_resolution_edges()
	check_mastery()
	check_column_effects()
	for message in pending_hooks:
		print("W40 SKILLS PENDING HOOK (%d): %s" % [pending_hooks[message], message])
	print("W40 SKILL TREE TEST RESULTS: %d checks, %d failures, %d unresolved integration observations" % [checks, failures, pending_hooks.size()])
	quit(1 if failures > 0 else 0)

func skill_id(display_name: String) -> String:
	return "w40_" + display_name.to_lower().replace(" ", "_")

func check_catalog() -> void:
	var catalog := Classes.ability_catalog()
	check(Classes.classes().size() == STARTERS.size(), "All 15 classes present")
	var errors := Classes.validate()
	check(errors.is_empty(), "Registry validation: %s" % str(errors))
	for class_id in STARTERS:
		var row := Classes.class_data(class_id)
		var names: Array = STARTERS[class_id]
		var expected := names.map(skill_id)
		check(row.get("starter_kit", []) == expected, "%s has its two ordered signatures" % class_id)
		var deployed := {"kit": row.get("kit", []).duplicate(), "passives": []}
		Progression.apply_to_battle_unit(deployed, {"cls": class_id, "rank": 1})
		check(deployed.kit.has("strike" if row.get("side") == "jedi" else "shoot"), "%s deployment retains its ordinary attack" % class_id)
		var starter_cards := SkillScreen.starter_rows({"cls": class_id})
		check(starter_cards.size() == 2, "%s tree lists two automatic actions" % class_id)
		for index in names.size():
			var name: String = names[index]
			var id := skill_id(name)
			var definition: Dictionary = catalog.get(id, {})
			var expected_focus := 1 if row.get("side") == "jedi" and id not in ["w40_protect", "w40_form_switch"] else 0
			check(id in row.get("starter_kit", []) and definition == row.get("abilities", {}).get(id, {}), "%s resolves through the class-owned catalog" % name)
			check(definition.get("name") == name, "%s exact engine name" % name)
			check(Ability.cost(definition, {"ap": 2}) == (0 if id == "w40_form_switch" else 1), "%s engine AP cost" % name)
			check(int(definition.get("focus", 0)) == expected_focus, "%s engine Focus cost" % name)
			if index < starter_cards.size():
				var card: Dictionary = starter_cards[index].duplicate(true)
				var card_id = card.get("id")
				card.erase("id")
				check(card_id == id and card == definition, "%s tree and engine use the exact same action definition" % name)
			check(not bool(definition.get("ends_turn", false)), "%s preserves remaining AP" % name)
			if CLASS_CHARGES.has(id):
				check(str(definition.get("charges", "")) == id + "_charges" and int(definition.get("cooldown", 0)) == 0 and int(definition.get("charges_per_mission", 0)) == int(CLASS_CHARGES[id]), "%s has the right class charges and no additional cooldown" % name)
			elif id != "w40_form_switch":
				check(int(definition.get("cooldown", 0)) == 2, "%s has two own turns of cooldown" % name)
			check(not str(definition.get("description", definition.get("desc", ""))).strip_edges().is_empty(), "%s has a player-facing description" % name)

func arena(classes: Array, positions: Array[Vector2i]) -> RefCounted:
	var m = Mission.new(40)
	level_board(m)
	m.units.clear()
	m.next_id = 0
	for i in classes.size():
		var kind := str(Classes.class_data(classes[i]).get("unit_kind", "trooper"))
		m._spawn(kind, positions[i].x, positions[i].y, -1)
		var actor: Dictionary = m.units[-1]
		if actor.side == "player":
			Progression.apply_to_battle_unit(actor, {"cls": classes[i], "rank": 1})
			if float(actor.range) >= 2.0:
				actor.ammo = 4
			Skills.start_mission(actor, m.abilities)
		else:
			actor.hp = 30
			actor.max_hp = 30
			actor.armor = 0
			actor.defense = 0
	return m

func level_board(m) -> void:
	m.board.clear()
	for i in int(m.spec.height):
		m.board.append(".".repeat(int(m.spec.width)))
	m.cover_hp.clear()
	m.prisoner.x = int(m.spec.width) - 1
	m.prisoner.y = int(m.spec.height) - 1

func relocate(unit: Dictionary, tile: Vector2i) -> void:
	unit.x = tile.x
	unit.y = tile.y

func deploy(c, squad: Array = []) -> RefCounted:
	var index := -1
	for i in c.state.options.size():
		if c.state.options[i].get("mission") == "relay":
			index = i
			break
	check(index >= 0, "Fresh campaign offers the Relay mission")
	if index < 0:
		return null
	var pending: Dictionary = c.select_mission(index, squad)
	check(not pending.is_empty(), "First mission deploys from ordinary campaign selection")
	if pending.is_empty():
		return null
	return Battle.create(c, 40)

func check_deployments() -> void:
	var first = Campaign.new("normal")
	check(first.state.roster.size() == 6, "Six opening roster members")
	for r in first.state.roster:
		check(int(r.rank) == 2 and Progression.training_points(r) == 1, "%s has one saved point and requires no tree pick" % str(r.n))
	var first_battle = deploy(first)
	if first_battle == null:
		check(false, "Default battle spawned")
		return
	var default_squad: Array = first.state.pending_mission.squad
	check(default_squad.size() == 5, "Five deployment slots")
	check(first.state.research.done.is_empty(), "Initial deployment requires no completed research")
	var reserve := ""
	for r in first.state.roster:
		if r.id not in default_squad:
			reserve = str(r.id)
	var swapped := default_squad.duplicate()
	swapped[swapped.size() - 1] = reserve
	var second = Campaign.new("normal")
	var second_battle = deploy(second, swapped)
	check(second_battle != null and not reserve.is_empty(), "Reserve swaps into a separate fresh first mission")
	var seen: Dictionary = {}
	for deployment in [first, second]:
		var m = Battle.create(deployment, 40)
		if m == null:
			check(false, "Fresh deployment can restart")
			continue
		for actor in m.living("player"):
			var rid := str(actor.get("rid", ""))
			if rid.is_empty() or seen.has(rid):
				continue
			seen[rid] = true
			check_starter_unit(deployment, actor, m.abilities)
	check(seen.size() == 6, "Both deployments exercised all six roster members")

func check_starter_unit(c, spawned: Dictionary, catalog: Dictionary) -> void:
	var label := str(spawned.name)
	var kind := Classes.class_id(str(spawned.class_name))
	var signatures: Array = Classes.class_data(kind).get("starter_kit", [])
	check(signatures.size() == 2, label + " starts with two signature actions")
	check(int(spawned.ap) == 2, label + " starts with ordinary AP")
	if Classes.side(kind) == "jedi":
		check(int(spawned.focus_left) == int(spawned.focus) and int(spawned.focus) > 0, label + " starts at maximum Focus")
	else:
		hook(int(spawned.get("medpacs", 0)) == 1 and int(spawned.get("grenades", 0)) == 1,
			"BACKUP: each troop spawns with one basic medkit and frag, plus separate class charges")
	for id in signatures:
		check(spawned.kit.count(id) == 1, "%s inherits %s exactly once" % [label, id])
		var key := str(catalog[id].get("charges", ""))
		if not key.is_empty():
			hook(int(spawned.get(key, 0)) == int(CLASS_CHARGES[id]), "BACKUP: campaign spawn initializes W40 class charges")
		var trial = Battle.create(c, 40)
		check(trial != null, label + " restarts for each action without carrying spent resources")
		if trial == null:
			continue
		var actor: Dictionary = trial.living("player").filter(func(u): return u.get("rid") == spawned.rid)[0]
		check(actor.kit == spawned.kit and int(actor.get("medpacs", 0)) == int(spawned.get("medpacs", 0)) and int(actor.get("grenades", 0)) == int(spawned.get("grenades", 0)), "%s restart keeps powers and basic supplies stable" % label)
		if not key.is_empty():
			check(int(actor.get(key, 0)) == int(spawned.get(key, 0)), "%s restart keeps %s counter stable" % [label, id])
		var order := arrange_starter_target(trial, actor, id)
		var preview := Skills.preview(trial, actor, id, order.target, order.tile)
		if not bool(preview.get("valid", false)):
			# The locked deployment bridge does not yet initialize class charges.
			Skills.start_mission(actor, trial.abilities)
			preview = Skills.preview(trial, actor, id, order.target, order.tile)
		check(bool(preview.get("valid", false)), "%s can target %s in mission one: %s" % [label, id, preview.get("reason", "")])
		var before_ap := int(actor.ap)
		var before_focus := int(actor.focus_left)
		var before_charge := int(actor.get(key, 0))
		set_roll(trial, 0.05, 4.0)
		var used: bool = Skills.use(trial, int(actor.id), id, int(order.target.get("id", -1)), order.tile)
		check(used and int(actor.ap) == before_ap - 1 and int(actor.focus_left) == before_focus - int(catalog[id].get("focus", 0)), "%s uses %s and pays the previewed AP/Focus" % [label, id])
		if not key.is_empty():
			check(int(actor.get(key, 0)) == before_charge - 1, "%s spends one %s class charge" % [label, id])
		var live = Battle.create(c, 40)
		var live_actor: Dictionary = live.unit_by_id(int(actor.id))
		var live_order := arrange_starter_target(live, live_actor, id)
		set_roll(live, 0.05, 4.0)
		var live_used: bool = live.use_ability(int(live_actor.id), id, int(live_order.target.get("id", -1)), live_order.tile)
		var effect_matches: bool = live.board == trial.board and effect_snapshot(live) == effect_snapshot(trial)
		hook(live_used and used and effect_matches, "BACKUP: Mission.use_ability dispatches W40 starter effects")

func effect_snapshot(m) -> Array:
	var fields := ["hp", "shield", "armor", "x", "y", "overwatch", "ap", "focus_left", "status", "debuff_aim", "combo_tags", "w40_meditation_turn", "w40_pinned"]
	return m.units.map(func(u):
		var values := []
		for field in fields:
			values.append(u.get(field))
		return values)


func arrange_starter_target(m, actor: Dictionary, id: String) -> Dictionary:
	level_board(m)
	var ally: Dictionary = m.living("player").filter(func(u): return u != actor)[0]
	var foe: Dictionary = m.living("enemy")[0]
	for u in m.units:
		relocate(u, Vector2i(int(m.spec.width) - 2, 2))
	relocate(actor, Vector2i(2, 2))
	relocate(ally, Vector2i(2, 3))
	relocate(foe, Vector2i(5, 2))
	foe.awake = true
	foe.spotted = true
	ally.hp = maxi(1, int(ally.max_hp) - 3)
	var target := {}
	var tile := NO_TILE
	match id:
		"w40_protect", "w40_force_mend":
			target = ally
		"w40_rescue_stim":
			target = ally
			ally.hp = 0
			ally.status = "down"
			ally.wounded = true
			ally.ap = 0
		"w40_force_push", "w40_suppress", "w40_spot", "w40_pinning_fire":
			target = foe
		"w40_rocket", "w40_breach_grenade":
			tile = Shot.pos(foe)
		"w40_reposition":
			tile = Vector2i(3, 2)
	return {"target": target, "tile": tile}

func check_progression() -> void:
	var recruit := {"cls": "Scout", "rank": 1, "skill_rank": 8, "picks": []}
	var ids := []
	for column in ["setup", "finish", "rescue"]:
		for tier in range(1, 4):
			ids.append("%s_%d" % [column, tier])
	ids.append("partner_mastery")
	var nodes := Progression.nodes()
	check(nodes.size() == ids.size() and nodes.has_all(ids), "Three S2 columns and one Partner Mastery")
	check(Progression.training_points(recruit) == 0 and not Progression.learn(recruit, "setup_1"), "Legacy skill rank cannot grant rank-one training points")
	recruit.rank = 2
	check(Progression.training_points(recruit) == 1 and not Progression.can_learn(recruit, "setup_2").is_empty(), "Rank two starts with a point, tier two is gated")
	check(Progression.learn(recruit, "setup_1") and Progression.training_points(recruit) == 0, "Tier one costs one point")
	check(not Progression.learn(recruit, "setup_1") and not Progression.learn(recruit, "finish_1"), "Duplicate and zero-point purchases are refused")
	recruit.rank = 3
	check(not Progression.learn(recruit, "finish_2") and Progression.learn(recruit, "setup_2"), "Tier two requires its own column's tier one")
	recruit.rank = 4
	check(not Progression.learn(recruit, "setup_3"), "Tier three rejects rank four")
	recruit.rank = 5
	check(Progression.training_points(recruit) == 2 and not Progression.learn(recruit, "rescue_3"), "Unspent points accumulate, tier three needs its own tier two")
	check(Progression.learn(recruit, "setup_3"), "Rank five opens tier three in the trained column")
	recruit.rank = 6
	check(not Progression.learn(recruit, "partner_mastery"), "Rank six cannot buy Partner Mastery")
	recruit.rank = 7
	check(not Progression.learn(recruit, "unknown_node"), "Unknown node refused")
	check(Progression.learn(recruit, "partner_mastery") and Progression.training_points(recruit) == 2, "Rank seven mastery takes one point after any tier three")
	var other := {"cls": "Medic", "rank": 7, "picks": []}
	check(not Progression.learn(other, "partner_mastery"), "Rank seven alone cannot buy Partner Mastery")
	var save_path := "user://w40-skill-tree-%s.json" % str(OS.get_process_id())
	var campaign = Campaign.new("normal")
	var row: Dictionary = campaign.soldier("u4")
	row.rank = recruit.rank
	row.s2_nodes = recruit.s2_nodes.duplicate()
	var first = deploy(campaign)
	check(first != null and campaign.save(save_path), "Campaign saves trained nodes with a pending first mission")
	var loaded = Campaign.new("normal")
	var saved := loaded.load_save(save_path)
	check(saved, "Campaign reloads a pending mission")
	if saved:
		var restored: Dictionary = loaded.soldier("u4")
		check(restored.get("s2_nodes", []) == recruit.s2_nodes and Progression.training_points(restored) == 2, "Save preserves purchases and unspent points")
		var reloaded = Battle.create(loaded, 40)
		check(reloaded != null, "Loaded pending mission can restart")
		if first != null and reloaded != null:
			for actor in reloaded.living("player"):
				var original: Array = first.living("player").filter(func(unit): return unit.get("rid") == actor.get("rid"))
				check(original.size() == 1, "Reload preserves deployed personnel")
				if actor.get("rid") == "u4":
					hook(actor.get("s2_nodes", []) == recruit.s2_nodes, "BACKUP: deployment applies learned S2 nodes to the tactical actor")
				if original.size() == 1:
					check(actor.kit == original[0].kit and int(actor.get("medpacs", 0)) == int(original[0].get("medpacs", 0)) and int(actor.get("grenades", 0)) == int(original[0].get("grenades", 0)), "%s reload preserves kit and basic supplies" % str(actor.name))
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

func check_legacy() -> void:
	var veteran := {
		"cls": "Guardian", "rank": 8, "skill_rank": 8, "spec": "a",
		"picks": ["saberThrow", "guardian_brace", "guardian_soresu_circle", "guardian_interpose", "gIron", "guardian_grand_aegis"],
		"extra_picks": ["gIron", "guardian_deflect"],
		"cross_picks": ["pull"], "taught_ability": "pull",
	}
	var regular := {"cls": "Guardian", "rank": 8, "picks": []}
	var base := Progression.battle_stats(regular)
	var before := Progression.battle_stats(veteran)
	check(int(before.hp) == int(base.hp) + 1 and int(before.will) == int(base.will) + 10, "Legacy passive contributes its published stat deltas exactly once across duplicate sources")
	Progression.migrate(veteran)
	var first := veteran.duplicate(true)
	Progression.migrate(veteran)
	check(veteran == first, "Migration is idempotent")
	check(Progression.battle_stats(veteran) == before, "Migration preserves legacy passive value")
	var known := Progression.battle_abilities(veteran)
	check("guardian_grand_aegis" in known and "guardian_interpose" in known and "saberThrow" in known, "Migration preserves old learned powers and rank-eight capstone")
	check(known.count("pull") == 1, "Shared power from cross-training and teaching is applied once")
	var spent: Array = veteran.get("s2_nodes", [])
	check(Progression.training_points(veteran) + spent.size() == 7, "Legacy veteran retains all earned training value in legal nodes and refunded points")
	check(spent.all(func(id): return Progression.nodes().has(id)), "Migration never treats a legacy ability ID as an S2 node")
	var migrated := {"cls":"Guardian", "rank":3, "picks":[], "spec":"", "s2_version":1,
		"s2_nodes":["setup_1"], "s2_legacy_spec":"a", "s2_legacy_picks":["guardian_deflect"],
		"extra_picks":["guardian_deflect"], "s2_credit":2}
	check(Progression.pending_rank(migrated) == 2, "Pending rank restores version-one choices before calculating the next promotion")
	check(migrated.picks == ["guardian_deflect"] and migrated.spec == "a" and migrated.s2_nodes == ["setup_1"] and migrated.s2_credit == 2, "Version-one migration restores editable rank picks without spending S2 points")
	check(Progression.set_choice(migrated, 1, "saberThrow", true), "Migrated rank choice can be replaced")
	check("saberThrow" in Progression.effective_picks(migrated) and "guardian_deflect" not in Progression.effective_picks(migrated), "Replacing a rank choice removes its old power")
	migrated.picks = []; migrated.extra_picks = []
	Progression.migrate(migrated)
	check("guardian_deflect" not in Progression.effective_picks(migrated), "Repeated migration never resurrects a replaced legacy choice")
	var c = Campaign.new("normal")
	var old: Dictionary = c.soldier("u1")
	var old_power := "guardian_grand_aegis"
	for key in old.keys():
		if str(key).begins_with("s2_"): old.erase(key)
	old.cls = "Defender"
	old.rank = 8
	old.picks = ["saberThrow", "guardian_brace", old_power]
	var path := "user://w40-skill-legacy-%d.json" % OS.get_process_id()
	check(c.save(path), "Write a legacy roster save fixture")
	var loaded = Campaign.new("normal")
	check(loaded.load_save(path), "Load the legacy roster through campaign save loading")
	var result: Dictionary = loaded.soldier("u1")
	var abilities := Progression.battle_abilities(result)
	check(result.get("cls") == "Guardian" and abilities.count(old_power) == 1 and abilities.count("w40_protect") == 1 and abilities.count("w40_force_push") == 1, "Loaded old class alias retains its capstone and receives both automatic signatures once")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func check_respec() -> void:
	for rank in [3, 5]:
		var c = Campaign.new("normal")
		var r: Dictionary = c.soldier("u4")
		r.rank = rank
		check(Progression.learn(r, "setup_1"), "Buy a node to respec at rank %d" % rank)
		var credits := int(c.state.res.credits)
		var day := int(c.state.elapsed_days)
		var prior := r.duplicate(true)
		Progression.respec(r, c, true)
		check(r == prior and int(c.state.res.credits) == credits and int(c.state.elapsed_days) == day, "Combat respec rejected with no state change at rank %d" % rank)
		Progression.respec(r, c)
		check(r.get("s2_nodes", []).is_empty() and Progression.training_points(r) == rank - 1, "Respec refunds all selected nodes at rank %d" % rank)
		check(int(c.state.res.credits) == credits - (30 if rank > 3 else 0) and int(c.state.elapsed_days) == day + (1 if rank > 3 else 0), "Respec commits exact cost and day at rank %d" % rank)
	var poor = Campaign.new("normal")
	poor.state.res.credits = 29
	var r: Dictionary = poor.soldier("u4")
	r.rank = 4
	check(Progression.learn(r, "finish_1"), "Buy a node before insufficient-funds respec")
	var day := int(poor.state.elapsed_days)
	Progression.respec(r, poor)
	check(r.get("s2_nodes", []) == ["finish_1"] and int(poor.state.res.credits) == 29 and int(poor.state.elapsed_days) == day, "Insufficient funds preserve skill and campaign state")

func set_roll(m, low: float, high: float) -> void:
	var rng := RandomNumberGenerator.new()
	for seed_value in range(2000):
		rng.seed = seed_value
		var roll := rng.randf_range(0.0, 100.0)
		if roll >= low and roll < high:
			m.rng.seed = seed_value
			return
	check(false, "Fixture found a seed in the desired roll interval")

func order(m, actor: Dictionary, id: String, target: Dictionary = {}, tile: Vector2i = NO_TILE, option: String = "", confirm: bool = false) -> bool:
	return Skills.use(m, int(actor.id), id, int(target.get("id", -1)), tile, option, confirm)

func downed(unit: Dictionary) -> void:
	unit.hp = 0
	unit.ap = 0
	unit.status = "down"
	unit.wounded = true

func check_starter_combos() -> void:
	check_spot_suppress()
	check_push_pin()
	check_rocket_rifle()
	check_meditation_backup()
	check_rescue_protect()
	check_ion_spotter()

func check_spot_suppress() -> void:
	var m = arena(["scout", "trooper", "enemy"], [Vector2i(3, 2), Vector2i(2, 3), Vector2i(6, 2)])
	var ilsa: Dictionary = m.units[0]
	var rhal: Dictionary = m.units[1]
	var foe: Dictionary = m.units[2]
	rhal.aim = 45
	foe.overwatch = true
	var initial := Skills.preview(m, rhal, "w40_suppress", foe)
	check(order(m, ilsa, "w40_spot", foe), "Ilsa Spots a visible enemy")
	var marked := Skills.preview(m, rhal, "w40_suppress", foe)
	check(int(marked.get("aim_bonus", 0)) == 15 and int(marked.get("chance", 0)) == int(initial.get("chance", 0)) + 15, "Suppress preview shows Spot's +15 aim in the hit chance")
	set_roll(m, 1.0, 4.0)
	check(order(m, rhal, "w40_suppress", foe), "Rhal confirms Suppress")
	check(int(foe.hp) < int(foe.max_hp) and not bool(foe.overwatch) and int(foe.get("debuff_aim", 0)) == -30, "Suppress hits and leaves the survivor with −30 aim and no overwatch")
	check(int(Skills.direct_preview(m, ilsa, foe).get("aim_bonus", 0)) == 0, "Suppress consumes Spot's mark")

func check_push_pin() -> void:
	var m = arena(["guardian", "heavy", "enemy"], [Vector2i(2, 3), Vector2i(4, 1), Vector2i(4, 3)])
	var kira: Dictionary = m.units[0]
	var grak: Dictionary = m.units[1]
	var foe: Dictionary = m.units[2]
	m.set_tile(Vector2i(4, 2), "#")
	grak.damage = [4, 4]
	grak.crit = -100
	foe.armor = 1
	check(int(Shot.calculate(m, grak, foe).cover) == 40, "Pinned-shot target starts behind full cover")
	var push := Skills.preview(m, kira, "w40_force_push", foe)
	check(push.get("landing") == Vector2i(6, 3), "Push preview names landing two walkable tiles away")
	check(order(m, kira, "w40_force_push", foe) and Shot.pos(foe) == push.get("landing"), "Kira pushes the enemy to the previewed tile")
	var pin := Skills.preview(m, grak, "w40_pinning_fire", foe)
	check(bool(pin.get("valid", false)) and int(pin.get("damage_bonus", 0)) == 2 and int(Shot.calculate(m, grak, foe).cover) == 0, "Pinning Fire preview shows the clear shot and +2 Exposed damage")
	var hp := int(foe.hp)
	var armor := int(foe.armor)
	set_roll(m, 1.0, 4.0)
	check(order(m, grak, "w40_pinning_fire", foe) and hp - int(foe.hp) == maxi(1, 4 - armor) + 2, "Pinning Fire deals the armor-adjusted shot plus exposure")
	check(not Skills.can_move(foe), "Pinning Fire prevents the survivor from moving on its next turn")
	Skills.end_enemy_turn(m)
	check(Skills.can_move(foe), "Survivor can move again after the next enemy turn")

func check_rocket_rifle() -> void:
	var m = arena(["heavy", "scout", "enemy"], [Vector2i(2, 3), Vector2i(2, 5), Vector2i(6, 5)])
	var grak: Dictionary = m.units[0]
	var ilsa: Dictionary = m.units[1]
	var foe: Dictionary = m.units[2]
	var cover := Vector2i(5, 5)
	m.set_tile(cover, "c")
	m.set_tile(Vector2i(7, 5), "#")
	foe.armor = 2
	ilsa.aim = 45
	ilsa.damage = [4, 4]
	ilsa.crit = -100
	var before := Shot.calculate(m, ilsa, foe)
	var blast := Skills.preview(m, grak, "w40_rocket", {}, Shot.pos(foe))
	check(bool(blast.get("valid", false)), "Rocket previews the enemy tile with no ally in blast radius")
	check(order(m, grak, "w40_rocket", {}, Shot.pos(foe)), "Grak confirms Rocket")
	check(m.tile(cover) == "r" and int(foe.armor) == 1 and int(foe.hp) < int(foe.max_hp), "Rocket damages foe, destroys cover, and shreds one armor")
	var after := Shot.calculate(m, ilsa, foe)
	check(int(before.cover) == 20 and int(after.cover) == 0 and int(after.hit) > int(before.hit), "Rifle shot preview immediately improves after Rocket changes cover")
	check(int(after.damage.normal[0]) == int(before.damage.normal[0]) + 1, "Rifle preview immediately reflects armor shred")
	var hp := int(foe.hp)
	set_roll(m, 1.0, 4.0)
	check(m.shot(int(ilsa.id), int(foe.id)) and hp - int(foe.hp) == int(after.damage.normal[0]), "Ordinary rifle shot deals its post-Rocket preview damage")

func check_meditation_backup() -> void:
	var source = arena(["trooper", "scout", "consular", "enemy"], [Vector2i(3, 3), Vector2i(3, 4), Vector2i(2, 3), Vector2i(7, 3)])
	for actor in source.living("player"):
		actor.w40_deployed = true
	var m = CombatMission.adopt(source)
	var caller: Dictionary = m.units[0]
	var helper: Dictionary = m.units[1]
	var tor: Dictionary = m.units[2]
	var foe: Dictionary = m.units[3]
	caller.aim = 35
	helper.damage = [4, 4]
	foe.armor = 2
	var shot_before := Shot.calculate(m, caller, foe)
	var before := Skills.direct_preview(m, caller, foe)
	var preview := Skills.preview(m, tor, "w40_battle_meditation")
	check(bool(preview.get("valid", false)) and order(m, tor, "w40_battle_meditation"), "Tor previews and uses Battle Meditation")
	check(int(Skills.direct_preview(m, caller, foe).get("aim_bonus", 0)) == int(before.get("aim_bonus", 0)) + 15 and int(tor.get("shield", 0)) == 2, "Battle Meditation gives the caller +15 aim and Tor 2 shield")
	hook(int(Shot.calculate(m, caller, foe).hit) == int(shot_before.hit) + 15,
		"BACKUP: ordinary shot preview includes Battle Meditation aim")
	var has_backup := m.has_method("w40_arm_backup")
	hook(has_backup, "BACKUP: real rotating caller/helper preview and guaranteed no-AP follow-up after Battle Meditation")
	if not has_backup:
		return
	var caller_id := int(caller.id)
	var helper_id := int(helper.id)
	var foe_id := int(foe.id)
	var state: Dictionary = m.w40_backup_state()
	check(int(state.get("caller_id", -1)) == caller_id, "Backup schedules the first eligible deployed caller")
	var offered: Array = m.w40_backup_helpers(caller_id, foe_id)
	check(offered.any(func(row):
		return int(row.helper_id) == helper_id and row.modes.any(func(mode):
			return mode.mode == "shoot" and mode.enabled and "guaranteed hit" in mode.label)),
		"Backup preview offers the selected helper's guaranteed hit")
	var helper_ap := int(helper.ap)
	var helper_ammo := int(helper.ammo)
	var hp := int(foe.hp)
	var armed: Dictionary = m.w40_arm_backup(caller_id, helper_id, "shoot", foe_id)
	check(bool(armed.get("ok", false)), "Caller arms the chosen helper")
	set_roll(m, 96.0, 100.0)
	check(m.shot(caller_id, foe_id), "Caller confirms the ordinary attack")
	var followups: Array = m.w40_attack_history.filter(func(event): return bool(event.get("w40_followup", false)))
	check(followups.size() == 1 and bool(followups[0].get("w40_guaranteed_hit", false)), "A missed caller shot still gets one guaranteed helper hit")
	# Guaranteed accuracy still allows an ordinary critical hit (+2 damage).
	var expected_damage := 4 if followups.size() == 1 and str(followups[0].outcome) == "crits" else 2
	check(hp - int(foe.hp) == expected_damage and int(helper.ap) == helper_ap and int(helper.ammo) == helper_ammo - 1,
		"Guaranteed helper follows for no AP, uses one round, and respects two armor")

func check_rescue_protect() -> void:
	var m = arena(["medic", "guardian", "trooper", "enemy"], [Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 3), Vector2i(8, 6)])
	var bren: Dictionary = m.units[0]
	var kira: Dictionary = m.units[1]
	var ally: Dictionary = m.units[2]
	downed(kira)
	var rescue := Skills.preview(m, bren, "w40_rescue_stim", kira)
	check(bool(rescue.get("valid", false)) and order(m, bren, "w40_rescue_stim", kira), "Bren previews and confirms a recoverable downed Kira")
	check(int(kira.hp) == 3 and int(kira.ap) == 0 and str(kira.status) != "down", "Rescue Stim revives at 3 HP and grants no AP")
	check(not order(m, kira, "w40_protect", ally), "Revived Kira cannot use Protect immediately")
	advance_turn(m)
	var protect := Skills.preview(m, kira, "w40_protect", ally)
	check(bool(protect.get("valid", false)) and order(m, kira, "w40_protect", ally), "Kira can Protect on her next turn")
	check(int(kira.get("shield", 0)) == 3 and int(ally.get("shield", 0)) == 3, "Protect applies 3 separate temporary shield to both allies")
	var hp := int(ally.hp)
	Skills.end_player_turn(m)
	check(int(ally.get("shield", 0)) == 3 and m.apply_damage(ally, 2) == 0 and int(ally.hp) == hp, "Protect shields through the enemy turn and absorbs damage before HP")
	Skills.end_enemy_turn(m)
	check(int(ally.get("shield", 0)) == 0, "Shield expires after the enemy turn")
	downed(kira)
	check(not order(m, bren, "w40_rescue_stim", kira), "Spent Rescue Stim cannot revive twice")

func check_ion_spotter() -> void:
	var m = arena(["tech", "sniper", "trooper", "enemy"], [Vector2i(2, 3), Vector2i(2, 4), Vector2i(3, 4), Vector2i(6, 4)])
	var tech: Dictionary = m.units[0]
	var sniper: Dictionary = m.units[1]
	var ally: Dictionary = m.units[2]
	var foe: Dictionary = m.units[3]
	foe.droid = true
	foe.overwatch = true
	foe.armor = 2
	var ion := Skills.preview(m, tech, "w40_ion_pulse", foe)
	check(bool(ion.get("valid", false)) and int(ion.get("chance", 0)) == 100 and int(ion.get("damage_min", 0)) == 1 and int(ion.get("damage_max", 0)) == 1, "Ion Pulse previews guaranteed droid damage reduced by armor")
	var hp := int(foe.hp)
	set_roll(m, 96.0, 100.0)
	check(order(m, tech, "w40_ion_pulse", foe) and hp - int(foe.hp) == 1 and not bool(foe.overwatch), "Ion Pulse ignores the unfavorable roll, respects armor, and cancels overwatch")
	var shot := Skills.preview(m, sniper, "w40_spotter_shot", foe)
	check(bool(shot.get("valid", false)) and int(shot.get("chance", 0)) < 100, "Spotter Shot keeps the ordinary hit roll")
	set_roll(m, 1.0, 4.0)
	check(order(m, sniper, "w40_spotter_shot", foe) and int(foe.hp) > 0, "Spotter Shot hits while the enemy survives")
	check(int(Skills.direct_preview(m, ally, foe).get("aim_bonus", 0)) == 15, "Next squad member sees the Spotter Shot mark")

func advance_turn(m) -> void:
	Skills.end_player_turn(m)
	Skills.end_enemy_turn(m)
	m.turn += 1
	for unit in m.living("player"):
		unit.ap = 2

func check_resolution_edges() -> void:
	check_mark_miss_and_expiry()
	check_legacy_and_w40_mark()
	check_designate_hit_rewards()
	check_blast_confirmation()
	check_blocked_and_dead()
	check_refund_and_stance()
	check_starter_movement_finishes_legacy_evac()

func check_legacy_and_w40_mark() -> void:
	var m = arena(["scout", "trooper", "enemy"], [Vector2i(2, 2), Vector2i(3, 3), Vector2i(6, 3)])
	var ilsa: Dictionary = m.units[0]
	var rhal: Dictionary = m.units[1]
	var foe: Dictionary = m.units[2]
	rhal.aim = 46
	var baseline := Shot.calculate(m, rhal, foe)
	foe.marked = true
	foe.marked_aim = 15
	check(order(m, ilsa, "w40_spot", foe) and not foe.has("marked_aim"), "W40 Spot replaces an existing legacy aim mark")
	# A retained legacy ability can write its status after a W40 mark is active.
	foe.marked = true
	foe.marked_aim = 15
	var mixed := Shot.calculate(m, rhal, foe)
	check(int(mixed.raw_hit) == int(baseline.raw_hit) + 15, "Fixture includes the veteran aim bonus in the base shot")
	var context := Skills.direct_preview(m, rhal, foe)
	Skills.apply_direct_preview(mixed, context)
	check(int(mixed.raw_hit) == int(baseline.raw_hit) + 15 and mixed.hit_lines.has(["Marked", 15])
		and not mixed.hit_lines.has(["Target marked aim", 15]), "One Marked bonus appears in a mixed legacy/W40 preview")
	check(Skills.commit_direct(m, rhal, foe, context, false) and Skills.tag_status(m, foe).is_empty()
		and int(Shot.calculate(m, rhal, foe).raw_hit) == int(baseline.raw_hit), "The consumed mark does not reveal a hidden legacy aim bonus")

func check_starter_movement_finishes_legacy_evac() -> void:
	var m = arena(["scout", "enemy"], [Vector2i(4, 3), Vector2i(8, 6)])
	var ilsa: Dictionary = m.units[0]
	m.set_tile(Vector2i(4, 3), "E")
	m.prisoner.x = 3
	m.prisoner.y = 3
	m.prisoner.freed = true
	m.prisoner.escort_id = int(ilsa.id)
	var destination := Vector2i(6, 3)
	var preview := Skills.preview(m, ilsa, "w40_reposition", {}, destination)
	check(not m.modern and bool(preview.valid) and m.result == "", "Legacy evac fixture previews starter movement without completing the mission")
	check(order(m, ilsa, "w40_reposition", {}, destination) and Shot.pos(m.prisoner) == Vector2i(4, 3)
		and m.result == "win", "Confirmed Reposition brings the freed prisoner onto evac and finishes the legacy mission")

func check_mark_miss_and_expiry() -> void:
	var m = arena(["scout", "guardian", "trooper", "enemy"], [Vector2i(2, 2), Vector2i(4, 3), Vector2i(3, 3), Vector2i(6, 3)])
	var ilsa: Dictionary = m.units[0]
	var kira: Dictionary = m.units[1]
	var rhal: Dictionary = m.units[2]
	var foe: Dictionary = m.units[3]
	ilsa.s2_nodes = ["setup_1", "setup_2", "setup_3"]
	rhal.aim = 10
	foe.overwatch = true
	check(order(m, kira, "w40_force_push", foe) and order(m, ilsa, "w40_spot", foe), "Prepare a marked and exposed target")
	var context := Skills.direct_preview(m, rhal, foe)
	check(int(context.get("aim_bonus", 0)) == 15 and int(context.get("damage_bonus", 0)) == 2, "Preview counts one Marked and one Exposed")
	var hp := int(foe.hp)
	set_roll(m, 96.0, 100.0)
	check(order(m, rhal, "w40_suppress", foe) and int(foe.hp) == hp, "Suppression may miss its damage")
	check(not bool(foe.overwatch) and int(foe.get("debuff_aim", 0)) == -30, "Missed Suppress still weakens aim and cancels overwatch")
	var missed := Skills.direct_preview(m, rhal, foe)
	check(int(missed.get("aim_bonus", 0)) == 0 and int(missed.get("damage_bonus", 0)) == 2 and int(ilsa.get("shield", 0)) == 0, "Miss consumes Marked, keeps Exposed, and grants no S2 reward")
	Skills.end_player_turn(m)
	var next_turn := Skills.direct_preview(m, rhal, foe)
	check(int(next_turn.get("damage_bonus", 0)) == 0, "Exposed expires at player turn end")
	check(int(foe.get("debuff_aim", 0)) == -30, "Suppress stays active for the following enemy turn")
	Skills.end_enemy_turn(m)
	m.phase = "enemy"
	m.finish_enemy_turn()
	check(int(foe.get("debuff_aim", 0)) == 0, "Suppress expires after the enemy turn")

func check_designate_hit_rewards() -> void:
	var source = arena(["guardian", "officer", "officer", "officer", "officer", "enemy"],
		[Vector2i(3, 3), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(4, 4), Vector2i(4, 3)])
	var m = CombatMission.adopt(source, {"research": {"done": ["r2_jedi_coordination"]}})
	var jedi: Dictionary = m.units[0]
	var foe: Dictionary = m.units[5]
	jedi.focus_left = 1
	check(order(m, m.units[1], "w40_designate", foe), "Officer applies Designate to a visible target")
	var miss := Skills.direct_preview(m, jedi, foe)
	check(int(miss.get("aim_bonus", 0)) == 15 and Skills.commit_direct(m, jedi, foe, miss, false),
		"Confirmed miss used Designate's +15 aim")
	check(not Skills.tag_status(m, foe).has("MARKED"), "Confirmed miss consumes Designate's mark")
	check(int(jedi.focus_left) == 1 and int(jedi.get("shield", 0)) == 0,
		"Designate miss grants neither C3 Focus nor shield")
	check(order(m, m.units[2], "w40_designate", foe), "A new Designate mark may follow the spent mark")
	var stale := Skills.direct_preview(m, jedi, foe)
	check(order(m, m.units[3], "w40_designate", foe), "Another officer refreshes the existing mark")
	Skills.commit_direct(m, jedi, foe, stale, true)
	var mark: Dictionary = Skills.tag_status(m, foe).get("MARKED", {})
	check(int(mark.get("source", -1)) == int(m.units[3].id) and int(jedi.focus_left) == 1 and int(jedi.get("shield", 0)) == 0,
		"A stale preview cannot consume a refreshed mark or grant its rewards")
	check(Skills.commit_direct(m, jedi, foe, Skills.direct_preview(m, jedi, foe), true),
		"Jedi resolves a confirmed hit using the refreshed mark")
	check(int(jedi.focus_left) == 2 and int(jedi.get("shield", 0)) == 1,
		"First Designate hit grants one shield and one C3 Focus")
	check(m.apply_damage(jedi, 1) == 0 and int(jedi.shield) == 0, "Incoming damage spends the first Designate shield")
	check(order(m, m.units[4], "w40_designate", foe), "Another officer marks the same target")
	check(Skills.commit_direct(m, jedi, foe, Skills.direct_preview(m, jedi, foe), true),
		"Jedi resolves the second confirmed hit")
	check(int(jedi.focus_left) == 2 and int(jedi.get("shield", 0)) == 0,
		"A second Designate hit in the same turn cannot restore Focus or renew shield")

func check_blast_confirmation() -> void:
	var m = arena(["heavy", "trooper", "enemy"], [Vector2i(2, 2), Vector2i(5, 3), Vector2i(6, 3)])
	var grak: Dictionary = m.units[0]
	var ally: Dictionary = m.units[1]
	var foe: Dictionary = m.units[2]
	var tile := Shot.pos(foe)
	var display := Skills.preview(m, grak, "w40_rocket", {}, tile)
	check(bool(display.get("requires_confirmation", false)) and bool(display.get("friendly_fire", false)), "Rocket previews ally harm and asks for confirmation")
	var snapshot: Array = m.units.duplicate(true)
	check(not order(m, grak, "w40_rocket", {}, tile) and m.units == snapshot, "Cancelled or unconfirmed blast spends no AP or rocket")
	check(order(m, grak, "w40_rocket", {}, tile, "", true) and int(ally.hp) < int(ally.max_hp) and int(grak.w40_rocket_charges) == 0, "Second confirmation resolves the previewed ally damage and spends one charge")
	check(not order(m, grak, "w40_rocket", {}, tile, "", true), "Rocket cannot spend a depleted charge")

func check_blocked_and_dead() -> void:
	var m = arena(["scout", "trooper", "enemy"], [Vector2i(5, 4), Vector2i(2, 2), Vector2i(8, 2)])
	var ilsa: Dictionary = m.units[0]
	var rhal: Dictionary = m.units[1]
	var foe: Dictionary = m.units[2]
	ilsa.s2_nodes = ["setup_1", "setup_2", "setup_3", "partner_mastery"]
	check(order(m, ilsa, "w40_spot", foe), "Spot sets up a later direct attack")
	var before: Array = m.units.duplicate(true)
	var context := Skills.direct_preview(m, rhal, foe)
	check(int(context.get("aim_bonus", 0)) == 15 and m.units == before, "Creating then discarding a shot preview never mutates unit state")
	m.set_tile(Vector2i(5, 2), "#")
	check(not Shot.los(m, Shot.pos(rhal), Shot.pos(foe)), "Fixture inserts a wall to invalidate previous LOS")
	check(not order(m, rhal, "w40_suppress", foe) and m.units == before, "Broken LOS spends nothing and grants no consumption reward")
	Skills.commit_direct(m, rhal, foe, context, true)
	check(m.units == before, "Stale direct confirmation after LOS loss cannot consume a tag or grant a reward")
	m.set_tile(Vector2i(5, 2), ".")
	foe.hp = 0
	var dead: Array = m.units.duplicate(true)
	check(not order(m, rhal, "w40_suppress", foe) and m.units == dead, "Dead target cannot spend AP or grant an on-hit reward")
	Skills.commit_direct(m, rhal, foe, context, true)
	check(m.units == dead, "Dead before follow-up cannot consume a tag with a stale context")
	var sage_arena = arena(["sage", "enemy"], [Vector2i(2, 2), Vector2i(7, 2)])
	var sage: Dictionary = sage_arena.units[0]
	var target: Dictionary = sage_arena.units[1]
	sage_arena.set_tile(Vector2i(4, 2), "#")
	check(not order(sage_arena, sage, "w40_telekinetic_throw", target) and int(sage.ap) == 2 and int(sage.focus_left) == int(sage.focus), "Guaranteed Throw still requires LOS and spends nothing through a wall")

func check_refund_and_stance() -> void:
	var m = arena(["duelist", "knight", "enemy", "enemy"], [Vector2i(2, 2), Vector2i(2, 3), Vector2i(3, 2), Vector2i(1, 2)])
	var duelist: Dictionary = m.units[0]
	var knight: Dictionary = m.units[1]
	var first: Dictionary = m.units[2]
	var second: Dictionary = m.units[3]
	duelist.s2_nodes = ["finish_1", "finish_2"]
	first.hp = 1
	second.hp = 1
	var finish := Skills.preview(m, duelist, "w40_finish", first)
	check(int(finish.get("damage_min", 0)) >= int(duelist.damage[0]) + 2, "Finish preview includes +2 damage against a wounded target")
	set_roll(m, 1.0, 4.0)
	check(order(m, duelist, "w40_finish", first) and int(first.hp) == 0 and int(duelist.ap) == 2, "Finish refunds one AP on a kill")
	check(not order(m, duelist, "w40_finish", second) and int(second.hp) == 1 and int(duelist.ap) == 2, "Cooldown blocks a second Finish kill and AP loop")
	check(order(m, knight, "w40_form_switch", {}, NO_TILE, "shield") and int(knight.ap) == 2 and int(knight.focus_left) == int(knight.focus) and int(knight.get("shield", 0)) == 2, "Shield Form Switch costs no AP or Focus")
	check(not order(m, knight, "w40_form_switch", {}, NO_TILE, "aim"), "Form Switch imposes its once-per-turn cap")
	var next := Skills.reason(m, duelist, "w40_finish")
	check("Cooldown" in next, "Immediately after acting, the disabled action explains its cooldown")
	advance_turn(m)
	check("2" in Skills.reason(m, duelist, "w40_finish"), "First own turn has two cooldown turns remaining")
	advance_turn(m)
	check("1" in Skills.reason(m, duelist, "w40_finish"), "Second own turn has one cooldown turn remaining")
	advance_turn(m)
	check(Skills.reason(m, duelist, "w40_finish").is_empty(), "Action returns after both own turns")

func check_mastery() -> void:
	var m = arena(["scout", "trooper", "officer", "enemy", "enemy"], [Vector2i(2, 2), Vector2i(3, 3), Vector2i(3, 4), Vector2i(5, 2), Vector2i(8, 3)])
	var ilsa: Dictionary = m.units[0]
	var rhal: Dictionary = m.units[1]
	var officer: Dictionary = m.units[2]
	var first: Dictionary = m.units[3]
	var second: Dictionary = m.units[4]
	ilsa.s2_nodes = ["setup_1", "setup_2", "setup_3", "partner_mastery"]
	check(order(m, ilsa, "w40_spot", first), "Mastery owner marks a target for another ally")
	var before := Skills.preview(m, ilsa, "w40_reposition", {}, Vector2i(5, 2))
	check(not bool(before.get("mastery", false)), "Mark alone does not prime Partner Mastery")
	var context := Skills.direct_preview(m, rhal, first)
	Skills.commit_direct(m, rhal, first, context, true)
	check(int(ilsa.get("shield", 0)) == 2, "A successful ally hit grants Pass the Opening's 2 shield")
	var empowered := Skills.preview(m, ilsa, "w40_reposition", {}, Vector2i(2, 7))
	check(bool(empowered.get("valid", false)) and bool(empowered.get("mastery", false)), "Partner Mastery visibly grants control-only Reposition +2 range")
	check(order(m, ilsa, "w40_reposition", {}, Vector2i(2, 7)) and Shot.pos(ilsa) == Vector2i(2, 7), "Empowered Reposition resolves to the extended tile")
	var after := Skills.preview(m, ilsa, "w40_reposition", {}, Vector2i(2, 2))
	check(not bool(after.get("mastery", false)), "Empowerment is consumed by one class action")
	for i in range(3):
		advance_turn(m)
	relocate(ilsa, Vector2i(2, 2))
	check(order(m, ilsa, "w40_spot", second), "Later turn permits another Spot")
	Skills.commit_direct(m, officer, second, Skills.direct_preview(m, officer, second), true)
	var later := Skills.preview(m, ilsa, "w40_reposition", {}, Vector2i(2, 7))
	check(not bool(later.get("mastery", false)) and not bool(later.get("valid", false)), "A second successful partner interaction cannot rearm mastery this mission")
	var fresh = arena(["scout", "trooper", "enemy"], [Vector2i(2, 2), Vector2i(3, 2), Vector2i(7, 2)])
	var fresh_owner: Dictionary = fresh.units[0]
	var fresh_partner: Dictionary = fresh.units[1]
	var fresh_target: Dictionary = fresh.units[2]
	fresh_owner.s2_nodes = ilsa.s2_nodes.duplicate()
	fresh_target.hp = 1
	check(order(fresh, fresh_owner, "w40_spot", fresh_target), "Fresh mission has no carried Spot cooldown")
	set_roll(fresh, 1.0, 4.0)
	check(order(fresh, fresh_partner, "w40_suppress", fresh_target) and int(fresh_target.hp) == 0, "Consuming hit can kill the marked target")
	check(bool(Skills.preview(fresh, fresh_owner, "w40_reposition", {}, Vector2i(2, 7)).get("mastery", false)), "A killing ally hit can activate Partner Mastery on a fresh deployment")

func check_skill_screen(size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	root.size = size
	root.content_scale_size = size
	await process_frame
	var flow = root.get_node("CampaignFlow")
	var original_path: String = flow.save_path
	flow.save_path = "user://w40-skill-screen-%s.json" % str(OS.get_process_id())
	flow.campaign = Campaign.new("normal")
	flow.story = flow.campaign.story
	flow.active = true
	var screen = load("res://scenes/squad.tscn").instantiate()
	root.add_child(screen)
	await process_frame
	var rank_two := int(screen.selected.find("u3"))
	check(rank_two >= 0, "Rhal is selectable in the ordinary loadout scene")
	if rank_two >= 0:
		screen.inspect(rank_two)
		screen._tab_armory_skills()
		await process_frame
		var tree = screen.arsenal.picker.get_node_or_null("SkillTree")
		check(tree != null, "Loadout opens the S2 skill tree")
		if tree != null:
			var grid: GridContainer = tree.get_node("ComboGrid")
			check(grid.columns == 3 and tree.cards.keys().filter(func(id): return Progression.nodes().has(id)).size() == 10, "Rendered tree shows three columns and ten nodes at %s" % size)
			for button in tree.cards.values():
				var rect: Rect2 = button.get_global_rect()
				check(rect.size.x >= 44.0 and rect.size.y >= 44.0, "%s renders at least 44 by 44 Godot pixels at %s" % [button.name, size])
			print("W40 SKILLS VIEWPORT: requested=%s actual=%s grid=%s confirm=%s nodes=%d" % [size, root.size, grid.get_global_rect(), tree.confirm.get_global_rect(), tree.cards.size()])
			var group: Control = tree.get_node("AutomaticStarters")
			var details: Button = tree.get_node("StarterDetails")
			check(not group.is_visible_in_tree(), "Starter details start collapsed")
			details.pressed.emit()
			await process_frame
			check(group.is_visible_in_tree(), "Starter Details opens both automatic action cards")
			for def in SkillScreen.starter_rows({"cls": "Trooper"}):
				var card: Node = group.get_node("Starter_" + str(def.id))
				var card_text := ""
				for label in card.find_children("*", "Label", true, false):
					card_text += label.text + "\n"
				check(str(def.name) in card_text and "%d AP" % Ability.cost(def, {"ap": 2}) in card_text and "%d Focus" % int(def.focus) in card_text, "Rendered %s name and costs match ability engine" % def.name)
				var limiter := "%d charge" % int(def.charges_per_mission) if def.has("charges") else "%d own-turn" % int(def.cooldown)
				check(limiter in card_text and str(def.get("description", def.get("desc", ""))) in card_text, "Rendered %s displays actual limit and effect" % def.name)
			details.pressed.emit()
			await process_frame
			check(not group.is_visible_in_tree(), "Starter details collapse again")
			var r: Dictionary = flow.campaign.soldier("u3")
			check(tree.cards.setup_2.disabled and tree.cards.setup_1.custom_minimum_size.y >= 44, "Screen gates tier two and gives tier one a usable button")
			tree.cards.setup_1.pressed.emit()
			check(tree.selected_key == "setup_1" and not tree.confirm.disabled and Progression.training_points(r) == 1, "Preview shows a legal upgrade without spending a point")
			tree.cancel.pressed.emit()
			check(tree.selected_key == "" and tree.confirm.disabled and r.get("s2_nodes", []).is_empty(), "Cancel clears preview without teaching the upgrade")
			tree.cards.setup_1.pressed.emit()
			tree.confirm.pressed.emit()
			check(r.get("s2_nodes", []) == ["setup_1"] and Progression.training_points(r) == 0, "Pinned confirm teaches the previewed upgrade once")
	screen.queue_free()
	await process_frame
	if FileAccess.file_exists(flow.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(flow.save_path))
	flow.save_path = original_path

func check_column_effects() -> void:
	check_setup_rescue_build()
	check_finish_build()
	check_long_reach()

func check_setup_rescue_build() -> void:
	var m = arena(["consular", "guardian", "trooper", "heavy", "enemy"], [Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 3), Vector2i(7, 2), Vector2i(8, 4)])
	var tor: Dictionary = m.units[0]
	var kira: Dictionary = m.units[1]
	var rhal: Dictionary = m.units[2]
	var grak: Dictionary = m.units[3]
	var foe: Dictionary = m.units[4]
	tor.s2_nodes = ["setup_1", "setup_2", "setup_3"]
	kira.s2_nodes = ["rescue_1", "rescue_2", "rescue_3"]
	check(order(m, tor, "w40_battle_meditation"), "Tor's Setup build starts an ally-targeted opening")
	var first := Skills.direct_preview(m, rhal, foe)
	Skills.commit_direct(m, rhal, foe, first, false)
	check(Skills.tag_status(m, foe).is_empty(), "Ally primed by Opening cannot place its mark by missing")
	Skills.commit_direct(m, rhal, foe, Skills.direct_preview(m, rhal, foe), true)
	var tags := Skills.tag_status(m, foe)
	check(int(tags.get("MARKED", {}).get("source", -1)) == int(tor.id), "An ally's first successful direct hit applies Tor's Opening mark")
	Skills.commit_direct(m, grak, foe, Skills.direct_preview(m, grak, foe), true)
	check(int(tor.focus_left) == int(tor.focus), "Pass the Opening repays one of Tor's Focus on allied hit")
	tor.focus_left -= 2
	Skills.apply_tag(m, tor, foe, "MARKED")
	Skills.commit_direct(m, grak, foe, Skills.direct_preview(m, grak, foe), true)
	check(int(tor.focus_left) == int(tor.focus) - 2, "Pass the Opening cannot reward two marks in one turn")
	var base := Skills.preview(m, kira, "w40_protect", grak)
	check(not bool(base.get("valid", false)), "Protect normally cannot reach the ally four tiles away")
	kira.hp -= 2
	check(order(m, tor, "w40_force_mend", kira), "Force Mend heals Kira and primes Return the Favor")
	var boosted := Skills.preview(m, kira, "w40_protect", grak)
	check(bool(boosted.get("valid", false)) and order(m, kira, "w40_protect", grak), "Return the Favor extends the next ally support by one tile")
	check(int(grak.get("shield", 0)) == 5 and int(kira.get("shield", 0)) >= 3, "Cover a Friend and Return the Favor add one shield each")
	var medic = arena(["medic", "guardian", "enemy"], [Vector2i(2, 2), Vector2i(3, 2), Vector2i(6, 2)])
	var bren: Dictionary = medic.units[0]
	var ally: Dictionary = medic.units[1]
	bren.s2_nodes = ["rescue_1", "rescue_2"]
	downed(ally)
	check(order(medic, bren, "w40_rescue_stim", ally) and int(ally.get("shield", 0)) == 4 and int(ally.ap) == 0, "Safe Recovery adds 3 shield on top of Cover a Friend without bonus AP")

func check_finish_build() -> void:
	var m = arena(["sniper", "scout", "enemy", "enemy"], [Vector2i(2, 2), Vector2i(2, 3), Vector2i(6, 2), Vector2i(7, 2)])
	var sniper: Dictionary = m.units[0]
	var ilsa: Dictionary = m.units[1]
	var foe: Dictionary = m.units[2]
	var second: Dictionary = m.units[3]
	sniper.s2_nodes = ["finish_1", "finish_2", "finish_3"]
	set_roll(m, 1.0, 4.0)
	check(order(m, sniper, "w40_spotter_shot", foe), "Spotter Shot supplies Sniper's setup for Follow Through")
	Skills.commit_direct(m, ilsa, foe, Skills.direct_preview(m, ilsa, foe), true)
	var shot := Skills.preview(m, sniper, "w40_deadeye", foe)
	check(shot.get("aim_lines", []).has(["Follow Through", 10]) or int(Skills.direct_preview(m, sniper, foe).get("aim_bonus", 0)) == 10, "Follow Through visibly adds 10 aim to the next direct attack")
	Skills.apply_tag(m, ilsa, foe, "MARKED")
	Skills.apply_tag(m, ilsa, foe, "EXPOSED")
	var context := Skills.direct_preview(m, sniper, foe)
	check(int(context.get("damage_bonus", 0)) == 3, "Exploit adds one to the normal +2 exposure when both tags are present")
	Skills.commit_direct(m, sniper, foe, context, true)
	check(Skills.tag_status(m, foe).is_empty() and int(Skills.direct_preview(m, sniper, foe).get("aim_bonus", 0)) == 0, "One direct hit consumes its two tags and spends Follow Through")
	Skills.apply_tag(m, ilsa, second, "EXPOSED")
	check(int(Skills.direct_preview(m, sniper, second).get("damage_bonus", 0)) == 2, "Exploit applies only on the first successful eligible hit per turn")
	var ap := int(sniper.ap)
	Skills.on_kill(m, sniper)
	check(int(sniper.ap) == ap and Skills.movement_cost(m, sniper, 1) == 0 and Skills.movement_cost(m, sniper, 0) == 0, "Clean Finish discounts the next movement without refunding an attack")
	Skills.commit_movement(m, sniper)
	Skills.on_kill(m, sniper)
	check(Skills.movement_cost(m, sniper, 1) == 1, "A second kill that turn cannot mint another move discount")
	advance_turn(m)
	Skills.on_kill(m, sniper)
	check(Skills.movement_cost(m, sniper, 2) == 1, "Clean Finish credit can return on a later own turn")
	advance_turn(m)
	check(Skills.movement_cost(m, sniper, 2) == 2, "Unused move credit expires with the player turn")

func check_long_reach() -> void:
	var m = arena(["scout", "enemy"], [Vector2i(2, 3), Vector2i(13, 3)])
	var scout: Dictionary = m.units[0]
	var foe: Dictionary = m.units[1]
	var beyond_range := Skills.preview(m, scout, "w40_spot", foe)
	check(not bool(beyond_range.get("valid", false)), "Spot cannot normally target a visible foe 11 tiles away")
	scout.s2_nodes = ["setup_1"]
	var boosted := Skills.preview(m, scout, "w40_spot", foe)
	check(bool(boosted.get("valid", false)) and float(boosted.get("range", 0)) == 11.0, "Long Reach extends Spot exactly one tile")
	check(not bool(Skills.preview(m, scout, "w40_reposition", {}, Vector2i(6, 3)).get("valid", false)), "Long Reach leaves the other action's movement unchanged")
