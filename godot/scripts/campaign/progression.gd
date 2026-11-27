extends RefCounted
const Data = preload("res://scripts/campaign/data.gd")
const Classes = preload("res://scripts/class_registry.gd")
const OPENING_ALTS = {"guardian":"saberThrow", "knight":"strike", "duelist":"guard", "sage":"guard", "consular":"forceHeal", "sentinel":"pull", "wayseeker":"beastCalm", "trooper":"hunker", "heavy":"hunker", "sniper":"hunker", "scout":"deadeye", "medic":"shieldDrone", "tech":"mark", "droid":"hunker", "officer":"mark"}
const TITLES = ["", "Recruit", "Private", "Corporal", "Sergeant", "Lieutenant", "Captain", "Commander", "Veteran Commander", "Elite Commander", "Legend"]
# S2 is progression currency. Never spend tactical AP or Focus here.
const NODE_DATA = {
	"setup_1": {"name":"Long Reach", "column":"Setup", "tier":1, "rank":2, "description":"+1 range or movement to your setup action."},
	"finish_1": {"name":"Exploit", "column":"Finish", "tier":1, "rank":2, "description":"Your first successful hit each turn against Marked or Exposed deals +1 damage. Does not consume a second tag."},
	"rescue_1": {"name":"Cover a Friend", "column":"Rescue", "tier":1, "rank":2, "description":"Your first heal or shield given to an ally each turn adds 1 shield. Without a support action, applies to your basic medkit."},
	"setup_2": {"name":"Opening", "column":"Setup", "tier":2, "rank":3, "requires":"setup_1", "description":"Your first successful setup each turn also Marks its enemy. An ally-targeted setup instead makes that ally's next direct hit Mark its enemy."},
	"finish_2": {"name":"Clean Finish", "column":"Finish", "tier":2, "rank":3, "requires":"finish_1", "description":"Your first kill each turn makes your next movement cost 1 fewer AP, minimum 0. Expires this turn; never refunds an attack."},
	"rescue_2": {"name":"Safe Recovery", "column":"Rescue", "tier":2, "rank":3, "requires":"rescue_1", "description":"Reviving an ally gives it 3 shield. Without a revive action, gain 2 shield after using a medkit."},
	"setup_3": {"name":"Pass the Opening", "column":"Setup", "tier":3, "rank":5, "requires":"setup_2", "description":"After a different ally consumes your mark with a successful hit, restore 1 Focus if Jedi, otherwise gain 2 shield. Once per turn; misses give nothing."},
	"finish_3": {"name":"Follow Through", "column":"Finish", "tier":3, "rank":5, "requires":"finish_2", "description":"After a different ally consumes your setup tag with a successful hit, your next direct attack this turn gains +10 aim. Once per turn; no extra attack."},
	"rescue_3": {"name":"Return the Favor", "column":"Rescue", "tier":3, "rank":5, "requires":"rescue_2", "description":"The first time an ally heals or shields you each turn, your next ally-targeted support has +1 range and +1 heal or shield. No cooldown reset or charge refund."},
	"partner_mastery": {"name":"Partner Mastery", "column":"Partner", "tier":4, "rank":7, "description":"Once per mission, after a different ally consumes your mark or exposure with a successful hit, empower your next class action: +2 damage, heal or shield; control-only actions get +2 range."}
}

static func nodes() -> Dictionary:
	return NODE_DATA.duplicate(true)

static func migrate(r: Dictionary) -> void:
	if int(r.get("s2_version", 0)) >= 2: return
	var previous: Array = r.get("picks", []).duplicate()
	# Version one moved rank picks into retention arrays. Restore them once so
	# replacing a rank choice also removes the old power.
	if int(r.get("s2_version", 0)) == 1:
		if previous.is_empty(): previous = r.get("s2_legacy_picks", []).duplicate()
		if str(r.get("spec", "")) == "": r.spec = str(r.get("s2_legacy_spec", ""))
	var learned: Array = r.get("s2_nodes", []).duplicate()
	var retained: Array = r.get("extra_picks", []).duplicate()
	var original := []
	for id in previous:
		if NODE_DATA.has(str(id)):
			if id not in learned: learned.append(id)
		else:
			if id not in original: original.append(id)
			retained.erase(id)
	# Rank-one's old pick was automatic value, not an extra earned training point.
	# Keep its power, refund the subsequent legacy selections; don't mint points on reload.
	r.s2_legacy_picks = original.duplicate()
	r.s2_legacy_spec = str(r.get("spec", ""))
	r.s2_credit = int(r.get("s2_credit", 0)) if int(r.get("s2_version", 0)) == 1 else maxi(0, original.size() - 1 - maxi(0, int(r.get("rank", 1)) - 1))
	r.s2_nodes = learned
	r.extra_picks = retained
	# S2 upgrades supplement the rank tree; migration must retain its selections.
	r.picks = original
	r.s2_version = 2
	r.pick = _pending_rank(r)

