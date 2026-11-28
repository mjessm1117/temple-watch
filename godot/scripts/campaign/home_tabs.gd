extends RefCounted
const UI = preload("res://scripts/campaign/ui.gd")
const Icon = preload("res://scripts/campaign/home_tab_icon.gd")

static func decorate(button: Button, name: String) -> void:
	button.name = "Tab_" + name
	button.text = "     " + name
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", 14)
	var glyph := Icon.new(); glyph.name = "Icon"; glyph.kind = name
	glyph.anchor_top = 0.5; glyph.anchor_bottom = 0.5
	glyph.offset_left = 10; glyph.offset_right = 28
	glyph.offset_top = -9; glyph.offset_bottom = 9
	button.add_child(glyph)
	var badge := Label.new(); badge.name = "Badge"; badge.visible = false
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", Color("091116"))
	var chip := StyleBoxFlat.new(); chip.bg_color = UI.GOLD; chip.set_corner_radius_all(8)
	badge.add_theme_stylebox_override("normal", chip)
	badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left = -26; badge.offset_right = -4; badge.offset_top = 1; badge.offset_bottom = 23
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(badge)

static func update(buttons: Dictionary, badges: Dictionary, page: String, opened: bool) -> void:
	for name in buttons:
		var button: Button = buttons[name]
		var active: bool = opened and name == ("Command" if page in ["Council", "Settings"] else page)
		button.button_pressed = active
		for state in ["normal", "hover", "pressed", "focus"]:
			var fill := Color("263b40") if active else Color("101d22")
			var border := UI.GOLD if active else UI.BORDER
			if state == "hover": fill = fill.lightened(0.14)
			var style := UI.style(fill, border); style.set_content_margin_all(9)
			style.content_margin_top = 18; style.content_margin_bottom = 2
			if active: style.border_width_bottom = 3
			button.add_theme_stylebox_override(state, style)
		var icon: Control = button.get_node("Icon")
		icon.ink = UI.GOLD if active else UI.MUTED; icon.queue_redraw()
		var badge: Label = button.get_node("Badge")
		badge.visible = badges.has(name)
		if badge.visible:
			badge.text = str(mini(9, int(badges[name].count))) + ("+" if int(badges[name].count) > 9 else "")
			button.tooltip_text = str(badges[name].get("label", badges[name].why)) + " · " + str(badges[name].why)
		else: button.tooltip_text = "Open " + str(name)

## Readable badge explanation on the first visit, including touch without hover.
static func visit(view, page: String) -> void:
	view.set_meta("badge_visit", page)

static func explain_first_visit(view) -> void:
	var page := str(view.get_meta("badge_visit", "Galaxy"))
	var seen: Dictionary = view.get_meta("badge_seen", {})
	var badges: Dictionary = preload("res://scripts/campaign/home_badges.gd").collect(view.campaign)
	if seen.has(page) or not badges.has(page): return
	seen[page] = true; view.set_meta("badge_seen", seen)
	var prior: Node = view.get_node_or_null("BadgeExplanation")
	if prior != null: view.remove_child(prior); prior.queue_free()
	var hint := UI.label(str(badges[page].get("label", badges[page].why)), 14, UI.TEXT)
	hint.name = "BadgeExplanation"; hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UI.style(UI.PANEL_ALT, UI.GOLD); style.set_content_margin_all(6)
	hint.add_theme_stylebox_override("normal", style)
	var banner: Control = view.find_child("TaskRailCard", true, false)
	var caption: Label = view.find_child("PriorityBannerText", true, false)
	if banner == null: hint.queue_free(); return
	view.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hint.offset_left = banner.offset_left; hint.offset_right = banner.offset_right
	hint.offset_top = banner.offset_top; hint.offset_bottom = banner.offset_bottom
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if view.panel_open and view.page == "Research":
		hint.offset_top = 4; hint.offset_bottom = 48
	if caption != null and not view.panel_open: hint.text = caption.text + " · " + hint.text
	var timeout := hint.create_tween()
	timeout.tween_interval(5.0)
	timeout.tween_callback(hint.queue_free)
