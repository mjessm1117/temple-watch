extends Node
## Phone action details, confirmation ownership and non-blocking battle feedback.
const RESULT_MS := 2400
var hud
var objectives: VBoxContainer
var end_notice: Label
var end_cancel40: Button
var arm_warning40 := ""
var handoff_button: Button
var result_plate: PanelContainer
var result_label: Label
var result_until := 0
var arm_context := ""
var detail_id := ""
var detail_return_scroll := 0
var handoff_serial := -1
var handoff_drag := -1
var handoff_next := -1
var handoff_actor := -1
var handoff_panning := false

func setup(owner) -> void:
	hud = owner
	name = "PhoneBarFlow38"
	objectives = VBoxContainer.new(); objectives.name = "MoreObjectives"
	objectives.add_theme_constant_override("separation", 4)
	var shell: VBoxContainer = hud.detail_scroll.get_parent()
	shell.add_child(objectives); shell.move_child(objectives, 0); objectives.hide()
	end_notice = hud.night.label("", 14, Color("ffe19a"))
	end_notice.name = "EndTurnReadyCount"; end_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	end_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_notice.add_theme_stylebox_override("normal", hud.night.panel_style())
	hud.overlay.add_child(end_notice); end_notice.hide()
	end_cancel40 = hud._button("CANCEL", _cancel_end40)
	end_cancel40.name = "CancelEndTurn40"; end_cancel40.clip_text = true
	end_cancel40.add_theme_font_size_override("font_size", 12)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var cancel_style: StyleBoxFlat = end_cancel40.get_theme_stylebox(state).duplicate()
		cancel_style.set_content_margin_all(4); end_cancel40.add_theme_stylebox_override(state, cancel_style)
	hud.overlay.add_child(end_cancel40); end_cancel40.hide()
	handoff_button = hud._button("", cancel_handoff)
	handoff_button.name = "NextUnitHandoff"; hud.overlay.add_child(handoff_button); handoff_button.hide()
	result_plate = PanelContainer.new(); result_plate.name = "ImpactResult38"
	result_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_plate.add_theme_stylebox_override("panel", hud.night.panel_style())
	hud.overlay.add_child(result_plate); result_plate.hide()
	result_label = hud.night.label("", 16, Color("ffe19a"))
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_plate.add_child(result_label)
	# Selecting an already-selected action must also disarm confirmation.
	for button in hud.ability_buttons:
		button.button_down.connect(action_chosen)

func _context() -> String:
	var g = hud.g
	return str([g.mission.turn, g.mission.phase, g.selected_id, g.action, g.target_id, g.preview_tile, g.mission.unit_by_id(g.selected_id).get("ap", 0)])

func reset_end() -> void:
	if hud.end_confirm:
		if hud.g.warning_label.text == arm_warning40: hud.g.warning_label.text = ""
		hud.g.end_turn_armed = false
	hud.end_confirm = false; arm_context = ""; arm_warning40 = ""
	hud.end_button.text = "END TURN"; hud.end_button.set_pressed_no_signal(false)
	end_notice.hide(); end_cancel40.hide()

func _cancel_end40() -> void:
	reset_end(); hud.refresh()

func action_chosen() -> void:
	reset_end()
	cancel_handoff()

func end_turn() -> void:
	sync()
	var g = hud.g
	if g.is_input_busy24():
		hud.end_button.disabled = true
		return
	if g.mission.phase != "player" or g.mission.result != "":
		reset_end(); return
	cancel_handoff()
	if hud.open_card != "": hud._close()
	if str(g.action) not in ["move", "free"] or g.preview_tile.x >= 0:
		g._cancel_order()
	# Only this HUD's current context can authorize its second tap.
	if not hud.end_confirm: g.end_turn_armed = false
	g._request_end_turn()
	if g.end_turn_armed:
		hud.end_confirm = true
		arm_context = _context()
		arm_warning40 = g.warning_label.text
		var ready := 0
		for unit in g.mission.living("player"):
			if int(unit.get("ap", 0)) > 0: ready += 1
		end_notice.text = "%d squad members still have actions. End turn?" % ready
		hud.end_button.text = "END TURN?"; hud.end_button.set_pressed_no_signal(true)
	else: reset_end()
	sync()
	var decision = g.get_meta("w40_turn_decision") if g.has_meta("w40_turn_decision") else null
	if is_instance_valid(decision): decision.sync40()

