extends RefCounted
const Shot = preload("res://scripts/shot.gd")
const Events = preload("res://scripts/feelcam22_events.gd")
const Pressure = preload("res://scripts/mission_pressure.gd")
const FeelBeats24 = preload("res://scripts/w24_feelcam_beats.gd")
const Impact31 = preload("res://scripts/w31c_impact.gd")
const Trail31 = preload("res://scripts/w31c_trail.gd")
const W31ECard = preload("res://scripts/w31e_enemy_card.gd")
const EnemyTiming = preload("res://scripts/w34c_enemy_timing.gd")
const Feedback38 = preload("res://scripts/w38hit_feedback.gd")
const Contact46 = preload("res://scripts/w46_contact_beats.gd")
const kill_hold_ms := 300

static func _point(m: RefCounted, tile: Vector2i, height: float = 0.0) -> Vector3:
	return Vector3(tile.x, Shot.elevation(m, tile) * 0.7 + height, tile.y)

static func drain(game: Node3D) -> void:
	decorate(game)
	while not game.mission.action_events.is_empty():
		var event: Dictionary = game.mission.action_events.pop_front()
		if str(event.kind) != "move": await flush_for_event(game, event)
		await show_event(game, event)
	decorate(game)
	if not game.presentation_routes.is_empty(): await flush_quiet(game)
	for id in game.presentation_routes:
		var u: Dictionary = game.mission.unit_by_id(int(id))
		var view: Node3D = game.views.get(int(id))
		if view == null or int(u.get("hp",0)) <= 0: continue
		if not game.cam.skip_requested:
			var meta24: Dictionary = game.presentation_route_meta24.get(id, {})
			if view.has_method("travel24"): view.travel24(game.presentation_routes[id], bool(meta24.get("dash", false)), meta24.get("segments", []))
			else: view.travel(game.presentation_routes[id])
			if game.playing_enemy_events and view.motion != null: view.motion.set_speed_scale(EnemyTiming.move_speed_scale())
			while view.motion != null and view.motion.is_running() and not game.cam.skip_requested and not game.cam.fast_forward_w34c: await game.get_tree().process_frame
		if view.motion != null and view.motion.is_running(): view.motion.kill()
		view.position = _point(game.mission, Shot.pos(u))
	game.presentation_routes.clear()
	game.presentation_route_meta24.clear()
	Trail31.clear_trail_ghosts(game.get_tree())

static func flush_for_event(game: Node3D, event: Dictionary) -> void:
	# Only participants must arrive before resolution. Unrelated committed moves
	# continue underneath the shot instead of serially delaying every actor.
	if not game.playing_enemy_events:
		await flush_quiet(game)
		return
	await flush_quiet(game, [int(event.get("actor", -1)), int(event.get("target", -1))])

static func flush_quiet(game: Node3D, participants: Array = []) -> void:
	for view in game.quiet_motions.duplicate():
		if not is_instance_valid(view): continue
		if not participants.is_empty() and not participants.has(view.unit_id): continue
		while view.motion != null and view.motion.is_running() and not game.cam.skip_requested and not game.cam.fast_forward_w34c:
			await game.get_tree().process_frame
		if view.motion != null and view.motion.is_running(): view.motion.kill()
		if game.quiet_targets.has(view.unit_id): view.position = game.quiet_targets[view.unit_id]
		game.quiet_motions.erase(view)
		game.quiet_targets.erase(view.unit_id)

static func release_quiet_w34c(game: Node3D) -> void:
	# The mission has committed these destinations. Let their visual tails finish
	# under the player handoff instead of holding the phase open.
	for view in game.quiet_motions:
		if not is_instance_valid(view): continue
		var destination: Vector3 = game.quiet_targets.get(view.unit_id, view.position)
		if view.motion != null and view.motion.is_running():
			view.motion.finished.connect(func() -> void:
				if is_instance_valid(view): view.position = destination)
		else: view.position = destination
	game.quiet_motions.clear()
	game.quiet_targets.clear()

