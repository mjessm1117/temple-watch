extends RefCounted

const Shot = preload("res://scripts/shot.gd")
const InputControls = preload("res://scripts/input_controls.gd")
const Ability = preload("res://scripts/abilities_engine.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Rules12 = preload("res://scripts/rules12_actions.gd")
const Threat22 = preload("res://scripts/decision22_threat.gd")
const ChainSignature = preload("res://scripts/w27d_ability_signature.gd")
const W31ECard = preload("res://scripts/w31e_enemy_card.gd")
const Preview27 = preload("res://scripts/w27c_phone_preview.gd")
const Objectives = preload("res://scripts/mission_objectives.gd")
var g
var techniques: HFlowContainer
var techniques_open := false
var targeting = preload("res://scripts/combat_targeting.gd").new()
var night
var phone
var bar
var left_panel: PanelContainer
var right_panel: PanelContainer
var desktop_bottom: PanelContainer
var desktop_threat_chip: Label
var cue_row31: HBoxContainer
var cue_overwatch31: Label
var cue_flank31: Label
var cue_reinforcement31: Label
var chain_hint_turn31 := -1
var aim_ui
var layout_touch40 := false
var rebuilding40 := false
var last_layout_size40 := Vector2.ZERO
var last_layout_safe40 := Vector4(-1,-1,-1,-1)
var backup_picker40
var combo_overlay: Control
var move_decision: Dictionary = {}
var move_tactical27: Dictionary = {}
var move_destination := Vector2i(-1, -1)
var preview_card26: PanelContainer
var preview_text26: Label
const MOVE_RANGE_FILL_ALPHA26 := 0.06

static func ap_pips(unit: Dictionary) -> String:
	var maximum: int = int(unit.get("max_ap", Rules12.ACTIONS_PER_TURN))
	var available: int = clampi(int(unit.get("ap", 0)), 0, maximum)
	return "%d/%d" % [available,maximum]

static func move_color(ap_cost: int) -> Color:
	return Color("60b9ff") if ap_cost == 1 else Color("ffd16a")

static func move_fill(ap_cost: int) -> Color:
	var color := Color("0875df") if ap_cost == 1 else Color("e6a000")
	color.a = 0.24
	return color

func _range_edge(parent: Node3D, p: Vector2i, ap_cost: int, blue: Dictionary, all: Dictionary) -> void:
	var at := Vector3(p.x, Shot.elevation(g.mission, p) * 0.7 + 0.13, p.y)
	for entry in [[Vector2i.LEFT, Vector3(-0.43, 0, 0)], [Vector2i.RIGHT, Vector3(0.43, 0, 0)], [Vector2i.UP, Vector3(0, 0, -0.43)], [Vector2i.DOWN, Vector3(0, 0, 0.43)]]:
		var next: Vector2i = p + entry[0]
		if all.costs.has(next) and (blue.costs.has(next) == (ap_cost == 1)): continue
		var size := Vector3(0.10, 0.05, 0.86) if entry[0].x != 0 else Vector3(0.86, 0.05, 0.10)
		g._box(parent, at + entry[1], size, move_color(ap_cost))

func _route_end(parent: Node3D, p: Vector2i, color: Color, previous: Vector2i) -> void:
	var at := Vector3(p.x, Shot.elevation(g.mission, p) * 0.7 + 0.23, p.y)
	for offset in [Vector3(-0.32, 0, -0.32), Vector3(0.32, 0, -0.32), Vector3(-0.32, 0, 0.32), Vector3(0.32, 0, 0.32)]:
		g._box(parent, at + offset, Vector3(0.16, 0.05, 0.16), color)
	var marker: MeshInstance3D = g._box(parent, at, Vector3(0.34, 0.06, 0.34), color)
	marker.rotation.y = PI / 4.0
	var direction := Vector3(p.x - previous.x, 0, p.y - previous.y).normalized()
	if direction.length_squared() < 0.1: return
	var tip := at + direction * 0.39
	var side := Vector3(-direction.z, 0, direction.x)
	for wing in [tip - direction * 0.30 + side * 0.19, tip - direction * 0.30 - side * 0.19]:
		var arrow: MeshInstance3D = g._box(parent, (tip + wing) * 0.5, Vector3(0.11, 0.05, tip.distance_to(wing)), color)
		arrow.look_at(wing, Vector3.UP)

func _border(parent: Node3D, p: Vector2i, color: Color, height: float = 0.12) -> void:
	var at := Vector3(p.x, Shot.elevation(g.mission, p) * 0.7 + height, p.y)
	for side in [Vector3(-0.43, 0, 0), Vector3(0.43, 0, 0), Vector3(0, 0, -0.43), Vector3(0, 0, 0.43)]:
		var size := Vector3(0.08, 0.05, 0.86) if side.x != 0 else Vector3(0.86, 0.05, 0.08)
		g._box(parent, at + side, size, color)

func _refresh_highlights(force: bool = false) -> void:
	if preview_card26 != null: preview_card26.visible = false
	g._clear(g.hover_highlights)
	move_decision = {}; move_tactical27 = {}; move_destination = Vector2i(-1, -1)
	targeting.g = g
	if force: targeting.detection()
	if force: g._clear(g.range_highlights)
	if g.path_label != null:
		g.path_label.text = ""
		g.path_label.add_theme_color_override("font_color", Color("edf3f4"))
	var u: Dictionary = g.mission.unit_by_id(g.selected_id)
	if u.is_empty() or g.mission.result != "" or g.mission.phase != "player":
		if phone != null: phone._refresh_odds()
		return
	if g.target_id >= 0:
		var target: Dictionary = g.mission.unit_by_id(g.target_id)
		if not target.is_empty(): _border(g.hover_highlights, Shot.pos(target), Color("71ed9a") if str(target.side) == "player" else Color("ff746b"), 0.23)
	if force and g.action == "move" and int(u.ap) > 0:
		var blue: Dictionary = g.mission.reach_tiles(u, 1)
		var yellow: Dictionary = g.mission.reach_tiles(u, 2) if int(u.ap) >= 2 else blue
		for p in yellow.costs:
			if p == Shot.pos(u): continue
			var ap_cost := 1 if blue.costs.has(p) else 2
			_range_edge(g.range_highlights, p, ap_cost, blue, yellow)
	elif force and g.action not in ["move", "free", "overwatch", "hunker"] and g.mission.abilities.has(g.action):
		var target_kind := str(g.mission.abilities[g.action].target)
		if target_kind.begins_with("tile"):
			for p in Ability.tiles(g.mission, u, g.action): _border(g.range_highlights, p, Color("7bc7ff"))
		elif target_kind.begins_with("ally") or target_kind.begins_with("enemy"):
			for t in InputControls.valid_targets(g.mission, u, g.action): _border(g.range_highlights, Shot.pos(t), Color("62d992") if str(t.side) == "player" else Color("f3a570"))
	if g.preview_tile.x >= 0 and g.mission.in_bounds(g.preview_tile):
		_border(g.hover_highlights, g.preview_tile, Color("f8f3c5"), 0.21)
	var shown: Vector2i = g.hovered if g.hovered.x >= 0 else g.preview_tile
	if shown.x >= 0 and g.mission.in_bounds(shown):
		_border(g.hover_highlights, shown, Color("ffffff"), 0.18)
		if g.action == "move":
			var preview: Dictionary = InputControls.move_preview(g.mission, u, shown)
			if not preview.is_empty():
				move_decision = preview; move_destination = shown
				var decision: Dictionary = g.mission.decision_preview27(int(u.id), shown) if g.mission.has_method("decision_preview27") else {}
				move_tactical27 = decision
				var path: Array = decision.get("path", [])
				var route_color := Color("65ddf5")
				_route_end(g.hover_highlights, shown, route_color, preview.prev.get(shown, Shot.pos(u)))
				var next: Vector2i = Shot.pos(u)
				for cursor in path:
					var here := Vector3(cursor.x, Shot.elevation(g.mission, cursor) * 0.7 + 0.20, cursor.y)
					var next_at := Vector3(next.x, Shot.elevation(g.mission, next) * 0.7 + 0.20, next.y)
					var line: MeshInstance3D = g._box(g.hover_highlights, (here + next_at) * 0.5, Vector3(0.15, 0.06, here.distance_to(next_at) * 0.98), route_color)
					line.look_at(next_at, Vector3.UP)
					next = cursor
				var first: Dictionary = decision.get("first_danger", {})
				var danger_tile: Vector2i = first.get("tile", preview.first_danger_tile)
				if danger_tile.x >= 0: _border(g.hover_highlights, danger_tile, Color("ff655a"), 0.24)
				var cost_label := "1 action · 1 action remains" if int(preview.ap) == 1 and int(u.ap) == 2 else "1 action" if int(preview.ap) == 1 else "DASH: ends turn"
				var risk := Preview27.route_text(decision)
				g.path_label.text = "%s  ·  %d tiles  ·  %s" % [cost_label, int(preview.tiles), "CLEAR ROUTE" if risk.is_empty() else risk]
				g.path_label.add_theme_color_override("font_color", Color("ffd16a") if not risk.is_empty() else Color("91d6fa"))
			else: g.path_label.text = ""
		else: g.path_label.text = ""
		var shields := "  •  COVER "
		for entry in [["N", Vector2i.UP], ["E", Vector2i.RIGHT], ["S", Vector2i.DOWN], ["W", Vector2i.LEFT]]:
			var value := Shot.cover(g.mission, shown, shown + entry[1] * 2)
			shields += "%s%s " % [entry[0], "⬟" if value == 40 else "◐" if value == 20 else "○"]
		g.path_label.text += shields
	_update_preview_card26(shown, u)
	if phone != null and g.warning_label.text == "" and g.action == "move":
		var path_text: String = g.path_label.text.get_slice("  •  COVER", 0)
		phone.action_name.text = path_text if path_text != "" else "Blue: 1 action  ·  Amber: DASH ends turn"

	if phone != null: phone._refresh_odds()

func preview26(tile: Vector2i, actor_id: int) -> Dictionary:
	return InputControls.preview26(g.mission, tile, actor_id)

func _update_preview_card26(tile: Vector2i, actor: Dictionary) -> void:
	if preview_card26 == null:
		preview_card26 = PanelContainer.new()
		preview_card26.name = "TacticalPreview26"
		preview_card26.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.035, 0.09, 0.14, 0.90)
		style.border_color = Color("65ddf5")
		style.set_border_width_all(0)
		style.set_content_margin_all(6)
		preview_card26.add_theme_stylebox_override("panel", style)
		preview_text26 = _label("", 13)
		preview_text26.add_theme_color_override("font_color", Color("e4f7fb"))
		preview_card26.add_child(preview_text26)
		g.overlay.add_child(preview_card26)
	var allowed: bool = g.action in ["move", "shoot", "strike", "push"] and g.mission.phase == "player" and g.mission.result == "" and not g.cinematic
	preview_card26.visible = allowed and not actor.is_empty() and tile.x >= 0 and g.mission.in_bounds(tile)
	if not preview_card26.visible: return
	var tactical: Dictionary = move_tactical27 if g.action == "move" and tile == move_destination else {}
	var data: Dictionary = {}
	var shields: Array[String] = []
	if tactical.is_empty() or tactical.get("path", []).is_empty():
		data = preview26(tile, int(actor.id))
		for entry in [["N", Vector2i.UP], ["E", Vector2i.RIGHT], ["S", Vector2i.DOWN], ["W", Vector2i.LEFT]]:
			var cover := Shot.cover(g.mission, tile, tile + entry[1] * 2)
			if cover > 0: shields.append("%s %s" % [entry[0], "FULL" if cover == 40 else "HALF"])
		preview_text26.text = "%d%% HIT  ·  SEEN BY %d\n%s" % [int(data.hit_pct_vs_nearest), int(data.seen_by), "  ".join(shields) if not shields.is_empty() else "NO COVER"]
	else:
		preview_text26.text = Preview27.move_text(tactical)
	if g.action == "move":
		if Shot.elevation(g.mission, tile) == 2: preview_text26.text = "▲  " + preview_text26.text
	var area: Vector2 = g.overlay.size
	var portrait := area.y > area.x
	preview_card26.set_anchors_preset(Control.PRESET_TOP_LEFT)
	preview_card26.position = Vector2(12, 190) if portrait else Vector2(maxf(8.0, area.x - 306.0), 50)
	preview_card26.size = Vector2(300, 48)

