extends RefCounted
## Phone action tray, overflow order, and its layout wiring.
const Signature = preload("res://scripts/w27d_ability_signature.gd")
const STANDARD = ["move", "shoot", "strike", "overwatch", "push", "reload", "hunker", "guard", "rapidFire", "suppress"]
const UTILITY = ["free", "medpac", "revive", "reviveStim", "heal", "forceHeal", "massHeal", "forceRevive"]

static func setup_action_bar(h, layout: Dictionary, abilities: HFlowContainer) -> void:
	var night = h.night
	var overlay: Control = h.overlay
	var ability_buttons: Array[Button] = h.ability_buttons
	var ability_tray: PanelContainer
	var momentum_plate: Control
	var momentum_pips: Label
	var momentum_display: Label
	var action_name: Label
	var momentum_row: HBoxContainer
	var ability_scroll: ScrollContainer
	var momentum_strike: Button
	var more_button: Button
	var action_art: Control
	var tray := PanelContainer.new(); tray.name = "AbilityTray"; ability_tray = tray
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preload("res://scripts/hud_phone_layout.gd").place(tray, Rect2(layout.tray.position, layout.tray.size - Vector2(8, 0)))
	var tray_style: StyleBoxFlat = night.panel_style(); tray_style.set_content_margin_all(0)
	tray.add_theme_stylebox_override("panel", tray_style); overlay.add_child(tray)
	var tray_box := VBoxContainer.new(); tray_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray_box.add_theme_constant_override("separation", 0); tray.add_child(tray_box)
	momentum_plate = Control.new(); momentum_plate.name = "MomentumPlate"
	momentum_plate.mouse_filter = Control.MOUSE_FILTER_STOP
	momentum_plate.custom_minimum_size = Vector2(82, 17); tray_box.add_child(momentum_plate)
	momentum_pips = night.label("", 14, Color.TRANSPARENT); momentum_pips.name = "ChainPips"
	momentum_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	momentum_pips.position = Vector2(2, 0); momentum_plate.add_child(momentum_pips)
	momentum_display = night.label("MOM 0/3", 14, Color("e9ca83")); momentum_display.name = "ChainCount"
	momentum_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	momentum_display.position = Vector2(2, 0); momentum_plate.add_child(momentum_display)
	action_name = night.label("Choose an action", 14, Color("e9ca83"))
	action_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_name.name = "AbilityReadout"; action_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	action_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	action_name.custom_minimum_size.y = 17; overlay.add_child(action_name)
	momentum_row = HBoxContainer.new(); momentum_row.name = "ChainMomentum"
	momentum_row.visible = false; tray_box.add_child(momentum_row)
	var scroll := preload("res://scripts/touch_scroll.gd").new(); scroll.name = "Abilities"
	ability_scroll = scroll; scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.custom_minimum_size.y = 44; scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; tray_box.add_child(scroll)
	tray_box.move_child(momentum_plate, tray_box.get_child_count() - 1)
	scroll.get_h_scroll_bar().modulate.a = 0.0
	var track := GridContainer.new(); track.name = "ActionColumn"; track.columns = 1
	track.add_theme_constant_override("h_separation", 0); track.add_theme_constant_override("v_separation", 0); scroll.add_child(track)
	for node in abilities.get_children():
		var button: Button = node
		button.reparent(track); button.custom_minimum_size = Vector2(124, 44)
		button.flat = true
		ability_buttons.append(button)
		button.set_meta("graphics_custom_minimum_size", Vector2(124, 44))
		button.set_meta("shared_phone_art", true)
		button.set("compact", true); button.set("phone_icon", true)
		button.button_down.connect(h._show_ability.bind(button))
		button.pressed.connect(h._show_ability.bind(button))
		button.gui_input.connect(h._ability_input.bind(button))
	momentum_strike = h._button("STRIKE", h._claim_strike)
	momentum_strike.name = "MomentumStrike"; momentum_strike.custom_minimum_size = Vector2(124, 44)
	momentum_strike.add_theme_font_size_override("font_size", 11); track.add_child(momentum_strike)
	more_button = h._button("MORE", h._toggle.bind("more")); more_button.custom_minimum_size = Vector2(124, 44); track.add_child(more_button)
	var momentum_actions := HBoxContainer.new(); momentum_actions.name = "MomentumActions"
	momentum_actions.add_theme_constant_override("separation", 4); momentum_actions.visible = false; track.add_child(momentum_actions)
	for button in [momentum_strike, more_button]:
		for state in ["normal", "hover", "pressed", "disabled"]:
			var round_style := StyleBoxFlat.new()
			round_style.bg_color = Color("12303a") if state != "disabled" else Color("28333c")
			round_style.border_color = Color("a8f3bb") if button == momentum_strike and state != "disabled" else Color("be9d5b")
			round_style.set_border_width_all(1); round_style.set_corner_radius_all(18)
			button.add_theme_stylebox_override(state, round_style)
	action_art = preload("res://scripts/w34a_action_art.gd").new()
	action_art.name = "PhoneActionArt"; action_art.buttons = ability_buttons
	preload("res://scripts/hud_phone_layout.gd").place(action_art, Rect2(layout.tray.position, layout.tray.size - Vector2(8, 0)))
	overlay.add_child(action_art)
	h.ability_tray = ability_tray
	h.momentum_plate = momentum_plate
	h.momentum_pips = momentum_pips
	h.momentum_display = momentum_display
	h.action_name = action_name
	h.momentum_row = momentum_row
	h.ability_scroll = ability_scroll
	h.momentum_strike = momentum_strike
	h.more_button = more_button
	h.action_art = action_art