func sync() -> void:
	if hud == null or not is_instance_valid(hud.overlay): return
	var g = hud.g
	if hud.end_confirm and (not g.end_turn_armed or _context() != arm_context or g.playing_enemy_events): reset_end()
	hud.end_button.disabled = g.is_input_busy24() or g.mission.phase != "player" or g.mission.result != ""
	objectives.visible = hud.open_card == "more" and objectives.get_child_count() > 0
	hud.more_back_button.text = "BACK TO ACTIONS" if hud.open_card == "ability_detail" else "BACK TO BATTLE"
	end_notice.visible = hud.end_confirm and hud.open_card == ""
	end_cancel40.visible = end_notice.visible
	if hud.end_confirm: hud.end_button.text = "END TURN?"
	var left: float = hud.unit_plate.position.x + hud.unit_plate.size.x + 8
	var right: float = hud.end_button.position.x - 8
	var area: Vector2 = hud.overlay.size
	var portrait := area.y > area.x
	var status_box := Rect2(left, area.y - 64, maxf(44, right - left), 56)
	if portrait: status_box = Rect2(8, area.y - 70, maxf(44, hud.end_button.position.x - 16), 62)
	if hud.overlay.has_meta("w52_notice_rect"):
		status_box = hud.overlay.get_meta("w52_notice_rect")
	elif hud.overlay.has_meta("w52_commands_rect"):
		status_box = hud.overlay.get_meta("w52_commands_rect")
	var ratio := preload("res://scripts/phone_layout.gd").logical_size(preload("res://scripts/phone_layout.gd").window_size()).x / maxf(1, hud.root_control.size.x)
	var cancel_width := maxf(44, 84 / ratio)
	end_cancel40.add_theme_font_size_override("font_size", roundi(14 / ratio))
	preload("res://scripts/hud_phone_layout.gd").place(end_notice, Rect2(status_box.position, Vector2(maxf(0, status_box.size.x - cancel_width - 6), status_box.size.y)))
	preload("res://scripts/hud_phone_layout.gd").place(end_cancel40, Rect2(status_box.end.x - cancel_width, status_box.position.y, cancel_width, status_box.size.y))
	preload("res://scripts/hud_phone_layout.gd").place(handoff_button, status_box)
	if handoff_serial >= 0:
		var invalid: bool = g.mission.phase != "player" or g.playing_enemy_events or not RescueSettings.battle_value("auto_select") or int(g.get_meta("w36turn_handoff_serial", 0)) != handoff_serial or g.camera_drag_serial24 != handoff_drag
		invalid = invalid or g.selected_id != (handoff_next if handoff_panning else handoff_actor)
		if invalid or (handoff_panning and (g.camera_tween == null or not g.camera_tween.is_running())):
			handoff_serial = -1
	var decision = g.get_meta("w40_turn_decision") if g.has_meta("w40_turn_decision") else null
	var deciding: bool = is_instance_valid(decision) and decision.visible
	handoff_button.visible = handoff_serial >= 0 and hud.open_card == "" and not hud.end_confirm and not deciding and not hud.overlay.has_meta("w52_commands_rect")
	result_plate.visible = Time.get_ticks_msec() < result_until and not deciding and not hud.end_confirm and hud.open_card == ""
	if result_plate.visible: place_result()

func _process(_delta: float) -> void:
	sync()

func clear_objectives() -> void:
	for child in objectives.get_children():
		objectives.remove_child(child); child.queue_free()