static func play(game: Node3D, events: Array[Dictionary], _sequence: int) -> void:
	for event in events:
		if str(event.kind) != "move": await flush_for_event(game, event)
		await show_event(game, event)
	await flush_quiet(game)

static func show_event(game: Node3D, event: Dictionary) -> void:
	var actor: Node3D = game.views.get(int(event.get("actor", -1)))
	var kind := str(event.kind)
	var reaction := kind in ["intent", "attack", "push"] and bool(event.get("reaction", false))
	var reaction_names := {"watcher": "", "target": ""}
	if game.cam.skip_requested: W31ECard.clear(game, true); Contact46.hide(game)
	var quiet_offscreen := false
	if game.playing_enemy_events and kind in ["move", "reload"] and actor != null:
		quiet_offscreen = not EnemyTiming.on_screen(game, actor.position)
		if kind == "move":
			var path_points: Array[Vector3] = []
			for tile in event.get("path", [event.to]): path_points.append(_point(game.mission, tile))
			quiet_offscreen = not EnemyTiming.visible_move(game, _point(game.mission, event.from), path_points)
	if quiet_offscreen:
		var quiet_reason := str(event.get("reason27", event.get("intent_reason24", event.get("intent_reason", ""))))
		if quiet_reason != "": game.phase_banner.text = quiet_reason; game.phase_banner.visible = true
	if game.playing_enemy_events and not quiet_offscreen and kind in ["intent", "attack", "push", "overwatch", "reload", "objective_attack", "vip_attack"]:
		var actor_id := int(event.get("actor", -1))
		var reason := str(event.get("reason27", event.get("intent_reason24", event.get("intent_reason", ""))))
		if reason == "" and game.mission.has_method("intent_explain27"): reason = str(game.mission.call("intent_explain27", event))
		if reason == "" and game.mission.has_method("intent_reason24"): reason = str(game.mission.call("intent_reason24", event))
		if reason != "": game.phase_banner.text = reason; game.phase_banner.visible = true
		var card: PanelContainer = W31ECard.current(game)
		if not game.cam.skip_requested and (card == null or int(card.get_meta("actor_id", -1)) != actor_id):
			var unit: Dictionary = game.mission.unit_by_id(actor_id)
			if int(unit.get("hp", 0)) > 0:
				W31ECard.show_actor(game, unit, reason)
	if reaction:
		var watcher: Dictionary = game.mission.unit_by_id(int(event.actor))
		var target: Dictionary = game.mission.unit_by_id(int(event.target))
		reaction_names = {"watcher": str(watcher.get("name", "Watcher")), "target": str(target.get("name", "Target"))}
		game.cam.trace.append("reaction_%s_to_%s" % [reaction_names.watcher, reaction_names.target])
		game.phase_banner.text = "REACTION FIRE"; game.phase_banner.visible = true
		var victim: Node3D = game.views.get(int(event.target))
		if victim != null:
			if victim.motion != null and victim.motion.is_running(): victim.motion.kill()
			victim.position = _point(game.mission, event.to)
		if not game.cam.skip_requested:
			await game.cam.frame(_point(game.mission, event.from), _point(game.mission, event.from), "w46_reaction")
			Contact46.show(game, "OVERWATCH / REACTION FIRE", _point(game.mission, event.from))
			Contact46.cue(game, "reaction")
			await game.cam.wait(0.16, true)
	if kind == "intent":
		var a: Dictionary = game.mission.unit_by_id(int(event.actor))
		var t: Dictionary = game.mission.unit_by_id(int(event.target))
		if int(a.get("hp", 0)) <= 0 or int(t.get("hp", 0)) <= 0: return
		await game.cam.frame(_point(game.mission, event.from), _point(game.mission, event.to), str(event.mode))
		if game.playing_enemy_events and not reaction:
			Contact46.show(game, Contact46.odds(event), _point(game.mission, event.from))
			await game.cam.wait(0.16, true)
		game.cam.trace.append("resolve_%d" % int(event.actor))
		var intent_info: Dictionary = event.get("info", {})
		event = game.mission.resolve_intent(event)
		if event.is_empty():
			Contact46.hide(game)
			game.cam.finish()
			return
		event.flanked = bool(intent_info.get("flanked", false))
		game.mission.action_events.erase(event)
		kind = str(event.kind)
	elif kind in ["attack", "push"] and not bool(event.get("framed", false)):
		await game.cam.frame(_point(game.mission, event.from), _point(game.mission, event.to), str(event.get("mode", "push")))
	match kind:
		"objective_attack", "vip_attack":
			game._refresh()
			var to := _point(game.mission,event.to,1.0)
			var from := actor.position + Vector3.UP if actor != null else _point(game.mission, event.get("from", event.to), 1.0)
			await game.cam.frame(from, to, "objective")
			game.fx.bolt(from, to, true, false)
			var hp := Events.objective_hp(game, kind)
			game.fx.float_text(to + Vector3.UP * 0.7, "GATE %d HP  -%d" % [hp, int(event.damage)] if kind == "objective_attack" else "VIP %d HP  -%d" % [hp, int(event.damage)], Color("ffad8d"))
			var source: Dictionary = game.mission.unit_by_id(int(event.actor))
			game.phase_banner.text = "%s HIT  •  %d HP  •  %s" % ["GATE" if kind == "objective_attack" else "VIP", hp, str(source.get("name", "ENEMY"))]
			game.phase_banner.visible = true
			W31ECard.result(game, int(event.actor), "HIT")
			Events.emit(game, "objective_hit", event, to, {"source_pos":from})
			Events.cue(game, "objective_hit")
			await game.cam.hold_drama_w34c()
		"reinforcement":
			game._refresh_figures()
			game.fx.float_text(_point(game.mission,event.at,1.8),"REINFORCEMENTS",Color("ffad8d"))
			Events.emit(game, "reinforce", event, _point(game.mission,event.at))
			await game.cam.hold_drama_w34c()
		"activation":
			game._refresh_figures()
			actor = game.views.get(int(event.actor))
			if actor != null: actor.position = _point(game.mission, event.at)
			var unit: Dictionary = game.mission.unit_by_id(int(event.actor))
			var group_id := int(unit.get("group", -1))
			if Contact46.first_group(game, group_id):
				game.last_reveal_group = group_id
				var members: Array = []
				var center := Vector3.ZERO
				for enemy in game.mission.living("enemy"):
					if int(enemy.get("group", -2)) != group_id: continue
					members.append(enemy)
					center += _point(game.mission, Shot.pos(enemy))
				if not members.is_empty(): center /= float(members.size())
				var pressure_script: Script = Pressure
				var info: Dictionary = pressure_script.call("reveal_info", game.mission, members) if pressure_script.has_method("reveal_info") else {}
				game.phase_banner.text = str(info.get("title", "PATROL ALERTED"))
				game.phase_banner.visible = true
				var reveal_started := Time.get_ticks_msec()
				await game.cam.frame(center, center, "w46_reveal")
				Contact46.show(game, "POD SPOTTED", center)
				Contact46.spotted(game, members)
				Events.emit(game, "reveal", event, center, {"group":group_id, "count":members.size(), "title":game.phase_banner.text})
				Events.cue(game, "alert")
				Events.music(game, "contact")
				await Contact46.reveal_wait(game, reveal_started)
		"move":
			if actor == null:
				game._refresh_figures(); actor = game.views.get(int(event.actor))
			if actor != null:
				actor.position = _point(game.mission, event.from)
				var points: Array[Vector3] = []
				var stop: Vector2i = event.to
				for queued in game.mission.action_events:
					if str(queued.get("kind", "")) in ["intent", "attack", "push"] and bool(queued.get("reaction",false)) and int(queued.target) == int(event.actor): stop = queued.to; break
				var remainder: Array[Vector3] = []
				var past := false
				for p in event.get("path", [event.to]):
					if past: remainder.append(_point(game.mission,p))
					else: points.append(_point(game.mission,p))
					if p == stop: past = true
				if not remainder.is_empty():
					game.presentation_routes[int(event.actor)] = remainder
					var remaining_segments24: Array = preload("res://scripts/w24_threat_route.gd").segments(game.mission, event.get("path", [event.to]), event.from).slice(points.size()) if game.mission.has_method("route_segments24") else []
					game.presentation_route_meta24[int(event.actor)] = {"dash":bool(event.get("dash24", false)), "segments":remaining_segments24}
				if not game.cam.skip_requested and not quiet_offscreen and not game.cam.fast_forward_w34c:
					var route24: Array = event.get("path", [event.to])
					var segments24: Array = preload("res://scripts/w24_threat_route.gd").segments(game.mission, route24, event.from) if game.mission.has_method("route_segments24") else []
					if actor.has_method("travel24"): actor.travel24(points, bool(event.get("dash24", false)), segments24.slice(0, points.size()))
					else: actor.travel(points)
					if game.playing_enemy_events and actor.motion != null: actor.motion.set_speed_scale(EnemyTiming.move_speed_scale())
					if not game.quiet_motions.has(actor): game.quiet_motions.append(actor)
					game.quiet_targets[int(event.actor)] = _point(game.mission, stop)
				else: actor.position = _point(game.mission, stop)
		"attack", "push":
			await impact(game, event)
			if reaction and not game.playing_enemy_events and not game.cam.skip_requested: await game.cam.wait(0.24, true)
			if reaction and game.hud_controls.phone != null and game.hud_controls.phone.has_method("w36_show_enemy_callout"):
				game.hud_controls.phone.call("w36_show_enemy_callout", reaction_names.watcher, "%s reacts" % reaction_names.target, "Hit" if int(event.get("damage", 0)) > 0 else "Miss")
		"overwatch", "reload":
			if actor != null:
				if not quiet_offscreen: await game.cam.frame(actor.position, actor.position, "reveal")
				game.fx.float_text(actor.position + Vector3.UP * 1.7, kind.to_upper(), Color("f2ba47"))
				if kind == "reload": actor.act("reload")
			if kind == "overwatch": await game.cam.hold_drama_w34c()
			elif not quiet_offscreen: await game.cam.wait(0.2)
		"cover_break":
			FeelBeats24.clutch(game, event, _point(game.mission, event.get("at", Vector2i.ZERO)))
			FeelBeats24.cue(game, "cover_break", _point(game.mission, event.get("at", Vector2i.ZERO)))
	if kind != "move": game.cam.finish()
	if kind != "move": Contact46.hide(game)
	if game.cam.skip_requested: W31ECard.clear(game, true)
	decorate(game)