func _label(text_value: String, size: int = 18) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_override("font", preload("res://scripts/campaign/ui.gd").font("display" if size >= 24 else "body"))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", preload("res://scripts/campaign/ui.gd").TEXT)
	return label


func _button(text_value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(72, 44)
	button.add_theme_color_override("font_color", Color("dceaf1"))
	button.add_theme_font_size_override("font_size", 14)
	button.pressed.connect(callback)
	return button


func _style_panel(panel: PanelContainer) -> void:
	var style: StyleBoxFlat = preload("res://scripts/campaign/ui.gd").style(preload("res://scripts/campaign/ui.gd").SURFACE, preload("res://scripts/campaign/ui.gd").BORDER)
	style.set_content_margin_all(9)
	panel.add_theme_stylebox_override("panel", style)


func _build_ui() -> void:
	layout_touch40 = touch_layout40()
	g.hud = CanvasLayer.new(); g.add_child(g.hud)
	var root := Control.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; g.hud.add_child(root)
	g.overlay = root
	var mira_cue := preload("res://scripts/w37B_objective_cue.gd").new()
	mira_cue.game = g
	root.add_child(mira_cue)
	# --- wave10 story ---
	var bond_lines := preload("res://scripts/campaign/bond_overlay.gd").new()
	bond_lines.name = "BondLines"; bond_lines.game = g
	bond_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bond_lines)
	g.fx.setup(g.camera, root)
	var top := PanelContainer.new(); top.anchor_right = 1.0; top.offset_bottom = 48; root.add_child(top); _style_panel(top)
	var top_row := HBoxContainer.new(); top.add_child(top_row)
	g.title_label = _label("TEMPLE WATCH", 20); g.title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top_row.add_child(g.title_label)
	g.objective_label = _label("", 15); g.objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; g.objective_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top_row.add_child(g.objective_label)
	var left := PanelContainer.new(); left.offset_top = 58; left.offset_left = 10; left.offset_right = 194; left.offset_bottom = 440; root.add_child(left); _style_panel(left)
	left_panel = left
	var left_box := VBoxContainer.new(); left.add_child(left_box)
	left_box.add_child(_label("SQUAD", 17))
	for u in g.mission.living("player"):
		var id: int = int(u.id)
		var squad_button := _button(str(u.name), func() -> void: g._select(id))
		squad_button.custom_minimum_size.y = 44; left_box.add_child(squad_button)
	g.portrait_viewport = SubViewport.new(); g.portrait_viewport.size = Vector2i(132, 100); g.portrait_viewport.transparent_bg = true; g.portrait_viewport.own_world_3d = true; g.portrait_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS; g.add_child(g.portrait_viewport)
	var portrait_camera := Camera3D.new(); portrait_camera.position = Vector3(0.12, 1.6, 1.15); portrait_camera.fov = 30; g.portrait_viewport.add_child(portrait_camera); portrait_camera.look_at(Vector3(0, 1.45, 0)); portrait_camera.current = true
	var portrait_light := DirectionalLight3D.new(); portrait_light.rotation_degrees = Vector3(-30, -35, 0); portrait_light.light_energy = 2.0; g.portrait_viewport.add_child(portrait_light)
	var portrait := TextureRect.new(); portrait.texture = g.portrait_viewport.get_texture(); portrait.custom_minimum_size = Vector2(140, 44); portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; left_box.add_child(portrait)
	g.selected_label = _label("", 14); left_box.add_child(g.selected_label)
	var right := PanelContainer.new(); right.anchor_left = 1.0; right.anchor_right = 1.0; right.offset_left = -258; right.offset_right = -10; right.offset_top = 58; right.offset_bottom = 318; root.add_child(right); _style_panel(right)
	right_panel = right
	var right_box := VBoxContainer.new(); right.add_child(right_box)
	right_box.add_child(_label("TARGETING", 17))
	g.hit_big_label = _label("--%", 31); g.hit_big_label.add_theme_color_override("font_color", Color("e9ca83")); right_box.add_child(g.hit_big_label)
	g.shot_label = _label("Hover over a target", 14); g.shot_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; right_box.add_child(g.shot_label)
	var log_title := _label("COMBAT LOG", 17); log_title.visible = false; right_box.add_child(log_title)
	g.log_label = _label("", 14); g.log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; g.log_label.visible = false; right_box.add_child(g.log_label)
	var bottom := PanelContainer.new(); bottom.anchor_left = 0.5; bottom.anchor_right = 0.5
	desktop_bottom = bottom
	bottom.anchor_top = 1.0; bottom.anchor_bottom = 1.0
	bottom.offset_left = -500; bottom.offset_right = 500; bottom.offset_top = -200
	root.add_child(bottom); _style_panel(bottom)
	var bottom_box := VBoxContainer.new(); bottom.add_child(bottom_box)
	var info_row := HBoxContainer.new(); bottom_box.add_child(info_row)
	info_row.visible = false
	g.path_label = _label("", 15); g.path_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL; info_row.add_child(g.path_label)
	info_row.add_child(_label("LMB PREVIEW/CONFIRM  •  RMB CANCEL/PAN  •  TAB / Q-E TARGET  •  WASD PAN  •  SPACE SKIP", 12))
	g.warning_label = _label("", 15); g.warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; g.warning_label.add_theme_color_override("font_color", Color("ffd37a")); bottom_box.add_child(g.warning_label)
	g.warning_label.visible = false
	var ability_scroll := preload("res://scripts/touch_scroll.gd").new(); ability_scroll.name = "DesktopAbilities"
	ability_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ability_scroll.custom_minimum_size.y = 60; ability_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_box.add_child(ability_scroll)
	var row := HFlowContainer.new(); row.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ability_scroll.add_child(row)
	var keys := {"move": "1", "shoot": "2", "strike": "3", "push": "4", "free": "5", "overwatch": "6", "hunker": "7"}
	if g.mission.modern: keys.erase("free"); keys.interact = "5"
	for mode in keys:
		var b = preload("res://scripts/hud_ability_button.gd").new(); b.custom_minimum_size = Vector2(108, 58); b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: targeting.choose_action40(g, mode))
		row.add_child(b); g.action_buttons[mode] = b
	for mode in g.mission.abilities:
		if mode in keys or mode == "move": continue
		var b = preload("res://scripts/hud_ability_button.gd").new(); b.custom_minimum_size = Vector2(108, 58); b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: targeting.choose_action40(g, mode))
		row.add_child(b)
		g.action_buttons[mode] = b
	var command_row := HBoxContainer.new(); bottom_box.add_child(command_row)
	command_row.add_child(_button("INFO",func():
		g.Prefs.set_value("numbers",not bool(g.Prefs.get_value("numbers"))); _refresh()))
	var spacer := Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL; command_row.add_child(spacer)
	var cine_button := _button("Cinematics: On", func() -> void: g.action_camera = not g.action_camera; _refresh())
	cine_button.custom_minimum_size.x = 150
	cine_button.name = "CineButton"; command_row.add_child(cine_button)
	var mute_button := _button("SOUND", func() -> void: g.sound.muted = not g.sound.muted)
	command_row.add_child(mute_button)
	g.audio_slider = HSlider.new(); g.audio_slider.custom_minimum_size = Vector2(75, 44); g.audio_slider.max_value = 100; g.audio_slider.value = 55; g.audio_slider.value_changed.connect(func(value: float) -> void: g.sound.volume = value / 100.0); command_row.add_child(g.audio_slider)
	desktop_threat_chip = _label("", 14); desktop_threat_chip.name = "DesktopThreatChip"
	desktop_threat_chip.add_theme_font_override("font", preload("res://scripts/campaign/ui.gd").font("body"))
	desktop_threat_chip.custom_minimum_size.x = 104; desktop_threat_chip.visible = false
	command_row.add_child(desktop_threat_chip)
	command_row.add_child(_button("END TURN", g._request_end_turn))
	command_row.add_child(_button("RESTART", func() -> void: g.get_tree().reload_current_scene()))
	g.phase_banner = _label("ENEMY ACTIVITY", 30); g.phase_banner.visible = false; g.phase_banner.anchor_left = 0.5; g.phase_banner.anchor_right = 0.5; g.phase_banner.anchor_top = 0.18; g.phase_banner.offset_left = -370; g.phase_banner.offset_right = 370; g.phase_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; g.phase_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; root.add_child(g.phase_banner)
	g.phase_banner.modulate.a = 0.0
	cue_row31 = HBoxContainer.new(); cue_row31.name = "W31EPersistentCues"
	cue_row31.anchor_left = 0.5; cue_row31.anchor_right = 0.5
	cue_row31.offset_left = -60; cue_row31.offset_right = 60
	cue_row31.offset_top = 49; cue_row31.offset_bottom = 75
	cue_row31.alignment = BoxContainer.ALIGNMENT_CENTER
	cue_row31.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cue_row31)
	for cue in [["OverwatchCue", "⌖", "f2ba47"], ["FlankCue", "◇", "ff8e72"], ["ReinforcementCue", "⇣", "9bd5ff"]]:
		var icon := _label(str(cue[1]), 20)
		icon.name = str(cue[0]); icon.custom_minimum_size = Vector2(32, 25)
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.add_theme_color_override("font_color", Color(str(cue[2])))
		icon.mouse_filter = Control.MOUSE_FILTER_STOP
		icon.visible = false
		cue_row31.add_child(icon)
		match str(cue[0]):
			"OverwatchCue": cue_overwatch31 = icon
			"FlankCue": cue_flank31 = icon
			"ReinforcementCue": cue_reinforcement31 = icon
	cue_row31.visible = false
	g.result_panel = PanelContainer.new(); g.result_panel.visible = false; g.result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER); g.result_panel.offset_left = -220; g.result_panel.offset_right = 220; g.result_panel.offset_top = -100; g.result_panel.offset_bottom = 100; root.add_child(g.result_panel)
	var result_box := VBoxContainer.new(); g.result_panel.add_child(result_box)
	g.result_label = _label("", 28); result_box.add_child(g.result_label)
	result_box.add_child(_button("Restart mission", func() -> void: g.get_tree().reload_current_scene()))
	result_box.add_child(_button("Main menu", func() -> void: g.get_node("/root/CampaignFlow").go("menu")))
	night = preload("res://scripts/hud_night1.gd").new(); night.g = g; root.add_child(night); night.setup(left_box, right_box)
	if not layout_touch40: night.vitals_pips.custom_minimum_size.x = 150
	if g.has_signal("battle_event") and not g.is_connected("battle_event", _on_battle_event): g.connect("battle_event", _on_battle_event)
	aim_ui = preload("res://scripts/battle12_aim.gd").new()
	aim_ui.setup(g, root, layout_touch40)
	if layout_touch40:
		phone = preload("res://scripts/hud_phone.gd").new()
		phone.setup(g, night, root, top, left, right, bottom, row)
		# Phone HUD uses a static portrait, so the hidden 3D portrait need not render.
		g.portrait_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		bar = preload("res://scripts/battle13_bar.gd").new()
		bar.setup(g, root, row, g.action_buttons)
	combo_overlay = preload("res://scripts/hud18_tags.gd").new()
	root.add_child(combo_overlay)
	combo_overlay.setup(g)
	backup_picker40 = preload("res://scripts/w40_backup_picker.gd").new()
	root.add_child(backup_picker40)
	backup_picker40.setup(g, phone.overlay if phone != null else root)
	backup_picker40.badge.position = Vector2(8, 4)

	var monitor := Timer.new(); monitor.name = "HudMonitor40"; monitor.wait_time = 0.25
	monitor.timeout.connect(_monitor40); root.add_child(monitor); monitor.start()
	var frame = g.get_node_or_null("/root/W40Frame")
	if frame != null and frame.has_signal("viewport_changed") and not frame.is_connected("viewport_changed", _frame_changed40): frame.connect("viewport_changed", _frame_changed40)
	if not root.resized.is_connected(_resize40): root.resized.connect(_resize40)
	if not g.tree_exiting.is_connected(_exit40): g.tree_exiting.connect(_exit40)