static func effective_picks(r: Dictionary) -> Array:
	migrate(r)
	var retained := []
	# A prepaid legacy retrain can clear the old arrays after migration.
	for id in r.get("s2_legacy_picks", []) + r.get("picks", []) + r.get("extra_picks", []):
		if id not in retained: retained.append(id)
	return retained

static func training_points(r: Dictionary) -> int:
	migrate(r)
	return maxi(0, int(r.get("rank", 1)) - 1 + int(r.get("s2_credit", 0)) - r.s2_nodes.size())

static func can_learn(r: Dictionary, id: String) -> String:
	migrate(r)
	if not NODE_DATA.has(id): return "Unknown upgrade"
	if bool(r.get("in_combat", false)): return "Between missions only"
	if id in r.s2_nodes: return "Learned"
	var node: Dictionary = NODE_DATA[id]
	if int(r.get("rank", 1)) < int(node.rank): return "Reach rank %d" % int(node.rank)
	var required := str(node.get("requires", ""))
	if required != "" and required not in r.s2_nodes: return "Learn " + str(NODE_DATA[required].name)
	if id == "partner_mastery" and not r.s2_nodes.any(func(key): return key in ["setup_3", "finish_3", "rescue_3"]): return "Learn any Tier 3 upgrade"
	if training_points(r) < 1: return "Need 1 training point"
	return ""

static func learn(r: Dictionary, id: String) -> bool:
	if can_learn(r, id) != "": return false
	r.s2_nodes.append(id)
	r.s2_training_started = true
	r.pick = pending_rank(r)
	return true

static func respec_blocker(r: Dictionary, campaign = null, in_combat: bool = false) -> String:
	migrate(r)
	var state: Dictionary = campaign.state if campaign != null else {}
	if in_combat or bool(r.get("in_combat", false)) or bool(state.get("in_combat", false)) or state.get("flow_stage") == "battle":
		return "Respec is only available between missions"
	if r.s2_nodes.is_empty(): return "No S2 upgrades to refund"
	if int(r.get("rank", 1)) <= 3: return ""
	if campaign == null or not campaign.can_afford({"credits":30}): return "Need 30 Cr and 1 campaign day"
	if campaign.sith.project_status().defeated: return "Campaign ended. A campaign day cannot advance."
	return ""

static func respec(r: Dictionary, campaign = null, in_combat: bool = false) -> Dictionary:
	var reason := respec_blocker(r, campaign, in_combat)
	if reason != "": return {"ok":false, "reason":reason, "credits":0, "days":0}
	var paid := int(r.get("rank", 1)) > 3
	if paid: campaign.spend({"credits":30})
	r.s2_nodes = []
	# Refunding upgrades does not reopen the old extra-ability purchase path.
	r.s2_training_started = true
	r.pick = pending_rank(r)
	if paid: campaign.advance_days(1)
	return {"ok":true, "reason":"Training points refunded", "credits":30 if paid else 0, "days":1 if paid else 0}

static func is_jedi(r: Dictionary) -> bool:
	return Classes.side(str(r.get("cls", ""))) == "jedi" or bool(Data.get_table("core", "CLASS").get(str(r.get("cls", "")), {}).get("jedi", false))

static func skill_rank(r: Dictionary) -> int:
	return int(r.get("rank", 1))

