extends SceneTree
## Controlled engine fixtures; captures do not establish touch or audible playback.
const Phone = preload("res://scripts/phone_layout.gd")
const Campaign = preload("res://scripts/campaign/state.gd")
const Card = preload("res://scripts/w31e_enemy_card.gd")
const Presentation = preload("res://scripts/enemy_presentation.gd")
const Feedback = preload("res://scripts/w38hit_feedback.gd")
const Impact35 = preload("res://scripts/w31c_impact.gd")
const OUT := "/home/jess/projects/tw-logs/w38/lane-hit/"
const CASES := [
	{"result":"HIT", "outcome":"hits", "damage":3, "events":["hit"]},
	{"result":"MISS", "outcome":"misses", "damage":0, "events":["miss"]},
	{"result":"CRIT", "outcome":"crits", "damage":6, "events":["hit", "crit"]},
	{"result":"DEFLECT", "outcome":"deflected", "damage":0, "events":["miss"]},
	{"result":"KILL", "outcome":"hits", "damage":8, "events":["hit", "kill"]},
]
var checks := 0
var failures := 0

class NoHookPhone extends RefCounted:
	var source
	func _get(property: StringName) -> Variant: return source.get(property)
	func hud_safe_rect28() -> Rect2: return source.hud_safe_rect28()
	func refresh(force: bool = false) -> void: source.refresh(force)
	func queue_radio(speaker: String, words: String, priority: int = 1) -> void: source.queue_radio(speaker, words, priority)
	func _update_group_reveal() -> void: source._update_group_reveal()
	func w36_show_enemy_callout(actor_name: String, reason: String, result: String) -> void: source.w36_show_enemy_callout(actor_name, reason, result)

class HookPhone extends "res://scripts/hud_phone.gd":
	var calls: Array[Dictionary] = []
	func w38bar_show_impact_result(actor_name: String, result: String, damage: int) -> void:
		calls.append({"actor":actor_name, "result":result, "damage":damage})

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func frames(count: int) -> void:
	for i in count: await process_frame

func battle() -> Node3D:
	var flow: Node = root.get_node("CampaignFlow")
	var campaign = Campaign.new()
	campaign.state.flow_stage = "battle"
	var squad: Array = campaign.state.roster.slice(0, 5).map(func(member): return member.id)
	campaign.state.pending_mission = {"mission_id":"rescue", "squad":squad, "fewer":0}
	flow.campaign = campaign; flow.story = campaign.story; flow.active = true
	var game: Node3D = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await frames(18)
	game.demo_mode = true; game.animate_headless = true; game.set_process(false)
	game.phase_banner.hide(); game.action_camera = false
	var actor: Dictionary = game.mission.living("player")[0]
	var enemy: Dictionary = game.mission.living("enemy")[0]
	enemy.x = int(actor.x) + 3; enemy.y = int(actor.y) - 2
	enemy.awake = true; enemy.spotted = true
	game._refresh_figures()
	game.pivot = Vector3((float(actor.x) + float(enemy.x)) * 0.5, 0, (float(actor.y) + float(enemy.y)) * 0.5)
	game.zoom = 14.0; game._update_camera(); game._refresh()
	await frames(4)
	return game

func attack(actor: Dictionary, target: Dictionary, spec: Dictionary) -> Dictionary:
	return {"kind":"attack", "actor":int(actor.id), "target":int(target.id),
		"from":Vector2i(actor.x, actor.y), "to":Vector2i(target.x, target.y),
		"mode":"shoot", "enemy":str(actor.side) == "enemy", "outcome":str(spec.outcome),
		"damage":int(spec.damage), "killed":spec.result == "KILL", "framed":true}

func run_impact(game: Node3D, event: Dictionary, state: Dictionary) -> void:
	await Presentation.impact(game, event)
	state.done = true
	state.finished_ms = Time.get_ticks_msec()

func radio(game: Node3D) -> Control:
	var comms = game.get_meta("story_comms")
	comms.show_radio("Kira Venn", "Kira Venn", "Enemy contact. I have the shot.", 2)
	if comms.fade != null: comms.fade.kill()
	await frames(2)
	return comms.card

func cue_nodes() -> Array[Node]:
	return get_nodes_in_group("w38_impact_results").filter(func(node: Node): return not node.is_queued_for_deletion())

