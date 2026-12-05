extends Node
## Owns the battle HUD regions after legacy presentation guards run.
const Layout = preload("res://scripts/hud_phone_layout.gd")
var h
var squad: HBoxContainer
var members: Dictionary = {}
var previous: Button
var next: Button
var reason_until := 0
var last_layout := ""
var boxes: Dictionary = {}
var objective_box := Rect2()

func setup(hud) -> void:
	h = hud
	name = "CommandDeck52"
	process_priority = 1100
	squad = HBoxContainer.new(); squad.name = "SquadStrip52"
	squad.add_theme_constant_override("separation", 2)
	h.overlay.add_child(squad)
	previous = h.unit_plate_row.get_node("UnitPrevious")
	next = h.unit_plate_row.get_node("UnitNext")
	previous.reparent(squad); previous.show()
	next.reparent(squad); next.show()
	h.unit_plate_row.add_theme_constant_override("separation", 3)
	# Header navigation remains independent from wrapping objective copy.
	h.menu_button.reparent(h.overlay)
	h.menu_button.text = "☰"
	for scroll in h.root_control.find_children("*", "ScrollContainer", true, false):
		preload("res://scripts/w30d_ability_hud.gd").disable_scroll(scroll)
	_disable_scrolls.call_deferred()

func _disable_scrolls() -> void:
	for scroll in h.root_control.find_children("*", "ScrollContainer", true, false):
		preload("res://scripts/w30d_ability_hud.gd").disable_scroll(scroll)

func _process(_delta: float) -> void:
	if not is_instance_valid(h.overlay) or h.g.mission == null: return
	layout()
	refresh()

func layout() -> void:
	if not is_instance_valid(h.overlay) or h.overlay.size.x <= 0: return
	var count := 0
	for button in h.ability_buttons:
		if bool(button.get_meta("battle12_available", false)): count += 1
	if h.momentum_strike.visible: count += 1
	var key := "%s/%s/%s" % [h.overlay.size, count, h.g.selected_id]
	boxes = Layout.boxes(h.overlay.size, count)
	h.overlay.set_meta("w52_commands_rect", boxes.tray)
	h.overlay.set_meta("w52_footer_rect", boxes.footer)
	h.overlay.set_meta("w52_radio_rect", boxes.radio)
	h.overlay.set_meta("w52_notice_rect", boxes.tray)
	h.g.overlay.set_meta("w52_fps_rect", Rect2(boxes.fps.position + h.overlay.position, boxes.fps.size))
	# Container minimums settle after layout; shrink the dock again each frame.
	# Otherwise its first one-column minimum can retain a screen-tall panel.
	Layout.place(h.ability_tray, boxes.tray)
	Layout.place(h.unit_plate, boxes.plate)
	h.camera_rail.columns = 3 if boxes.camera.size.x > boxes.camera.size.y else 1
	for button in h.camera_rail.get_children(): button.custom_minimum_size = Vector2(44,44)*Layout.pixel()
	Layout.place(h.camera_rail,boxes.camera)
	if key == last_layout: return
	last_layout = key
	var p := Layout.pixel()
	for pair in [[h.unit_plate,"plate"], [h.end_button,"end"], [squad,"squad"], [h.ability_tray,"tray"], [h.action_art,"tray"], [h.camera_rail,"camera"], [h.camera_art,"camera"]]:
		pair[0].custom_minimum_size = Vector2.ZERO
		Layout.place(pair[0], boxes[pair[1]])
	h.unit_portrait.custom_minimum_size = Vector2(40, 44) * p
	h.unit_card.custom_minimum_size = Vector2(44, 44) * p
	h.end_button.custom_minimum_size = Vector2(112, 44) * p
	h.end_button.add_theme_font_size_override("font_size", roundi(13*p))
	for arrow in [previous, next]:
		arrow.custom_minimum_size = Vector2(44,44)*p
		arrow.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		arrow.add_theme_font_size_override("font_size", roundi(22*p))
	for button in h.camera_rail.get_children(): button.custom_minimum_size = Vector2(44,44)*p
	h.camera_rail.add_theme_constant_override("h_separation", roundi(4*p))
	h.camera_rail.add_theme_constant_override("v_separation", roundi(4*p))
	var track: GridContainer = h.ability_scroll.get_node("ActionColumn")
	track.columns = maxi(1, floori((h.overlay.size.x/p - 16) / 80.0))
	var width: float = (boxes.tray.size.x - 3 * (track.columns-1)) / track.columns
	var strike_font: Font = h.momentum_strike.get_theme_font("font")
	var strike_size := roundi(14*p)
	while strike_size > roundi(11*p) and strike_font.get_string_size("Momentum",HORIZONTAL_ALIGNMENT_LEFT,-1,strike_size).x > width-4*p:
		strike_size -= 1
	h.momentum_strike.add_theme_font_size_override("font_size",strike_size)
	var index := 0
	for button in h.ability_buttons + [h.momentum_strike]:
		button.custom_minimum_size = Vector2(width,48*p)
		button.set_meta("graphics_custom_minimum_size", button.custom_minimum_size)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if button.visible:
			index += 1; button.set_meta("w52_order", index)
	h.ability_scroll.custom_minimum_size = Vector2.ZERO
	Layout.place(h.enemy_card, Rect2(boxes.radio.position, boxes.radio.size))
	h.enemy_text.add_theme_font_size_override("font_size", roundi(12*p))
	layout_header()
	# Optional details never use a scroll gesture.
	Layout.place(h.popup, Rect2(Vector2(8, 68)*p, Vector2(h.overlay.size.x-16*p, maxf(44*p, boxes.tray.position.y-76*p))))
	if h.g.cam != null: h.g.cam.frame_selected_safe29.call_deferred()

