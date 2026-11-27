extends RefCounted

const Gear = preload("res://scripts/campaign/gear.gd")
const Roster = preload("res://scripts/campaign/strat_roster.gd")
const S = preload("res://scripts/campaign/loadout_style.gd")
const UI = preload("res://scripts/campaign/ui.gd")

const STAT_LABELS := {"hp": "HP", "aim": "Aim", "mob": "Mob", "will": "Will", "armor": "Armor"}

static func rank_label(r: Dictionary) -> String:
	return "Rank %d" % int(r.get("rank", 1))

static func grid(c, r: Dictionary, portrait: bool = false) -> GridContainer:
	var stats := Gear.battle_stats(c, str(r.id))
	var result := GridContainer.new()
	result.name = "SoldierStats"
	result.columns = 5 if portrait else 3
	result.add_theme_constant_override("h_separation", 8)
	for key in STAT_LABELS:
		var stat := UI.label("%s %d" % [STAT_LABELS[key], int(stats.get(key, 0))], 14)
		stat.autowrap_mode = TextServer.AUTOWRAP_OFF
		stat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		result.add_child(stat)
	return result

static func name_plate(c, r: Dictionary, action: Callable, portrait: Texture2D = null) -> PanelContainer:
	var plate := S.panel()
	plate.name = "Card_" + str(r.id)
	plate.add_theme_stylebox_override("panel", S.box(S.PANEL, S.EDGE, 4))
	plate.custom_minimum_size = Vector2(120, 86)
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var content := S.column(2)
	content.name = "RosterContent"
	plate.add_child(content)
	var select := S.button("", action)
	select.custom_minimum_size.y = 52
	select.tooltip_text = "%s · %s" % [r.n, r.cls]
	content.add_child(select)

	var soldier_name := UI.label("", 14)
	soldier_name.name = "SoldierName"
	soldier_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	soldier_name.clip_text = true
	soldier_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	soldier_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	select.add_child(soldier_name)
	soldier_name.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	soldier_name.offset_left = 43
	soldier_name.offset_right = -4

	var class_icon := TextureRect.new()
	class_icon.name = "ClassIcon"
	class_icon.texture = S.icon(str(r.cls).to_lower())
	class_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	class_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	class_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	select.add_child(class_icon)
	class_icon.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	class_icon.offset_left = 4
	class_icon.offset_right = 24
	class_icon.offset_top = -10
	class_icon.offset_bottom = 10

	if portrait != null:
		var face := TextureRect.new()
		face.texture = portrait
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		select.add_child(face)
		face.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		face.offset_left = -34
		face.offset_right = -2
		face.offset_top = -18
		face.offset_bottom = 18
		soldier_name.offset_right = -36

	var full_name := str(r.n)
	soldier_name.text = full_name
	soldier_name.resized.connect(func() -> void:
		soldier_name.text = _visible_name(soldier_name, full_name)
	)

	var stats := Gear.battle_stats(c, str(r.id))
	var summary := UI.label("%s · HP %d" % [rank_label(r), int(stats.get("hp", 0))], 14, S.GOLD)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(summary)
	var identity := S.column(2)
	identity.name = "RosterIdentity"
	identity.hide()
	content.add_child(identity)
	var class_label := UI.label(str(r.get("cls", "")), 14)
	class_label.name = "ClassName"; identity.add_child(class_label)
	var tier := UI.label(Roster.rank_tier_label(r), 14, S.GOLD)
	tier.name = "RankTier"; identity.add_child(tier)
	var tag := Roster.chain_tag_label(r)
	var chain := UI.label("CHAIN · %s" % (tag if tag != "" else "—"), 14, S.CYAN)
	chain.name = "ChainTag"; identity.add_child(chain)
	if not Roster.ready(r):
		plate.modulate = Color("899194")
	return plate

static func _visible_name(label: Label, full_name: String) -> String:
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var first := full_name.get_slice(" ", 0)
	for candidate in [full_name, first]:
		if _name_width(candidate, font, font_size) <= label.size.x:
			return candidate
	var shortened := first
	while shortened.length() > 1 and _name_width(shortened + "…", font, font_size) > label.size.x:
		shortened = shortened.left(shortened.length() - 1)
	return shortened + "…"

static func _name_width(text: String, font: Font, font_size: int) -> float:
	# Keep names readable when the theme font falls back during startup/export.
	return maxf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)

static func header(host, r: Dictionary) -> HBoxContainer:
	var result := HBoxContainer.new()
	result.name = "SelectedSoldier"
	result.custom_minimum_size.y = 60
	result.add_theme_constant_override("separation", 8)
	result.add_child(_arrow("‹", "PreviousSoldier", "Previous soldier", host.navigate_soldier.bind(-1)))

	var soldier_name := UI.label("%s\n%s · %s" % [r.n, rank_label(r), r.cls], 14)
	soldier_name.name = "SoldierName"
	soldier_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	soldier_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	soldier_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	soldier_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.add_child(soldier_name)

	result.add_child(_arrow("›", "NextSoldier", "Next soldier", host.navigate_soldier.bind(1)))
	return result

static func _arrow(symbol: String, node_name: String, tooltip: String, action: Callable) -> Button:
	var button := S.button(symbol, action)
	button.name = node_name
	button.tooltip_text = tooltip
	button.custom_minimum_size = Vector2(52, 52)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 28)
	button.add_theme_color_override("font_color", S.RED)
	button.add_theme_color_override("font_disabled_color", Color("e5eff1"))
	button.add_theme_stylebox_override("normal", S.box(Color("482326"), S.RED, 4))
	button.add_theme_stylebox_override("hover", S.box(Color("653137"), S.RED, 4))
	button.add_theme_stylebox_override("pressed", S.box(Color("79383d"), S.RED, 4))
	return button
