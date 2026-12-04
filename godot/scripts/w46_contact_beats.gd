extends RefCounted
## One reusable, input-transparent world callout for contact, reaction, and odds.
const PhoneLayout = preload("res://scripts/phone_layout.gd")
const Feedback = preload("res://scripts/w38hit_feedback.gd")
const CALLOUT_SIZE := Vector2(320, 48)
const REVEAL_SECONDS := 1.1

static func first_group(game: Node3D, group_id: int) -> bool:
	var seen: Dictionary = game.get_meta("w46_seen_groups", {})
	if seen.has(group_id): return false
	seen[group_id] = true
	game.set_meta("w46_seen_groups", seen)
	return true

static func _panel(game: Node3D) -> PanelContainer:
	var panel: PanelContainer = game.get_meta("w46_contact_panel") if game.has_meta("w46_contact_panel") else null
	if is_instance_valid(panel): return panel
	var layer := CanvasLayer.new()
	layer.name = "W46ContactLayer"
	layer.layer = 20
	game.add_child(layer)
	panel = PanelContainer.new()
	panel.name = "W46WorldCallout"
	panel.size = CALLOUT_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	panel.add_child(label)
	label.name = "W46WorldCallout"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color("fff3d8"))
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color("18232f", 0.92)
	backing.border_color = Color("f2ba47")
	backing.set_border_width_all(2)
	backing.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", backing)
	layer.add_child(panel)
	panel.hide()
	game.set_meta("w46_contact_panel", panel)
	return panel

static func safe_rect(game: Node3D) -> Rect2:
	var viewport: Vector2 = game.get_viewport().get_visible_rect().size
	var safe := PhoneLayout.safe_rect(viewport).grow(-8.0)
	if game.hud_controls != null and game.hud_controls.phone != null and game.hud_controls.phone.has_method("hud_safe_rect28"):
		var map: Rect2 = game.hud_controls.phone.call("hud_safe_rect28")
		if map.has_area(): safe = safe.intersection(map)
	return safe

static func show(game: Node3D, words: String, world: Vector3, color: Color = Color("f2ba47")) -> void:
	if game.cam.skip_requested:
		hide(game)
		return
	var panel := _panel(game)
	var safe := safe_rect(game)
	if not safe.has_area(): return
	var size := Vector2(minf(CALLOUT_SIZE.x, safe.size.x), minf(CALLOUT_SIZE.y, safe.size.y))
	var screen: Vector2 = game.camera.unproject_position(world + Vector3.UP * 1.5)
	var top := screen.y - size.y - 20.0
	if top < safe.position.y: top = screen.y + 20.0
	panel.position = Vector2(clampf(screen.x - size.x * 0.5, safe.position.x, safe.end.x - size.x), clampf(top, safe.position.y, safe.end.y - size.y))
	panel.size = size
	var label: Label = panel.get_child(0)
	label.text = words
	var backing: StyleBoxFlat = panel.get_theme_stylebox("panel")
	backing.border_color = color
	panel.show()

static func hide(game: Node3D) -> void:
	if game.has_meta("w46_contact_panel"):
		var panel: PanelContainer = game.get_meta("w46_contact_panel")
		if is_instance_valid(panel): panel.hide()

static func visible_panel(game: Node3D) -> PanelContainer:
	return game.get_meta("w46_contact_panel") if game.has_meta("w46_contact_panel") else null

static func cue(game: Node3D, key: String) -> void:
	if game.sound == null: return
	var known: Variant = game.sound.get("sounds")
	if key == "reaction" and (not known is Dictionary or not known.has(key)): key = "alert"
	game.sound.play(key)

static func spotted(game: Node3D, members: Array) -> void:
	for enemy in members:
		var point := Vector3(int(enemy.x), 0.0, int(enemy.y))
		game.fx.float_text(point + Vector3.UP * 1.8, "SPOTTED", Color("ffcc74"), false, true)

static func reveal_wait(game: Node3D, started_ms: int) -> void:
	if not game.action_camera: return
	while is_instance_valid(game) and game.is_inside_tree() and not game.cam.skip_requested:
		var limit := 0.12 if game.cam.fast_forward_w34c else REVEAL_SECONDS
		if Time.get_ticks_msec() - started_ms >= ceili(limit * 1000.0): return
		await game.get_tree().process_frame

static func odds(event: Dictionary) -> String:
	return "HIT CHANCE %d%%" % clampi(int(event.get("info", {}).get("hit", 0)), 0, 100)

static func result(event: Dictionary) -> String:
	return Feedback.result_kind(event)