func layout_header() -> void:
	if boxes.is_empty(): return
	var p := Layout.pixel()
	var portrait: bool = h.overlay.size.y > h.overlay.size.x
	Layout.place(h.overlay.get_node("PhoneTopBackground"), boxes.header)
	Layout.place(h.overlay.get_node("PhoneTopStrip"), Rect2(0,0,0,0))
	h.top_heading.hide()
	h.menu_button.custom_minimum_size = Vector2(44,44)*p
	Layout.place(h.menu_button, Rect2(h.overlay.size.x-48*p,0,44*p,44*p))
	h.threat_chip.custom_minimum_size = Vector2(44,44)*p
	Layout.place(h.threat_chip, Rect2(4*p,0,44*p,44*p))
	var picker = h.g.hud_controls.backup_picker40
	var left := 52*p
	if picker != null and is_instance_valid(picker.badge):
		picker.badge.custom_minimum_size = Vector2(108,44)*p
		picker.badge.add_theme_font_size_override("font_size", roundi(10*p))
		picker.badge.add_theme_constant_override("icon_max_width", roundi(22*p))
		Layout.place(picker.badge, Rect2(left,0,108*p,44*p))
		left += 112*p
	var top := 44*p if portrait else 0.0
	if portrait: left = 8*p
	var right: float = h.overlay.size.x - (8 if portrait else 52)*p
	objective_box = Rect2(left, top, right-left, 42*p if portrait else 44*p)
	Layout.place(h.objective_summary, objective_box)
	h.objective_summary.add_theme_font_size_override("font_size", roundi(12*p))
	h.objective_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	h.objective_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.objective_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.objective_summary.clip_text = false
	h.objective_summary.max_lines_visible = -1
	h.objective_summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.objective_summary.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING

func refresh() -> void:
	if boxes.is_empty(): layout()
	if boxes.is_empty(): return
	var g = h.g
	var flow = g.get_node_or_null("/root/CampaignFlow")
	var settings_open: bool = flow != null and is_instance_valid(flow.settings_panel)
	g.overlay.visible = not settings_open
	h._refresh_objective40()
	h.objective_summary.show()
	layout_header()
	var p := Layout.pixel()
	for unit in g.mission.units:
		if str(unit.get("side", "")) != "player": continue
		var id := int(unit.id)
		if not members.has(id):
			var button: Button = h._button("", select.bind(id))
			button.name = "SquadMember%d" % id; button.toggle_mode = true
			button.custom_minimum_size = Vector2(44,44)*p
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_font_size_override("font_size", roundi(12*p))
			for style_name in ["normal","hover","pressed","disabled","focus"]:
				button.add_theme_stylebox_override(style_name, squad_style(style_name == "pressed"))
			squad.add_child(button); squad.move_child(next, squad.get_child_count()-1)
			members[id] = button
		var button: Button = members[id]
		button.custom_minimum_size = Vector2(44,44)*p
		button.set_meta("graphics_custom_minimum_size", button.custom_minimum_size)
		var initial := ""
		for word in str(unit.get("name", "?")).split(" "):
			if not word.is_empty(): initial += word.left(1)
		var down := int(unit.get("hp", 0)) <= 0
		var ap := maxi(0, int(unit.get("ap", 0)))
		button.text = initial + "\n" + ("DOWNED" if down else "ACTED" if ap == 0 else "●".repeat(ap))
		button.tooltip_text = "%s · %s · %d AP" % [unit.get("name",""), unit.get("class_name",""), ap]
		button.set_pressed_no_signal(id == g.selected_id)
		button.disabled = down or g.mission.phase != "player" or g.is_input_busy24()
	for arrow in [previous,next]:
		arrow.custom_minimum_size = Vector2(44,44)*p
		arrow.set_meta("graphics_custom_minimum_size", arrow.custom_minimum_size)
	Layout.place(squad, boxes.squad)
	var aim: bool = g.hud_controls.aim_ui.panel.visible
	var decision = g.get_meta("w40_turn_decision") if g.has_meta("w40_turn_decision") else null
	var deciding: bool = is_instance_valid(decision) and decision.is_visible_in_tree()
	var picker = g.hud_controls.backup_picker40
	var modal: bool = h.open_card != "" or deciding or (picker != null and picker.is_open)
	if h.open_card != "": g.hud_controls.aim_ui.panel.hide()
	var playing: bool = g.mission.result == ""
	h.ability_tray.visible = playing and not aim and not modal and not h.end_confirm
	h.action_art.hide(); h.more_button.hide(); h.more_other_button.hide()
	h.camera_rail.visible = playing and not modal and not aim and not h.end_confirm
	h.camera_art.visible = h.camera_rail.visible
	if picker != null:
		picker.badge.disabled = modal or h.end_confirm
		h.menu_button.disabled = picker.is_open
		preload("res://scripts/hud_backup_grid.gd").refresh(h,picker)
	h.end_button.visible = playing
	h.end_button.disabled = g.mission.phase != "player" or g.is_input_busy24() or modal
	for button in members.values(): button.disabled = button.disabled or modal or h.end_confirm
	previous.disabled = modal or h.end_confirm or g.is_input_busy24()
	next.disabled = previous.disabled
	squad.visible = playing
	h.unit_plate.visible = playing
	h.unit_card.disabled = modal or h.end_confirm
	h.threat_chip.disabled = modal or h.end_confirm
	h.odds_plate.hide()
	h.feedback.ability_reason.visible = Time.get_ticks_msec() < reason_until and not modal and not aim and not h.end_confirm
	if h.feedback.ability_reason.visible: place_reason()
	# Legacy move placement runs at priority1000; keep confirmation in the deck.
	var move: Control = g.overlay.get_node_or_null("MoveConfirm24")
	if move != null and move.visible:
		h.ability_tray.hide()
		move.position = h.overlay.position + Vector2(boxes.tray.end.x - move.size.x, boxes.tray.end.y - move.size.y)
	var unit: Dictionary = g.mission.unit_by_id(g.selected_id)
	var hp := maxi(0,int(unit.get("hp",0)))
	var state := " · HUNKER" if bool(unit.get("hunkered",false)) else " · WATCH" if bool(unit.get("overwatch",false)) else ""
	h.unit_card_readout.add_theme_font_size_override("font_size", roundi(12*p))
	h.unit_card_readout.text = "%s · %s\nHP %s  AP %s%s" % [unit.get("name",""),unit.get("class_name",""),"▮".repeat(hp),"●".repeat(maxi(0,int(unit.get("ap",0)))),state]
	h.unit_card_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.unit_card.text = h.unit_card_readout.text + " · AP " + g.hud_controls.ap_pips(unit)
	if is_instance_valid(h.alerts) and h.alerts.card.visible: place_radio(h.alerts.card)

func select(id: int) -> void:
	if h.g.is_input_busy24() or h.g.mission.phase != "player": return
	reason_until = 0
	h._close()
	h.g.hud_controls.aim_ui._cancel()
	h.g._select(id)
	h.g._refresh()
	refresh()

func squad_style(selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("375166") if selected else Color("102431")
	style.border_color = Color("f5d68b") if selected else Color("536b79")
	style.set_border_width_all(2 if selected else 1); style.set_content_margin_all(0)
	return style

func place_radio(card: Control) -> void:
	if boxes.is_empty(): return
	if Time.get_ticks_msec() < reason_until:
		card.hide(); return
	var p := Layout.pixel()
	card.custom_minimum_size = Vector2.ZERO
	if card is PanelContainer:
		var style: StyleBox = card.get_theme_stylebox("panel").duplicate()
		style.set_content_margin_all(0)
		card.add_theme_stylebox_override("panel", style)
	for texture in card.find_children("*", "TextureRect", true, false): texture.hide()
	for label in card.find_children("*", "Label", true, false):
		label.custom_minimum_size = Vector2.ZERO
		label.add_theme_font_size_override("font_size", roundi(11*p))
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true; label.max_lines_visible = 1
	card.clip_contents = true; card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.global_position = h.overlay.global_position + boxes.radio.position
	card.size = boxes.radio.size

func show_reason(button: Button) -> void:
	reason_until = Time.get_ticks_msec() + 3500
	h.feedback.ability_reason.text = button.tooltip_text
	h.feedback.ability_reason.show()
	place_reason()

func place_reason() -> void:
	if boxes.is_empty(): return
	var notice: Label = h.feedback.ability_reason
	notice.custom_minimum_size = Vector2.ZERO
	notice.autowrap_mode = TextServer.AUTOWRAP_OFF
	notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	notice.clip_text = true; notice.max_lines_visible = 1
	notice.add_theme_font_size_override("font_size",roundi(11*Layout.pixel()))
	Layout.place(notice, boxes.radio)
	if is_instance_valid(h.alerts) and is_instance_valid(h.alerts.card): h.alerts.card.hide()
	if h.g.has_meta("story_comms"):
		var comms = h.g.get_meta("story_comms")
		if is_instance_valid(comms.card): comms.card.hide()