static func relayout(h) -> void:
	var overlay: Control = h.overlay
	var root_control: Control = h.root_control
	var threat_chip: Button = h.threat_chip
	var end_button: Button = h.end_button
	var unit_plate: PanelContainer = h.unit_plate
	var ability_tray: PanelContainer = h.ability_tray
	var action_art: Control = h.action_art
	var objective_summary: Label = h.objective_summary
	var action_name: Label = h.action_name
	var camera_rail: VBoxContainer = h.camera_rail
	var camera_art: Control = h.camera_art
	var unit_portrait: TextureRect = h.unit_portrait
	var unit_plate_row: HBoxContainer = h.unit_plate_row
	var portrait_frame: PanelContainer = h.portrait_frame
	var top_heading: HBoxContainer = h.top_heading
	var last_threat: Dictionary = h.last_threat
	var menu_button: Button = h.menu_button
	var end_confirm: bool = h.end_confirm
	var ability_scroll: ScrollContainer = h.ability_scroll
	var momentum_plate: Control = h.momentum_plate
	var odds_plate: PanelContainer = h.odds_plate
	var enemy_card: PanelContainer = h.enemy_card
	var odds_title: Label = h.odds_title
	var odds_hit: Label = h.odds_hit
	var odds_badge: Label = h.odds_badge
	var odds_scroll: ScrollContainer = h.odds_scroll
	var odds_modifiers: Label = h.odds_modifiers
	var feedback = h.feedback
	var g = h.g
	var alerts: Control = h.alerts
	var group_reveal: Label = h.group_reveal
	if not is_instance_valid(overlay) or root_control.size.x <= 0.0: return
	var safe := preload("res://scripts/phone_layout.gd").safe_margins(root_control.size)
	safe = Vector4(maxf(0.0, safe.x), maxf(0.0, safe.y), maxf(0.0, safe.z), maxf(0.0, safe.w))
	overlay.offset_left = clampf(safe.x, 0.0, root_control.size.x * 0.2)
	overlay.offset_top = clampf(safe.y, 0.0, root_control.size.y * 0.2)
	overlay.offset_right = -clampf(safe.z, 0.0, root_control.size.x * 0.2)
	overlay.offset_bottom = -clampf(safe.w, 0.0, root_control.size.y * 0.2)
	var area := root_control.size - Vector2(safe.x + safe.z, safe.y + safe.w)
	var boxes: Dictionary = preload("res://scripts/hud_phone_layout.gd").boxes(area)
	var layout = preload("res://scripts/hud_phone_layout.gd")
	layout.place(overlay.find_child("PhoneTopBackground", false, false), boxes.header)
	layout.place(overlay.find_child("PhoneTopStrip", false, false), boxes.header)
	var portrait := area.y > area.x
	layout.place(threat_chip, Rect2(8, 2, 44, 44))
	layout.place(end_button, boxes.end)
	layout.place(unit_plate, boxes.plate)
	var column: Rect2 = preload("res://scripts/w34a_action_column.gd").box(area, boxes.plate)
	if portrait and g.hud_controls.aim_ui.panel.visible:
		column.position.y = 126
		column.size.y = minf(column.size.y, boxes.plate.position.y - column.position.y - 8)
	layout.place(ability_tray, column)
	layout.place(action_art, column)
	h._update_actions.call_deferred(false)
	layout.place(objective_summary, Rect2(60, 2, area.x - 132, 44))
	layout.place(action_name, Rect2(column.end.x + 8, column.position.y, area.x - column.end.x - 16, 20))
	action_name.hide()
	layout.place(camera_rail, boxes.camera)
	layout.place(camera_art, boxes.camera)
	if unit_portrait.get_parent() != unit_plate_row:
		unit_portrait.reparent(unit_plate_row)
		unit_plate_row.move_child(unit_portrait, 0)
	portrait_frame.hide()
	layout.place(group_reveal, Rect2(8, 78 if portrait else 54, minf(240.0, area.x - 70.0), 32))
	if portrait and g.objective_label.get_parent() != overlay:
		g.objective_label.reparent(overlay)
	elif not portrait and g.objective_label.get_parent() != top_heading:
		g.objective_label.reparent(top_heading)
		top_heading.move_child(g.objective_label, 0)
	top_heading.alignment = BoxContainer.ALIGNMENT_END
	g.objective_label.hide()
	threat_chip.visible = preload("res://scripts/w28d_phone_labels.gd").threat(last_threat) != ""
	menu_button.custom_minimum_size = Vector2(64, 52)
	menu_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	end_button.add_theme_font_size_override("font_size", 15)
	if end_confirm: end_button.set_pressed_no_signal(true)
	ability_scroll.custom_minimum_size = Vector2(124, 44)
	momentum_plate.visible = false
	ability_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ability_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The battle column owns button taps only; board drags belong to the camera.
	ability_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_scroll.set_process_input(false)
	ability_scroll.set_process(false)
	for child in ability_scroll.find_children("*", "Control", true, false):
		if child.gui_input.is_connected(ability_scroll._gui_input):
			child.gui_input.disconnect(ability_scroll._gui_input)
	var track: GridContainer = ability_scroll.get_node("ActionColumn")
	track.columns = 1
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for button in h.ability_buttons:
		button.custom_minimum_size = Vector2(124, 44)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Sheets remain above status and below the header, including advanced details.
	h.popup.anchor_bottom = 0.0
	h.popup.offset_top = 128 if g.hud_controls.aim_ui.panel.visible else 54
	h.popup.offset_bottom = boxes.plate.position.y - 8
	unit_portrait.custom_minimum_size = Vector2(44, 44)
	layout.place(odds_plate, Rect2(boxes.map.position, Vector2(boxes.map.size.x,64)))
	layout.place(enemy_card, Rect2(boxes.map.position,Vector2(minf(236,boxes.map.size.x),76)))
	h.popup.anchor_left = 0.0; h.popup.anchor_right = 0.0
	var phone_size: Vector2 = preload("res://scripts/phone_layout.gd").logical_size(preload("res://scripts/phone_layout.gd").window_size())
	h.popup.offset_left = 8 if phone_size.y > phone_size.x else column.end.x + 8
	h.popup.offset_right = minf(area.x - 8, phone_size.x - 8) if phone_size.y > phone_size.x else area.x - 8
	odds_title.add_theme_font_size_override("font_size", 12 if portrait else 14)
	odds_hit.add_theme_font_size_override("font_size", 24)
	odds_badge.visible = not portrait
	odds_scroll.custom_minimum_size.y = 20
	odds_scroll.custom_minimum_size.x = 140 if portrait else 300
	odds_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if portrait else ScrollContainer.SCROLL_MODE_AUTO
	odds_modifiers.custom_minimum_size.x = 134 if portrait else 294
	odds_modifiers.add_theme_font_size_override("font_size", 14)
	odds_scroll.visible = true
	feedback.relayout(area)
	var help_box := Rect2(boxes.plate.end.x + 8, area.y - 64, maxf(44, boxes.end.position.x - boxes.plate.end.x - 16), 56)
	if portrait: help_box = Rect2(8, area.y - 70, maxf(44,boxes.end.position.x - 16),62)
	layout.place(feedback.ability_reason, help_box)
	feedback.ability_reason.clip_text = true
	feedback.ability_reason.max_lines_visible = 3

	if portrait:
		odds_scroll.show()
		feedback.details_button.hide()
	h._place_reinforcement()
	if g != null and g.cam != null and g.selected_id >= 0: g.cam.frame_selected_safe29.call_deferred()
	preload("res://scripts/w28d_phone_bridge.gd").publish.call_deferred(h)
	if is_instance_valid(alerts):
		alerts.call("set_safe_area", area)
		alerts.card.position.y = boxes.plate.end.y + 38
	if g.hud_controls != null and g.hud_controls.aim_ui != null:
		var aim = g.hud_controls.aim_ui
		if portrait:
			aim.odds.get_parent().visible = false
			aim.odds_detail.visible = false
			aim.panel.anchor_left = 0.0; aim.panel.anchor_right = 1.0
			aim.panel.offset_left = 12 + safe.x; aim.panel.offset_right = -12 - safe.z
			aim.panel.offset_top = -72 - safe.w; aim.panel.offset_bottom = -8 - safe.w
			aim.confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			# D34 portrait row carries name + HP bar, so it spans the phone width.
			aim.target_row.anchor_left = 0.0; aim.target_row.anchor_right = 1.0
			aim.target_row.offset_left = 12 + safe.x; aim.target_row.offset_right = -12 - safe.z
			aim.target_row.offset_top = 64 + safe.y; aim.target_row.offset_bottom = 118 + safe.y
			aim.aim_momentum.visible = false
		else:
			aim.odds.get_parent().visible = true
			aim.aim_momentum.visible = true
			aim.odds.get_parent().custom_minimum_size.x = 144
			aim.odds_detail.visible = true
			aim.panel.anchor_left = 1.0; aim.panel.anchor_right = 1.0
			aim.panel.anchor_top = 1.0; aim.panel.anchor_bottom = 1.0
			aim.panel.offset_left = -minf(356.0, area.x - 262.0) - safe.z
			aim.panel.offset_right = -12 - safe.z
			aim.panel.offset_top = -62 - safe.w; aim.panel.offset_bottom = -4 - safe.w
			aim.target_row.anchor_left = 1.0; aim.target_row.anchor_right = 1.0
			aim.target_row.offset_left = -minf(340.0, area.x * 0.48) - safe.z
			aim.target_row.offset_right = -12 - safe.z
			aim.target_row.offset_top = 64 + safe.y; aim.target_row.offset_bottom = 118 + safe.y