static func decorate(game: Node3D) -> void:
	for u in game.mission.units:
		if not u.has("visual_tint") or int(u.get("hp",0)) <= 0: continue
		var view: Node3D = game.views.get(int(u.id))
		if view == null or view.has_meta("enemy11_tinted"): continue
		view.set_meta("enemy11_tinted",true)
		view.model.scale = Vector3.ONE * 1.2 * float(u.get("visual_scale",1.0))
		var overlay := StandardMaterial3D.new()
		overlay.albedo_color = Color(str(u.visual_tint),0.32)
		overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_tint(view.model,overlay)

static func _tint(node: Node, overlay: Material) -> void:
	# Keep the side rim and chest band on meshes already decorated for readability.
	if node is MeshInstance3D and not node.has_meta("gfx_rim"): node.material_overlay = overlay
	for child in node.get_children(): _tint(child,overlay)

static func impact(game: Node3D, event: Dictionary) -> void:
	var from := _point(game.mission, event.from, 1.15)
	var to := _point(game.mission, event.to, 1.1)
	var mode := str(event.get("mode", "push"))
	var actor: Node3D = game.views.get(int(event.actor))
	var victim: Node3D = game.views.get(int(event.target))
	if actor != null: actor.face(to); actor.act("cast" if mode == "push" else "swing" if mode == "strike" else "shoot")
	if mode == "push": game.fx.shockwave(from, to); game.sound.play("push")
	elif mode == "strike": game.fx.saber(from, to); game.sound.play("saber_swing")
	else: game.fx.bolt(from, to, bool(event.get("enemy", false)), int(event.damage) == 0); game.sound.play("shot")
	await game.cam.wait(0.28 if mode == "push" else 0.16 if mode == "strike" else clampf(from.distance_to(to) / 38.0, 0.11, 0.31), game.playing_enemy_events)
	var damage := int(event.damage)
	var outcome := str(event.get("outcome", ""))
	if damage > 0:
		if not game.playing_enemy_events and not game.cam.skip_requested:
			Impact31.apply_hit_shake(game.camera, 2.0, 50)
			var contact_node := Node3D.new(); contact_node.name = "W31CContactAnchor"; game.fx.add_child(contact_node); contact_node.position = to
			Impact31.enlarge_contact_flash(contact_node, game.fx.contact_scale27(to) if game.fx.has_method("contact_scale27") else 2.0)
		Events.emit(game, "hit", event, to)
		Events.cue(game, "saber_hit" if mode == "strike" else "hit")
		Events.music(game, "contact")
		if bool(event.get("flanked", false)): Events.emit(game, "flank", event, to)
		if outcome == "crits": Events.emit(game, "crit", event, to); Events.cue(game, "crit")
		var target_data: Dictionary = game.mission.unit_by_id(int(event.target))
		if str(target_data.get("side", "")) == "player": Events.emit(game, "hurt", event, to)
		if bool(event.killed): Events.emit(game, "kill", event, to); Events.cue(game, "kill")
		if not game.villain_retreat_seen and str(game.mission.objective_state.get("villain_outcome", "")) == "retreated":
			game.villain_retreat_seen = true
			Events.emit(game, "villain_retreat", event, to)
	elif mode != "push":
		Events.emit(game, "miss", event, to, {"result":Feedback38.result_kind(event), "miss_pos":Feedback38.miss_endpoint(from, to)})
		if outcome == "is deflected by": game.sound.play("saber_deflect")
	# The bolt owns the missed-path impact; D35's event now owns its dodge/puff.
	if damage > 0 or mode == "push": FeelBeats24.impact(game, event, from, to, victim)
	else: FeelBeats24.clutch(game, event, to)
	if game.playing_enemy_events: W31ECard.result(game, int(event.actor), Feedback38.result_kind(event))
	Feedback38.show_result(game, event, to)
	if game.playing_enemy_events or bool(event.get("reaction", false)):
		Contact46.show(game, Contact46.result(event), to, Color("ff8278") if damage > 0 else Color("b8ddff"))
	var result_started := Time.get_ticks_msec()
	if game.playing_enemy_events:
		game.cam.trace.append("result_visible_%d" % int(event.actor))
	if int(event.get("armor_lost", 0)) > 0: game.fx.float_text(to + Vector3.UP * 0.15, "SHRED -%d" % int(event.armor_lost), Color("f0c68b"))
	if victim != null:
		if mode == "push": victim.stagger_to(_point(game.mission, event.destination))
		elif damage > 0: victim.act("hit")
		if bool(event.killed):
			var target: Dictionary = game.mission.unit_by_id(int(event.target))
			if str(target.side) == "player": victim.set_downed(true)
			else:
				if victim.has_method("fall24"): victim.call("fall24", -1, to - from)
				else: victim.fall()
				game.views.erase(int(event.target))
	if bool(event.get("killed", false)) and not game.cam.skip_requested and not game.playing_enemy_events: await game.cam.wait(float(kill_hold_ms) / 1000.0)
	if damage > 0 and mode != "strike": game.sound.play("hit")
	if not game.cam.skip_requested and (outcome == "crits" or bool(event.killed)) and not bool(event.get("killcam_played", false)):
		await game.cam.impact_beat(to)
	if victim != null and not bool(event.killed): victim.set_status(game.mission.unit_by_id(int(event.target)))
	if actor != null: actor.set_status(game.mission.unit_by_id(int(event.actor)))
	if game.playing_enemy_events:
		await game.cam.hold_result_w39(result_started, event)
		game.cam.trace.append("result_held_%d" % int(event.actor))
	game.cam.trace.append("impact_%d" % int(event.actor))
	game._sync_terrain()
	if not bool(event.get("killed", false)) and not game.playing_enemy_events: await game.cam.wait(0.10)
