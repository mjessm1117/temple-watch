extends "res://scripts/mission.gd"
## Combat extension stays separate from the missions lane's objective implementation.
const Backup40 = preload("res://scripts/w40_backup.gd")
const Round = preload("res://scripts/combat_round.gd")
const ThreatRoute24 = preload("res://scripts/w24_threat_route.gd")
const DecisionPreview27 = preload("res://scripts/w27b_decision_preview.gd")
const Concealment = preload("res://scripts/combat_concealment.gd")
const Bonds = preload("res://scripts/combat_bonds.gd")
const Bleed48 = preload("res://scripts/w48_bleed.gd")
var combat_initialized := false
var presentation_active := false
var defer_resolution := false
var resolving_reaction := false
var squad_concealed := false
var bond_pairs: Dictionary = {}
var momentum := 0
var squad_uses: Dictionary = {}
var identity: RefCounted
var mercy_events: Array = []
var action_serial := 0
var cover_source24: Dictionary = {}
# Plain mission-owned values; no static turn caches or activation-time rerolls.
var w40_backup_data: Dictionary = {}
var w40_intent_serial := 0
var w40_pending_intents: Dictionary = {}
var w40_resolved_intents: Dictionary = {}
var w40_attack_history: Array = []

func w40_backup_state() -> Dictionary:
	return Backup40.state(self)

func w40_backup_helpers(caller_id: int, target_id: int) -> Array:
	return Backup40.helpers(self, caller_id, target_id)

func w40_arm_backup(caller_id: int, helper_id: int, mode: String, target_id: int = -1) -> Dictionary:
	return Backup40.arm(self, caller_id, helper_id, mode, target_id)

func w40_cancel_backup(caller_id: int) -> Dictionary:
	return Backup40.cancel(self, caller_id)

func finish_enemy_turn() -> void:
	super.finish_enemy_turn()
	if result == "" and phase == "player": Bleed48.player_turn(self)
	Backup40.begin_turn(self)


func route_segments24(path: Array, actor_id: int = -1) -> Array:
	var actor := unit_by_id(actor_id) if actor_id >= 0 else {}
	var start: Vector2i = Shot.pos(actor) if not actor.is_empty() else (path[0] if not path.is_empty() else Vector2i.ZERO)
	return ThreatRoute24.segments(self, path, start)

func w36_overwatch_watchers_for(tile: Vector2i) -> Array:
	return ThreatRoute24.watchers_for(self, tile)

func route_threat24(path: Array, actor_id: int) -> Dictionary:
	var actor := unit_by_id(actor_id)
	var overwatch_tiles: Array = []
	var reveal_tiles: Array = []
	var flanked_end := false
	if actor.is_empty() or path.is_empty(): return {"overwatch_tiles":overwatch_tiles, "reveal_tiles":reveal_tiles, "flanked_end":false, "danger_index":0}
	var fired: Dictionary = {}
	var revealed: Dictionary = {}
	var active_count := 0
	for enemy in living("enemy"):
		if bool(enemy.awake): active_count += 1
	for step in path:
		var q: Vector2i = step
		var shots: Array = []
		for watcher in living("enemy" if str(actor.side) == "player" else "player"):
			var id := int(watcher.id)
			if fired.has(id) and not preload("res://scripts/ability_chains.gd").has_tag(watcher, "READY"): continue
			if not ThreatRoute24.reaction_info(self, watcher, actor, q).is_empty():
				shots.append(id); fired[id] = true
		if not shots.is_empty(): overwatch_tiles.append({"tile":q, "watchers":shots})
		var groups: Array = []
		for enemy in living("enemy"):
			var group := int(enemy.get("group", -1))
			if group < 0 or bool(enemy.awake) or revealed.has(group): continue
			var distance := Shot.distance(q, Shot.pos(enemy))
			var hidden_assassin: bool = str(enemy.get("kind", "")) == "assassin11" and not bool(enemy.get("revealed11", false)) and distance > 1.5 and not ("sense" in actor.get("passives", []) and distance <= 5.0 and Shot.los(self, q, Shot.pos(enemy)))
			if not hidden_assassin and distance <= 8.0 and Shot.los(self, q, Shot.pos(enemy)) and (not modern or not bool(actor.get("concealed", false)) or distance <= 2.0):
				if group not in groups: groups.append(group)
		for group in groups:
			var members := 0
			for enemy in living("enemy"):
				if int(enemy.get("group", -1)) == group: members += 1
			if active_count + members > int(difficulty.get("active_cap", 6)): continue
			active_count += members
			revealed[group] = true
			reveal_tiles.append({"tile":q, "group":group})
	var end: Vector2i = path.back()
	var probe := actor.duplicate(); probe.x = end.x; probe.y = end.y
	for enemy in living("enemy" if str(actor.side) == "player" else "player"):
		if str(enemy.side) == "enemy" and not bool(enemy.awake): continue
		if bool(Shot.calculate(self, enemy, probe, false).flanked): flanked_end = true; break
	return {"overwatch_tiles":overwatch_tiles, "reveal_tiles":reveal_tiles, "flanked_end":flanked_end, "danger_index":overwatch_tiles.size() * 2 + reveal_tiles.size() + (1 if flanked_end else 0)}