func _on_battle_event(kind: String, _actor_id: String, _target_id: String, context: Dictionary) -> void:
	if kind not in ["reveal", "villain_reveal"] or night == null: return
	var group: Array = []
	var token: Variant = context.get("group", [])
	if token is Array: group = token
	elif token is int or token is String and str(token).is_valid_int():
		for enemy in g.mission.living("enemy"):
			if int(enemy.get("group", -999)) == int(token): group.append(enemy)
	var info: Dictionary = Threat22.reveal(g.mission, group)
	if not info.is_empty(): night.show_reveal(str(info.get("title", "")))


func _refresh() -> void:
	if g.mission.phase == "player" and not g.playing_enemy_events: W31ECard.clear(g)
	_refresh_cues31()
	var u: Dictionary = g.mission.unit_by_id(g.selected_id)
	if phone == null and desktop_threat_chip != null:
		var forecast: Dictionary = Threat22.summary(g.mission)
		desktop_threat_chip.text = Threat22.chip(forecast)
		desktop_threat_chip.visible = not forecast.is_empty()
	g.warning_label.visible = phone == null and g.warning_label.text != "" and not g.warning_label.text.begins_with("TAB / SHIFT+TAB")
	if u.is_empty() or int(u.get("hp", 0)) <= 0:
		var survivors: Array[Dictionary] = g.mission.living("player")
		if not survivors.is_empty():
			g.selected_id = int(survivors[0].id)
			u = survivors[0]
	var objective: Dictionary = g.mission.objective_status()
	var clock_note := " · %d turns left" % int(objective.turns_left) if int(objective.turns_left) >= 0 else " · clock starts on reveal" if objective.get("clock_trigger", "") == "concealment" else ""
	if phone != null:
		var brief: String = str(objective.label).replace("Free Mira Tal, then escort to evac", "Free Mira Tal").replace("Escort Mira Tal to evac", "Escort Mira Tal").replace("Rescue Mira and escort to evac", "Rescue Mira Tal")
		if Phone.window_size().x < 600: brief = "MIRA TAL" if Objectives.mira_rescue(g.mission) else brief.get_slice(" · ", 0)
		g.objective_label.text = "T%d · %s · %d left" % [g.mission.turn, brief, int(objective.turns_left)] if int(objective.turns_left) >= 0 else "T%d · %s" % [g.mission.turn, brief]
	else:
		g.objective_label.text = "TURN %d · %s%s · %s" % [g.mission.turn,objective.label,clock_note,str(objective.phase).to_upper()]
	g.selected_label.text = "%s\n%s%s\nHP %d/%d\nARMOR %d\nAP %s\nFOCUS %d  •  MEDPACS %d%s" % [u.get("name", ""), u.get("class_name", ""), "  WOUNDED" if bool(u.get("wounded", false)) else "", int(u.get("hp",0)), int(u.get("max_hp",0)), int(u.get("armor",0)), ap_pips(u), int(u.get("focus_left", 0)), int(u.get("medpacs", 0)), "\nHUNKERED  +30 DEF" if bool(u.get("hunkered", false)) else ""]
	if u.has("ammo"): g.selected_label.text += "\nAMMO %d/%d" % [int(u.ammo), int(u.clip)]
	# --- wave10 story ---
	var flow = g.get_node_or_null("/root/CampaignFlow")
	if flow != null and flow.active and u.has("rid"):
		g.selected_label.text += "\nBOND  " + preload("res://scripts/campaign/bond_overlay.gd").summary(flow.session().state,str(u.rid))
	if bool(u.get("concealed", false)): g.selected_label.text += "\nCONCEALED"
	if g.mission.get("momentum") != null: g.selected_label.text += "\nMOMENTUM %d/10" % int(g.mission.momentum)
	var kind := str(u.get("model", ""))
	if kind != g.portrait_kind and g.model_cache.has(kind):
		if g.portrait_model != null: g.portrait_model.queue_free()
		g.portrait_model = g.model_cache[kind].instantiate()
		g.portrait_model.rotation.y = PI
		g.portrait_viewport.add_child(g.portrait_model)
		g.portrait_kind = kind
	g.log_label.text = "\n".join(g.mission.log_lines.slice(max(0, g.mission.log_lines.size() - 4)))
	var extras: Array = []
	var shared: Array = ["revive"] if str(u.get("class_name", "")) == "Medic" else ["medpac", "revive"]
	for id in shared + u.get("kit", []):
		if id not in ["move", "shoot", "strike", "push", "free", "overwatch", "hunker"] and id not in extras: extras.append(id)
	for mode in g.action_buttons:
		var button: Button = g.action_buttons[mode]
		var core: bool = mode in ["move", "shoot", "strike", "push", "free", "overwatch", "hunker"]
		button.visible = mode == "move" or mode in u.get("kit", []) or mode in extras
		if mode == "free": button.visible = not g.mission.modern
		if mode == "backup" and g.has_method("w40_backup_state"): button.visible = false
		button.set_meta("battle13_available", button.visible)
		button.set_meta("battle12_available", button.visible)
		if not button.visible:
			button.disabled = true
			continue
		var def: Dictionary = g.mission.abilities[mode]
		var reason: String = "" if mode == "move" else g.mission.ability_reason(g.selected_id, mode)
		if mode == "move" and int(u.get("ap", 0)) <= 0: reason = "Need AP"
		if mode == "backup" and not g.has_method("w40_backup_state"): reason = "Backup service unavailable"
		var key := str(["move", "shoot", "strike", "push", "free", "overwatch", "hunker"].find(mode) + 1) if core else ("F%d" % (extras.find(mode) + 1) if extras.find(mode) < 12 else "")
		if mode == "interact": key = "5"
		var ap := "all" if str(def.get("ap")) == "remaining" else str(int(def.get("ap", 1)))
		var charges := str(def.get("charges", ""))
		var detail := " • %d left" % int(u.get(charges, 0)) if charges != "" else ""
		var cd: Dictionary = u.get("cooldowns", {})
		var turns := maxi(0, int(cd.get(mode, 0)) - g.mission.turn)
		button.call("configure", mode, str(def.get("name", mode.capitalize())), key, ap, turns, reason, g.action == mode)
		button.call("set_chain", def, g.mission.unit_by_id(g.target_id))
		button.set_meta("w34a_charges", int(u.get(charges, 0)) if charges != "" else -1)
		button.set_meta("battle13_available", button.visible)
		if charges != "": button.tooltip_text += detail
	g.result_panel.visible = g.mission.result != ""
	var cine_button: Button = g.overlay.find_child("CineButton", true, false)
	if cine_button != null: cine_button.text = "Cinematics: %s" % ("On" if g.action_camera else "Off")
	if g.mission.result != "":
		var wounded: Array[String] = []
		for member in g.mission.units:
			if str(member.side) == "player" and bool(member.get("wounded", false)): wounded.append(str(member.name))
		g.result_label.text = ("MISSION COMPLETE" if g.mission.result == "win" else "MISSION FAILED") + "\nWounded: " + (", ".join(wounded) if not wounded.is_empty() else "None")
	g._refresh_figures(); _refresh_highlights(true); _show_shot(); night.refresh()
	if phone == null:
		night.log_heading.visible = false
		g.log_label.visible = false
	if phone != null: phone.refresh(true)
	if bar != null: bar.refresh()
	# All equipped actions have stable positions; a combo hint must not displace one.
	if aim_ui != null: aim_ui.refresh()
	_sync_aim_confirm31()
	if phone != null: night.chips.visible = false
	if phone == null:
		var aiming: bool = aim_ui != null and aim_ui.panel.visible
		left_panel.visible = true
		right_panel.visible = not aiming and g.action != "move"