func safe_label(label: Label, active_radio: Control, game: Node3D) -> bool:
	var rect := label.get_global_rect()
	if not game.get_viewport().get_visible_rect().encloses(rect) or rect.intersects(active_radio.get_global_rect()): return false
	var summary: Control = game.hud_controls.phone.objective_summary
	return summary == null or not summary.is_visible_in_tree() or not rect.intersects(summary.get_global_rect())

func capture(result: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.get_size() == Vector2i(844, 390), result + " capture is 844x390")
	if image != null:
		check(image.save_png(OUT + "after-" + result.to_lower() + "-844x390.png") == OK, result + " capture saved")

func fallback_case(game: Node3D, actor: Dictionary, target: Dictionary, spec: Dictionary) -> void:
	var cleanup_started := Time.get_ticks_msec()
	while not cue_nodes().is_empty() and Time.get_ticks_msec() - cleanup_started < 10000: await process_frame
	check(cue_nodes().is_empty(), str(spec.result) + " starts with prior result retired")
	var result := str(spec.result)
	var event := attack(actor, target, spec)
	var victim: Node3D = game.views[int(target.id)]
	var model_origin: Vector3 = victim.model.position
	var active_radio: Control = await radio(game)
	check(active_radio.is_visible_in_tree() and active_radio.modulate.a > 0.9, result + " radio active")
	var seen: Array[Dictionary] = []
	var observed := {"flash":false, "flinch":false, "crit_mark":false, "miss_mark":false,
		"puff_path":false, "marker_path":false, "marker_screen":false, "miss_shape":PackedVector2Array(), "miss_color":Color.WHITE}
	var from: Vector3 = Presentation._point(game.mission, event.from, 1.15)
	var to: Vector3 = Presentation._point(game.mission, event.to, 1.1)
	var direction := (to - from).normalized()
	var expected_miss := to + direction * 1.35 + direction.cross(Vector3.UP).normalized() * 0.55
	var expected_scorch := Vector3(expected_miss.x, maxf(0.018, expected_miss.y - 1.08), expected_miss.z)
	var scorches_before: Dictionary = {}
	for scorch in game.fx._scorches: scorches_before[scorch.get_instance_id()] = true
	var observed_scorches: Dictionary = {}
	var observer := func(kind: String, _actor: String, target_id: String, context: Dictionary) -> void:
		if target_id != str(target.id) or kind not in ["hit", "miss", "crit", "kill"]: return
		seen.append({"kind":kind, "context":context.duplicate()})
		if kind == "hit":
			var meshes: Array[MeshInstance3D] = []
			Impact35._meshes(victim.model, meshes)
			observed.flash = meshes.any(func(mesh: MeshInstance3D): return mesh.has_meta("d35_flash_active"))
			observed.flinch = victim.impact_motion35 != null and victim.impact_motion35.is_running()
	game.battle_event.connect(observer)
	var state := {"done":false, "finished_ms":0}
	run_impact(game, event, state)
	var started := Time.get_ticks_msec()
	while cue_nodes().is_empty() and Time.get_ticks_msec() - started < 2500: await process_frame
	var nodes := cue_nodes()
	check(nodes.size() == 1, result + " creates exactly one fallback result")
	var label := nodes[0] as Label if nodes.size() == 1 else null
	var first_result_ms := Time.get_ticks_msec()
	var distinct: Dictionary = {}
	var geometry_ok := true
	var peak_dodge := 0.0
	var samples := 0
	var captured := false
	var simulation_elapsed := 0.0
	while simulation_elapsed < 1.1 and Time.get_ticks_msec() - first_result_ms < 10000:
		for node in cue_nodes(): distinct[node.get_instance_id()] = true
		for scorch in game.fx._scorches:
			if not scorches_before.has(scorch.get_instance_id()): observed_scorches[scorch.get_instance_id()] = scorch.position.distance_to(expected_scorch) < 0.001
		if is_instance_valid(label) and label.visible and label.modulate.a > 0.05:
			samples += 1
			geometry_ok = geometry_ok and safe_label(label, active_radio, game)
		if is_instance_valid(victim): peak_dodge = maxf(peak_dodge, victim.model.position.distance_to(model_origin))
		for mark in get_nodes_in_group("w38_impact_marks"):
			if str(mark.get_meta("result", "")) == "CRIT": observed.crit_mark = true
			if str(mark.get_meta("result", "")) == result and result in ["MISS", "DEFLECT"]:
				observed.miss_mark = true
				observed.marker_path = Vector3(mark.get_meta("world_pos", Vector3.INF)).distance_to(expected_miss) < 0.001
				if mark is Line2D:
					observed.marker_screen = mark.global_position.distance_to(game.camera.unproject_position(expected_miss)) < 3.0
					observed.miss_shape = mark.points
					observed.miss_color = mark.default_color
		for child in root.get_children():
			if child is CPUParticles2D and child.name == "D35MissPuff":
				observed.puff_path = child.position.distance_to(game.camera.unproject_position(expected_miss)) < 3.0
		if not captured and simulation_elapsed >= (0.20 if result == "KILL" else 0.045):
			captured = true
			if label != null:
				check(label.text == ("%s -%d" % [result, int(spec.damage)] if int(spec.damage) > 0 else result), result + " label has exact outcome and damage")
				check(label.is_visible_in_tree() and label.modulate.a > 0.5 and label.get_theme_font_size("font_size") >= 23, result + " result visibly readable")
				check(str(label.get_meta("result", "")) == result and int(label.get_meta("damage", -1)) == int(spec.damage), result + " cue payload matches event")
			await capture(result)
		await process_frame
		simulation_elapsed += root.get_process_delta_time()
	check(samples > 0 and geometry_ok, result + " result remains in viewport and clears active radio/objective")
	check(distinct.size() == 1, result + " emits no duplicate fallback while animating")
	check(bool(state.done), result + " shared presentation completes")
	var kinds: Array = seen.map(func(item: Dictionary): return item.kind)
	check(kinds == spec.events, result + " emits correct ordered battle events: " + str(kinds))
	check(seen.all(func(item: Dictionary): return int(item.context.get("damage", -1)) == int(spec.damage)), result + " event damage matches deterministic outcome")
	if int(spec.damage) > 0:
		check(observed.flash and observed.flinch, result + " retains D35 flash and directional flinch")
		check(bool(observed.crit_mark) == (result == "CRIT"), result + " crit accent is distinct from ordinary hit/kill")
	else:
		check(seen.size() == 1 and str(seen[0].context.get("result", "")) == result, result + " miss event retains precise outcome")
		check(seen.size() == 1 and Vector3(seen[0].context.get("miss_pos", Vector3.INF)).distance_to(expected_miss) < 0.001, result + " event records actual missed bolt endpoint")
		check(observed.miss_mark and observed.marker_path and observed.marker_screen and observed.puff_path, result + " marker and D35 puff land on missed path")
		check(observed_scorches.size() == 1 and observed_scorches.values().all(func(correct: bool): return correct), result + " bolt makes one contact at its actual endpoint")
		check(peak_dodge > 0.06 and victim.alive, result + " victim visibly reacts without falling")
		check(victim.model.position.distance_to(model_origin) < 0.02, result + " reaction returns model to original position")
		game.set_meta("w38_test_" + result.to_lower(), {"shape":observed.miss_shape, "color":observed.miss_color})
	if result == "KILL":
		check(not victim.alive and not game.views.has(int(target.id)) and victim.route_beats27.any(func(beat: String): return beat.begins_with("fall_")), "KILL starts existing fall and removes living view")
		check(Presentation.kill_hold_ms == 300 and int(state.finished_ms) - first_result_ms >= 280, "KILL retains 300 ms hold")
	else: check(victim.alive and game.views.has(int(target.id)), result + " leaves victim standing")
	game.battle_event.disconnect(observer)
	await frames(3)

