extends SceneTree
## Battle composition and presentation checks at the phone and desktop sizes.
const InputControls = preload("res://scripts/input_controls.gd")
const Shot = preload("res://scripts/shot.gd")
const Quality = preload("res://scripts/graphics_settings.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Camera = preload("res://scripts/battle11_camera.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(message)

func body_bounds(game, unit: Dictionary) -> Rect2:
	var at: Vector3 = game.views[int(unit.id)].global_position
	var bounds := Rect2()
	var first := true
	for x in [-0.3, 0.3]:
		for y in [0.2, 1.85]:
			for z in [-0.3, 0.3]:
				var screen: Vector2 = game.camera.unproject_position(at + Vector3(x, y, z))
				if first: bounds = Rect2(screen, Vector2.ZERO); first = false
				else: bounds = bounds.expand(screen)
	return bounds

func check_tactical(game, unit: Dictionary, label: String) -> void:
	var bounds := body_bounds(game, unit)
	var board: Rect2 = game.hud_controls.hud_safe_rect28()
	check(board.encloses(bounds), "%s selected soldier clears the phone HUD: %s within %s" % [label, bounds, board])
	var middle := Rect2(board.position + board.size * 0.2, board.size * 0.6)
	check(middle.has_point(bounds.get_center()), "%s selected soldier stays in the middle of the board: %s" % [label, bounds.get_center()])

func check_phone_targets(game, size: Vector2i, label: String) -> void:
	var phone = game.hud_controls.phone
	var view: Rect2 = game.get_viewport().get_visible_rect()
	var to_css := Vector2(size) / view.size
	var badge: Button = game.hud_controls.backup_picker40.badge
	var objective: Rect2 = phone.objective_summary.get_global_rect()
	check(not objective.intersects(badge.get_global_rect()) and not objective.intersects(phone.menu_button.get_global_rect()), "%s %s objective, backup and menu occupy separate hit regions" % [size, label])
	var text_width := badge.size.x - badge.get_theme_stylebox("normal").get_minimum_size().x
	if badge.icon != null: text_width -= badge.get_theme_constant("icon_max_width") + badge.get_theme_constant("h_separation")
	for line in badge.text.split("\n"):
		var rendered := badge.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, badge.get_theme_font_size("font_size")).x
		check(rendered <= text_width, "%s %s backup label fully fits: %s" % [size, label, line])
	var controls: Array[Control] = [phone.menu_button, phone.threat_chip, phone.more_button, phone.end_button, badge]
	for child in phone.unit_plate_row.get_children():
		if child is Button: controls.append(child)
	controls.append_array(phone.ability_buttons)
	controls.append_array(phone.camera_rail.get_children())
	var aim = game.hud_controls.aim_ui
	if aim.panel.is_visible_in_tree():
		controls.append_array([aim.confirm, aim.cancel])
		for child in aim.targets.get_parent().get_children():
			if child is Button: controls.append(child)
		controls.append_array(aim.targets.get_children())
	var smallest := Vector2(INF, INF)
	var count := 0
	for control in controls:
		if not control.is_visible_in_tree(): continue
		var hit := control.get_global_rect().intersection(view)
		var parent := control.get_parent()
		while parent is Control:
			if parent.clip_contents or parent is ScrollContainer: hit = hit.intersection(parent.get_global_rect())
			parent = parent.get_parent()
		var css_size := hit.size * to_css
		smallest = smallest.min(css_size)
		count += 1
		check(css_size.x >= 40.0 and css_size.y >= 40.0, "%s %s %s hit target reaches 40 CSS px: %s" % [size, label, control.name, css_size])
	check(count >= 8, "%s %s phone retains its interactive controls" % [size, label])
	print("BATTLE14 CSS ", size, " DPR ", Phone.device_scale(), " ", label, " count=", count, " minimum=", smallest)

