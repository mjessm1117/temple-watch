extends PanelContainer
## A decision yields immediately to tactical previews. Cancel returns to the decision.
const UI = preload("res://scripts/campaign/ui.gd")
const Phone = preload("res://scripts/phone_layout.gd")
var layer: CanvasLayer
var game: Node
var choices: Array[Button] = []
var resolved := false
var deferred_for_targeting := false
var body: VBoxContainer
var text_scroll: ScrollContainer
var message: Label
var choice_grid: GridContainer

func present(owner: Node, scene: Dictionary, chosen: Callable) -> void:
	game = owner
	if game.has_meta("w40_turn_decision"):
		var previous = game.get_meta("w40_turn_decision")
		if is_instance_valid(previous) and previous != self: previous.close()
	name = "TurnDecision40"
	layer = CanvasLayer.new(); layer.layer = 16
	game.add_child(layer); layer.add_child(self)
	game.set_meta("w40_turn_decision", self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := UI.style(Color(0.04, 0.075, 0.085, 0.97), UI.GOLD)
	style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", style)
	body = UI.column(4); add_child(body)
	var compact: bool = scene.get("choices", []).size() <= 2
	if compact:
		body.add_child(UI.label("TURN DECISION · " + str(scene.get("name", "FIELD COMMS")).to_upper(), 14, UI.GOLD))
	text_scroll = ScrollContainer.new()
	text_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	text_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	text_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_scroll.custom_minimum_size.y = 28
	body.add_child(text_scroll)
	message = UI.label("TURN DECISION · " + str(scene.get("name", "FIELD COMMS")) + " · " + str(scene.get("text", "")), 14, UI.TEXT)
	message.name = "TurnDecisionMessage"
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_scroll.add_child(message)
	if not compact:
		choice_grid = GridContainer.new(); choice_grid.name = "TurnDecisionChoices"
		choice_grid.add_theme_constant_override("h_separation", 6)
		choice_grid.add_theme_constant_override("v_separation", 4)
		body.add_child(choice_grid)
	for choice in scene.get("choices", []):
		var id := str(choice.get("id", ""))
		var button := UI.button(str(choice.get("label", "Choose")), func() -> void:
			if resolved or deferred_for_targeting or not visible: return
			resolved = true
			for option in choices: option.disabled = true
			chosen.call(id))
		button.name = "TurnDecisionChoice_" + id.replace(":", "_")
		button.custom_minimum_size.y = 44
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			var button_style: StyleBoxFlat = button.get_theme_stylebox(state).duplicate()
			button_style.set_content_margin_all(4); button.add_theme_stylebox_override(state, button_style)
		choices.append(button)
		if compact: body.add_child(button)
		else: choice_grid.add_child(button)
	sync40()

func _process(_delta: float) -> void:
	sync40()

func sync40() -> void:
	if not is_instance_valid(game): return
	var action: Variant = game.get("action")
	var tile: Variant = game.get("preview_tile")
	deferred_for_targeting = (action != null and str(action) not in ["move", "free"]) or (tile is Vector2i and tile.x >= 0)
	deferred_for_targeting = deferred_for_targeting or bool(game.get("player_attack_pending")) or bool(game.get("playing_enemy_events"))
	var mission: Variant = game.get("mission")
	if mission != null: deferred_for_targeting = deferred_for_targeting or str(mission.get("result")) != ""
	var controls: Variant = game.get("hud_controls")
	var hud: Variant = controls.phone if controls != null else null
	# A decision, an order confirmation and End Turn are mutually exclusive.
	# The pending decision remains available when the player cancels the order.
	if hud != null:
		deferred_for_targeting = deferred_for_targeting or hud.end_confirm or hud.open_card != ""
	visible = not deferred_for_targeting and not resolved
	if not visible: return
	var viewport_size := game.get_viewport().get_visible_rect().size
	var ratio := Phone.logical_size(Phone.window_size()).x / maxf(1, viewport_size.x)
	var bounds := Phone.safe_rect(viewport_size).grow(-8)
	var portrait := viewport_size.y > viewport_size.x
	var rows := choices.size()
	if choice_grid != null:
		var columns := mini(2, choices.size()) if portrait else choices.size()
		choice_grid.columns = maxi(1, columns)
		rows = ceili(float(choices.size()) / choice_grid.columns)
	var minimum_height := (44 * rows + 4 * maxi(0, rows - 1) + 44) / ratio
	message.add_theme_font_size_override("font_size", roundi(14 / ratio))
	if hud != null and hud.overlay.has_meta("w52_commands_rect"):
		bounds = hud.overlay.get_meta("w52_commands_rect")
		bounds.position += hud.overlay.global_position
		# Keep the whole short decision readable as well as every choice, without a scroll.
		var font := message.get_theme_font("font")
		var words_height := font.get_multiline_string_size(message.text, HORIZONTAL_ALIGNMENT_LEFT, bounds.size.x - 12, roundi(14 / ratio)).y
		minimum_height = maxf(minimum_height, words_height + (44 * rows + 4 * maxi(0, rows - 1) + 16) / ratio)
		# A third portrait choice needs another row; grow upward, never over squad/End Turn.
		var extra := maxf(0, minimum_height - bounds.size.y)
		bounds.position.y -= extra
		bounds.size.y += extra
	else:
		# Non-phone fallback stays in a bottom dock, away from the actionable map.
		bounds.position.y = maxf(bounds.position.y, bounds.end.y - minimum_height)
		bounds.size.y = minimum_height
		if choices.size() <= 2:
			var right := bounds.end.x
			bounds.size.x = minf(bounds.size.x, 350)
			bounds.position.x = right - bounds.size.x
	custom_minimum_size = Vector2.ZERO
	size = bounds.size
	position = bounds.position
	for button in choices:
		button.custom_minimum_size.y = maxf(44, 44 / ratio)
		button.add_theme_font_size_override("font_size", roundi(14 / ratio))
	message.add_theme_font_size_override("font_size", roundi(14 / ratio))
	text_scroll.custom_minimum_size.y = 28 / ratio
	set_meta("w52_modal", true)
	set_meta("w40_input_contract", "defer_during_targeting")

func snapshot40() -> Dictionary:
	var buttons: Array = []
	for button in choices:
		var box := button.get_global_rect()
		buttons.append({"text": button.text, "name": str(button.name), "ready": button.is_visible_in_tree() and not button.disabled, "rect": [box.position.x, box.position.y, box.size.x, box.size.y]})
	var bounds := get_global_rect()
	return {"observed": true, "visible": is_visible_in_tree(), "ready": is_visible_in_tree() and not resolved, "deferred": deferred_for_targeting, "contract": "defer_during_targeting", "bounds": [bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y], "choices": buttons}

func close() -> void:
	resolved = true; hide()
	if is_instance_valid(game) and game.has_meta("w40_turn_decision") and game.get_meta("w40_turn_decision") == self: game.remove_meta("w40_turn_decision")
	if is_instance_valid(layer): layer.queue_free()