func reason_for(button: Button) -> String:
	var reason := str(hud.g.mission.ability_reason(hud.g.selected_id, button.ability_id)).strip_edges()
	if reason == "" and button.cooldown > 0: reason = "Cooldown: wait %d turn(s) before using this action." % button.cooldown
	if reason == "": reason = "Unavailable for this unit right now. Choose another action or unit."
	var advice := ""
	if reason == "No target tile": advice = "Move within range of an unfinished objective, then try this action again."
	elif reason == "Move adjacent": advice = "Move this unit next to the prisoner, then use the rescue action."
	elif reason == "No valid target": advice = "Move within range and line of sight of a valid target for this action."
	elif reason.begins_with("Need "): advice = "Choose a unit with enough resources, or recover them before trying again."
	elif reason.begins_with("Cooldown"): advice = "Wait for the remaining turns to pass, or choose another action."
	elif reason == "No charges": advice = "This unit has no uses left. Choose another action or a unit with supplies."
	elif reason == "Not in kit": advice = "Choose a unit equipped with this ability."
	return reason + ("\n" + advice if advice != "" else "")

func more_item(button: Button, parent: Control, objective: bool = false) -> void:
	var mode: String = button.ability_id
	var title := "%s%s  ·  %s AP" % ["OBJECTIVE · " if objective else "", button.display_name, button.cost]
	var item: Button = hud._button(title, func() -> void:
		if button.disabled: return
		action_chosen(); preload("res://scripts/combat_targeting.gd").choose_action40(hud.g, mode); hud._close())
	item.name = "MoreAbility_" + mode; item.set_meta("ability_id", mode)
	item.custom_minimum_size.y = 44; item.clip_text = true
	item.disabled = button.disabled
	if not button.disabled:
		parent.add_child(item); return
	var row := HBoxContainer.new(); row.name = "Unavailable_" + mode
	parent.add_child(row)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.text = "%s%s\n%s AP · unavailable" % ["OBJECTIVE · " if objective else "", button.display_name, button.cost]
	item.tooltip_text = reason_for(button)
	item.add_theme_color_override("font_disabled_color", Color("89969e"))
	row.add_child(item)
	# Disabled actions never emit pressed, but their whole row still explains why.
	item.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			if event.pressed: item.set_meta("touch_start", event.position)
			elif event.position.distance_to(item.get_meta("touch_start", event.position)) < 10 and not hud.detail_scroll.touch_dragging: show_detail(mode)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed: show_detail(mode))
	var why: Button = hud._button("WHY?", show_detail.bind(mode))
	why.name = "Why_" + mode; why.custom_minimum_size = Vector2(64, 44); row.add_child(why)

func show_detail(mode: String) -> void:
	reset_end(); detail_id = mode; detail_return_scroll = hud.detail_scroll.scroll_vertical
	hud.open_card = "ability_detail"
	hud.popup.offset_top = 56
	hud.popup.offset_bottom = minf(-84, hud.unit_plate.position.y - hud.overlay.size.y - 8)
	hud.detail_scroll.scroll_vertical = 0; hud.refresh()

func build_detail() -> void:
	for button in hud.ability_buttons:
		if button.ability_id != detail_id: continue
		var title: Label = hud.night.label(button.display_name.to_upper() + " · UNAVAILABLE", 18, Color("efd49b"))
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; hud.popup_body.add_child(title)
		var reason: Label = hud.night.label(reason_for(button), 16)
		reason.name = "FullAbilityReason"; reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hud.popup_body.add_child(reason)
		break

func back() -> void:
	if hud.open_card == "ability_detail":
		hud.open_card = "more"; hud.more_list_key = ""; hud.refresh()
		hud.detail_scroll.set_deferred("scroll_vertical", detail_return_scroll)
	else: hud._close()

func show_handoff(next_id: int, serial: int, panning: bool = false) -> void:
	var g = hud.g
	if not panning:
		handoff_actor = g.selected_id; handoff_drag = g.camera_drag_serial24
	handoff_serial = serial; handoff_next = next_id; handoff_panning = panning
	var current: Dictionary = g.mission.unit_by_id(handoff_actor)
	var next: Dictionary = g.mission.unit_by_id(next_id)
	handoff_button.text = "%s → %s\n%s" % [current.get("name", "Unit"), next.get("name", "Next unit"), "Moving camera · tap to stop" if panning else "Next ready unit · tap to stay"]
	sync()

func cancel_handoff() -> void:
	if handoff_serial < 0: return
	var g = hud.g
	g.set_meta("w36turn_handoff_serial", int(g.get_meta("w36turn_handoff_serial", 0)) + 1)
	g.cancel_camera_glide24()
	handoff_serial = -1; handoff_button.hide()

