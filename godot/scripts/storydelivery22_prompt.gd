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

func present(owner: Node, scene: Dictionary, chosen: Callable) -> void:
	game = owner
	name = "TurnDecision40"
	layer = CanvasLayer.new(); layer.layer = 16
	game.add_child(layer); layer.add_child(self)
	game.set_meta("w40_turn_decision", self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := UI.style(Color(0.04, 0.075, 0.085, 0.97), UI.GOLD)
	style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", style)
	body = UI.column(4); add_child(body)
	body.add_child(UI.label("TURN DECISION · " + str(scene.get("name", "FIELD COMMS")).to_upper(), 14, UI.GOLD))
	text_scroll = ScrollContainer.new()
	text_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	text_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_scroll.custom_minimum_size.y = 28
	body.add_child(text_scroll)
	var message := UI.label(str(scene.get("text", "")) + "\nChoose now, or aim; CANCEL returns here.", 14, UI.TEXT)
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_scroll.add_child(message)
	for choice in scene.get("choices", []):
		var id := str(choice.get("id", ""))
		var button := UI.button(str(choice.get("label", "Choose")), func() -> void:
			if resolved or deferred_for_targeting or not visible: return
			resolved = true
			for option in choices: option.disabled = true
			chosen.call(id))
		button.name = "TurnDecisionChoice_" + id.replace(":", "_")
		button.custom_minimum_size.y = 44
		choices.append(button); body.add_child(button)
	sync40()

func _process(_delta: float) -> void:
	sync40()

func sync40() -> void:
	if not is_instance_valid(game): return
	var action: Variant = game.get("action")
	var tile: Variant = game.get("preview_tile")
	deferred_for_targeting = (action != null and str(action) not in ["move", "free"]) or (tile is Vector2i and tile.x >= 0)
	deferred_for_targeting = deferred_for_targeting or bool(game.get("player_attack_pending")) or bool(game.get("playing_enemy_events"))
	visible = not deferred_for_targeting and not resolved
	if not visible: return
	var viewport_size := game.get_viewport().get_visible_rect().size
	var bounds := Rect2(Vector2(12, 64), Vector2(viewport_size.x - 24, maxf(144, viewport_size.y - 144)))
	var hud: Variant = game.get("hud_controls")
	if hud != null and hud.phone != null:
		bounds = preload("res://scripts/hud_phone_layout.gd").boxes(hud.phone.overlay.size).map
		bounds.position += hud.phone.overlay.global_position
	var ratio := Phone.logical_size(Phone.window_size()).x / maxf(1, viewport_size.x)
	var width := minf(350 / ratio, bounds.size.x)
	var height := minf(220 / ratio, bounds.size.y)
	custom_minimum_size = Vector2.ZERO
	size = Vector2(width, height)
	position = Vector2(bounds.end.x - width, bounds.position.y)
	for button in choices:
		button.custom_minimum_size.y = maxf(44, 44 / ratio)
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
	if is_instance_valid(game) and game.get_meta("w40_turn_decision", null) == self: game.remove_meta("w40_turn_decision")
	if is_instance_valid(layer): layer.queue_free()
