extends Control
const UI = preload("res://scripts/campaign/ui.gd")
const Settings = preload("res://scripts/settings.gd")
const World = preload("res://scripts/ui_world.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Theme13 = preload("res://scripts/armory13_theme.gd")
const SaveSlots = preload("res://scripts/campaign/save_slots.gd")
var picked := "normal"
var buttons: Dictionary = {}

func _ready() -> void:
	if Phone.screen_class(Phone.window_size()) == "tablet":
		_build_tablet(); Theme13.apply_tree(self); return
	if Phone.narrow(Phone.window_size()):
		_build_phone(); Theme13.apply_tree(self); return
	var backdrop := World.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var overlay := preload("res://scripts/ui_atmosphere.gd").new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var outer := MarginContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: outer.add_theme_constant_override("margin_"+side,36)
	add_child(outer)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",48)
	outer.add_child(row)
	var identity := UI.column(12)
	identity.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(identity)
	identity.add_child(UI.label("JEDI COUNCIL  /  CORUSCANT  /  3,660 BBY",14,UI.GOLD))
	identity.add_child(UI.label("TEMPLE\nWATCH",64,UI.TEXT))
	identity.add_child(UI.label("COMMAND THE ORDER.\nBEND WHAT IS COMING.",18,UI.ACCENT))
	var space := Control.new()
	space.size_flags_vertical = SIZE_EXPAND_FILL
	identity.add_child(space)
	identity.add_child(UI.label("Your first order: hold the Temple gate.", 18, UI.GOLD))
	var frame := UI.panel(Color(0.04,0.075,0.09,0.96))
	frame.custom_minimum_size.x = 490
	row.add_child(frame)
	var scroll := preload("res://scripts/touch_scroll.gd").new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	var column := UI.column(12)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(column)
	var flow = get_node("/root/CampaignFlow")
	column.add_child(_settings_button(flow.open_settings))
	column.add_child(UI.label("THE SEALED RECORD",26,UI.ACCENT))
	column.add_child(UI.label("NEW CAMPAIGN  /  CHOOSE YOUR DIFFICULTY",13,UI.MUTED))
	var descriptions := {
		"story":"Weaker enemies, 6 turns to bleed out, an extra medkit, more Senate money.",
		"normal":"The intended fight. 4 turns to bleed out. Misses in a row get a hidden aim boost.",
		"hard":"Sharper enemies, an extra trooper per wave, 3 turns to bleed out, no aim help.",
		"legend":"Tougher, sharper enemies and 2 turns to bleed out. Expect losses."}
	var choices := Settings.all()
	for id in ["story", "normal", "hard", "legend"]:
		var entry: Dictionary = choices[id]
		var button := UI.button("%s\n%s" % [entry.name,descriptions[id]],_pick.bind(id))
		button.toggle_mode = true
		button.button_pressed = id == picked
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.y = 83
		button.add_theme_font_size_override("font_size",14)
		column.add_child(button)
		buttons[id] = button
	column.add_child(UI.button("New Campaign",func(): flow.new_campaign(picked)))
	var saved = preload("res://scripts/campaign/state.gd").new()
	column.add_child(UI.button("Continue Campaign",flow.continue_campaign,saved.load_save(flow.save_path)))
	column.add_child(UI.label(SaveSlots.description(0),14,UI.MUTED))
	column.add_child(UI.button("Save / Load",func(): flow.open_saves("menu")))
	column.add_child(UI.button("Direct Rescue Mission",_start))
	column.add_child(UI.label("THE ARCHIVE REMEMBERS EVERY CHOICE",12,UI.MUTED))
	UI.slide(outer)
	Theme13.apply_tree(self)

func _build_tablet() -> void:
	var backdrop := World.new(); backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(backdrop)
	var shade := ColorRect.new(); shade.color = Color("071116c9")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(shade)
	var outer := MarginContainer.new(); outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var safe := Phone.safe_margins(get_viewport_rect().size)
	outer.add_theme_constant_override("margin_left", 28 + int(safe.x))
	outer.add_theme_constant_override("margin_right", 28 + int(safe.z))
	outer.add_theme_constant_override("margin_top", 24 + int(safe.y))
	outer.add_theme_constant_override("margin_bottom", 24 + int(safe.w))
	add_child(outer)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 28); outer.add_child(row)
	var identity := UI.column(18); identity.name = "TabletIdentity"
	identity.size_flags_horizontal = SIZE_EXPAND_FILL; identity.size_flags_stretch_ratio = 1.22
	row.add_child(identity)
	identity.add_child(UI.label("JEDI COUNCIL  /  CORUSCANT", 16, UI.GOLD))
	var logo := UI.label("TEMPLE\nWATCH", 58, UI.TEXT); logo.name = "TabletLogo"; identity.add_child(logo)
	identity.add_child(UI.label("COMMAND THE ORDER.\nBEND WHAT IS COMING.", 20, UI.ACCENT))
	var spacer := Control.new(); spacer.size_flags_vertical = SIZE_EXPAND_FILL; identity.add_child(spacer)
	identity.add_child(UI.label("Your first order: hold the Temple gate.", 18, UI.GOLD))
	var frame := UI.panel(Color(0.04, 0.075, 0.09, 0.96)); frame.name = "TabletActions"
	frame.size_flags_horizontal = SIZE_EXPAND_FILL; row.add_child(frame)
	var scroll := preload("res://scripts/touch_scroll.gd").new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; frame.add_child(scroll)
	var actions := UI.column(10); actions.size_flags_horizontal = SIZE_EXPAND_FILL; scroll.add_child(actions)
	var flow = get_node("/root/CampaignFlow")
	var saved = preload("res://scripts/campaign/state.gd").new()
	var continuing := UI.button("Continue Campaign", flow.continue_campaign, saved.load_save(flow.save_path))
	continuing.name = "ContinueButton"; _tablet_action(actions, continuing)
	var starting := UI.button("New Campaign", func(): flow.new_campaign(picked))
	starting.name = "StartButton"; _tablet_action(actions, starting)
	actions.add_child(UI.label("DIFFICULTY", 18, UI.ACCENT))
	for id in ["story", "normal", "hard", "legend"]:
		var button := UI.button(id.capitalize(), _pick.bind(id)); button.toggle_mode = true
		button.button_pressed = id == picked; _tablet_action(actions, button); buttons[id] = button
	_tablet_action(actions, _settings_button(flow.open_settings))
	_tablet_action(actions, UI.button("Save / Load", func(): flow.open_saves("menu")))
	_tablet_action(actions, UI.button("Direct Rescue Mission", _start))
	actions.add_child(UI.label(SaveSlots.description(0), 16, UI.MUTED))