func decision_preview27(actor_id: int, tile: Vector2i) -> Dictionary:
	return DecisionPreview27.build(self, actor_id, tile)

func intent_explain27(event: Dictionary) -> String:
	if str(event.get("reason27", "")) != "": return str(event.reason27)
	var actor: Dictionary = unit_by_id(int(event.get("actor", -1)))
	var target: Dictionary = unit_by_id(int(event.get("target", -1)))
	var name: String = str(target.get("name", "the squad"))
	if bool(event.get("reaction", false)): return "Overwatch on %s" % name
	if bool(event.get("flanked", false)) or bool(event.get("info", {}).get("flanked", false)): return "Flanking %s" % name
	match str(event.get("kind", "")):
		"overwatch": return "Overwatch on gate" if str(spec.get("id", "")).contains("relay") else "Overwatch on lane"
		"move": return "Taking cover" if str(event.get("reason24", "")) == "Low health" else "Advancing on squad"
		"attack", "intent": return "Firing at %s" % name
		"push": return "Dislodging %s" % name
		"reload": return "Reloading"
	return str(event.get("reason24", ""))

func intent_reason24(event: Dictionary) -> String:
	if event.has("reason24"): return str(event.reason24)
	if bool(event.get("reaction", false)): return "Overwatch"
	if bool(event.get("flanked", false)) or bool(event.get("info", {}).get("flanked", false)): return "Flanking"
	return ""

static func adopt(source: RefCounted, campaign_state: Dictionary = {}) -> RefCounted:
	if source.get("combat_initialized") == true: return source
	var extended = load("res://scripts/combat_mission.gd").new()
	for property in source.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			extended.set(property.name, source.get(property.name))
	extended.setup_combat(campaign_state)
	return extended

func setup_combat(campaign_state: Dictionary = {}) -> void:
	if modern:
		abilities.rewardSafe = {"name":"Safe hack", "target":"tile_reward", "effect":"reward_hack", "ap":1, "cost":1, "ends_turn":false, "range":4}
		abilities.rewardRisky = {"name":"Risky hack", "target":"tile_reward", "effect":"reward_hack", "ap":1, "cost":1, "ends_turn":false, "range":4}
		abilities.relayAttack = {"name":"Fire at relay", "target":"tile_relay", "effect":"relay_attack", "ap":1, "cost":1, "ends_turn":true, "range":"weapon", "ammo_cost":1}
	identity = preload("res://scripts/tactical_identity.gd").new(campaign_state)
	squad_concealed = bool(spec.get("concealed", spec.get("concealment", false)))
	for u in units:
		if float(u.range) >= 2.0:
			u.clip = int(u.get("clip", 4)); u.ammo = int(u.get("ammo", u.clip))
		if str(u.side) == "player":
			u.concealed = squad_concealed
			if not "interact" in u.kit: u.kit.append("interact")
			if u.has("ammo") and not "reload" in u.kit: u.kit.append("reload")
			if str(u.class_name) in ["Guardian", "Consular"] and (not u.has("rid") or int(u.get("rank", 2)) > 1):
				for skill in ["pull", "breach"]:
					if skill not in u.kit: u.kit.append(skill)
			if modern:
				u.kit.append_array(["rewardSafe","rewardRisky"])
				if u.has("ammo"): u.kit.append("relayAttack")
			u.grenades = int(u.get("grenades", 1))
			u.med_beacon = 1
		if str(u.side) == "enemy":
			u.aim = int(u.aim) + int(difficulty.get("combat_enemy_aim", 0))
	preload("res://scripts/combat_loadout.gd").setup(self, campaign_state)
	Bonds.setup(self, campaign_state)
	if squad_concealed: Concealment.observe(self)
	Backup40.setup(self, campaign_state)
	combat_initialized = true

func break_concealment(reason: String) -> void:
	super.break_concealment(reason)
	squad_concealed = false

