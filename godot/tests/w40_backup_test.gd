extends SceneTree
## W40 engine acceptance. Browser/HUD/LOADOUT proof is separately required.
const Mission = preload("res://scripts/combat_mission.gd")
const Backup = preload("res://scripts/w40_backup.gd")
const Shot = preload("res://scripts/shot.gd")
const Round = preload("res://scripts/combat_round.gd")
const Settings = preload("res://scripts/settings.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
const Roster = preload("res://scripts/campaign/strat_roster.gd")
const Gear = preload("res://scripts/campaign/gear.gd")
const BasicGear = preload("res://scripts/campaign/w40_basic_gear.gd")
const Battle = preload("res://scripts/campaign/battle_bridge.gd")
var checks := 0
var failures := 0

class QuietMission extends "res://scripts/combat_mission.gd":
	# Exercise the real turn lifecycle without unrelated AI moving this rules fixture.
	func enemy_actor(_enemy: Dictionary, _fired: Dictionary) -> void:
		pass

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W40 BACKUP: " + message)

func arena(seed_value: int = 1, kinds: Array = ["soldier", "soldier", "soldier", "officer"]) -> RefCounted:
	var m := QuietMission.new(seed_value)
	m.units.clear()
	m.next_id = 0
	m.modern = false
	m.spec.turn_limit = 1000
	m.spec.reinforcement.announce_turn = 900
	m.spec.reinforcement.drop_turn = 901
	for y in range(1, int(m.spec.height) - 1):
		for x in range(1, int(m.spec.width) - 1): m.set_tile(Vector2i(x, y), "_")
	for i in kinds.size():
		m._spawn(str(kinds[i]), 2, 2 + i * 2, -1)
		m.units.back().w40_deployed = true
		m.units.back().name = "Roster %d" % i
	m._spawn("trooper", 6, 2, 0)
	var enemy: Dictionary = m.units.back()
	enemy.name = "Target"
	enemy.hp = 10000; enemy.max_hp = 10000
	enemy.awake = true; enemy.spotted = true
	enemy.armor = 0; enemy.defense = 0; enemy.hunkered = true
	m.setup_combat()
	for u in m.units:
		u.hp = 10000; u.max_hp = 10000
		u.aim = 1000; u.crit = 0; u.damage = [5, 5]
		u.range = 20; u.passives = []; u.overwatch = false
		if u.has("ammo"): u.ammo = 20; u.clip = 20
	m.action_events.clear()
	m.log_lines.clear()
	return m

func attacks(m: RefCounted) -> Array:
	return m.action_events.filter(func(event: Dictionary) -> bool: return str(event.get("kind", "")) == "attack")

func target(m: RefCounted) -> Dictionary:
	return m.units.back()

func state(m: RefCounted) -> Dictionary:
	return m.w40_backup_state()

func arm(m: RefCounted, helper: int = 1, mode: String = "shoot") -> Dictionary:
	return m.w40_arm_backup(int(state(m).caller_id), helper, mode, int(target(m).id))

func next_turn(m: RefCounted, synchronous: bool = false) -> void:
	if synchronous: m.end_turn()
	else:
		Round.begin(m)
		Round.finish(m)

func run() -> void:
	Settings.difficulty = "normal"
	rotation()
	selection_and_cancel()
	commit_revalidation()
	shot_resolution()
	bonus_mode()
	deferred_resolution()
	accounting_and_pending()
	getter_and_turn_parity()
	gear()
	await animated_presentation()
	print("W40 BACKUP TEST RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func rotation() -> void:
	var m := arena(1, ["soldier", "guardian", "medic", "officer"])
	for cycle_turn in range(1, 10):
		var expected := (cycle_turn - 1) % 4
		check(int(state(m).caller_id) == expected and int(state(m).turn) == cycle_turn, "mixed roster stable caller through two full cycles, turn %d" % cycle_turn)
		if expected == 1:
			check(not bool(state(m).available) and str(state(m).reason) == "No ordinary shooting action; alternate backup trigger requires a product decision", "melee-only Jedi stays scheduled with exact unresolved-trigger reason")
		else:
			check(not bool(state(m).used) and not bool(state(m).armed), "unspent call does not accumulate")
		var before_turn: int = m.turn
		next_turn(m, cycle_turn % 2 == 0)
		check(int(m.turn) == before_turn + 1, "live/synchronous player-turn increment exactly once")
		var caller: int = state(m).caller_id
		Round.finish(m)
		check(int(m.turn) == before_turn + 1 and int(state(m).caller_id) == caller, "duplicate finish cannot advance turn or caller")
	m = arena(2, ["soldier", "guardian", "medic", "soldier", "soldier", "soldier", "soldier", "soldier"])
	m.units[1].hp = 0; m.units[1].status = "dead"
	m.units[2].status = "down"
	m.units[3].status = "captured"
	m.units[4].vip = true
	m.units[5].summoned = true
	m.units[6].controllable = false
	for expected in [7, 0, 7, 0]:
		next_turn(m)
		check(int(state(m).caller_id) == expected, "boundary skips dead/down/captured/VIP/summon/uncontrolled roster entries")
	m = arena(3, ["soldier"])
	for i in 4:
		check(int(state(m).caller_id) == 0 and not bool(state(m).used), "one-member caller persists each new turn")
		check(not bool(m.w40_arm_backup(0, 0, "shoot").ok), "one-member squad cannot back itself")
		next_turn(m)
	m = arena(4, [])
	check(int(state(m).caller_id) == -1 and not bool(state(m).available), "empty squad shows no caller")
	m = arena(5, ["soldier", "soldier"])
	m.units[0].hp = 0; m.units[0].status = "dead"
	m.units[1].hp = 0; m.units[1].status = "down"
	# All-excluded boundary is a rules transition; ordinary mission lifecycle correctly ends a dead squad.
	m.turn += 1
	Backup.begin_turn(m)
	check(int(state(m).caller_id) == -1, "no remaining eligible roster entry shows none")
	m = arena()
	var scheduled := int(state(m).caller_id)
	m.units[scheduled].ammo = 0
	check(int(state(m).caller_id) == scheduled and not bool(state(m).available) and str(state(m).reason) != "", "ammo change disables scheduled caller without reroll")
	m.units[scheduled].ammo = 20
	m.units[scheduled].x = 20
	check(int(state(m).caller_id) == scheduled, "movement and range cannot reroll caller")
	m.units[scheduled].x = 2
	for y in range(1, int(m.spec.height) - 1): m.set_tile(Vector2i(4, y), "#")
	m.w40_backup_helpers(1, int(target(m).id))
	check(int(state(m).caller_id) == scheduled, "LoS and inspecting a different selected unit cannot reroll caller")
	m = arena()
	m.units[0].hp = 0
	check(int(state(m).caller_id) == 0 and not bool(state(m).available), "death during current turn never substitutes a caller")
	next_turn(m)
	check(int(state(m).caller_id) == 1, "dead current caller skipped only at next boundary")
	# Campaign order is the deployed squad order, not units array order or class/focus filter.
	m = arena(7, ["soldier", "guardian", "officer"])
	for i in 3: m.units[i].rid = "r%d" % i
	m.w40_backup_data = {}
	Backup.setup(m, {"pending_mission":{"squad":["r2", "r1", "r0"]}})
	for expected in [2, 1, 0, 2, 1, 0]:
		check(int(state(m).caller_id) == expected, "campaign deployed order preserved")
		next_turn(m)
	m = arena()
	m._spawn("soldier", 3, 8, -1)
	m.units.back().summoned = true
	m.units.back().w40_deployed = true
	Backup.setup(m)
	for expected in [0, 1, 2, 3, 0]:
		check(int(state(m).caller_id) == expected, "mid-mission spawn/activation cannot insert a caller or reroll rotation")
		next_turn(m)

func selection_and_cancel() -> void:
	var m := arena()
	var caller: Dictionary = m.units[0]
	var helper: Dictionary = m.units[2]
	var ammo := int(helper.ammo)
	var helper_ap := int(helper.ap)
	var caller_ap := int(caller.ap)
	check(not bool(m.w40_arm_backup(1, 2, "shoot").ok), "wrong caller cannot arm")
	check(not bool(m.w40_arm_backup(0, 0, "shoot").ok), "caller cannot select self")
	check(not bool(m.w40_arm_backup(0, 9999, "shoot").ok), "missing helper cannot arm")
	check(not bool(m.w40_arm_backup(0, int(target(m).id), "shoot").ok), "enemy cannot help")
	check(not bool(m.w40_arm_backup(0, 1, "unknown").ok), "unknown mode cannot arm")
	check(not bool(m.w40_arm_backup(0, 1, "damage_boost").ok), "support mode limited by data-defined helper class")
	check(not bool(state(m).armed) and int(state(m).helper_id) == -1, "no implicit helper selection")
	var choices: Array = m.w40_backup_helpers(0, int(target(m).id))
	check(choices.size() == 3 and int(choices[1].helper_id) == 2 and not choices[1].modes.is_empty(), "picker exposes IDs/names and modes for explicit non-default choice")
	check(bool(arm(m, 2).ok) and int(state(m).helper_id) == 2 and bool(state(m).armed), "explicit non-default helper arms")
	check(int(helper.ammo) == ammo and int(helper.ap) == helper_ap and int(caller.ap) == caller_ap, "arming costs no AP/ammo")
	check(bool(m.w40_cancel_backup(0).ok) and not bool(state(m).armed) and not bool(state(m).used), "cancel clears selection without spending call")
	check(int(helper.ammo) == ammo and int(helper.ap) == helper_ap and int(caller.ap) == caller_ap, "cancel costs no AP/ammo")
	check(not bool(m.w40_cancel_backup(1).ok), "wrong caller cannot cancel")
	check(bool(arm(m, 2).ok), "movement fixture arms")
	check(m.move(0, Vector2i(3, 2)) and bool(state(m).armed) and not bool(state(m).used) and int(state(m).caller_id) == 0, "ordinary movement leaves armed call and scheduled caller unchanged")
	check(m.shot(0, int(target(m).id)) and bool(state(m).used), "caller can shoot normally after moving")
	m.units[0].ap = 2
	check(m.move(0, Vector2i(3, 3)) and bool(state(m).used) and not bool(arm(m, 1).ok), "movement after use cannot refresh the call")
	for invalid in ["dead", "down", "captured", "stunned", "disarmed", "ammo", "range", "no_shoot", "vip", "summoned"]:
		m = arena()
		helper = m.units[1]
		match invalid:
			"dead": helper.hp = 0; helper.status = "dead"
			"down", "captured": helper.status = invalid
			"stunned", "disarmed", "vip", "summoned": helper[invalid] = true
			"ammo": helper.ammo = 0
			"range": helper.range = 1
			"no_shoot": helper.kit.erase("shoot")
		var response := arm(m)
		check(not bool(response.ok) and str(response.reason) != "" and not bool(state(m).armed), "invalid helper rejected with reason: " + invalid)
	m = arena()
	m.units[1].ap = 0
	check(bool(arm(m).ok), "helper with zero AP may provide free backup")
	m = arena()
	m.units[1].x = 7; m.units[1].y = 5
	for x in range(1, int(m.spec.width) - 1): m.set_tile(Vector2i(x, 4), "#")
	check(not bool(arm(m).ok), "helper blocked line of sight cannot arm")
	m = arena()
	m.units[1].x = 6; m.units[1].y = 4
	m.units[2].x = 7; m.units[2].y = 4; m.units[2].passives = ["spotter"]
	for y in range(1, int(m.spec.height) - 1): m.set_tile(Vector2i(4, y), "#")
	check(bool(Shot.calculate(m, m.units[0], target(m)).los) and not bool(arm(m).ok), "spotter sight cannot replace caller's own LoS")

func commit_revalidation() -> void:
	for invalid in ["ammo", "range", "los", "dead", "captured", "disarmed"]:
		var m := arena()
		check(bool(arm(m).ok), "revalidation fixture arms: " + invalid)
		var helper: Dictionary = m.units[1]
		var before_ap := int(helper.ap)
		match invalid:
			"ammo": helper.ammo = 0
			"range": helper.range = 1
			"los":
				helper.x = 7; helper.y = 5
				for x in range(1, int(m.spec.width) - 1): m.set_tile(Vector2i(x, 4), "#")
			"dead": helper.hp = 0
			"captured": helper.status = "captured"
			"disarmed": helper.disarmed = true
		var rounds := int(helper.ammo)
		check(m.shot(0, int(target(m).id)), "ordinary caller shot still resolves: " + invalid)
		check(attacks(m).size() == 1 and int(helper.ammo) == rounds and int(helper.ap) == before_ap, "commit rechecks helper and cannot fire invalid followup: " + invalid)
		check(bool(state(m).used), "ordinary shot consumes armed slot once even when helper became invalid")
	var m := arena()
	check(bool(arm(m).ok), "caller LoS recheck arms")
	m.units[1].x = 6; m.units[1].y = 4
	m.units[2].x = 7; m.units[2].y = 4; m.units[2].passives = ["spotter"]
	for y in range(1, int(m.spec.height) - 1): m.set_tile(Vector2i(4, y), "#")
	check(m.shot(0, int(target(m).id)) and attacks(m).size() == 1, "caller LoS rechecked even when ordinary shot allowed via spotter")
	m = arena()
	check(bool(arm(m).ok), "invalid ordinary shot fixture arms")
	m.units[0].ammo = 0
	check(not m.shot(0, int(target(m).id)) and bool(state(m).armed) and not bool(state(m).used), "rejected ordinary shot does not consume call")

func shot_resolution() -> void:
	var misses := 0
	for seed_value in range(1, 101):
		var m := arena(seed_value)
		var caller: Dictionary = m.units[0]
		var helper: Dictionary = m.units[2]
		caller.aim = -1000; helper.aim = -1000; helper.ap = seed_value % 3
		var helper_ap := int(helper.ap)
		var helper_ammo := int(helper.ammo)
		var caller_ammo := int(caller.ammo)
		check(bool(arm(m, 2).ok), "seed %d explicit helper arms" % seed_value)
		check(m.shot(0, int(target(m).id)), "seed %d direct shot resolves" % seed_value)
		var events := attacks(m)
		check(events.size() == 2, "seed %d exactly caller and helper attack events" % seed_value)
		if events.size() != 2: continue
		check(int(events[0].actor) == 0 and int(events[1].actor) == 2 and int(events[0].target) == int(events[1].target), "seed %d caller before explicitly chosen helper at same enemy" % seed_value)
		check(str(events[1].outcome) in ["hits", "crits"] and int(events[1].damage) > 0, "seed %d actual backup path always hits, never graze/miss/deflect" % seed_value)
		if str(events[0].outcome) == "misses": misses += 1
		check(int(caller.ap) == 0 and int(caller.ammo) == caller_ammo - 1 and int(helper.ap) == helper_ap and int(helper.ammo) == helper_ammo - 1, "seed %d ordinary caller cost, zero helper AP, one helper round" % seed_value)
		check(bool(state(m).used) and not bool(state(m).armed), "seed %d backup slot consumed exactly once" % seed_value)
		check(not bool(arm(m, 1).ok) and not m.shot(0, int(target(m).id)), "repeated clicks cannot arm/fire exhausted caller")
		var hp := int(target(m).hp)
		caller.ap = 2
		m.shot(0, int(target(m).id))
		check(attacks(m).size() == 3 and int(helper.ammo) == helper_ammo - 1 and int(target(m).hp) <= hp, "extra caller action never earns a second helper shot")
	check(misses >= 50, "seed variation includes many real caller misses that still trigger guaranteed helper hits")
	var m := arena(1)
	var original_state := state(m).duplicate(true)
	check(bool(arm(m).ok), "reaction fixture arms")
	m.resolving_reaction = true
	m._apply_attack(m.units[0], target(m), Shot.calculate(m, m.units[0], target(m)), "shoot")
	m.resolving_reaction = false
	check(attacks(m).size() == 1 and bool(state(m).armed) and not bool(state(m).used), "overwatch/reaction does not trigger armed backup")
	check(int(state(m).caller_id) == int(original_state.caller_id), "reaction cannot advance caller")
	m = arena(1)
	var doomed: Dictionary = target(m)
	doomed.hp = 1
	check(bool(arm(m).ok), "kill fixture arms")
	m._spawn("trooper", 7, 2, 0)
	var spare: Dictionary = m.units.back()
	spare.awake = true; spare.spotted = true
	var spare_hp := int(spare.hp)
	var helper_ammo := int(m.units[1].ammo)
	m.shot(0, int(doomed.id))
	check(int(doomed.hp) <= 0 and attacks(m).size() == 1 and int(m.units[1].ammo) == helper_ammo and int(spare.hp) == spare_hp, "caller kill gives no helper damage/ammo event and cannot redirect to another legal enemy")
	m = arena(17)
	target(m).armor = 4
	m.units[0].aim = -1000
	check(bool(arm(m).ok), "armor fixture arms")
	m.shot(0, int(target(m).id))
	var events := attacks(m)
	if events.size() == 2 and str(events[0].outcome) == "misses":
		check(int(events[1].damage) == 1 and int(target(m).armor) == 3, "guaranteed hit preserves weapon damage, armor and ordinary shred")
	else: check(false, "armor seed must contain a caller miss")
	m = arena(8, ["guardian"])
	var defender: Dictionary = m.units[0]
	var enemy: Dictionary = target(m)
	defender.guard = true; defender.guard_deflect = 100; defender.armor = 4
	m._apply_attack(enemy, defender, {"hit":0,"crit":0,"w40_guaranteed_hit":true,"w40_followup":true}, "shoot")
	check(str(attacks(m).back().outcome) == "hits" and int(attacks(m).back().damage) == 1, "explicit guarantee flag bypasses zero displayed odds and 100% deflection while preserving armor")
	m._apply_attack(enemy, defender, {"hit":100,"crit":0}, "shoot")
	check(str(attacks(m).back().outcome) == "is deflected by" and int(attacks(m).back().damage) == 0, "ordinary resolution still obeys deflection without guarantee flag")

func bonus_mode() -> void:
	var m := arena(1)
	var baseline := arena(1)
	var helper: Dictionary = m.units[3]
	helper.ammo = 0; helper.ap = 0
	var rows: Array = m.w40_backup_helpers(0, int(target(m).id))
	var officer: Dictionary = rows.filter(func(row: Dictionary) -> bool: return int(row.helper_id) == 3)[0]
	check(officer.modes.any(func(mode: Dictionary) -> bool: return str(mode.mode) == "damage_boost" and bool(mode.enabled) and int(mode.damage_bonus) == 1), "data-driven Officer bonus mode explicitly lists +1 damage")
	check(bool(arm(m, 3, "damage_boost").ok), "support bonus does not require shooting ammo/AP")
	baseline.shot(0, int(target(baseline).id))
	m.shot(0, int(target(m).id))
	check(attacks(m).size() == 1 and int(attacks(m)[0].damage) == int(attacks(baseline)[0].damage) + 1, "support grants +1 damage once instead of an extra shot")
	check(int(helper.ammo) == 0 and int(helper.ap) == 0 and bool(state(m).used), "support costs no helper AP/ammo and consumes slot")
	m.units[0].ap = 2; baseline.units[0].ap = 2
	m.shot(0, int(target(m).id)); baseline.shot(0, int(target(baseline).id))
	check(int(attacks(m).back().damage) == int(attacks(baseline).back().damage), "support bonus cannot leak into a later caller shot")
	m = arena()
	check(bool(arm(m, 3, "damage_boost").ok), "support LoS fixture arms")
	m.units[3].y = 7
	for x in range(1, int(m.spec.width) - 1): m.set_tile(Vector2i(x, 4), "#")
	m.shot(0, int(target(m).id))
	check(attacks(m).size() == 1 and int(attacks(m)[0].damage) == 5, "support bonus rechecks helper LoS before damage")

func deferred_resolution() -> void:
	var m := arena(4)
	var synchronous := arena(4)
	check(bool(arm(m, 2).ok) and bool(arm(synchronous, 2).ok), "animated/headless parity fixtures arm")
	m.defer_resolution = true
	var hp := int(target(m).hp)
	check(m.shot(0, int(target(m).id)) and int(target(m).hp) == hp and m.action_events.back().kind == "intent", "deferred caller waits for resolution")
	var intent: Dictionary = m.action_events.pop_back()
	var copied := intent.duplicate(true)
	var result: Dictionary = m.resolve_intent(intent)
	synchronous.shot(0, int(target(synchronous).id))
	check(not result.is_empty() and attacks(m).size() == 2, "deferred resolution emits caller then helper")
	check(attacks(m).map(func(event: Dictionary) -> Array: return [event.actor,event.target,event.outcome,event.damage]) == attacks(synchronous).map(func(event: Dictionary) -> Array: return [event.actor,event.target,event.outcome,event.damage]), "animated and synchronous gameplay event order/results identical")
	var helper_ammo := int(m.units[2].ammo)
	hp = int(target(m).hp)
	check(m.resolve_intent(copied).is_empty() and int(target(m).hp) == hp and int(m.units[2].ammo) == helper_ammo and attacks(m).size() == 2, "copied presentation replay cannot resolve caller/helper twice")
	m = arena()
	check(bool(arm(m).ok), "deferred revalidation fixture arms")
	m.defer_resolution = true
	m.shot(0, int(target(m).id))
	intent = m.action_events.pop_back()
	m.units[1].ammo = 0
	m.resolve_intent(intent)
	check(attacks(m).size() == 1 and int(m.units[1].ammo) == 0, "deferred commit revalidates helper at actual resolution")
	# Setup/adoption must preserve existing mission-owned schedule and spent state.
	m = arena()
	arm(m)
	m.shot(0, int(target(m).id))
	var before := state(m).duplicate(true)
	Backup.setup(m)
	check(state(m) == before and Mission.adopt(m) == m, "reinitialization/adoption cannot restore used slot or reroll caller")

func accounting_and_pending() -> void:
	var m := arena(17)
	m.units[0].aim = -1000
	m.units[0].rival = "veyra"
	check(bool(arm(m).ok) and m.shot(0, int(target(m).id)), "caller-accounting fixture resolves backup")
	var events := attacks(m)
	check(events.size() == 2 and str(events[0].outcome) == "misses" and str(events[1].outcome) == "hits", "accounting seed has caller miss followed by helper hit")
	check(int(m.momentum) == 1, "only helper damage earns momentum when caller misses")
	check(int(m.units[0].get("buff_defense", 0)) == -10 and int(m.units[0].get("buff_until", 0)) == int(m.turn) + 2, "helper hit cannot erase caller rival miss debuff")
	for kind in ["enemy", "reaction"]:
		for disposition in ["discarded", "actor_dead", "target_dead"]:
			m = arena(4)
			var original_enemy: Dictionary = target(m)
			m._spawn("trooper", 7, 3, 0)
			var spare: Dictionary = m.units.back()
			spare.awake = true; spare.spotted = true; spare.hp = 10000; spare.max_hp = 10000
			var source: Dictionary = original_enemy if kind == "enemy" else m.units[2]
			var victim: Dictionary = m.units[3] if kind == "enemy" else original_enemy
			m.defer_resolution = true
			m.resolving_reaction = kind == "reaction"
			m._apply_attack(source, victim, Shot.calculate(m, source, victim), "shoot")
			m.resolving_reaction = false
			check(not m.action_events.is_empty() and m.action_events.back().kind == "intent", "pending %s fixture queues intent" % kind)
			if disposition == "actor_dead": source.hp = 0
			elif disposition == "target_dead": victim.hp = 0
			# Presentation may skip a dead actor/target without calling resolve_intent.
			m.action_events.clear()
			m.defer_resolution = false
			check(m.w40_pending_intents.is_empty() and bool(arm(m).ok), "unresolved %s/%s cannot leave backup arm locked" % [kind, disposition])
			check(m.shot(0, int(spare.id)) and attacks(m).size() == 2, "unresolved %s/%s cannot block ordinary shot and backup" % [kind, disposition])
	m = arena(4)
	check(bool(arm(m).ok), "pending direct fixture arms")
	m.defer_resolution = true
	check(m.shot(0, int(target(m).id)), "pending direct fixture queues ordinary shot")
	var stale: Dictionary = m.action_events.back().duplicate(true)
	m.units[0].ap = 2
	check(not bool(arm(m, 2).ok) and not bool(m.w40_cancel_backup(0).ok) and not m.shot(0, int(target(m).id)), "pending direct shot blocks rearm, cancel and repeat even if AP remains")
	var old_turn := int(m.turn)
	next_turn(m)
	m.defer_resolution = false
	check(int(m.turn) == old_turn + 1 and int(state(m).caller_id) == 1 and m.w40_pending_intents.is_empty(), "new player turn expires unresolved direct shot and rotates once")
	check(bool(m.w40_arm_backup(1, 0, "shoot", int(target(m).id)).ok), "new caller can arm after old pending shot expires")
	var hp := int(target(m).hp)
	var ammo := int(m.units[0].ammo)
	check(m.resolve_intent(stale).is_empty() and int(target(m).hp) == hp and int(m.units[0].ammo) == ammo and bool(state(m).armed), "stale copied direct intent cannot fire or consume next turn's armed backup")
	check(m.shot(1, int(target(m).id)) and attacks(m).size() == 2, "new caller shot and helper still resolve after stale replay rejection")

func getter_and_turn_parity() -> void:
	var m := arena()
	var assassin: Dictionary = target(m)
	assassin.kind = "assassin11"; assassin.x = 3; assassin.y = 2
	assassin.awake = true; assassin.spotted = false; assassin.revealed11 = false
	var before_units: Array = m.units.duplicate(true)
	var before_log: Array = m.log_lines.duplicate()
	var before_schedule: Dictionary = m.w40_backup_data.duplicate(true)
	var before_rng: int = m.rng.state
	for repeat in 3:
		m.w40_backup_state()
		m.w40_backup_helpers(0, int(assassin.id))
	check(m.units == before_units and m.log_lines == before_log and m.w40_backup_data == before_schedule and int(m.rng.state) == before_rng, "state/helper getters are pure even beside an awake unrevealed assassin")
	check(not bool(assassin.revealed11) and not bool(assassin.spotted), "getter never reveals nearby assassin or changes spotted state")
	var live := arena()
	var synchronous := arena()
	for mission in [live, synchronous]:
		mission.units[1].hp = 1
		preload("res://scripts/ability_chains.gd").apply_tag(mission.units[1], "BURNING")
	next_turn(live)
	next_turn(synchronous, true)
	check(int(live.units[1].hp) == 0 and int(synchronous.units[1].hp) == 0 and str(live.units[1].status) == "down" and str(synchronous.units[1].status) == "down", "animated and synchronous turn paths both apply lethal burning before rotation")
	check(int(state(live).caller_id) == 2 and state(live) == state(synchronous) and int(live.turn) == 2, "both turn paths skip newly downed scheduled member and advance once")

func animated_presentation() -> void:
	var packed = load("res://scenes/rescue.tscn")
	var game = packed.instantiate()
	root.add_child(game)
	await process_frame
	game.demo_mode = true
	game.animate_headless = true
	game.action_camera = true
	# Heavy cover chip exercises the real non-modern resolver while retaining this
	# controlled ordinary-shoot kit; breaking cover emits events before the attack.
	var control := arena(1)
	var animated := arena(1)
	for m in [control, animated]:
		m.units[0].class_name = "Heavy"
		m.set_tile(Vector2i(5, 2), "c")
		m.cover_hp[Vector2i(5, 2)] = 1
		check(bool(arm(m, 2).ok), "cover-prefix presentation fixture explicitly arms non-default helper")
	control.shot(0, int(target(control).id))
	check(str(control.action_events[0].kind) == "cover_damage" and str(control.action_events[1].kind) == "cover_break" and str(control.action_events[2].kind) == "attack", "fixture produces cover event prefix before caller attack")
	game.mission = animated
	game.selected_id = 0
	game.cam.trace.clear()
	game._refresh()
	var caller_ammo := int(animated.units[0].ammo)
	var helper_ammo := int(animated.units[2].ammo)
	var helper_ap := int(animated.units[2].ap)
	await game._attack(int(target(animated).id), "shoot")
	var caller_impact: int = game.cam.trace.find("impact_0")
	var helper_impact: int = game.cam.trace.find("impact_2")
	check(caller_impact >= 0 and helper_impact > caller_impact and game.cam.trace.count("impact_0") == 1 and game.cam.trace.count("impact_2") == 1, "real animated game presents caller then helper exactly once despite cover prefix")
	check(int(animated.units[0].ammo) == caller_ammo - 1 and int(animated.units[2].ammo) == helper_ammo - 1 and int(animated.units[2].ap) == helper_ap, "animated presentation charges both rounds once and preserves helper AP")
	check(animated.action_events.is_empty() and not game.player_attack_pending and not animated.presentation_active and animated.tile(Vector2i(5, 2)) == "r", "animated queue drains cover/attack events and restores interaction")
	check(animated.w40_attack_history.map(func(event: Dictionary) -> Array: return [event.actor,event.target,event.outcome,event.damage]) == control.w40_attack_history.map(func(event: Dictionary) -> Array: return [event.actor,event.target,event.outcome,event.damage]), "real animated and synchronous cover-prefix resolution have identical attack results/order")
	game.queue_free()
	await process_frame

func roster_unit(m: RefCounted, id: String) -> Dictionary:
	for u in m.living("player"):
		if u.get("rid") == id: return u
	return {}

func gear() -> void:
	var c := Campaign.new()
	var troop := c.soldier("u3")
	var medic := c.soldier("u5")
	var heavy := c.soldier("u6")
	check(c.state.res.credits == 500 and c.state.research.done.is_empty(), "basic issue requires no credits or research")
	for id in ["u3", "u4", "u5", "u6"]:
		check(c.soldier(id).gear.basic == {"medpac":2,"frag":1}, "new troop basic kit: " + id)
	check(not c.soldier("u1").gear.has("basic") and Gear.basic_gear(c.soldier("u1")).basic.is_empty(), "Jedi basic gear unchanged")
	var kit := Gear.basic_gear(troop)
	check(kit.basic == [{"id":"medpac","label":"Medkit","charges":2},{"id":"frag","label":"Frag grenade","charges":1}] and kit.utility == {"id":"none","label":"Empty","charges":0}, "LOADOUT API distinguishes basic kit from elective utility")
	var hire: Dictionary = c.state.cands.filter(func(row: Dictionary) -> bool: return not bool(row.jedi))[0]
	check(Roster.hire(c, str(hire.id)) and c.state.roster.back().gear.basic == troop.gear.basic, "new hire receives same independent basic kit")
	check(Gear.fit_module(c, "u3", "w", "scope") and Gear.buy_utility(c, "u3", "frag") and Gear.buy_utility(c, "u5", "medpac"), "armory modules and elective purchases still work")
	medic.evo = true; heavy.evo = true
	c.state.research.done.append_array(["fieldMed", "ordnance"])
	troop.gear.erase("basic")
	medic.gear.basic.erase("frag")
	var save := "user://w40-backup-test.json"
	check(c.save(save), "save legacy and partial basic-kit fixtures")
	var restored := Campaign.new()
	check(restored.load_save(save), "legacy campaign save loads")
	restored._migrate()
	troop = restored.soldier("u3")
	check(troop.gear.basic == {"medpac":2,"frag":1} and int(restored.soldier("u5").gear.basic.frag) == 1, "repeated migration fills only missing basic-kit fields")
	check(troop.gear.mods == ["scope"] and troop.gear.util == "frag" and Gear.basic_gear(troop).utility == {"id":"frag","label":"Frag grenade","charges":1}, "migration preserves purchased utility and module")
	check(not restored.select_mission(0, ["u1","u3","u5","u6"]).is_empty(), "select real campaign deployment")
	for repetition in range(2):
		var m = Battle.create(restored, 8)
		check(m != null, "real campaign deployment %d" % repetition)
		if m == null: continue
		var actor := roster_unit(m, "u3")
		var big := roster_unit(m, "u6")
		var doc := roster_unit(m, "u5")
		check(int(actor.medpacs) == 2 and int(actor.grenades) == 2 and actor.kit.count("grenade") == 1 and actor.kit.count("medpac") == 1, "basic and purchased utility charges apply independently once")
		check(int(doc.medpacs) == 7 and int(doc.grenades) == 1 and doc.kit.count("heal") == 1, "Medic class/elective/research/EVO bonuses additive once")
		check(int(big.medpacs) == 2 and int(big.grenades) == 5, "Heavy class/research/EVO bonuses additive once")
		check(roster_unit(m,"u1").w40_deployed and not roster_unit(m,"u1").kit.has("grenade"), "Jedi deployed caller eligibility independent of troop-only kit")
		actor.hp = int(actor.hp) - 1
		check(m.use_ability(int(actor.id), "medpac", int(actor.id)) and int(actor.medpacs) == 1, "basic medkit has usable tactical charge")
		var grenade_tiles: Array[Vector2i] = m.Ability.tiles(m, actor, "grenade")
		check(not grenade_tiles.is_empty() and m.use_ability(int(actor.id), "grenade", -1, grenade_tiles.back()) and int(actor.grenades) == 1, "basic frag has usable tactical charge")
		check(restored.save(save) and restored.load_save(save), "save/load strategic campaign while mission remains active")
		for r in restored.state.roster: BasicGear.ensure(r)
		Gear.apply_campaign_effects(m, restored)
		check(int(actor.medpacs) == 1 and int(actor.grenades) == 1, "save/load, migration and gear reapplication cannot restore spent active tactical charges")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save))
