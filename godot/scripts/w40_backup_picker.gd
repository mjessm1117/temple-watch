extends Node
## Presentation-only consumer of BACKUP's mission snapshot and game mutation wrappers.
## The scheduled caller is never inferred from selection, ammo or helper eligibility.
const UI = preload("res://scripts/campaign/ui.gd")
const Phone = preload("res://scripts/phone_layout.gd")
var g
var host: Control
var badge: Button
var panel: PanelContainer
var body: VBoxContainer
var heading: Label
var explanation: Label
var choices: VBoxContainer
var cancel_arm: Button
var close_button: Button
var feedback: Label
var scroll: ScrollContainer
var scroll_body: VBoxContainer
var caller_id := -1
var selection_at_open := -1
var action_at_open := ""
var last_signature := ""
var last_activation := -10000
var is_open := false
var refresh_elapsed := 0.0
var portrait_path := ""

static func read_state(game) -> Dictionary:
	if game == null: return {"caller_id":-1, "available":false, "reason":"No active battle"}
	if game.has_method("w40_backup_state"): return game.call("w40_backup_state")
	if game.mission != null and game.mission.has_method("w40_backup_state"): return game.mission.call("w40_backup_state")
	return {"caller_id":-1, "available":false, "armed":false, "used":false, "helper_id":-1, "mode":"", "reason":"Backup helper service is not installed"}

static func badge_text(value: Dictionary) -> String:
	if bool(value.get("used", false)): return "USED"
	if bool(value.get("armed", false)): return "ARMED"
	return "AVAILABLE" if bool(value.get("available", false)) else "UNAVAILABLE"

func setup(game, root: Control, badge_parent: Control = null) -> void:
	g = game; host = root
	name = "BackupPicker40"
	badge = Button.new(); badge.name = "BackupCallerBadge40"
	badge.focus_mode = Control.FOCUS_NONE; badge.custom_minimum_size = Vector2(88, 44)
	badge.expand_icon = true; badge.add_theme_constant_override("icon_max_width", 28)
	badge.clip_text = true; badge.size = Vector2(132,44); badge.pressed.connect(open_picker)
	UI.style_button(badge)
	badge.add_theme_font_size_override("font_size", 14)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := badge.get_theme_stylebox(state).duplicate()
		style.content_margin_top = 4; style.content_margin_bottom = 4
		style.content_margin_left = 4; style.content_margin_right = 4
		badge.add_theme_stylebox_override(state, style)
	(badge_parent if badge_parent != null else host).add_child(badge)
	panel = PanelContainer.new(); panel.name = "BackupHelperSheet40"
	panel.z_index = 35; panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := UI.style(Color("101b26fa"), UI.LINE); panel_style.set_content_margin_all(4)
	panel.add_theme_stylebox_override("panel", panel_style)
	host.add_child(panel)
	body = VBoxContainer.new(); body.add_theme_constant_override("separation", 4); panel.add_child(body)
	heading = _label("BACKUP", 14); heading.max_lines_visible = 1; heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; body.add_child(heading)
	explanation = _label("", 12)
	scroll = preload("res://scripts/touch_scroll.gd").new(); scroll.name = "BackupHelpersScroll40"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.custom_minimum_size.y = 44; body.add_child(scroll)
	scroll_body = VBoxContainer.new(); scroll_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(scroll_body); scroll_body.add_child(explanation)
	choices = VBoxContainer.new(); choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL; choices.add_theme_constant_override("separation", 6); scroll_body.add_child(choices)
	feedback = _label("", 12); feedback.custom_minimum_size.y = 26; feedback.max_lines_visible = 2; body.add_child(feedback)
	var footer := HBoxContainer.new(); footer.add_theme_constant_override("separation", 8); body.add_child(footer)
	cancel_arm = _button("CANCEL BACKUP", _cancel); cancel_arm.name = "BackupCancelArm40"; footer.add_child(cancel_arm)
	close_button = _button("BACK TO BATTLE", close_picker); close_button.name = "BackupClose40"; footer.add_child(close_button)
	panel.hide(); refresh()
	set_process(true)

func _label(value: String, size: int) -> Label:
	var label := Label.new(); label.text = value; label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	return label

func _button(value: String, callback: Callable) -> Button:
	var button := Button.new(); button.text = value; button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(44, 44); button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 12); button.clip_text = true; button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.style_button(button); button.pressed.connect(callback)
	return button

func _helpers(id: int) -> Array:
	var target: int = _target()
	if g.has_method("w40_backup_helpers"): return g.call("w40_backup_helpers", id, target)
	if g.mission != null and g.mission.has_method("w40_backup_helpers"): return g.mission.call("w40_backup_helpers", id, target)
	return []

func _target() -> int:
	var target: Dictionary = g.mission.unit_by_id(int(g.target_id))
	return int(g.target_id) if str(target.get("side", "")) == "enemy" else -1

func state() -> Dictionary:
	return read_state(g)