func _refresh_cues31() -> void:
	if cue_row31 == null: return
	var player_turn: bool = g.mission.phase == "player" and not g.playing_enemy_events and g.mission.result == ""
	var overwatch_count := 0
	var flank_count := 0
	if player_turn:
		var enemies: Array[Dictionary] = g.mission.living("enemy")
		for enemy in enemies:
			if bool(enemy.get("overwatch", false)): overwatch_count += 1
		for player in g.mission.living("player"):
			for enemy in enemies:
				if not bool(enemy.get("awake", false)) or bool(enemy.get("stunned", false)) or float(enemy.get("range", 0)) < 2.0: continue
				var info: Dictionary = Shot.calculate(g.mission, enemy, player, false)
				if bool(info.flanked) and bool(info.los) and bool(info.range_ok):
					flank_count += 1
					break
	cue_overwatch31.visible = player_turn and overwatch_count > 0
	cue_overwatch31.tooltip_text = "%d enemies on Overwatch" % overwatch_count
	cue_flank31.visible = player_turn and flank_count > 0
	cue_flank31.tooltip_text = "%d Jedi flanked" % flank_count
	var incoming: bool = player_turn and (not g.mission.pressure_state.get("pending", []).is_empty() or g.mission.reinforcement_marker.x >= 0 and not bool(g.mission.reinforcement_dropped))
	cue_reinforcement31.visible = incoming
	cue_reinforcement31.tooltip_text = "Reinforcements incoming"
	cue_row31.visible = cue_overwatch31.visible or cue_flank31.visible or cue_reinforcement31.visible

