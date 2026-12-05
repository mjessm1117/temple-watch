extends RefCounted
## Every available order stays in the fixed deck; no overflow branch.
const Signature = preload("res://scripts/w27d_ability_signature.gd")
const STANDARD = ["move", "shoot", "strike", "overwatch", "push", "reload", "hunker", "guard", "rapidFire", "suppress"]
const UTILITY = ["free", "medpac", "revive", "reviveStim", "heal", "forceHeal", "massHeal", "forceRevive"]
const Layout = preload("res://scripts/hud_phone_layout.gd")

static func setup_action_bar(h, _layout: Dictionary, abilities: HFlowContainer) -> void:
	h.ability_tray = PanelContainer.new(); h.ability_tray.name = "AbilityTray"
	h.ability_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = h.night.panel_style(); style.set_content_margin_all(0)
	h.ability_tray.add_theme_stylebox_override("panel", style)
	h.overlay.add_child(h.ability_tray)
	h.ability_scroll = preload("res://scripts/touch_scroll.gd").new()
	h.ability_scroll.name = "Abilities"; h.ability_tray.add_child(h.ability_scroll)
	var track := GridContainer.new(); track.name = "ActionColumn"
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_theme_constant_override("h_separation", 3)
	track.add_theme_constant_override("v_separation", 3)
	h.ability_scroll.add_child(track)
	for button in abilities.get_children():
		button.reparent(track)
		h.ability_buttons.append(button)
		button.set_meta("shared_phone_art", true)
		button.set("phone_icon", true)
		button.set("compact", true)
		button.flat = true
		button.button_down.connect(h._show_ability.bind(button))
		button.gui_input.connect(h._ability_input.bind(button))
		var art := preload("res://scripts/hud_command_icon.gd").new()
		art.source = button; button.add_child(art)
	h.momentum_strike = h._button("Momentum\nStrike", h._claim_strike)
	h.momentum_strike.name = "MomentumStrike"; track.add_child(h.momentum_strike)
	h.momentum_strike.add_theme_font_size_override("font_size", roundi(14 * Layout.pixel()))
	for state in ["normal","hover","pressed","disabled","focus"]:
		var strike_style: StyleBoxFlat = h.night.panel_style()
		strike_style.set_content_margin_all(0)
		h.momentum_strike.add_theme_stylebox_override(state,strike_style)
	# Retain references for older callers; these controls never become menus.
	h.more_button = h._button("", func() -> void: h._close())
	h.more_button.name = "RetiredMore"; h.more_button.hide(); track.add_child(h.more_button)
	var retired := HBoxContainer.new(); retired.name = "MomentumActions"; retired.hide(); track.add_child(retired)
	h.momentum_row = HBoxContainer.new(); h.momentum_row.hide(); h.overlay.add_child(h.momentum_row)
	h.momentum_plate = Control.new(); h.momentum_plate.hide(); h.overlay.add_child(h.momentum_plate)
	h.momentum_pips = Label.new(); h.momentum_plate.add_child(h.momentum_pips)
	h.momentum_display = Label.new(); h.momentum_plate.add_child(h.momentum_display)
	h.action_name = Label.new(); h.action_name.hide(); h.overlay.add_child(h.action_name)
	h.action_art = Control.new(); h.action_art.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.overlay.add_child(h.action_art)
	disable_scroll(h.ability_scroll)

static func disable_scroll(scroll: ScrollContainer) -> void:
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.set_process_input(false); scroll.set_process(false)
	for child in scroll.find_children("*", "Control", true, false):
		if child.gui_input.is_connected(Callable(scroll, "_gui_input")): child.gui_input.disconnect(Callable(scroll, "_gui_input"))

static func relayout(h) -> void:
	if not is_instance_valid(h.overlay): return
	var safe := preload("res://scripts/phone_layout.gd").safe_margins(h.root_control.size)
	h.overlay.offset_left = safe.x; h.overlay.offset_top = safe.y
	h.overlay.offset_right = -safe.z; h.overlay.offset_bottom = -safe.w
	for scroll in [h.ability_scroll, h.detail_scroll, h.odds_scroll]: disable_scroll(scroll)
	h.odds_plate.hide(); h.action_name.hide(); h.momentum_plate.hide()
	h.feedback.details_button.hide()
	h._place_reinforcement()
	if h.command_deck != null: h.command_deck.layout()
	preload("res://scripts/w28d_phone_bridge.gd").publish.call_deferred(h)

static func update_actions(h, _from_game: bool) -> void:
	var unit: Dictionary = h.g.mission.unit_by_id(h.g.selected_id)
	h.last_unit_id = h.g.selected_id; h.last_unit_ap = int(unit.get("ap", 0))
	for button in h.ability_buttons:
		button.visible = bool(button.get_meta("battle12_available", false))
		button.queue_redraw()
		for child in button.get_children():
			if child is Control: child.queue_redraw()
	h.more_button.hide()
	h.momentum_strike.visible = int(h.g.mission.chain_momentum) >= 3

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
	h._close()

static func more_key(_h) -> String:
	return "all-commands-visible"