func edge_cases(game: Node3D) -> void:
	var active_radio: Control = await radio(game)
	var event := attack(game.mission.living("player")[0], game.mission.living("enemy")[0], CASES[2])
	for point in [Vector2(-80, -60), Vector2(840, -60), Vector2(-80, 385), Vector2(840, 385), active_radio.get_global_rect().get_center()]:
		var at: Vector3 = game.camera.project_position(point, 12.0)
		Feedback.show_result(game, event, at)
		var nodes := cue_nodes()
		var label := nodes[0] as Label if nodes.size() == 1 else null
		await frames(3)
		check(label != null and safe_label(label, active_radio, game), "floating result clamps edge/radio position " + str(point))
		if label != null:
			check(label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "floating result does not intercept touch")
			label.queue_free()
		await frames(2)
	var target_point: Vector3 = Presentation._point(game.mission, event.to, 1.1)
	Feedback.show_result(game, event, target_point)
	Feedback.show_result(game, event, target_point)
	await frames(3)
	var rapid := cue_nodes()
	check(rapid.size() == 2 and not (rapid[0] as Control).get_global_rect().intersects((rapid[1] as Control).get_global_rect()), "rapid same-target results remain separate")
	check(rapid.size() == 2 and rapid.all(func(node: Node): return safe_label(node as Label, active_radio, game)), "rapid results remain on screen and clear radio/objective")
	for node in rapid: node.queue_free()
	await frames(3)