func _pulse_chain_hint31(actor: Dictionary) -> void:
	if chain_hint_turn31 == g.mission.turn or g.mission.phase != "player" or g.playing_enemy_events or actor.is_empty(): return
	for mode in g.action_buttons:
		var source: Button = g.action_buttons[mode]
		if g.mission.ability_reason(int(actor.id), str(mode)) != "": continue
		var def: Dictionary = g.mission.abilities.get(mode, {})
		if def.get("chain", {}).get("consume", []).is_empty(): continue
		var targets: Array[Dictionary] = InputControls.valid_targets(g.mission, actor, str(mode))
		if str(def.get("target", "")) == "self": targets.append(actor)
		for target in targets:
			if not ChainSignature.chain_ready(def, target, actor): continue
			var button: Button = source
			var exposed := false
			if bar != null and bar.copies.has(mode):
				button = bar.copies[mode]
				if not button.visible:
					var displaced: Button = null
					for candidate in bar.copies.values():
						if candidate.visible: displaced = candidate
					if displaced != null: displaced.visible = false
					button.call("configure", mode, source.display_name, "", source.cost, source.cooldown, "", g.action == mode)
					button.call("set_chain", def, target)
					button.visible = true
					exposed = true
			elif phone != null and not source.visible:
				var displaced: Button = null
				for candidate in phone.ability_buttons:
					if candidate.visible: displaced = candidate
				if displaced != null: displaced.visible = false
				source.visible = true
				phone.action_art.queue_redraw()
				exposed = true
			if not button.is_visible_in_tree(): continue
			chain_hint_turn31 = g.mission.turn
			button.set_meta("w31e_hint_pulse", chain_hint_turn31)
			var ring := Panel.new()
			ring.name = "W31EChainHintPulse"
			ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			var style := StyleBoxFlat.new()
			style.bg_color = Color.TRANSPARENT
			style.border_color = Color("fff2ac")
			style.set_border_width_all(3)
			ring.add_theme_stylebox_override("panel", style)
			button.add_child(ring)
			ring.pivot_offset = button.size * 0.5
			ring.modulate.a = 0.0
			var pulse := ring.create_tween()
			pulse.tween_property(ring, "modulate:a", 1.0, 0.12)
			pulse.parallel().tween_property(ring, "scale", Vector2(1.07, 1.07), 0.12)
			pulse.tween_property(ring, "modulate:a", 0.0, 0.25)
			pulse.tween_callback(func() -> void:
				ring.queue_free()
				if exposed and bar != null: bar.refresh()
				elif exposed and phone != null: phone._update_actions(false))
			return


