extends RefCounted
## Shared aim strip for desktop and landscape phones.
const InputControls = preload("res://scripts/input_controls.gd")
const Shot = preload("res://scripts/shot.gd")
const Targeting39 = preload("res://scripts/combat_targeting.gd")
var g
var panel: PanelContainer
var targets: HBoxContainer
var target_row: PanelContainer
var target_name: Label
var target_hp_fill: ColorRect
var odds: Label
var odds_detail: Label
var cancel: Button
var aim_momentum: Label
var confirm: Button
var details: Button
var summary: Label
var phone := false
var sight: Control
var lighting: Node
var cine_toggle: Button
var swipe24: Node
var submitted40 := ""

static func phone_frame_point(game, midpoint: Vector3) -> Vector3:
	var size: Vector2i = preload("res://scripts/phone_layout.gd").window_size()
	if not preload("res://scripts/phone_layout.gd").narrow(size): return midpoint
	return midpoint + Vector3(sin(game.yaw), 0.0, cos(game.yaw)) * 0.5

static func frame_zoom(game, base_zoom: float) -> float:
	var size: Vector2i = preload("res://scripts/phone_layout.gd").window_size()
	return base_zoom * (1.6 if preload("res://scripts/phone_layout.gd").narrow(size) else 1.18)

func setup(game, root: Control, on_phone: bool) -> void:
	g = game; phone = on_phone
	lighting = preload("res://scripts/cine15_lighting.gd").new()
	lighting.name = "Cine15AimLighting"; lighting.game = g; g.add_child(lighting)
	var desktop_toggle: Button = root.find_child("CineButton", true, false)
	if desktop_toggle != null:
		desktop_toggle.pressed.connect(func() -> void:
			preload("res://scripts/campaign/strat_preferences.gd").set_value("cine", g.action_camera))
	panel = PanelContainer.new(); panel.name = "AimStrip"
	panel.anchor_left = 0.5; panel.anchor_right = 0.5
	panel.offset_left = -minf(350.0, root.size.x * 0.47)
	panel.offset_right = minf(350.0, root.size.x * 0.47)
	if phone:
		panel.anchor_left = 1.0; panel.anchor_right = 1.0
		panel.anchor_top = 1.0; panel.anchor_bottom = 1.0
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		panel.offset_left = -minf(350.0, root.size.x - 262.0); panel.offset_right = -6
		panel.offset_top = -62; panel.offset_bottom = -4
		if root.size.x < root.size.y:
			panel.anchor_left = 0.0; panel.anchor_right = 1.0
			panel.offset_left = 6; panel.offset_right = -12
			panel.offset_top = -64; panel.offset_bottom = 0
	else:
		panel.anchor_top = 1.0; panel.anchor_bottom = 1.0
		panel.offset_top = -94; panel.offset_bottom = -8
	var style := StyleBoxFlat.new(); style.bg_color = Color("101b26ee")
	style.border_color = Color("d2aa65"); style.set_border_width_all(1)
	style.set_content_margin_all(4); panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)
	sight = preload("res://scripts/battle14_sight.gd").new()
	sight.name = "AimSight"; sight.game = g
	sight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(sight)
	root.move_child(sight, panel.get_index())
	var body := VBoxContainer.new(); body.add_theme_constant_override("separation", 2); panel.add_child(body)
	summary = Label.new(); summary.name = "TargetSummary"; summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.add_theme_font_size_override("font_size", 14); summary.add_theme_color_override("font_color", Color("f2d99a"))
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; body.add_child(summary)
	summary.visible = not phone
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 4); body.add_child(row)
	if phone:
		var odds_box := VBoxContainer.new(); odds_box.custom_minimum_size.x = 96 if root.size.x < root.size.y else 144; row.add_child(odds_box)
		odds_box.name = "AimInlineOdds"
		odds = Label.new(); odds.name = "AimOdds"; odds.clip_text = true; odds.add_theme_font_size_override("font_size", 21)
		odds.add_theme_color_override("font_color", Color("f2d99a")); odds_box.add_child(odds)
		odds_detail = Label.new(); odds_detail.name = "AimOddsDetail"; odds_detail.clip_text = true; odds_detail.add_theme_font_size_override("font_size", 12)
		odds_detail.add_theme_color_override("font_color", Color("e7edf0")); odds_box.add_child(odds_detail)
		var portrait := root.size.x < root.size.y
		odds_box.visible = not portrait
		confirm = _button("SHOOT", 105, _confirm); confirm.name = "FireButton"; row.add_child(confirm)
		cancel = _button("CANCEL", 70 if root.size.x < 600 else 76, g._cancel_order); cancel.name = "AimCancel"; row.add_child(cancel)
		if portrait:
			for button in [confirm, cancel]:
				button.custom_minimum_size = Vector2(0, 56)
				button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				button.add_theme_font_size_override("font_size", 18)
			_style_action(confirm, Color("205c3c"), Color("e7ffed"))
			_style_action(cancel, Color("39454d"), Color("f0f2f2"))
		target_row = PanelContainer.new(); target_row.name = "AimTargetRow"
		target_row.anchor_left = 1.0; target_row.anchor_right = 1.0
		target_row.offset_left = -minf(340.0, root.size.x * 0.48); target_row.offset_right = -6
		target_row.offset_top = 48; target_row.offset_bottom = 102
		if portrait:
			target_row.anchor_left = 0.0
			target_row.offset_left = 6
		target_row.add_theme_stylebox_override("panel", style.duplicate()); root.add_child(target_row)
		var target_box := HBoxContainer.new(); target_box.add_theme_constant_override("separation", 3); target_row.add_child(target_box)
		target_box.add_child(_button("‹", 44, func() -> void: _cycle40(-1)))
		targets = HBoxContainer.new(); targets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		targets.add_theme_constant_override("separation", 2); target_box.add_child(targets)
		target_name = Label.new(); target_name.name = "AimEnemyName"
		target_name.custom_minimum_size.x = 66; target_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		target_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		target_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		target_name.add_theme_font_size_override("font_size", 12)
		target_name.add_theme_color_override("font_color", Color("f2e5ca"))
		target_name.visible = portrait; target_box.add_child(target_name)
		var hp_slot := Control.new(); hp_slot.name = "AimHpSlot"
		hp_slot.custom_minimum_size = Vector2(76, 44); hp_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_slot.visible = false; target_box.add_child(hp_slot)
		var hp_bg := ColorRect.new(); hp_bg.color = Color("33434a")
		hp_bg.anchor_right = 1; hp_bg.anchor_top = 0.5; hp_bg.anchor_bottom = 0.5
		hp_bg.offset_top = -4; hp_bg.offset_bottom = 4; hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_slot.add_child(hp_bg)
		target_hp_fill = ColorRect.new(); target_hp_fill.color = Color("68c98a")
		target_hp_fill.anchor_bottom = 1; target_hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hp_bg.add_child(target_hp_fill)
		target_box.add_child(_button("›", 44, func() -> void: _cycle40(1)))
		details = _button("ODDS", 44, _details); target_box.add_child(details)
		details.visible = root.size.x >= 600
		aim_momentum = Label.new(); aim_momentum.name = "AimMomentum"
		aim_momentum.custom_minimum_size = Vector2(33, 44)
		aim_momentum.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		aim_momentum.add_theme_font_size_override("font_size", 11)
		aim_momentum.add_theme_color_override("font_color", Color("e9ca83"))
		target_box.add_child(aim_momentum)
		aim_momentum.visible = not portrait
		cine_toggle = _button("Cinematics: On", 116, _toggle_cine); cine_toggle.visible = false
		target_box.add_child(cine_toggle)
	else:
		row.add_child(_button("‹", 44, func() -> void: _cycle40(-1)))
		targets = HBoxContainer.new(); targets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		targets.add_theme_constant_override("separation", 3); row.add_child(targets)
		row.add_child(_button("›", 44, func() -> void: _cycle40(1)))
		confirm = _button("CONFIRM", 190, _confirm); confirm.name = "FireButton"; row.add_child(confirm)
		details = _button("ODDS", 64, _details); row.add_child(details)
		cine_toggle = _button("Cinematics: On", 142, _toggle_cine); cine_toggle.name = "Cine15Toggle"; row.add_child(cine_toggle)
		cine_toggle.add_theme_font_size_override("font_size", 13)
		cancel = _button("CANCEL", 76, g._cancel_order); cancel.name = "AimCancel"; row.add_child(cancel)
	panel.hide()
	if target_row != null: target_row.hide()
	swipe24 = preload("res://scripts/w24_command_aim_swipe.gd").new()
	swipe24.game = g; swipe24.aim = self; swipe24.panel = panel; swipe24.target_row = target_row
	root.add_child(swipe24)