func show_impact_result(actor_name: String, result: String, damage: int) -> void:
	result_label.text = "%s · %s%s" % [actor_name, result.to_upper(), " · %d damage" % damage if damage > 0 else ""]
	result_until = Time.get_ticks_msec() + RESULT_MS
	result_plate.show(); place_result()

func place_result() -> void:
	var g = hud.g
	var area: Vector2 = hud.overlay.size
	if hud.overlay.has_meta("w52_radio_rect"):
		var dock: Rect2 = hud.overlay.get_meta("w52_radio_rect")
		var compact_style: StyleBoxFlat = result_plate.get_theme_stylebox("panel").duplicate()
		compact_style.set_content_margin_all(0)
		result_plate.add_theme_stylebox_override("panel", compact_style)
		result_label.add_theme_font_size_override("font_size", 12)
		result_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		result_label.clip_text = true
		preload("res://scripts/hud_phone_layout.gd").place(result_plate, dock)
		return
	var width := minf(360, area.x - 156)
	if area.y > area.x: width = area.x - 24
	var blocked: Array[Rect2] = []
	for control in [hud.ability_tray, hud.unit_plate, hud.end_button, hud.camera_rail, hud.enemy_card, end_notice, end_cancel40, handoff_button]:
		if control.is_visible_in_tree(): blocked.append(control.get_global_rect())
	if g.has_meta("story_comms"):
		var comms = g.get_meta("story_comms")
		if comms != null and is_instance_valid(comms.card) and comms.card.is_visible_in_tree(): blocked.append(comms.card.get_global_rect())
	if is_instance_valid(hud.alerts) and hud.alerts.card.is_visible_in_tree(): blocked.append(hud.alerts.card.get_global_rect())
	# Protect the acting enemy as well as the selected player from the result chip.
	var actor_card = g.get_meta("w31e_actor_card") if g.has_meta("w31e_actor_card") else null
	var enemy_id: int = int(actor_card.get_meta("actor_id", -1)) if is_instance_valid(actor_card) else -1
	if is_instance_valid(actor_card) and actor_card.is_visible_in_tree(): blocked.append(actor_card.get_global_rect())
	for id in [g.selected_id, enemy_id]:
		var view = g.views.get(id)
		if is_instance_valid(view) and not g.camera.is_position_behind(view.global_position):
			var point: Vector2 = g.camera.unproject_position(view.global_position + Vector3.UP)
			blocked.append(Rect2(point - Vector2(24, 36), Vector2(48, 72)))
	var font: Font = result_label.get_theme_font("font")
	for chip_width in [width, minf(width, 260), minf(width, 200)]:
		var height := maxf(48, font.get_multiline_string_size(result_label.text, HORIZONTAL_ALIGNMENT_LEFT, chip_width - 20, 16).y + 16)
		for y in [area.y - 126, 132.0, 76.0, area.y - 190]:
			for x in [area.x - chip_width - 64, 144.0 if area.x > area.y else 12.0]:
				var box := Rect2(x, y, chip_width, height)
				if _result_fits(box, area, blocked):
					preload("res://scripts/hud_phone_layout.gd").place(result_plate, box); return
		# A compact chip can fit beside a radio card even when the wide chip cannot.
		for y in range(60, int(area.y - height - 8), 12):
			for x in range(144 if area.x > area.y else 12, int(area.x - chip_width - 8), 12):
				var box := Rect2(x, y, chip_width, height)
				if _result_fits(box, area, blocked):
					preload("res://scripts/hud_phone_layout.gd").place(result_plate, box); return
	preload("res://scripts/hud_phone_layout.gd").place(result_plate, Rect2(144 if area.x > area.y else 12, area.y - 126, width, 48))

func _result_fits(box: Rect2, area: Vector2, blocked: Array[Rect2]) -> bool:
	if not Rect2(Vector2.ZERO, area).encloses(box): return false
	var global_box := Rect2(box.position + hud.overlay.global_position, box.size)
	return not blocked.any(func(rect: Rect2) -> bool: return rect.intersects(global_box))