func _show_shot() -> void:
	targeting.g = g
	targeting.clear_trace()
	if night != null: night.refresh_target.call_deferred()
	if phone != null: phone.refresh.call_deferred()
	if aim_ui != null: aim_ui.refresh.call_deferred()
	_sync_aim_confirm31.call_deferred()
	var actor: Dictionary = g.mission.unit_by_id(g.selected_id)
	if g.action not in ["shoot", "strike", "push", "move"]:
		var def: Dictionary = g.mission.abilities.get(g.action, {})
		var target: Dictionary = g.mission.unit_by_id(g.target_id)
		g.hit_big_label.text = str(def.get("name", "ABILITY")).to_upper()
		var lines: Array[String] = []
		if not target.is_empty(): lines.append("Target: %s • HP %d/%d" % [target.name, int(target.hp), int(target.max_hp)])
		elif g.preview_tile.x >= 0: lines.append("Tile: %d, %d" % [g.preview_tile.x, g.preview_tile.y])
		lines.append("Range %s • %s AP • %d Focus" % [str(def.get("range", "self")), ("remaining" if str(def.get("ap")) == "remaining" else str(int(def.get("ap", 1)))), int(def.get("focus", 0))])
		if def.has("heal"): lines.append("Heal %d HP (capped at max)" % int(def.heal))
		if def.has("revive"): lines.append("Revive at %d HP" % int(def.revive))
		if def.has("damage"): lines.append("Damage %s" % str(def.damage))
		if def.has("status"): lines.append("Applies %s" % str(def.status))
		if def.has("chance"): lines.append("Chance %d%%" % int(def.chance))
		if g.action in ["rewardSafe","rewardRisky"] and g.preview_tile.x >= 0:
			var options: Dictionary = preload("res://scripts/mission_hack.gd").options(g.mission,actor,g.preview_tile)
			if not options.is_empty(): lines.append("Safe %d%% · reveal / Intel or stun\nRisky %d%% · stun / control; failure alerts enemies" % [options.safe,options.risky])
		lines.append("Choose a legal tile, then CONFIRM. CANCEL is free.")
		g.shot_label.text = "\n".join(lines)
		return
	var target: Dictionary = {}
	for u in g.mission.living("enemy"):
		if (int(u.id) == g.target_id or (g.target_id < 0 and Shot.pos(u) == g.hovered)) and (bool(u.awake) or bool(u.get("spotted", false))): target = u; break
	if actor.is_empty() or target.is_empty():
		g.hit_big_label.text = "--%"
		g.shot_label.text = "Choose Shoot, Strike or Push.\nTap a target, then confirm or cancel." if preload("res://scripts/phone_layout.gd").touch_device() else "Choose Shoot, Strike or Push.\nTab cycles valid targets.\nEnter confirms; Esc cancels."
		return
	if g.action == "push":
		var legal := false
		for option in InputControls.valid_targets(g.mission, actor, "push"):
			if int(option.id) == int(target.id): legal = true
		g.hit_big_label.text = "PUSH" if legal else "NO PUSH"
		g.shot_label.text = "%s  HP %d\n%s\nNo hit or crit roll.\nCosts %d AP and %d Focus." % [target.name, int(target.hp), "Guaranteed knockback if confirmed." if legal else "Move into range with clear line of sight.", Ability.cost(g.mission.abilities.push, actor), int(g.mission.abilities.push.focus)]
		if bool(g.mission.abilities.push.get("ends_turn", false)): g.shot_label.text += " Ends unit turn."
		return
	var info: Dictionary = targeting.shot_breakdown(g.mission, actor, target, g.action == "strike", int(actor.get("leap_aim", 0)) if g.action == "strike" else 0)
	g.hit_big_label.text = "%d%% HIT" % int(info.hit)
	var breakdown := ""
	for item in info.lines: breakdown += "%s  %+d\n" % [item[0], int(item[1])]
	var damage := Shot.damage_preview(actor, target)
	g.hit_big_label.text = "%d%% HIT" % int(info.hit) if bool(info.los) and bool(info.range_ok) else "BLOCKED" if not bool(info.los) else "OUT OF RANGE"
	g.shot_label.text = "%s  HP %d%s\nCRIT %d%%  ·  GRAZE %d%%\nDMG %d–%d  ·  ARMOR %d\nCRIT %d–%d  ·  GRAZE %d–%d\nSHRED %d on hit\n%s\n%s" % [target.name, int(target.hp), "  ·  FLANKED" if bool(info.flanked) else "", int(info.crit), int(info.graze), damage.normal[0], damage.normal[1], damage.armor, damage.critical[0], damage.critical[1], damage.graze[0], damage.graze[1], damage.shred, breakdown, "LOS CLEAR" if bool(info.los) else "LOS BLOCKED — red trace"]
	if actor.has("ammo"): g.shot_label.text += "\nAMMO %d/%d" % [int(actor.ammo), int(actor.clip)]
	if g.action in ["shoot", "strike"]: g.shot_label.text += "\n" + targeting.preview_cost40(g)
	targeting.trace(actor, target)