static func update_actions(h, from_game: bool) -> void:
	var g = h.g
	var ability_buttons: Array[Button] = h.ability_buttons
	var ability_tray: PanelContainer = h.ability_tray
	var momentum_strike: Button = h.momentum_strike
	var more_button: Button = h.more_button
	var action_art: Control = h.action_art
	var ability_scroll: ScrollContainer = h.ability_scroll
	var unit: Dictionary = g.mission.unit_by_id(g.selected_id)
	var available: int = int(unit.get("ap", 0))
	for button in ability_buttons:
		var charges: String = str(g.mission.abilities.get(button.ability_id, {}).get("charges", ""))
		button.set_meta("w34a_charges", int(unit.get(charges, 0)) if charges != "" else -1)
	h.last_unit_id = g.selected_id; h.last_unit_ap = available
	if from_game:
		for button in ability_buttons: button.set_meta("battle12_available", button.visible)
	var primary: Array[String] = ["move", "shoot" if "shoot" in unit.get("kit", []) else "strike", "overwatch"]
	for button in ability_buttons:
		button.visible = bool(button.get_meta("battle12_available", false)) and button.ability_id in primary
	more_button.visible = true
	var track: GridContainer = ability_scroll.get_node("ActionColumn")
	var momentum_actions: HBoxContainer = track.get_node("MomentumActions")
	var full_momentum: bool = int(g.mission.chain_momentum) >= 3
	if full_momentum:
		momentum_actions.visible = true
		for button in [momentum_strike, more_button]:
			button.custom_minimum_size.x = 60
			if button.get_parent() != momentum_actions: button.reparent(momentum_actions)
	else:
		for button in [momentum_strike, more_button]:
			if button.get_parent() != track: button.reparent(track)
			button.custom_minimum_size.x = 124
		momentum_actions.visible = false
	var order := primary
	for index in order.size():
		for button in ability_buttons:
			if button.ability_id == order[index] and button.get_parent() == track: track.move_child(button, index)
	if not full_momentum: track.move_child(more_button, track.get_child_count() - 1)
	momentum_strike.visible = full_momentum
	# Selection can be queried before the container's deferred sort runs.
	# Publish the same fixed rectangles immediately so stale hidden-row bounds
	# never overlap newly visible buttons or intercept the next tap.
	var y := 0.0
	for child in track.get_children():
		if child is Control and child.visible:
			child.custom_minimum_size.y = 44
			child.position = Vector2(0, y)
			child.size = Vector2(132, 44)
			y += 44
	action_art.queue_redraw()

