extends Node
## A horizontal gesture changes the aim target exactly once; release never confirms fire.
var game: Node
var aim
var panel: Control
var target_row: Control
var finger := -1
var start := Vector2.ZERO
var cycled := false
var board_finger40 := -1
var board_start40 := Vector2.ZERO
var board_dragged40 := false

func _input(event: InputEvent) -> void:
	_preview_tap40(event)
	if not is_instance_valid(panel) or not panel.visible: return
	if event is InputEventScreenTouch:
		if event.pressed and finger < 0 and (panel.get_global_rect().has_point(event.position) or (is_instance_valid(target_row) and target_row.get_global_rect().has_point(event.position))):
			finger = event.index; start = event.position; cycled = false
		elif not event.pressed and event.index == finger:
			if cycled: get_viewport().set_input_as_handled()
			finger = -1
	elif event is InputEventScreenDrag and event.index == finger and not cycled:
		var delta: Vector2 = event.position - start
		if absf(delta.x) >= 34.0 and absf(delta.x) > absf(delta.y) * 1.3:
			cycled = true
			if is_instance_valid(game) and game.has_method("_cycle_target"):
				if aim != null: aim._cycle40(1 if delta.x < 0 else -1)
				else: game._cycle_target(1 if delta.x < 0 else -1)
			get_viewport().set_input_as_handled()

# Leave gestures with CAMERA. On a settled board tap, remove only the old
# confirmation sentinel before its existing picker sees the same target again.
# The picker therefore previews every tap; only the visible CONFIRM commits.
func _preview_tap40(event: InputEvent) -> void:
	if not is_instance_valid(game) or not game.has_method("_screen_tile"): return
	if game.player_attack_pending or game.playing_enemy_events: return
	if event is InputEventScreenTouch:
		if event.pressed:
			if board_finger40 >= 0: board_dragged40 = true; return
			if game.cam.touch._control_at(get_viewport(), event.position) != null: return
			board_finger40 = event.index; board_start40 = event.position; board_dragged40 = false
		elif event.index == board_finger40:
			if not board_dragged40 and event.position.distance_to(board_start40) <= 18: _remove_repeat40(event.position)
			board_finger40 = -1
	elif event is InputEventScreenDrag and event.index == board_finger40:
		if event.position.distance_to(board_start40) > 18: board_dragged40 = true
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if game.cam.touch._control_at(get_viewport(), event.position) == null: _remove_repeat40(event.position)

func _remove_repeat40(point: Vector2) -> void:
	if game.action in ["move", "free"]: return
	if game.cam.preview_active and game.cam.preview_tween != null and game.cam.preview_tween.is_running(): return
	var tile: Vector2i = game._screen_tile(point)
	if game.preview_tile == tile and tile.x >= 0:
		game.preview_tile = Vector2i(-1, -1)
	if game.target_id < 0: return
	var actor: Dictionary = game.mission.unit_by_id(game.selected_id)
	var options: Array[Dictionary] = preload("res://scripts/input_controls.gd").valid_targets(game.mission, actor, game.action)
	var picked: Dictionary = preload("res://scripts/input_controls.gd").near_unit(game, point, options)
	for option in options:
		if int(option.id) == game.target_id and ((not picked.is_empty() and int(picked.id) == game.target_id) or (picked.is_empty() and Vector2i(int(option.x), int(option.y)) == tile)):
			game.target_id = -1
			return