func _sync_aim_confirm31() -> void:
	if phone != null and aim_ui != null and aim_ui.panel.visible and g.get_viewport().get_visible_rect().size.y > g.get_viewport().get_visible_rect().size.x and g.action in ["shoot", "strike"]:
		aim_ui.confirm.text = "CONFIRM %s" % ("FIRE" if g.action == "shoot" else "STRIKE")

static func touch_layout40() -> bool:
	return Phone.touch_device() or Phone.narrow(Phone.window_size())

func _frame_changed40(_size: Vector2, _safe: Rect2, _touch: bool) -> void:
	_resize40()

func _resize40() -> void:
	if rebuilding40: return
	# Existing phone controls adapt to orientation. Crossing the desktop boundary
	# rebuilds only presentation; mission, selection and preview stay untouched.
	if layout_touch40 != touch_layout40():
		rebuilding40 = true
		_rebuild40.call_deferred()
	elif phone != null:
		var size: Vector2 = g.overlay.size
		var safe := Phone.safe_margins(size)
		if size != last_layout_size40 or safe != last_layout_safe40:
			last_layout_size40 = size; last_layout_safe40 = safe
			phone._relayout.call_deferred()

func _rebuild40() -> void:
	if not is_instance_valid(g): return
	if phone != null and g.overlay.resized.is_connected(phone._relayout): g.overlay.resized.disconnect(phone._relayout)
	if phone != null and g.is_connected("input_busy_changed24", phone.feedback._busy_changed): g.disconnect("input_busy_changed24", phone.feedback._busy_changed)
	if aim_ui != null and is_instance_valid(aim_ui.lighting):
		aim_ui.lighting.reset(); g.remove_child(aim_ui.lighting); aim_ui.lighting.queue_free()
	# World route helpers keep a presentation pointer outside the HUD subtree.
	for node in g.highlights.get_children():
		if node.get("objective_cue36") != null: node.objective_cue36 = null
	var old_hud = g.hud
	old_hud.hide(); g.remove_child(old_hud); old_hud.queue_free()
	if is_instance_valid(g.portrait_viewport): g.portrait_viewport.queue_free()
	g.portrait_model = null; g.portrait_kind = ""
	phone = null; bar = null; night = null; aim_ui = null; preview_card26 = null; preview_text26 = null
	g.action_buttons.clear()
	_build_ui()
	rebuilding40 = false
	_refresh()