static func more_group(button: Button, abilities: Dictionary, unit: Dictionary, target: Dictionary) -> int:
	var id: String = button.ability_id
	var def: Dictionary = abilities.get(id, {})
	if Signature.chain_ready(def, target, unit): return 0
	if id in UTILITY or int(def.get("cost", def.get("ap", 1))) <= 0: return 3
	if int(def.get("rank", 0)) > 0 and unit.get("kit", []).has(id): return 1
	if id in STANDARD: return 2
	return 3

static func more_before(a: Button, b: Button, abilities: Dictionary, unit: Dictionary, target: Dictionary) -> bool:
	var a_group := more_group(a, abilities, unit, target)
	var b_group := more_group(b, abilities, unit, target)
	if a_group != b_group: return a_group < b_group
	var a_cost := int(abilities.get(a.ability_id, {}).get("cost", abilities.get(a.ability_id, {}).get("ap", 1)))
	var b_cost := int(abilities.get(b.ability_id, {}).get("cost", abilities.get(b.ability_id, {}).get("ap", 1)))
	if a_cost != b_cost: return a_cost > b_cost
	return a.ability_id < b.ability_id

static func build_more_list(h) -> void:
	var g = h.g
	var popup_body: VBoxContainer = h.popup_body
	var unit: Dictionary = g.mission.unit_by_id(g.selected_id)
	var target: Dictionary = g.mission.unit_by_id(g.target_id)
	if int(g.mission.chain_momentum) >= 3 and not h.momentum_strike.visible:
		var strike: Button = h._button("MOMENTUM STRIKE", func() -> void: h._claim_strike(); h._close())
		strike.disabled = h.momentum_strike.disabled
		popup_body.add_child(strike)
	var candidates: Array[Button] = []
	for button in h.ability_buttons:
		if button.visible or not bool(button.get_meta("battle12_available", false)) or button.ability_id == "": continue
		candidates.append(button)
	candidates.sort_custom(func(a: Button, b: Button) -> bool: return more_before(a, b, g.mission.abilities, unit, target))
	var usable: Array[Button] = []
	var objective: Array[Button] = []
	var other: Array[Button] = []
	for button in candidates:
		var id: String = button.ability_id.to_lower()
		var named_objective := ["free", "rescue", "hack", "evac", "extract", "interact"].any(func(word: String) -> bool: return id.contains(word) or button.display_name.to_lower().contains(word))
		named_objective = named_objective or str(g.mission.abilities.get(button.ability_id, {}).get("effect", "")) == "interact"
		if named_objective: objective.append(button)
		elif not button.disabled and button.cooldown <= 0: usable.append(button)
		else: other.append(button)
	for button in usable: _more_item(h, button)
	h.bar_flow.clear_objectives()
	# Keep one primary objective fixed; additional interactions remain in the open list.
	for button in objective:
		if button.ability_id == ("interact" if g.mission.modern else "free"):
			objective.erase(button); objective.push_front(button); break
	for index in objective.size():
		h.bar_flow.more_item(objective[index], h.bar_flow.objectives if index == 0 else popup_body, true)
	if not other.is_empty():
		h.more_other_button.text = "Other (%d)  %s" % [other.size(), "▲" if h.more_other_expanded else "▼"]
		h.more_other_button.show()
		if h.more_other_expanded:
			for button in other: _more_item(h, button)
	else: h.more_other_button.hide()

static func _more_item(h, button: Button) -> void:
	h.bar_flow.more_item(button, h.popup_body)

static func more_key(h) -> String:
	var parts := [str(h.g.selected_id), str(h.g.target_id), str(h.g.mission.turn), str(h.more_other_expanded), str(h.g.mission.phase), str(h.g.mission.unit_by_id(h.g.selected_id))]
	for button in h.ability_buttons:
		if bool(button.get_meta("battle12_available", false)):
			parts.append("%s:%s:%s" % [button.ability_id, button.disabled, button.cooldown])
	return "|".join(parts)
