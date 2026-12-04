extends RefCounted
const AI = preload("res://scripts/ai.gd")
const Round = preload("res://scripts/combat_round.gd")
const Presentation = preload("res://scripts/enemy_presentation.gd")
const Events = preload("res://scripts/feelcam22_events.gd")
const EnemyTiming = preload("res://scripts/w34c_enemy_timing.gd")
const TurnSweep = preload("res://scripts/w46_turn_sweep.gd")

static func play(game: Node3D) -> void:
	game.playing_enemy_events = true
	game.mission.presentation_active = true
	game.cam.skip_requested = false
	game.cam.fast_forward_w34c = false
	game.phase_banner.text = "ENEMY ACTIVITY  •  TAP TO SPEED UP"
	game.phase_banner.modulate.a = 1.0
	game.phase_banner.visible = false
	game.sound.play("turn")
	await TurnSweep.for_game(game).present(game, "ENEMY ACTIVITY")
	if not is_instance_valid(game) or not game.is_inside_tree(): return
	game.mission.defer_resolution = true
	Round.begin(game.mission)
	Events.emit(game, "enemy_turn_start", {}, game.pivot)
	Events.music(game, "enemy")
	await Presentation.drain(game)
	if not game.villain_seen:
		for enemy in game.mission.living("enemy"):
			if not bool(enemy.get("villain11", false)): continue
			game.villain_seen = true
			var at := Vector3(enemy.x, 0, enemy.y)
			await game.cam.frame(at, at, "reveal")
			Events.emit(game, "villain_reveal", {"actor":enemy.id}, at)
			Events.cue(game, "villain")
			Events.music(game, "contact")
			await game.cam.hold_drama_w34c()
			game.cam.finish()
			break
	var fired: Dictionary = {}
	var group_center := Vector3.ZERO
	var group_count := 0
	for near_enemy in game.mission.living("enemy"):
		if not bool(near_enemy.awake): continue
		group_center += Vector3(near_enemy.x, 0, near_enemy.y)
		group_count += 1
		if group_count == 4: break
	if group_count > 0 and EnemyTiming.on_screen(game, group_center / float(group_count)):
		game.cam.trace.append("group_frame_%d" % group_count)
	for enemy in game.mission.living("enemy"):
		if game.mission.result != "": break
		game.cam.trace.append("actor_%d" % int(enemy.id))
		game.mission.enemy_actor(enemy, fired)
		await Presentation.drain(game)
		# Important events finish before the next decision; quiet travel may overlap.
	Presentation.release_quiet_w34c(game)
	game.mission.defer_resolution = false
	Round.finish(game.mission)
	await Presentation.drain(game)
	game.cam.finish()
	Events.emit(game, "enemy_turn_end", {}, game.pivot)
	game.phase_banner.visible = false
	var refreshed := false
	if game.mission.result == "":
		Events.music(game, "contact")
		game.sound.play("turn")
		await TurnSweep.for_game(game).present(game, "YOUR TURN")
		if not is_instance_valid(game) or not game.is_inside_tree(): return
		Events.emit(game, "player_turn_start", {}, game.pivot)
	game.playing_enemy_events = false
	game.mission.presentation_active = false
	game.phase_banner.visible = false
	if game.mission.result == "":
		var next_id: int = preload("res://scripts/input_controls.gd").next_squad(game.mission, game.selected_id, 1, true)
		if next_id >= 0:
			game.selected_id = -1
			game._select(next_id) # Selection already rebuilds figures, HUD and reach.
			refreshed = true
	if not refreshed: game._refresh()
	game.get_node("/root/CampaignFlow").battle_beat(game)