func _spawn(kind: String, x: int, y: int, group: int) -> void:
	super._spawn(kind, x, y, group)
	var u: Dictionary = units.back()
	if float(u.range) >= 2.0: u.clip = int(u.get("clip",4)); u.ammo = int(u.clip)
	if combat_initialized and str(u.side) == "enemy":
		u.aim = int(u.aim) + int(difficulty.get("combat_enemy_aim",0)) + int(spec.get("sith_mods",{}).get("enemyAim",0))
		u.hp = int(u.hp) + int(spec.get("sith_mods",{}).get("enemyHp",0)); u.max_hp = u.hp

func shot(id: int, target_id: int, mode: String = "shoot") -> bool:
	var u := unit_by_id(id)
	if u.is_empty() or (str(u.get("side", "")) == "player" and not w40_pending_intents.is_empty()): return false
	if mode == "shoot" and (int(u.get("ammo", 1)) <= 0 or bool(u.get("disarmed", false))): return false
	return super.shot(id, target_id, mode)

func _apply_attack(a: Dictionary, t: Dictionary, info: Dictionary, mode: String) -> void:
	if int(a.hp) <= 0 or int(t.hp) <= 0: return
	if mode == "shoot" and int(a.get("ammo", 1)) <= 0: return
	if defer_resolution:
		w40_intent_serial += 1
		var token := str(w40_intent_serial)
		if bool(info.get("w40_direct_shot", false)) and not resolving_reaction: w40_pending_intents[token] = true
		var preview := info.duplicate(true)
		preview.erase("w40_direct_shot")
		action_events.append({"kind":"intent", "w40_intent_id":token, "w40_direct_shot":bool(info.get("w40_direct_shot", false)), "actor":int(a.id), "target":int(t.id), "mode":mode, "info":preview, "reaction":resolving_reaction, "from":Shot.pos(a), "to":Shot.pos(t)})
		return
	var call := Backup40.commit(self, a, t, info, mode)
	if not call.is_empty() and str(call.effect) == "damage_bonus":
		info = info.duplicate(true)
		info.w40_damage_bonus = int(call.damage_bonus)
	if mode == "shoot" and a.has("ammo"): a.ammo = int(a.ammo) - 1
	var was_concealed := bool(a.get("concealed", false))
	var ghost_used := bool(a.get("ghost_used", false))
	var armor := int(t.get("armor", 0))
	var before := int(t.hp)
	var old_phase := phase
	# Base resolution emits the full attack result in enemy phase. Capture it in either phase.
	phase = "enemy"
	super._apply_attack(a, t, info, mode)
	phase = old_phase
	if not action_events.is_empty():
		action_events.back().reaction = resolving_reaction
		action_events.back().armor_lost = armor - int(t.get("armor", 0))
		action_events.back().w40_followup = bool(info.get("w40_followup", false))
		action_events.back().w40_guaranteed_hit = bool(info.get("w40_guaranteed_hit", false))
		if not call.is_empty(): action_events.back().w40_backup = call.duplicate(true)
		w40_attack_history.append(action_events.back().duplicate(true))
		if w40_attack_history.size() > 32: w40_attack_history.pop_front()
	if int(t.hp) < before and mode == "strike" and bool(t.get("counter",{}).get("melee_interrupts_siphon",false)): t.siphon_stopped = turn+1
	if a.get("rival","") == "veyra" and int(t.hp) == before: a.buff_defense = -10; a.buff_until = turn+2
	if int(t.hp) < before and str(a.side) == "player" and str(t.side) == "enemy": momentum = mini(10, momentum + 1 + (1 if int(t.hp) <= 0 else 0))
	# Finish caller accounting before helper damage; both paths emit caller then helper.
	Backup40.follow_up(self, a, t, call)
	if str(a.side) == "player" and not bool(info.get("w40_followup", false)):
		var ghost_triggered := not ghost_used and bool(a.get("ghost_used", false))
		a.concealed = was_concealed
		Concealment.break_squad(self, a)
		if ghost_triggered: a.concealed = true