func _monitor40() -> void:
	_resize40()
	if phone != null:
		phone.refresh_status40()
		if backup_picker40 != null: backup_picker40.refresh()
	elif is_instance_valid(night): night.refresh()
	_publish40()

static func rect40(box: Rect2) -> Array:
	return [box.position.x, box.position.y, box.size.x, box.size.y]

func _publish40() -> void:
	if not OS.has_feature("web") or not is_instance_valid(g.overlay) or not g.is_inside_tree(): return
	var controls: Array = []
	for node in g.overlay.find_children("*", "Button", true, false):
		if not node.is_visible_in_tree(): continue
		var clipped := false
		var parent = node.get_parent()
		while parent != null and parent != g.overlay:
			if parent is ScrollContainer and not parent.get_global_rect().encloses(node.get_global_rect()): clipped = true
			parent = parent.get_parent()
		controls.append({"name": str(node.name), "text": node.text, "ability": str(node.get("ability_id") if node.get("ability_id") != null else node.get_meta("ability_id", "")), "enabled": not node.disabled, "rect": rect40(node.get_global_rect()), "reason": node.tooltip_text, "clipped": clipped})
	var decision := {"observed": false, "visible": false, "ready": false, "contract": "unobserved"}
	if g.has_meta("w40_turn_decision"):
		var prompt = g.get_meta("w40_turn_decision")
		if is_instance_valid(prompt): decision = prompt.snapshot40()
	var units: Array = []
	for member in g.mission.units:
		var item := {}
		for key in ["id", "name", "side", "hp", "max_hp", "armor", "ap", "ammo", "clip", "kit", "medpacs", "grenades", "x", "y", "cooldowns"]: item[key] = member.get(key)
		var world := Vector3(float(member.get("x",0)),0.8,float(member.get("y",0)))
		var screen: Vector2 = g.camera.unproject_position(world)
		item["screen"] = [screen.x,screen.y]
		units.append(item)
	var move_tiles: Array = []
	var actor: Dictionary = g.mission.unit_by_id(g.selected_id)
	if not actor.is_empty() and g.action == "move":
		var reachable: Dictionary = g.mission.reach_tiles(actor, mini(2,int(actor.get("ap",0))))
		for tile in reachable.get("costs",{}):
			var screen: Vector2 = g.camera.unproject_position(Vector3(tile.x,Shot.elevation(g.mission,tile)*0.7,tile.y))
			move_tiles.append({"tile":[tile.x,tile.y],"screen":[screen.x,screen.y],"cost": reachable.get("costs",{}).get(tile,0),"ap": (1 if int(reachable.get("costs",{}).get(tile,0)) <= int(actor.get("mob",0)) else 2)})
	var markers: Array = []
	for marker in g.get_meta("w40_marker_geometry", []):
		markers.append({"id":marker.id,"visible":marker.visible,"rect":rect40(marker.rect),"map":rect40(marker.map),"cssSize":[marker.css_size.x,marker.css_size.y]})
	var data := {"stale":false,"activeScene":"battle","observedAtMs":Time.get_ticks_msec(),"zoom":g.zoom,"yaw":g.yaw,"markers":markers,"actionScroll": phone.ability_scroll.scroll_vertical if phone != null else 0, "moveTiles":move_tiles,"root": [g.overlay.size.x,g.overlay.size.y], "controls": controls, "mapRect": rect40(hud_safe_rect28()), "unit": g.mission.unit_by_id(g.selected_id), "units": units, "selected": g.selected_id, "target": g.target_id, "previewTile": [g.preview_tile.x,g.preview_tile.y], "action": g.action, "turn": g.mission.turn, "phase": g.mission.phase, "turnDecision": decision, "backup": backup_picker40.state() if backup_picker40 != null else {"reason":"BACKUP API unavailable"}, "cameraDragSerial": g.camera_drag_serial24, "inputBusy": g.is_input_busy24(), "phone": phone != null, "statusRect": rect40(phone.unit_plate.get_global_rect()) if phone != null else rect40(left_panel.get_global_rect()), "statusVisible": phone.unit_plate.is_visible_in_tree() if phone != null else left_panel.is_visible_in_tree(), "objectiveDetail": str(night.objective_cue(g.mission).detail), "status": phone.unit_card_readout.text if phone != null else g.selected_label.text, "endConfirm": phone.end_confirm if phone != null else g.end_turn_armed}
	JavaScriptBridge.eval("window.w40HudProof = " + JSON.stringify(data) + "; window.w40HudProof.publishedAt = Date.now();")

func hud_safe_rect28() -> Rect2:
	# CAMERA integration hook: global viewport coordinates on both layouts.
	# Desktop actions wrap with the selected kit; measure their actual bounds.
	if phone != null: return phone.hud_safe_rect28()
	if not is_instance_valid(g.overlay): return Rect2()
	var base: Rect2 = g.overlay.get_global_rect().grow(-8)
	var controls: Array = [left_panel, right_panel, desktop_bottom, preview_card26, g.result_panel, cue_row31, g.phase_banner]
	if is_instance_valid(g.title_label): controls.append(g.title_label.get_parent().get_parent())
	if bar != null: controls.append_array([bar.row, bar.popup])
	if aim_ui != null: controls.append_array([aim_ui.panel, aim_ui.target_row])
	if is_instance_valid(night): controls.append_array([night.phase_plate, night.activity_plate, night.pause_back])
	if g.has_meta("w40_turn_decision"): controls.append(g.get_meta("w40_turn_decision"))
	if is_instance_valid(backup_picker40): controls.append_array([backup_picker40.panel, backup_picker40.badge])
	var blocked: Array[Rect2] = []
	for control in controls:
		if is_instance_valid(control) and control is Control and control.is_visible_in_tree(): blocked.append(control.get_global_rect())
	return preload("res://scripts/hud_phone.gd").clear_board_rect40(base, blocked)

func _exit40() -> void:
	var frame = g.get_node_or_null("/root/W40Frame")
	if frame != null and frame.is_connected("viewport_changed", _frame_changed40): frame.disconnect("viewport_changed", _frame_changed40)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (window.w40HudProof) { window.w40HudProof.stale = true; window.w40HudProof.activeScene = 'battle-exited'; window.w40HudProof.turnDecision = {observed:false, visible:false, ready:false, contract:'unobserved: battle exited'}; }")