func _button(value: String, width: float, action: Callable) -> Button:
	var b := Button.new(); b.text = value; b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(width, 50 if phone and value in ["SHOOT", "CONFIRM", "CANCEL"] else 44 if phone else 50)
	b.add_theme_font_size_override("font_size", 14 if phone else 13)
	b.pressed.connect(action)
	return b

func _style_action(button: Button, background: Color, foreground: Color) -> void:
	var box := StyleBoxFlat.new(); box.bg_color = background
	box.set_corner_radius_all(5)
	button.add_theme_stylebox_override("normal", box)
	var hover := box.duplicate(); hover.bg_color = background.lightened(0.12)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_color_override("font_color", foreground)
	button.add_theme_color_override("font_hover_color", foreground)
	button.add_theme_color_override("font_pressed_color", foreground)

func refresh() -> void:
	if not is_instance_valid(g) or not g.is_inside_tree() or g.is_queued_for_deletion(): return
	if panel == null: return
	var actor: Dictionary = g.mission.unit_by_id(g.selected_id)
	var kind: String = Targeting39.preview_kind40(g)
	var active: bool = kind != "" and not actor.is_empty() and g.mission.phase == "player" and g.mission.result == ""
	panel.visible = active
	if target_row != null: target_row.visible = active
	if aim_momentum != null:
		var pip_count: int = clampi(int(g.mission.chain_momentum), 0, 3)
		aim_momentum.text = "●".repeat(pip_count) + "○".repeat(3 - pip_count)
	sight.visible = active
	cine_toggle.text = "Cinematics: On" if g.action_camera else "Cinematics: Off"
	if phone and g.hud_controls.phone != null:
		var phone_hud = g.hud_controls.phone
		var margins = g.hud_controls.night.margin_buttons
		var margin_mode: bool = is_instance_valid(margins) and margins.active
		phone_hud.ability_tray.visible = not margin_mode
		var column: Rect2 = preload("res://scripts/w34a_action_column.gd").box(phone_hud.overlay.size, phone_hud.unit_plate.get_rect())
		if active and phone_hud.overlay.size.y > phone_hud.overlay.size.x:
			column.position.y = 126
			column.size.y = minf(column.size.y, phone_hud.unit_plate.position.y - column.position.y - 8)
		preload("res://scripts/hud_phone_layout.gd").place(phone_hud.ability_tray, column)
		preload("res://scripts/hud_phone_layout.gd").place(phone_hud.action_art, column)
		g.hud_controls.phone.camera_rail.visible = not active
		g.hud_controls.phone.camera_art.visible = not active
		g.hud_controls.phone.end_button.visible = not active and not margin_mode
		g.hud_controls.phone.unit_plate.show()

	elif g.hud_controls.desktop_bottom != null:
		g.hud_controls.desktop_bottom.visible = not active
		if active and g.hud_controls.bar != null: g.hud_controls.bar.popup.hide()
	if not active:
		lighting.reset()
		g.cam.end_preview()
		return
	for child in targets.get_children():
		targets.remove_child(child)
		child.queue_free()
	var options: Array[Dictionary] = InputControls.valid_targets(g.mission, actor, g.action)
	if kind == "self": options = [actor]
	elif not kind.begins_with("ally") and not kind.begins_with("enemy") and g.action not in ["shoot", "strike", "push"]:
		_refresh_tile40(actor, kind)
		return
	var selected_index := 0
	for index in range(options.size()):
		if int(options[index].id) == (g.selected_id if kind == "self" else g.target_id): selected_index = index
	var portrait: bool = phone and g.get_viewport().get_visible_rect().size.y > g.get_viewport().get_visible_rect().size.x
	for offset in range(mini(options.size(), 1 if phone else 2)):
		var enemy: Dictionary = options[(selected_index + offset) % options.size()]
		var id: int = int(enemy.id)
		var label := str(enemy.name) if g.action not in ["shoot", "strike"] else "◉" if phone else str(enemy.name)
		var marked := false
		if g.action in ["shoot", "strike"]:
			var info: Dictionary = Shot.calculate(g.mission, actor, enemy, g.action == "strike", int(actor.get("leap_aim", 0)) if g.action == "strike" else 0)
			marked = Targeting39.exposure_marker(info, g.action == "strike") != ""
			label = Targeting39.target_chip(info, g.action == "strike") if phone else label + "\n" + Targeting39.target_chip(info, g.action == "strike")
		var chip := _button(label, 104 if not phone else 80, func() -> void:
			if kind == "self": return
			g.target_id = id; g._frame_target(); g._refresh_highlights(); g._show_shot())
		chip.name = "TargetChip%d" % id
		chip.tooltip_text = str(enemy.name)
		chip.add_theme_font_size_override("font_size", 12 if phone else 13)
		chip.add_theme_color_override("font_color", Color("ffbd59") if marked else Color("f6d28a") if id == g.target_id else Color("e3edf0"))
		if marked:
			_style_action(chip, Color("3a2b18") if id == g.target_id else Color("20252b"), Color("ffbd59"))
		targets.add_child(chip)
	var target: Dictionary = actor if kind == "self" else g.mission.unit_by_id(g.target_id)
	confirm.disabled = target.is_empty() or g.player_attack_pending or g.playing_enemy_events or g.mission.ability_reason(g.selected_id, g.action) != ""
	if kind != "self": confirm.disabled = confirm.disabled or not options.any(func(option: Dictionary) -> bool: return int(option.id) == g.target_id)
	if target_name != null:
		target_name.text = str(target.get("name", ""))
		target_hp_fill.anchor_right = clampf(float(target.get("hp", 0)) / maxf(1.0, float(target.get("max_hp", 1))), 0.0, 1.0)
	if target.is_empty():
		confirm.text = "CONFIRM"; summary.text = "Choose a legal target · CANCEL is free"
		if phone: _layout_landscape39.call_deferred()
		return
	if kind != "self":
		g.cam.preview(actor, target); lighting.sync(actor, target)
	else:
		g.cam.end_preview(); lighting.reset()
	summary.text = "%s  ·  HP %d/%d" % [str(target.name), int(target.hp), int(target.max_hp)]
	if g.action in ["shoot", "strike"]:
		var info: Dictionary = Shot.calculate(g.mission, actor, target, g.action == "strike", int(actor.get("leap_aim", 0)) if g.action == "strike" else 0)
		var damage: Dictionary = Shot.damage_preview(actor, target)
		confirm.disabled = confirm.disabled or not Targeting39.legal_shot(info)
		confirm.text = ("SHOOT" if g.action == "shoot" else "STRIKE") if phone else "%s · %d%% HIT\n%d–%d DMG" % ["FIRE" if g.action == "shoot" else "STRIKE", int(info.hit), int(damage.normal[0]), int(damage.normal[1])]
		if phone and g.hud_controls.phone != null and g.get_viewport().get_visible_rect().size.y > g.get_viewport().get_visible_rect().size.x:
			var cover_icon := "◼ " if int(info.cover) >= 40 else "◩ " if int(info.cover) >= 20 else ""
			var title: Label = g.hud_controls.phone.odds_title
			if title != null:
				var plain := title.text.trim_prefix("◼ ").trim_prefix("◩ ")
				title.text = cover_icon + plain
		if phone:
			odds.text = "%d%% HIT" % int(info.hit)
			odds_detail.text = "DMG %d–%d · CRIT %d–%d" % [int(damage.normal[0]), int(damage.normal[1]), int(damage.critical[0]), int(damage.critical[1])]
	else:
		confirm.text = "CONFIRM" if phone else "CONFIRM\n%s" % str(g.mission.abilities.get(g.action, {}).get("name", g.action)).to_upper()
		if odds != null:
			odds.text = str(g.mission.abilities.get(g.action, {}).get("name", g.action)).to_upper()
			odds_detail.text = Targeting39.preview_cost40(g)
		summary.text = "%s · %s" % [target.get("name", "Self"), Targeting39.preview_cost40(g)]
	var chain: Dictionary = g.mission.abilities.get(g.action, {}).get("chain", {})
	var marks: Array[String] = []
	var ready := false
	for chain_kind in ["consume", "apply"]:
		for entry in chain.get(chain_kind, []):
			var tag := str(entry.get("tag", "")) if entry is Dictionary else str(entry)
			marks.append(("−" if chain_kind == "consume" else "+") + str(preload("res://scripts/hud18_icon.gd").GLYPHS.get(tag, "•")))
			if chain_kind == "consume" and target.get("combo_tags", {}).has(tag): ready = true
	if not marks.is_empty() and not phone: confirm.text += "  " + " ".join(marks)
	if not phone: confirm.modulate = Color("b2ffc1") if ready else Color.WHITE
	if phone: _layout_landscape39.call_deferred()
	if phone and portrait: _restore_phone_action.call_deferred()