func resolve_intent(event: Dictionary) -> Dictionary:
	# Presentation replay is read-only after the first resolution, including duplicate copies.
	var token := str(event.get("w40_intent_id", ""))
	if token != "":
		if w40_resolved_intents.has(token): return {}
		w40_resolved_intents[token] = true
		w40_pending_intents.erase(token)
	elif bool(event.get("w40_resolved", false)): return {}
	event.w40_resolved = true
	var old_defer := defer_resolution
	defer_resolution = false
	resolving_reaction = bool(event.get("reaction", false))
	var a := unit_by_id(int(event.actor))
	var t := unit_by_id(int(event.target))
	if a.is_empty() or t.is_empty():
		resolving_reaction = false; defer_resolution = old_defer
		return {}
	var destination := Shot.pos(t)
	if resolving_reaction: t.x = event.to.x; t.y = event.to.y
	var count := action_events.size()
	if event.mode == "push": push(int(a.id), int(t.id))
	else:
		var resolution_info: Dictionary = event.info.duplicate(true)
		resolution_info.w40_direct_shot = bool(event.get("w40_direct_shot", false))
		_apply_attack(a, t, resolution_info, str(event.mode))
	if resolving_reaction and int(t.hp) > 0: t.x = destination.x; t.y = destination.y
	resolving_reaction = false
	defer_resolution = old_defer
	for i in range(count, action_events.size()):
		if str(action_events[i].get("kind", "")) not in ["attack", "push"]: continue
		if int(action_events[i].get("actor", -1)) != int(event.actor): continue
		if event.has("reason24"): action_events[i].reason24 = event.reason24
		return action_events[i]
	return {}

func push(id: int, target_id: int) -> bool:
	if defer_resolution:
		var a := unit_by_id(id)
		var t := unit_by_id(target_id)
		if a.is_empty() or t.is_empty(): return false
		action_events.append({"kind":"intent", "actor":id, "target":target_id, "mode":"push", "from":Shot.pos(a), "to":Shot.pos(t)})
		return true
	var a := unit_by_id(id)
	var t := unit_by_id(target_id)
	var old := Shot.pos(t) if not t.is_empty() else Vector2i.ZERO
	var hp := int(t.get("hp", 0))
	var success := false
	if str(a.get("class_name", "")) in ["Guardian", "Consular", "Sith Warrior"]: success = super.push(id, target_id)
	else: success = Ability.use(self, id, "push", target_id)
	if not success: return false
	if phase != "enemy": action_events.append({"kind":"push", "actor":id, "target":target_id, "from":Shot.pos(a), "to":old, "destination":Shot.pos(t), "damage":hp-int(t.hp), "killed":int(t.hp)<=0})
	if str(a.side) == "player": Concealment.break_squad(self, a)
	return true

func move(id: int, dest: Vector2i) -> bool:
	var u := unit_by_id(id)
	if u.is_empty() or bool(u.get("rooted", false)) or preload("res://scripts/ability_chains.gd").has_tag(u, "PINNED") or preload("res://scripts/ability_chains.gd").has_tag(u, "LIFTED"): return false
	var reach := paths(u, int(u.mob) * 2)
	if not reach.costs.has(dest): return false
	var old := Shot.pos(u)
	var route: Array[Vector2i] = []
	var cursor := dest
	while cursor != old and reach.prev.has(cursor):
		route.push_front(cursor); cursor = reach.prev[cursor]
	# Base move owns escorts and mission hooks; reactions below inspect the entire route.
	u.combat_route = route
	u.dashing = int(reach.costs[dest]) > int(u.mob)
	var event_start := action_events.size()
	var ok := super.move(id, dest)
	if ok:
		for i in range(event_start, action_events.size()):
			if action_events[i].kind == "move" and int(action_events[i].actor) == id:
				action_events[i].path = route
				action_events[i].dash24 = bool(u.dashing)
		if str(u.side) == "enemy" and squad_concealed:
			for p in living("player"): Concealment.detect_path(self, p)
	u.erase("combat_route"); u.erase("dashing")
	return ok

func _wake_groups() -> void:
	if squad_concealed:
		Concealment.observe(self)
		return
	super._wake_groups()

func _reaction_fire(mover: Dictionary) -> void:
	_reactions(mover, "player")

func _enemy_reaction_fire(mover: Dictionary) -> void:
	if bool(mover.get("concealed", false)):
		Concealment.detect_path(self, mover)
		if bool(mover.get("concealed", false)): return
	_reactions(mover, "enemy")

func _reactions(mover: Dictionary, side: String) -> void:
	var end := Shot.pos(mover)
	var route: Array = mover.get("combat_route", [end])
	for q in route:
		mover.x = q.x; mover.y = q.y
		for watcher in living(side):
			if int(mover.hp) <= 0: break
			var info: Dictionary = ThreatRoute24.reaction_info(self, watcher, mover, q)
			if info.is_empty(): continue
			var ready := preload("res://scripts/ability_chains.gd").consume(self, watcher, "READY") if preload("res://scripts/ability_chains.gd").has_tag(watcher, "READY") else false
			watcher.overwatch = ready
			watcher.ow_hit = watcher.get("ow_hit", []) + [int(mover.id)]
			mover.erase("suppressed_by")
			resolving_reaction = true
			_apply_attack(watcher, mover, info, "shoot")
			resolving_reaction = false
		if int(mover.hp) <= 0: return
	mover.x = end.x; mover.y = end.y