func refresh() -> void:
	if not is_instance_valid(badge) or g == null: return
	var value := state()
	caller_id = int(value.get("caller_id", -1))
	var caller: Dictionary = g.mission.unit_by_id(caller_id) if g.mission != null else {}
	var caller_name := str(caller.get("name", "No caller"))
	if caller_name != portrait_path:
		portrait_path = caller_name
		badge.icon = preload("res://scripts/story14_portraits.gd").display_texture(caller_name)
	var status := badge_text(value)
	if g.hud_controls != null and g.hud_controls.phone != null:
		if status == "AVAILABLE": status = "READY"
		elif status == "UNAVAILABLE": status = "LOCKED" if host.size.y > host.size.x else "NOT READY"
		badge.text = "BACKUP\n" + status
	else: badge.text = "%s · BACKUP\n%s" % [caller_name, status]
	badge.tooltip_text = "%s · BACKUP %s\n%s" % [caller_name, status, str(value.get("reason", ""))]
	badge.set_meta("caller_id", caller_id); badge.set_meta("backup_state", value.duplicate(true))
	var visibility_changed := badge.visible != (caller_id >= 0)
	badge.visible = caller_id >= 0
	if visibility_changed and g.hud_controls != null and g.hud_controls.phone != null:
		g.hud_controls.phone.layout_objective40()
	if not is_open: return
	var helper: Dictionary = g.mission.unit_by_id(int(value.get("helper_id", -1)))
	var helper_name := str(helper.get("name", ""))
	var mode_name := "support +1 damage (proposed)" if str(value.get("mode", "")) == "damage_boost" else "guaranteed shot"
	heading.text = "%s · BACKUP %s" % [caller_name, badge_text(value)]
	explanation.text = "Next ordinary caller shot. Shot: guaranteed hit, normal armor, 1 helper round / 0 helper AP. Support (proposed): +1 raw damage on a damaging caller shot, no extra shot or ammo. Both need sight; shots also need range and ammo."
	feedback.text = "Chosen: %s · %s" % [helper_name, mode_name] if bool(value.get("armed", false)) else str(value.get("reason", ""))
	if str(value.get("last_reason", "")) != "": feedback.text += "\n" + str(value.last_reason)
	cancel_arm.disabled = not bool(value.get("armed", false)) or bool(value.get("used", false))
	var helpers := _helpers(caller_id)
	var signature := str([value, helpers])
	if signature != last_signature:
		last_signature = signature
		for child in choices.get_children(): choices.remove_child(child); child.queue_free()
		for item in helpers:
			for mode in item.get("modes", []):
				var enabled := bool(mode.get("enabled", false)) and bool(value.get("available", false)) and not bool(value.get("used", false))
				var reason := str(mode.get("reason", ""))
				var title := "%s · %s" % [str(item.get("name", "Ally")), str(mode.get("label", mode.get("mode", "")))]
				if str(mode.get("mode", "")) == "damage_boost": title += " (proposed)"
				if not enabled and reason != "": title += "\n" + reason
				var button := _button(title, _choose.bind(caller_id, int(item.helper_id), str(mode.mode)))
				button.name = "BackupHelper%d_%s" % [int(item.helper_id), str(mode.mode)]
				button.disabled = not enabled; button.tooltip_text = reason
				button.set_meta("helper_id", int(item.helper_id)); button.set_meta("mode", str(mode.mode)); button.set_meta("reason", reason)
				choices.add_child(button)
		if helpers.is_empty(): choices.add_child(_label(str(value.get("reason", "No eligible allies for this target")), 14))
	_layout()

func open_picker() -> void:
	if g == null or g.mission == null: return
	if str(g.mission.phase) != "player" or bool(g.playing_enemy_events): return
	# Choosing a helper is its own free UI step. Release any targeting preview
	# first so the sheet cannot cover a live target list or confirm button.
	if g.has_method("_cancel_order"): g.call("_cancel_order")
	selection_at_open = int(g.selected_id); action_at_open = str(g.action)
	is_open = true; panel.show(); last_signature = ""; refresh()

func close_picker() -> void:
	is_open = false
	if is_instance_valid(panel): panel.hide()

func _choose(id: int, helper: int, mode: String) -> void:
	if Time.get_ticks_msec() - last_activation < 350: return
	last_activation = Time.get_ticks_msec()
	var value := state()
	if id != int(value.get("caller_id", -1)) or bool(value.get("used", false)):
		refresh(); return
	if not g.has_method("w40_arm_backup"):
		feedback.text = "Backup helper service is not installed"; return
	var result: Dictionary = g.call("w40_arm_backup", id, helper, mode, _target())
	refresh()
	if not bool(result.get("ok", false)): feedback.text = str(result.get("reason", "Helper unavailable"))

func _cancel() -> void:
	if Time.get_ticks_msec() - last_activation < 350: return
	last_activation = Time.get_ticks_msec()
	if g.has_method("w40_cancel_backup"):
		var result: Dictionary = g.call("w40_cancel_backup", caller_id)
		refresh()
		if not bool(result.get("ok", false)): feedback.text = str(result.get("reason", "Cannot cancel"))

func _layout() -> void:
	var available := Rect2(Vector2(8, 64), host.size - Vector2(16, 156))
	if g.hud_controls != null and g.hud_controls.phone != null:
		var phone = g.hud_controls.phone
		available = preload("res://scripts/hud_phone_layout.gd").boxes(phone.overlay.size).map
		available.position += phone.overlay.global_position - host.global_position
	available = available.grow(-4)
	var width := minf(480, available.size.x)
	panel.position = Vector2(available.end.x - width, available.position.y)
	panel.size = Vector2(width, maxf(44, available.size.y))

func _process(delta: float) -> void:
	if not is_instance_valid(host) or not is_instance_valid(g): return
	if is_open and g.get("preview_tile") is Vector2i and g.get("preview_tile").x >= 0: close_picker()
	if is_open and (int(g.selected_id) != selection_at_open or str(g.action) != action_at_open or str(g.mission.phase) != "player" or bool(g.playing_enemy_events)):
		close_picker()
	refresh_elapsed += delta
	if refresh_elapsed >= 0.15:
		refresh_elapsed = 0.0
		refresh()

func snapshot() -> Dictionary:
	var value := state()
	value["visible"] = is_open
	value["badge_rect"] = badge.get_global_rect() if is_instance_valid(badge) and badge.visible else Rect2()
	value["sheet_rect"] = panel.get_global_rect() if is_instance_valid(panel) and is_open else Rect2()
	value["chosen_text"] = feedback.text if is_instance_valid(feedback) else ""
	return value