func _tablet_action(parent: Control, button: Button) -> void:
	button.custom_minimum_size.y = 52
	button.add_theme_font_size_override("font_size", 18)
	parent.add_child(button)

func _build_phone() -> void:
	var backdrop := World.new(); backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(backdrop)
	var shade := ColorRect.new(); shade.color = Color("071116c9")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(shade)
	var outer := MarginContainer.new(); outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var safe := Phone.safe_margins(get_viewport_rect().size)
	outer.add_theme_constant_override("margin_left", 12 + int(safe.x))
	outer.add_theme_constant_override("margin_top", 12 + int(safe.y))
	outer.add_theme_constant_override("margin_right", 12 + int(safe.z))
	outer.add_theme_constant_override("margin_bottom", 12 + int(safe.w))
	add_child(outer)
	var body := UI.column(5); outer.add_child(body)
	var head := HBoxContainer.new(); body.add_child(head)
	var title := UI.label("TEMPLE WATCH", 32, UI.TEXT); title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	var settings := _settings_button(get_node("/root/CampaignFlow").open_settings)
	head.add_child(settings)
	body.add_child(UI.label("COMMAND THE ORDER. BEND WHAT IS COMING.", 14, UI.ACCENT))
	if Phone.window_size().x < Phone.window_size().y:
		body.add_child(UI.label("Rotate your phone for the battle map.", 14, UI.GOLD))
	var choices := HFlowContainer.new(); choices.add_theme_constant_override("h_separation", 4); body.add_child(choices)
	for id in ["story", "normal", "hard", "legend"]:
		var button := UI.button(id.capitalize(), _pick.bind(id)); button.toggle_mode = true
		button.button_pressed = id == picked; choices.add_child(button); buttons[id] = button
	var actions := HFlowContainer.new(); actions.add_theme_constant_override("h_separation", 5); body.add_child(actions)
	var flow = get_node("/root/CampaignFlow")
	var start := UI.button("START", func(): flow.new_campaign(picked)); start.name = "StartButton"
	actions.add_child(start)
	var saved = preload("res://scripts/campaign/state.gd").new()
	var continuing := UI.button("CONTINUE", flow.continue_campaign, saved.load_save(flow.save_path))
	continuing.name = "ContinueButton"; actions.add_child(continuing)
	var details := UI.label(SaveSlots.description(0), 14, UI.MUTED)
	details.name = "ContinueMetadata"; body.add_child(details)
	actions.add_child(UI.button("SAVE / LOAD", func(): flow.open_saves("menu")))
	actions.add_child(UI.button("DIRECT RESCUE", _start))
	body.add_child(UI.label("Your first order: hold the Temple gate.", 15, UI.GOLD))

func _settings_button(action: Callable) -> Button:
	var button := UI.button("Settings", action)
	button.tooltip_text = "⚙ Settings"
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g fill="none" stroke="#e9eff0" stroke-width="2"><circle cx="12" cy="12" r="7"/><circle cx="12" cy="12" r="2.5"/></g>'
	for i in range(8): svg += '<rect x="10" y="1" width="4" height="4" rx="0.5" fill="#e9eff0" transform="rotate(%d 12 12)"/>' % (i * 45)
	svg += '</svg>'
	var image := Image.new()
	if image.load_svg_from_buffer(svg.to_utf8_buffer()) == OK:
		button.icon = ImageTexture.create_from_image(image)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return button

func _pick(id: String) -> void:
	picked = id
	for key in buttons: buttons[key].button_pressed = key == id

func _start() -> void:
	Settings.difficulty = picked
	get_node("/root/CampaignFlow").direct_rescue(picked)
