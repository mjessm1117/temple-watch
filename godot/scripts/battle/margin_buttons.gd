extends Control
## Responsive presentation adapter. Commands and backup state retain their owners.
const Phone = preload("res://scripts/phone_layout.gd")
const Layout = preload("res://scripts/hud_phone_layout.gd")
const Targeting = preload("res://scripts/combat_targeting.gd")
const InputControls = preload("res://scripts/input_controls.gd")
const Backup = preload("res://scripts/w40_backup_picker.gd")
const BUTTON := 64.0
const GAP := 8.0

class MarginButton extends Button:
	signal inspected
	var kind := ""
	var caption := ""
	var badge := ""
	var finger := -1
	var touch_start := Vector2.ZERO
	var dragged := false
	var last_touch := -100000
	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree(): finger = -1
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			last_touch = Time.get_ticks_msec()
			if event.pressed and finger < 0:
				finger = event.index; touch_start = event.position; dragged = false
				inspected.emit()
			elif not event.pressed and event.index == finger:
				finger = -1
				if not event.canceled and not dragged and not disabled and Rect2(Vector2.ZERO, size).has_point(event.position): pressed.emit()
			accept_event()
		elif event is InputEventScreenDrag and event.index == finger:
			if event.position.distance_to(touch_start) >= 10: dragged = true
			accept_event()
		elif event is InputEventMouseButton and Time.get_ticks_msec() - last_touch < 700:
			accept_event()
		elif event is InputEventMouseButton and event.pressed:
			inspected.emit()
	func _draw() -> void:
		var ink := Color("72838c") if disabled else Color("e9d39f")
		var lines := caption.replace("OVERWATCH", "OVER\nWATCH").replace("END TURN", "END\nTURN").split("\n")
		var icon_y := (16 if lines.size() > 1 else 25) if badge == "" else (24 if lines.size() > 1 else 31)
		var icon_scale := 1.0 if badge == "" else (0.45 if lines.size() > 1 else 0.65)
		draw_set_transform(Vector2(size.x * 0.5, icon_y), 0, Vector2.ONE * icon_scale)
		var c := Vector2.ZERO
		match kind:
			"wait":
				for x in [-5, 5]: draw_line(c + Vector2(x, -10), c + Vector2(x, 10), ink, 4)
			"dash":
				for x in [-7, 5]: draw_polyline(PackedVector2Array([c + Vector2(x - 5, -9), c + Vector2(x + 4, 0), c + Vector2(x - 5, 9)]), ink, 3)
			"primary", "overwatch":
				draw_arc(c, 10, 0, TAU, 24, ink, 2)
				draw_line(c + Vector2(-16, 0), c + Vector2(16, 0), ink, 2)
				draw_line(c + Vector2(0, -16), c + Vector2(0, 16), ink, 2)
				if kind == "overwatch": draw_arc(c, 16, PI, TAU, 20, ink, 2)
			"strike":
				draw_line(c + Vector2(-10, 10), c + Vector2(11, -11), ink, 4)
				draw_line(c + Vector2(-12, 2), c + Vector2(-2, 12), ink, 3)
			"backup":
				for x in [-8, 8]:
					draw_circle(c + Vector2(x, -5), 5, ink)
					draw_arc(c + Vector2(x, 9), 7, PI, TAU, 12, ink, 3)
			"end": draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -12), c + Vector2(10, 0), c + Vector2(-8, 12)]), ink)
			"more":
				for x in [-12, 0, 12]: draw_circle(c + Vector2(x, 0), 3, ink)
		draw_set_transform(Vector2.ZERO)
		var font := get_theme_font("font")
		var font_size := get_theme_font_size("font_size")
		for i in lines.size():
			var width := font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(font, Vector2((size.x - width) * 0.5, size.y - 3 - (lines.size() - i - 1) * font_size), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
		if badge != "": draw_string(font, Vector2(4, 14), badge, HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, font_size, ink)

var g
var phone
var buttons: Dictionary = {}
var active := false
var board_rect := Rect2()
var hidden_controls: Array[Control] = []
var saved_visibility: Dictionary = {}
var hint_labels: Array[Label] = []
var last_area := Vector2.ZERO

func setup() -> void:
	name = "BattleMarginButtons41"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 110
	phone = g.hud_controls.phone
	# Discover only keyboard/mouse instruction labels; never touch combat readouts.
	for node in g.overlay.find_children("*", "Label", true, false):
		if desktop_hint(node.text): hint_labels.append(node)
	if phone == null: return
	for entry in [["wait", "WAIT"], ["overwatch", "OVERWATCH"], ["dash", "DASH"], ["primary", "SHOOT"], ["backup", "BACKUP"], ["end", "END TURN"], ["more", "MORE"]]:
		var button := MarginButton.new()
		button.name = "Margin_" + entry[0]; button.kind = entry[0]; button.caption = entry[1]
		button.custom_minimum_size = Vector2(BUTTON, BUTTON)
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.add_theme_font_size_override("font_size", 14)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("183b49") if entry[0] == "end" else Color("101b26f5")
		style.border_color = Color("e7bf69") if entry[0] == "end" else Color("7899a6")
		style.set_border_width_all(2 if entry[0] == "end" else 1)
		style.set_corner_radius_all(6)
		button.add_theme_stylebox_override("normal", style)
		var disabled_style: StyleBoxFlat = style.duplicate()
		disabled_style.bg_color = Color("101b26dd"); disabled_style.border_color = Color("435560")
		button.add_theme_stylebox_override("disabled", disabled_style)
		button.pressed.connect(_command.bind(str(entry[0])))
		button.inspected.connect(_inspect.bind(str(entry[0])))
		add_child(button); buttons[entry[0]] = button
		button.hide()
	hidden_controls.assign([phone.ability_tray, phone.action_art, phone.end_button])
	buttons.wait.tooltip_text = "Wait: select the next ready soldier, keeping this soldier's AP"
	buttons.dash.tooltip_text = "Move / Dash: tap a destination to preview; amber routes cost 2 AP"
	buttons.more.tooltip_text = "All other abilities and objective actions"

static func desktop_hint(value: String) -> bool:
	var upper := value.to_upper()
	for token in ["WASD", "RMB", "LMB", "SHIFT+TAB", "SPACE TO", "SPACE SKIP", "SCROLL TO ZOOM", "MOUSE WHEEL", "ENTER / CLICK"]:
		if upper.contains(token): return true
	return false

## Board bounds are in overlay coordinates, not backing pixels. Both margins
## must be empty: a panned board can have a small width but no right margin.
static func strip_layout(area: Vector2, board: Rect2) -> Dictionary:
	if area.x <= 0 or area.y < 325: return {}
	if area.y > area.x and area.x < 600: return {}
	# Explicit iPad exception (including the HUD's 1.2 scale); larger touch
	# laptops still use measured board margins rather than unconditional rails.
	var tablet := minf(area.x, area.y) >= 600 and maxf(area.x, area.y) <= 1024
	if not tablet and (board.size.x <= 0 or board.size.x >= area.x * 0.60): return {}
	var left := board.position.x
	var right := area.x - board.end.x
	if not tablet and minf(left, right) < BUTTON + GAP: return {}
	var compact := area.y < 600
	# On short glass, More and camera sit beside the strips, above the status
	# card. Taller tablets have room for them underneath the action buttons.
	var camera_left := left >= 200
	if compact and not camera_left and (left < 144 or right < 128): return {}
	# Three left commands must clear the 64px unit plate, even at 1.2 UI scale.
	var y := minf(52, area.y - 64 - GAP - (BUTTON * 3 + GAP * 2)) if compact else maxf(100, (area.y - 352) * 0.5)
	var right_y := maxf(60, y) if compact else y
	var camera_y := maxf(54, y) if compact else y + 216
	var x := area.x - BUTTON - GAP
	return {"wait": Rect2(8, y, BUTTON, BUTTON),
		"overwatch": Rect2(8, y + 72, BUTTON, BUTTON),
		"dash": Rect2(8, y + 144, BUTTON, BUTTON),
		"primary": Rect2(x, right_y, BUTTON, BUTTON),
		"backup": Rect2(x, right_y + 72, BUTTON, BUTTON),
		"end": Rect2(x, area.y - 72, BUTTON, BUTTON),
		"more": Rect2((136 if camera_left else 80) if compact else 8, y + 144 if compact else y + 216, BUTTON, BUTTON),
		"camera": Rect2((80 if camera_left else area.x - 124) if compact else area.x - 52, camera_y, 44, 148)}

func chain_hint_button(mode: String) -> Button:
	_process(0)
	if not active: return null
	var actor: Dictionary = g.mission.unit_by_id(g.selected_id)
	var primary := "shoot" if "shoot" in actor.get("kit", []) else "strike"
	var key := "primary" if mode == primary else "dash" if mode == "move" else "overwatch" if mode == "overwatch" else "more"
	return buttons[key]

func projected_board() -> Rect2:
	var camera: Camera3D = g.camera
	var width := float(g.mission.spec.width)
	var height := float(g.mission.spec.height)
	var bounds := Rect2()
	var first := true
	# Project the ground grid, not the soldiers or scenery above it.
	for elevation in [0.0]:
		for corner in [Vector2(-0.5, -0.5), Vector2(width - 0.5, -0.5), Vector2(-0.5, height - 0.5), Vector2(width - 0.5, height - 0.5)]:
			var point := Vector3(corner.x, elevation, corner.y)
			if camera.is_position_behind(point): return Rect2()
			var screen: Vector2 = camera.unproject_position(point) - phone.overlay.global_position
			if first: bounds = Rect2(screen, Vector2.ZERO); first = false
			else: bounds = bounds.expand(screen)
	return bounds

func _set_active(value: bool) -> void:
	if value == active: return
	active = value
	if active:
		saved_visibility.clear()
		for control in hidden_controls: saved_visibility[control] = control.visible
	else:
		for control in hidden_controls: control.visible = bool(saved_visibility.get(control, true))
		# Restore only the controls we placed. A full phone relayout also asks
		# the camera to reframe, which must not interrupt a user's zoom gesture.
		var camera_box: Rect2 = Layout.boxes(phone.overlay.size).camera
		Layout.place(phone.camera_rail, camera_box)
		Layout.place(phone.camera_art, camera_box)

func _process(_delta: float) -> void:
	if g == null or g.mission == null: return
	if OS.has_feature("web") or Phone.narrow(Phone.window_size()):
		for label in hint_labels:
			if is_instance_valid(label): label.hide()
		if desktop_hint(g.warning_label.text): g.warning_label.hide()
	if phone == null: return
	# Phone HUD already presents these notes as reveal/radio cards. The legacy
	# transparent CanvasLayer must not intercept touches over the right strip.
	var notes = g.get_node_or_null("ThreatNotes11")
	if notes != null and is_instance_valid(notes.panel):
		notes.panel.modulate.a = 0.0
		notes.panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		notes.label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if phone.command_deck != null:
		_set_active(false)
		for button in buttons.values(): button.hide()
		return
	var blocked: bool = g.is_input_busy24() or g.mission.phase != "player" or g.mission.result != ""
	var aiming: bool = g.hud_controls.aim_ui.panel.visible
	# Keep the tactical layout during shot cameras; it is recomputed when the
	# camera returns, and on viewport changes even during a shot.
	if not (active and (blocked or aiming)) or last_area != phone.overlay.size:
		board_rect = projected_board()
	last_area = phone.overlay.size
	var layout := strip_layout(phone.overlay.size, board_rect)
	_set_active(not layout.is_empty())
	if not active:
		for button in buttons.values(): button.hide()
		return
	for control in hidden_controls: control.hide()
	Layout.place(phone.camera_rail, layout.camera)
	Layout.place(phone.camera_art, layout.camera)
	var picker = g.hud_controls.backup_picker40
	var modal: bool = phone.open_card != "" or picker.is_open or g.hud_controls.night.pause_back.visible
	_ensure_momentum_action()
	if g.has_meta("w40_turn_decision"):
		var decision = g.get_meta("w40_turn_decision")
		modal = modal or (is_instance_valid(decision) and decision.is_visible_in_tree())
	var actor: Dictionary = g.mission.unit_by_id(g.selected_id)
	var primary := "shoot" if "shoot" in actor.get("kit", []) else "strike"
	for id in buttons:
		var button: MarginButton = buttons[id]
		Layout.place(button, layout[id])
		button.position += phone.overlay.position
		button.visible = not modal and not aiming and not blocked
		button.disabled = blocked or actor.is_empty()
		button.badge = ""
		var source: Button = g.action_buttons.get(primary if id == "primary" else "move" if id == "dash" else id) if id in ["primary", "dash", "overwatch"] else null
		if source != null:
			button.disabled = button.disabled or source.disabled or not bool(source.get_meta("battle12_available", false))
			button.badge = str(source.cost) + " AP"
			if id != "dash": button.tooltip_text = source.tooltip_text
		if id == "primary":
			button.caption = "SHOOT" if primary == "shoot" else "STRIKE"
			button.kind = "primary" if primary == "shoot" else "strike"
		if id == "dash": button.badge = "1–2 AP"
		if id == "backup":
			var state := Backup.badge_text(picker.state())
			button.badge = "N/A" if state == "UNAVAILABLE" else "READY" if state == "AVAILABLE" else state
			button.tooltip_text = picker.badge.tooltip_text
		if id == "end": button.caption = "END TURN?" if phone.end_confirm else "END TURN"
		button.queue_redraw()

func _ensure_momentum_action() -> void:
	# The existing More builder checks the source button's local visibility,
	# not its hidden tray. Supply its existing command when that tray is hidden.
	if phone.open_card != "more": return
	var item: Button = phone.popup_body.get_node_or_null("MarginMomentumStrike41")
	if int(g.mission.chain_momentum) < 3:
		if item != null: item.hide()
		return
	if item == null:
		item = phone._button("MOMENTUM STRIKE", func() -> void: phone._claim_strike(); phone._close())
		item.name = "MarginMomentumStrike41"
		phone.popup_body.add_child(item)
		phone.popup_body.move_child(item, 0)
	item.visible = true
	item.disabled = phone.momentum_strike.disabled

func _inspect(id: String) -> void:
	var actor: Dictionary = g.mission.unit_by_id(g.selected_id)
	var mode := "move" if id == "dash" else ("shoot" if "shoot" in actor.get("kit", []) else "strike") if id == "primary" else id
	var source: Button = g.action_buttons.get(mode) if id in ["dash", "primary", "overwatch"] else null
	if source != null: phone._show_ability(source)

func _command(id: String) -> void:
	if not active or g.is_input_busy24() or g.mission.phase != "player" or g.mission.result != "": return
	if buttons[id].disabled: return
	match id:
		"end": phone._end_turn()
		"backup": g.hud_controls.backup_picker40.open_picker()
		"more": phone._toggle("more")
		"wait":
			phone.bar_flow.action_chosen()
			var next := InputControls.next_squad(g.mission, g.selected_id, 1, true)
			if next >= 0: g._select(next)
		_:
			phone.bar_flow.action_chosen()
			var actor: Dictionary = g.mission.unit_by_id(g.selected_id)
			var action := "move" if id == "dash" else ("shoot" if "shoot" in actor.get("kit", []) else "strike") if id == "primary" else id
			Targeting.choose_action40(g, action)
	_process(0)
