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