func check_portrait_objective(game) -> void:
	var mission = game.mission
	var saved_spec: Dictionary = mission.spec
	var saved_state: Dictionary = mission.objective_state
	mission.spec = saved_spec.duplicate(true)
	mission.spec.family = "defend"
	mission.spec.objective = {"points": [[5, 5]], "zone_radius": 2, "hold_turns": 6}
	mission.objective_state = {"phase": "primary", "relay_hp": 30, "held": 2}
	var hud = game.hud_controls.phone
	hud._refresh_objective40()
	var label: Label = hud.objective_summary
	var header: Control = hud.overlay.get_node("PhoneTopBackground")
	var lines := label.text.split("\n")
	check(lines.size() == 3 and lines[0] == "GATE 30 HP" and lines[1].ends_with("2/6"), "portrait displays gate HP, hold progress and zone counts in three lines")
	check(header.get_global_rect().encloses(label.get_global_rect()) and label.get_line_height() * lines.size() <= label.size.y, "portrait objective stays within the header")
	for line in lines:
		var width := label.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		check(width <= label.size.x, "portrait objective line fits: " + line)
	check(label.tooltip_text.contains("6 uncontested enemy-phase endings") and label.tooltip_text.contains("Inside now:"), "portrait preserves the full objective and hold-zone details")
	mission.spec = saved_spec
	mission.objective_state = saved_state
	hud._refresh_objective40()

