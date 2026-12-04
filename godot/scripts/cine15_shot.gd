extends RefCounted
## Short player-shot camera beats around the existing lit bolt and impact effects.
const Presentation = preload("res://scripts/enemy_presentation.gd")
const JediKillcam = preload("res://scripts/battle16_killcam.gd")

static func play(game: Node3D, event: Dictionary) -> void:
	var camera_on: bool = game.action_camera and not game.cam.skip_requested
	var hidden: Array[Node3D] = []
	if camera_on and str(event.get("mode", "shoot")) in ["shoot", "strike"]:
		for ally in game.mission.living("player"):
			if int(ally.id) == int(event.actor): continue
			var view: Node3D = game.views.get(int(ally.id))
			if view != null and view.visible:
				view.hide(); hidden.append(view)
		if game.hud_controls.aim_ui != null:
			game.hud_controls.aim_ui.panel.hide()
			if game.hud_controls.aim_ui.target_row != null: game.hud_controls.aim_ui.target_row.hide()
			game.hud_controls.aim_ui.sight.hide()
			game.hud_controls.night.chips.hide()
			if game.hud_controls.phone != null: game.hud_controls.phone.odds_plate.hide()
		var to: Vector2i = event.to
		var point := Vector3(float(to.x), 1.2, float(to.y))
		var forward: Vector3 = (point - game.camera.global_position).normalized()
		var tween := game.create_tween()
		tween.tween_property(game.camera, "position", game.camera.position + forward * 0.7, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await game.cam.wait(0.10)
		if tween.is_running(): tween.kill()
		await game.cam.wait(0.06)
		game.cam.trace.append("cine15_push")
	var jedi_close := camera_on and JediKillcam.eligible(game, event)
	if jedi_close:
		await JediKillcam.play(game, event)
		event.killcam_played = true
	if camera_on and bool(event.get("killed", false)) and not jedi_close:
		_fall_focus_on_impact(game, event, int(game.get_meta("w42_kill_impact_ms", 0)))
	await Presentation.show_event(game, event)
	if game.cam.skip_requested and game.has_meta("w42_kill_slow_active"):
		preload("res://scripts/w42_kill_timing.gd").end(game)
		game.remove_meta("w42_kill_slow_active")
	if camera_on and bool(event.get("killed", false)) and not game.cam.skip_requested:
		if not jedi_close:
			if game.cam.return_tween24 != null and game.cam.return_tween24.is_running(): game.cam.return_tween24.kill()
			game.cinematic = true
			var impact_ms := int(game.get_meta("w42_kill_impact_ms", Time.get_ticks_msec()))
			var final_enemy: bool = game.mission.living("enemy").is_empty()
			var remaining := maxf(0.0, (0.82 if final_enemy else 0.70) - float(Time.get_ticks_msec() - impact_ms) / 1000.0)
			if remaining > 0.0: await game.cam.wait(remaining)
			if game.has_meta("w42_kill_slow_active"):
				preload("res://scripts/w42_kill_timing.gd").end(game)
				game.remove_meta("w42_kill_slow_active")
		if not game.cam.skip_requested: game.cam.finish()
	for view in hidden:
		if is_instance_valid(view): view.show()

static func _fall_focus_on_impact(game: Node3D, event: Dictionary, previous_impact: int) -> void:
	var deadline := Time.get_ticks_msec() + 2500
	while is_instance_valid(game) and not game.cam.skip_requested and int(game.get_meta("w42_kill_impact_ms", 0)) <= previous_impact and Time.get_ticks_msec() < deadline:
		await game.get_tree().process_frame
	if not is_instance_valid(game) or game.cam.skip_requested or Time.get_ticks_msec() >= deadline: return
	var tile: Vector2i = event.to
	var at := Vector3(float(tile.x), 1.0, float(tile.y))
	var eye := at + Vector3(2.8, 2.1, 3.2)
	var right: Vector3 = (at - eye).normalized().cross(Vector3.UP).normalized()
	var look := at + right * 1.35 + Vector3.UP * 0.45
	var initial_look: Vector3 = game.camera.position - game.camera.global_basis.z * 8.0
	game.cam.shot_tween46 = game.create_tween().set_parallel(true).set_ignore_time_scale(true)
	game.cam.shot_tween46.tween_property(game.camera, "position", eye, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	game.cam.shot_tween46.tween_property(game.camera, "fov", 48.0, 0.16)
	game.cam.shot_tween46.tween_method(func(point: Vector3) -> void: game.camera.look_at(point, Vector3.UP), initial_look, look, 0.16)
	game.cam.trace.append("cine15_fall_frame")