static func promote(r: Dictionary, roster: Array = [], campaign = null) -> bool:
	var before := int(r.get("rank", 1))
	var side_name := "jedi" if is_jedi(r) else "soldier"
	var ranks := Classes.ranks(side_name)
	while int(r.get("rank", 1)) < ranks.size() and int(r.get("xp", 0)) >= int(ranks[int(r.rank)].xp):
		if side_name == "jedi" and int(r.rank) == 7 and roster.any(func(other): return other != r and str(other.get("status", "")) == "active" and is_jedi(other) and int(other.get("rank", 1)) >= 8): break
		var previous := int(r.rank)
		r.rank = int(r.rank) + 1
		r.title = str(Classes.rank_data(side_name, int(r.rank)).get("title", r.get("title", "")))
		r.tier = str(Classes.rank_data(side_name, int(r.rank)).get("tier", r.title))
		if campaign != null: campaign.rank_advanced(r, previous, int(r.rank))
	r.pick = pending_rank(r)
	return int(r.rank) > before

static func tree_options(r: Dictionary, rank: int) -> Array:
	var tree: Dictionary = Classes.legacy_tree(str(r.get("cls", "")))
	if tree.is_empty(): return []
	if rank == 1:
		var opening: Array = tree.get("trunk", {}).get("1", []).duplicate()
		var alternate: String = OPENING_ALTS.get(Classes.class_id(str(r.get("cls", ""))), "")
		if alternate != "" and alternate not in opening: opening.append(alternate)
		return opening
	if rank == 2: return tree.get("trunk", {}).get("2", [])
	if rank == 3:
		var out := []
		for spec in tree.get("specs", {}).values(): out.append(spec.sig)
		return out
	return tree.get("specs", {}).get(str(r.get("spec", "")), {}).get(str(rank), [])

static func pending_rank(r: Dictionary) -> int:
	migrate(r)
	return _pending_rank(r)

static func _pending_rank(r: Dictionary) -> int:
	# Automatic starters and optional S2 points do not start a legacy rank tree.
	if r.get("picks", []).is_empty() and not bool(r.get("rank_retraining", false)): return 0
	return _next_rank_choice(r)

static func _next_rank_choice(r: Dictionary) -> int:
	var rank: int = r.get("picks", []).size() + 1
	return rank if rank <= skill_rank(r) and not tree_options(r, rank).is_empty() else 0

static func choose(r: Dictionary, pick: String) -> bool:
	migrate(r)
	if NODE_DATA.has(pick): return learn(r, pick)
	# Explicit legacy choices can start a tree without making S2 points mandatory.
	var rank := _next_rank_choice(r)
	if rank == 0 or not tree_options(r, rank).has(pick): return false
	if not r.has("picks"): r.picks = []
	r.picks.append(pick)
	r.erase("rank_retraining")
	if rank == 3:
		var specs: Dictionary = Classes.legacy_tree(str(r.cls)).get("specs", {})
		for key in specs:
			if str(specs[key].sig) == pick: r.spec = key
	r.pick = pending_rank(r)
	return true

static func set_choice(r: Dictionary, rank: int, pick: String, allow_respec: bool = false) -> bool:
	migrate(r)
	if NODE_DATA.has(pick): return rank == int(NODE_DATA[pick].rank) and learn(r, pick)
	if rank <= r.get("picks", []).size() and bool(r.get("skill_picks_locked", false)): return false
	if rank < 1 or rank > skill_rank(r) or pick not in tree_options(r, rank): return false
	var index := rank - 1
	var picks: Array = r.get("picks", [])
	if index > picks.size(): return false
	if index < picks.size():
		if not allow_respec: return false
		var replaced: String = str(picks[index])
		# Editable rank picks must not retain the replaced power in migration archives.
		if replaced != pick:
			for key in ["s2_legacy_picks", "extra_picks"]:
				if r.has(key): r[key] = r[key].filter(func(id): return str(id) != replaced)
		picks[index] = pick
	else: picks.append(pick)
	r.picks = picks
	r.erase("rank_retraining")
	if rank == 3:
		var specs: Dictionary = Classes.legacy_tree(str(r.cls)).get("specs", {})
		for key in specs:
			if str(specs[key].sig) == pick: r.spec = key; break
	r.pick = pending_rank(r)
	return true