func _layout_landscape39() -> void:
	if not is_instance_valid(panel) or not panel.is_inside_tree() or panel.is_queued_for_deletion() or not panel.visible: return
	var root_size := panel.get_parent_control().size
	var css := preload("res://scripts/phone_layout.gd").logical_size(preload("res://scripts/phone_layout.gd").window_size())
	var scale39 := css.x / maxf(1.0, root_size.x)
	var safe := preload("res://scripts/phone_layout.gd").safe_margins(root_size)
	if css.y > css.x:
		panel.anchor_left = 0; panel.anchor_right = 1; panel.anchor_top = 1; panel.anchor_bottom = 1
		panel.offset_left = safe.x + 12 / scale39; panel.offset_right = -safe.z - 12 / scale39
		panel.offset_top = -safe.w - 68 / scale39; panel.offset_bottom = -safe.w - 6 / scale39
		target_row.anchor_left = 0; target_row.anchor_right = 1; target_row.anchor_top = 0; target_row.anchor_bottom = 0
		target_row.offset_left = safe.x + 12 / scale39; target_row.offset_right = -safe.z - 12 / scale39
		target_row.offset_top = safe.y + 64 / scale39; target_row.offset_bottom = safe.y + 118 / scale39
		for button in [confirm, cancel]: button.custom_minimum_size = Vector2(44, 44) / scale39
		for button in targets.get_parent().get_children():
			if button is Button: button.custom_minimum_size = Vector2(44, 44) / scale39
		details.hide(); aim_momentum.hide()
		return
	# Preserve 44 CSS-point touch targets even with web's extra HUD scale.
	details.hide(); aim_momentum.hide()
	target_row.offset_left = -280 / scale39 - safe.z; target_row.offset_right = -12 / scale39 - safe.z
	target_row.offset_top = 72 / scale39 + safe.y; target_row.offset_bottom = 126 / scale39 + safe.y
	for control in targets.get_parent().get_children():
		if control is Button:
			control.custom_minimum_size = Vector2(44, 44) / scale39
			control.add_theme_font_size_override("font_size", maxi(14, roundi(14 / scale39)))
	for chip in targets.get_children():
		chip.custom_minimum_size = Vector2(80, 44) / scale39
		chip.add_theme_font_size_override("font_size", maxi(14, roundi(12 / scale39)))
	panel.offset_left = -368 / scale39 - safe.z; panel.offset_right = -12 / scale39 - safe.z
	panel.offset_top = -62 / scale39 - safe.w; panel.offset_bottom = -4 / scale39 - safe.w
	confirm.custom_minimum_size = Vector2(105 / scale39, maxf(44.0, 50 / scale39))
	cancel.custom_minimum_size = Vector2(76 / scale39, maxf(44.0, 50 / scale39))
	for button in [confirm, cancel]: button.add_theme_font_size_override("font_size", maxi(14, roundi(14 / scale39)))
	odds.get_parent().custom_minimum_size.x = 148 / scale39
	odds.add_theme_font_size_override("font_size", roundi(21 / scale39))
	odds_detail.add_theme_font_size_override("font_size", roundi(12 / scale39))