func run() -> void:
	check(Quality.effective_tier("high", "gl_compatibility") == "low", "Compatibility remains Low")
	var graphics := root.get_node_or_null("Graphics")
	for connection in root.size_changed.get_connections():
		if connection.callable.get_object() == graphics: root.size_changed.disconnect(connection.callable)
	for size in [Vector2i(956, 440), Vector2i(844, 390), Vector2i(390, 844), Vector2i(1366, 768)]: await exercise(size)
	print("BATTLE14 TEST RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func exercise(size: Vector2i) -> void:
	var phone := size.x < 1000
	Phone.test_touch = int(phone)
	Phone.test_mobile = int(phone)
	Phone.test_scale = 3 if phone else 1
	Phone.test_window_size = size * int(Phone.test_scale)
	DisplayServer.window_set_size(size)
	root.size = size
	root.content_scale_size = size
	root.content_scale_factor = 1.2 if phone else 1.0
	for i in range(5): await process_frame
	var game = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.demo_mode = true
	game.set_process(false)
	if phone:
		var first: Dictionary = game.mission.unit_by_id(game.selected_id)
		check_tactical(game, first, "phone start %s" % size)
		check(game.zoom >= Camera.start_zoom(game.mission), "%s opening camera frames the squad and approach" % size)
		check_phone_targets(game, size, "tactical")
		if size.y > size.x: check_portrait_objective(game)
		var squad: Array[Dictionary] = game.mission.living("player")
		if squad.size() > 1:
			game._select(int(squad[1].id))
			if game.camera_tween != null and game.camera_tween.is_running(): game.camera_tween.kill()
			game.pivot = Vector3(squad[1].x, 0, squad[1].y)
			game.zoom = Camera.selected_zoom(game.mission)
			game._update_camera()
			game.cam.center_selected_safe40()
			check_tactical(game, squad[1], "phone second %s" % size)
	var actor: Dictionary = {}
	for unit in game.mission.living("player"):
		if "shoot" in unit.get("kit", []): actor = unit; break
	check(not actor.is_empty(), "shooter exists at %s" % size)
	if actor.is_empty(): game.queue_free(); return
	game._select(int(actor.id))
	if game.camera_tween != null and game.camera_tween.is_running(): game.camera_tween.kill()
	game.pivot = Vector3(actor.x, 0, actor.y)
	game.zoom = Camera.selected_zoom(game.mission)
	game._update_camera()
	if phone and size.x > size.y:
		game.cam.center_selected_safe40()
		var board: Rect2 = game.hud_controls.hud_safe_rect28()
		var cover_visible := false
		for y in range(game.mission.spec.height):
			for x in range(game.mission.spec.width):
				if Shot.cover(game.mission, Vector2i(x, y), Vector2i(x + 2, y)) <= 0: continue
				var screen: Vector2 = game.camera.unproject_position(Vector3(x, 0.5, y))
				if board.has_point(screen): cover_visible = true
		check(cover_visible, "phone tactical camera shows nearby cover")
	var nearby: Dictionary = game.mission.paths(actor, 3)
	for tile in nearby.costs:
		if int(nearby.costs[tile]) == 1:
			var enemy: Dictionary = game.mission.living("enemy")[0]
			enemy.x = tile.x; enemy.y = tile.y; enemy.awake = true; enemy.spotted = true
			break
	game._refresh_figures()
	game.action = "shoot"
	var options: Array[Dictionary] = InputControls.valid_targets(game.mission, actor, "shoot")
	check(not options.is_empty(), "shoot target exists at %s" % size)
	if options.is_empty(): game.queue_free(); return
	game.target_id = int(options[0].id)
	game._frame_target(); game._refresh()
	for i in range(35): await process_frame
	var target: Dictionary = game.mission.unit_by_id(game.target_id)
	var aim = game.hud_controls.aim_ui
	var viewport: Rect2 = game.get_viewport().get_visible_rect()
	var shooter_bounds := body_bounds(game, actor)
	var target_bounds := body_bounds(game, target)
	check(aim.panel.visible and viewport.encloses(aim.panel.get_global_rect()), "aim card fits at %s: %s within %s" % [size, aim.panel.get_global_rect(), viewport])
	var target_center: Vector2 = game.camera.unproject_position(game.views[int(target.id)].global_position + Vector3.UP * 1.2)
	check(viewport.has_point(target_center) and not aim.panel.get_global_rect().has_point(target_center), "aim target visible and clear of card at %s" % size)
	check(aim.sight.visible and (size.x < size.y or aim.sight.source_point.distance_to(aim.sight.target_point) > 25.0), "reticle and sightline connect units at %s" % size)
	check(game.views[int(actor.id)].aim_ready, "shooter takes a ready pose at %s" % size)
	check((aim.odds.text.contains("HIT") and aim.odds_detail.text.contains("DMG")) if aim.phone else (aim.confirm.text.contains("HIT") and aim.confirm.text.contains("DMG")), "fire, hit chance and damage remain visible at %s" % size)
	check(not game.scene_view.world.environment.ssao_enabled and not game.scene_view.sun.shadow_enabled, "Low lighting and post settings unchanged at %s" % size)
	if phone:
		if size.x > size.y:
			var scale_y := size.y / viewport.size.y
			check(shooter_bounds.size.y * scale_y >= 55 and target_bounds.size.y * scale_y >= 55, "both landscape phone units are at least 55 CSS px tall at %s" % size)
			check(game.cam.preview_shoulder != null and game.cam.preview_shoulder.visible and not game.views[int(actor.id)].model.visible, "foreground shooter shoulder fills the landscape aim view")
		var hud = game.hud_controls.phone
		check(hud.ability_tray.is_visible_in_tree() and hud.unit_plate.is_visible_in_tree(), "phone command column and status remain visible during aim at %s" % size)
		check(not hud.end_button.is_visible_in_tree() and not hud.camera_rail.is_visible_in_tree(), "phone end turn and camera controls fold during aim at %s" % size)
		check_phone_targets(game, size, "aim")
	else:
		check(not game.hud_controls.desktop_bottom.visible, "desktop action tray folds during aim")
		check(aim.panel.get_global_rect().get_area() <= float(size.x * size.y) * 0.25, "desktop aim HUD uses at most a quarter of the screen")
	for ally in game.mission.living("player"):
		if int(ally.id) != int(actor.id): check(not game.views[int(ally.id)].visible, "nearby allies clear the aim view")
	var from: Vector3 = game.views[int(actor.id)].global_position + Vector3.UP
	var to: Vector3 = game.views[int(target.id)].global_position + Vector3.UP
	var fx_children: int = game.fx.get_child_count()
	game.fx.bolt(from, to, false, true)
	game.fx.float_text(to, "MISS", Color.WHITE)
	check(game.fx.get_child_count() > fx_children, "bolt, miss whiff and shot read spawn")
	game._cancel_order()
	check(not aim.sight.visible and not game.views[int(actor.id)].aim_ready, "cancel clears sight and ready pose")
	if phone: check(game.cam.preview_shoulder == null and game.views[int(actor.id)].model.visible, "cancel restores the original shooter model")
	for ally in game.mission.living("player"):
		check(game.views[int(ally.id)].visible, "allies return after aim")
	var fov: float = game.camera.fov
	game.cam.impact_beat(to)
	await create_timer(0.14).timeout
	check(game.cam.beat_tween != null and game.cam.beat_tween.is_running(), "kill or crit camera beat starts")
	if phone:
		var press := InputEventScreenTouch.new()
		press.index = 0; press.position = game.hud_controls.hud_safe_rect28().get_center(); press.pressed = true
		game.cam.touch.handle(press)
		var release := InputEventScreenTouch.new()
		release.index = 0; release.position = press.position; release.pressed = false
		game.cam.touch.handle(release)
	else: game.cam.skip()
	await process_frame
	check(game.cam.skip_requested and is_equal_approx(game.camera.fov, fov), "tap skip restores camera FOV")
	game.queue_free()
	for i in range(3): await process_frame