static func battle_stats(r: Dictionary) -> Dictionary:
	migrate(r)
	var base: Dictionary = Classes.class_data(str(r.get("cls", ""))).get("base_stats", Data.get_table("core", "CLASS").get(str(r.get("cls", "")), {})).duplicate(true)
	if base.is_empty(): return {}
	for rank in range(2, int(r.get("rank", 1)) + 1):
		var gain: Dictionary = Data.get_table("core", "RANK_GAIN").get(str(rank), {})
		for key in ["hp", "aim", "will"]: base[key] = int(base.get(key, 0)) + int(gain.get(key, 0))
		var special: Dictionary = gain.get("jedi" if is_jedi(r) else "troop", {})
		for key in special:
			if base.has(key): base[key] = int(base[key]) + int(special[key])
	if is_jedi(r) and int(r.get("rank", 1)) >= 5:
		base.hp = int(base.get("hp", 0)) + 2
		base.aim = int(base.get("aim", 0)) + 10
		base.maxF = int(base.get("maxF", 0)) + 2
	for pick in effective_picks(r):
		var perk: Dictionary = Data.get_table("temple", "PERKS").get(str(pick), {})
		_add_mod(base, perk.get("mod", {}))
	return base

static func _add_mod(stats: Dictionary, mod: Dictionary) -> void:
	for key in mod:
		if key == "dmg":
			stats.dmg = [int(stats.dmg[0]) + int(mod[key]), int(stats.dmg[1]) + int(mod[key])]
		elif key == "dmgHi": stats.dmg[1] = int(stats.dmg[1]) + int(mod[key])
		else: stats[key] = int(stats.get(key, 0)) + int(mod[key])

static func battle_abilities(r: Dictionary) -> Array:
	migrate(r)
	## Merge this into the tactical kit at spawn; passive picks are handled by battle_stats.
	var catalog: Dictionary = Classes.ability_catalog()
	var out: Array = Classes.class_data(str(r.get("cls", ""))).get("starter_kit", []).duplicate()
	for pick in effective_picks(r):
		if catalog.has(pick) and not bool(catalog[pick].get("passive", false)) and pick not in out: out.append(pick)
	for pick in r.get("cross_picks", []):
		if catalog.has(pick) and not bool(catalog[pick].get("passive", false)) and pick not in out: out.append(pick)
	if str(r.get("taught_ability", "")) != "" and catalog.has(str(r.taught_ability)) and str(r.taught_ability) not in out: out.append(str(r.taught_ability))
	for legacy in r.get("legacies", []):
		if catalog.has(str(legacy.get("ability", ""))) and str(legacy.ability) not in out: out.append(str(legacy.ability))
	return out

static func apply_to_battle_unit(unit: Dictionary, roster_row: Dictionary) -> void:
	# BACKUP bridge calls once after its final rank-one kit/Focus override.
	migrate(roster_row)
	unit.s2_nodes = roster_row.s2_nodes.duplicate()
	# Legacy class kits for newly playable classes may be empty. Ordinary
	# attacks belong to deployment; class starters are merged below.
	var attack := "strike" if is_jedi(roster_row) else "shoot"
	if attack not in unit.kit: unit.kit.append(attack)
	var catalog := Classes.ability_catalog()
	for ability in battle_abilities(roster_row):
		if ability not in unit.get("kit", []): unit.kit.append(ability)
	for ability in effective_picks(roster_row):
		if bool(catalog.get(str(ability), {}).get("passive", false)) and ability not in unit.get("passives", []): unit.passives.append(ability)
	if is_jedi(roster_row): unit.focus_left = int(unit.get("focus", 0))

static func cross_options(r: Dictionary) -> Array:
	var out := []
	var primary: Dictionary = Classes.class_data(str(r.get("cls", "")))
	var known: Array = primary.get("kit", []) + primary.get("bonus_kit", []) + effective_picks(r) + r.get("cross_picks", [])
	for path_name in r.get("classes", []):
		if Classes.class_id(str(path_name)) == Classes.class_id(str(r.get("cls", ""))): continue
		var row := Classes.class_data(str(path_name))
		for id in row.get("abilities", {}):
			var def: Dictionary = row.get("abilities", {}).get(id, {})
			if def.is_empty() or int(def.get("rank", 1)) > mini(int(r.get("rank", 1)), Classes.ability_cap(r, str(path_name))) or bool(def.get("capstone", false)): continue
			if id not in known and id not in out: out.append(id)
	return out

static func choose_cross(r: Dictionary, id: String) -> bool:
	if id not in cross_options(r): return false
	r.cross_picks.append(id)
	return true