func _restore_phone_action() -> void:
	if not is_instance_valid(g) or not g.is_inside_tree() or g.is_queued_for_deletion(): return
	if is_instance_valid(confirm) and panel.visible and phone:
		confirm.text = "SHOOT" if g.action == "shoot" else "STRIKE" if g.action == "strike" else "CONFIRM"

func _confirm() -> void:
	if not panel.visible or confirm.disabled or g.player_attack_pending or g.playing_enemy_events: return
	var key := "%s:%s:%s:%s:%s:%s" % [g.mission.turn, g.selected_id, g.action, g.target_id, g.preview_tile, g.get_meta("w40_preview_serial", 0)]
	if key == submitted40: return
	if g.mission.ability_reason(g.selected_id, g.action) != "": refresh(); return
	submitted40 = key
	confirm.disabled = true
	var kind := Targeting39.preview_kind40(g)
	if g.action in ["shoot", "strike", "push"]: g._attack(g.target_id, g.action)
	elif g.action in ["overwatch", "hunker"]: g._choose_action(g.action)
	elif kind == "self": g._use_ability(-1)
	elif g.target_id >= 0: g._use_ability(g.target_id)
	elif g.preview_tile.x >= 0: g._use_ability(-1, g.preview_tile)

func _cycle40(direction: int) -> void:
	var kind := Targeting39.preview_kind40(g)
	if kind == "self": return
	if kind.begins_with("ally") or kind.begins_with("enemy") or g.action in ["shoot", "strike", "push"]:
		g._cycle_target(direction); return
	var actor: Dictionary = g.mission.unit_by_id(g.selected_id)
	var tiles: Array = preload("res://scripts/abilities_engine.gd").tiles(g.mission, actor, g.action)
	if tiles.is_empty(): return
	var index := tiles.find(g.preview_tile)
	g.preview_tile = tiles[posmod(index + direction, tiles.size())]
	g._refresh_highlights(); g._show_shot()