func hook_cases(game: Node3D) -> void:
	var actual_phone = game.hud_controls.phone
	var hook := HookPhone.new()
	# Copy the real UI references so incidental layout code remains realistic.
	for property in actual_phone.get_property_list():
		if str(property.name) != "script" and int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			hook.set(str(property.name), actual_phone.get(str(property.name)))
	game.hud_controls.phone = hook
	var actor: Dictionary = game.mission.living("player")[0]
	var target: Dictionary = game.mission.living("enemy")[0]
	for spec in CASES:
		hook.calls.clear()
		await Presentation.impact(game, attack(actor, target, spec))
		check(hook.calls == [{"actor":str(actor.name), "result":str(spec.result), "damage":int(spec.damage)}], str(spec.result) + " BAR hook receives one correct actor/result/damage")
		check(cue_nodes().is_empty(), str(spec.result) + " BAR hook suppresses floating fallback")
		await create_timer(0.45).timeout
	game.hud_controls.phone = actual_phone

func enemy_case(game: Node3D) -> void:
	var actor: Dictionary = game.mission.living("enemy")[0]
	var target: Dictionary = game.mission.living("player")[0]
	game.playing_enemy_events = true
	var card := Card.show_actor(game, actor, "Using cover")
	await Presentation.impact(game, attack(actor, target, CASES[0]))
	var point: Vector2 = game.camera.unproject_position(game.views[int(actor.id)].global_position + Vector3.UP)
	check(card.get_node("CardLines/ActionResult").text == "HIT", "compact enemy card preserves exact HIT baseline label")
	check(game.get_viewport().get_visible_rect().has_point(point) and not card.get_global_rect().has_point(point), "acting enemy remains visible outside compact card")
	var nodes := cue_nodes()
	check(nodes.size() == 1 and not (nodes[0] as Control).get_global_rect().has_point(point), "result leaves acting enemy visible")
	game.playing_enemy_events = false
	Card.clear(game, true)
	await create_timer(1.1).timeout

func run() -> void:
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	Phone.test_window_size = Vector2i(844, 390)
	root.get_node("Graphics").effective = "low"
	root.size = Vector2i(844, 390); root.content_scale_size = root.size
	if DisplayServer.get_name() != "headless": DisplayServer.window_set_size(root.size)
	var game: Node3D = await battle()
	var actual_phone = game.hud_controls.phone
	var no_hook := NoHookPhone.new(); no_hook.source = actual_phone
	game.hud_controls.phone = no_hook
	check(not game.hud_controls.phone.has_method("w38bar_show_impact_result"), "absent BAR hook explicitly exercises fallback")
	await edge_cases(game)
	var actor: Dictionary = game.mission.living("player")[0]
	var target: Dictionary = game.mission.living("enemy")[0]
	for spec in CASES: await fallback_case(game, actor, target, spec)
	var miss: Dictionary = game.get_meta("w38_test_miss", {})
	var deflect: Dictionary = game.get_meta("w38_test_deflect", {})
	check(not miss.is_empty() and not deflect.is_empty() and (miss.shape != deflect.shape or miss.color != deflect.color), "DEFLECT has a distinct visual accent from MISS")
	game.hud_controls.phone = actual_phone
	game.queue_free(); await frames(5)
	game = await battle()
	actual_phone = game.hud_controls.phone
	no_hook = NoHookPhone.new(); no_hook.source = actual_phone
	game.hud_controls.phone = no_hook
	await enemy_case(game)
	game.hud_controls.phone = actual_phone
	await hook_cases(game)
	game.queue_free(); await frames(5)
	Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_scale = 0
	Phone.test_window_size = Vector2i.ZERO
	print("W38HIT RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