func overwatch(id: int) -> bool:
	if int(unit_by_id(id).get("ammo", 1)) <= 0: return false
	return super.overwatch(id)

func begin_enemy_turn() -> void:
	if phase != "player" or result != "": return
	# Live playback calls Round.begin directly; status damage must share that boundary.
	for unit in units:
		if preload("res://scripts/ability_chains.gd").has_tag(unit, "BURNING") and int(unit.get("hp", 0)) > 0:
			if not bool(unit.get("droid", false)) and not preload("res://scripts/ability_chains.gd").has_tag(unit, "INSPIRED"): unit.panicked = true
			apply_damage(unit, 1)
	super.begin_enemy_turn()

func end_turn() -> void:
	if phase != "player" or result != "": return
	Round.begin(self)
	var fired: Dictionary = {}
	for e in living("enemy"):
		if result != "": break
		enemy_actor(e, fired)
	Round.finish(self)

func tick_combat_status() -> void:
	for u in units:
		if u.side == "enemy" and int(u.get("buff_until",0)) <= turn: u.erase("buff_aim"); u.erase("buff_defense")
		for status in ["disarmed", "rooted", "tricked"]:
			if int(u.get(status + "_until", 0)) <= turn: u.erase(status)
		u.erase("hold_line"); u.erase("ow_hit")
		if int(u.get("taunt_until", 0)) <= turn: u.erase("taunt")
		if str(u.side) == "player" and "wildBond" in u.get("passives", []): u.focus_left = maxi(int(u.focus_left), 0)

func enemy_actor(e: Dictionary, fired: Dictionary) -> void:
	if preload("res://scripts/ability_chains.gd").has_tag(e, "LIFTED"): return
	preload("res://scripts/campaign/battle_sith.gd").before_actor(self,e)
	super.enemy_actor(e,fired)

func apply_damage(target: Dictionary, amount: int, source: Dictionary = {}) -> int:
	var alive := int(target.get("hp",0)) > 0
	var actual := super.apply_damage(target,amount,source)
	if alive and actual > 0 and int(target.hp) <= 0 and str(target.get("side", "")) == "player": Bleed48.on_down(self,target)
	if actual > 0 and identity != null:
		identity.voice(self,target,"down" if int(target.hp) <= 0 else "hit")
		if alive and int(target.hp) <= 0 and not source.is_empty():
			identity.kill(self,source); identity.voice(self,source,"kill")
	return actual

func use_ability(id: int, ability_id: String, target_id: int = -1, target_tile: Vector2i = Vector2i(-1,-1)) -> bool:
	var before := {}
	for u in units: before[u.id] = {"hp":u.hp,"status":u.status,"stable":u.get("stable",false),"surrendered":u.get("surrendered",false)}
	cover_source24 = {"kind":ability_id, "actor":id}
	var ok := super.use_ability(id,ability_id,target_id,target_tile)
	cover_source24 = {}
	if not ok: return false
	action_serial += 1
	var actor := unit_by_id(id)
	if not actor.has("rid"): return true
	var mercy := false
	var points := 1
	for u in units:
		var old: Dictionary = before.get(u.id,{})
		if old.is_empty(): continue
		if u.side == "player" and (int(u.hp) > int(old.hp) or (not old.stable and u.get("stable",false))): mercy = true
		if u.side == "enemy" and old.status != "captured" and u.status == "captured":
			mercy = true
			if old.surrendered: points = 2
	if mercy: mercy_events.append({"unit_id":actor.rid,"action_id":"action_%d" % action_serial,"points":points})
	return true

func damage_cover(p: Vector2i, damage: int, cause: Dictionary = {}) -> String:
	if cause.is_empty(): cause = cover_source24
	var barrel: bool = spec.get("prop_overrides",{}).get(p,"") == "barrel" and tile(p) != "r"
	var after := super.damage_cover(p,damage,cause)
	if barrel and after == "r":
		spec.prop_overrides.erase(p)
		for u in units:
			if int(u.hp) > 0 and maxi(absi(int(u.x)-p.x),absi(int(u.y)-p.y)) <= 1: apply_damage(u,3)
		for y in range(p.y-1,p.y+2):
			for x in range(p.x-1,p.x+2):
				if Vector2i(x,y) != p: damage_cover(Vector2i(x,y),3,{"kind":"barrel", "actor":int(cause.get("actor", -1))})
		message("Fuel barrel explodes: 3 damage in a 3×3 area.")
	return after