func _refresh_tile40(actor: Dictionary, _kind: String) -> void:
	var tiles: Array = preload("res://scripts/abilities_engine.gd").tiles(g.mission, actor, g.action)
	var selected := tiles.find(g.preview_tile)
	for offset in range(mini(tiles.size(), 1 if phone else 2)):
		var tile: Vector2i = tiles[posmod(maxi(0, selected) + offset, tiles.size())]
		var chip := _button("Tile %d,%d" % [tile.x, tile.y], 80, func() -> void:
			g.preview_tile = tile; g._refresh_highlights(); g._show_shot())
		chip.name = "TileTarget%d_%d" % [tile.x, tile.y]; targets.add_child(chip)
	confirm.text = "CONFIRM"
	confirm.disabled = selected < 0 or g.player_attack_pending or g.playing_enemy_events or g.mission.ability_reason(g.selected_id, g.action) != ""
	summary.text = ("Choose a tile" if selected < 0 else "Tile %d,%d" % [g.preview_tile.x, g.preview_tile.y]) + " · " + Targeting39.preview_cost40(g)
	if target_name != null: target_name.text = "CHOOSE TILE" if selected < 0 else "TILE %d,%d" % [g.preview_tile.x, g.preview_tile.y]
	if target_hp_fill != null: target_hp_fill.anchor_right = 0
	if odds != null:
		odds.text = str(g.mission.abilities.get(g.action, {}).get("name", g.action)).to_upper()
		odds_detail.text = Targeting39.preview_cost40(g)
	sight.hide(); lighting.reset(); g.cam.end_preview()
	if phone: _layout_landscape39.call_deferred()

func _toggle_cine() -> void:
	g.action_camera = not g.action_camera
	preload("res://scripts/campaign/strat_preferences.gd").set_value("cine", g.action_camera)
	cine_toggle.text = "Cinematics: On" if g.action_camera else "Cinematics: Off"

func _details() -> void:
	if phone and g.hud_controls.phone != null:
		g.hud_controls.phone._toggle("target")
	else:
		g.hud_controls.night.detail_open = not g.hud_controls.night.detail_open
		g.hud_controls.night.refresh_target()
