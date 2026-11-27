extends RefCounted
## Battle gestures. Mouse emulation remains enabled for normal UI controls.
const THRESHOLD := 18.0 # Viewport positions are logical pixels on high-density phones.
const UNIT_PICK_RADIUS27 := 36.0
const CameraRules = preload("res://scripts/battle11_camera.gd")
const MoveInput28 = preload("res://scripts/w28e_move_input.gd")
var g
var fingers: Dictionary = {}
var start := Vector2.ZERO
var moved := false
var pinching := false
var pinch_distance := 0.0
var pinch_target := 0.0
var twist_angle := 0.0
var board_start := false
var unit_preview_start := false
var pressed_control: Control
var start_on_scroll := false
var gesture := ""
var pair_start_distance := 0.0
var pair_start_angle := 0.0
var pair_start_center := Vector2.ZERO
var pair_center := Vector2.ZERO
var cam_sensitivity := 1.0
var invert_rotate := false
var invert_pan := false
var pair_ids: Array[int] = []
var blocked_until_release := false
var suppress_mouse_until_ms := 0
var trace40: Array[Dictionary] = []
var last_point40 := Vector2.ZERO

func gesture_owns_touch24() -> bool:
	return not fingers.is_empty()

static func is_tap(distance: float) -> bool:
	return distance <= THRESHOLD

static func should_click(from: Vector2, to: Vector2, was_dragged: bool, was_pinched: bool) -> bool:
	return not was_dragged and not was_pinched and is_tap(from.distance_to(to))

static func pinched_zoom(current: float, before: float, after: float) -> float:
	return CameraRules.clamp_zoom(current * before / after) if before > 1.0 and after > 1.0 else current

static func snap_twist(yaw: float, accumulated: float) -> float:
	# Legacy helper kept for the W1 compatibility assertion; gestures use rotate_delta24.
	if absf(accumulated) < 0.35: return yaw
	return yaw + signf(accumulated) * PI * 0.5

static func rotate_delta24(yaw: float, delta: float) -> float:
	return yaw + clampf(delta, -0.25, 0.25)

func _settings() -> void:
	cam_sensitivity = 1.0; invert_rotate = false; invert_pan = false
	var cfg := ConfigFile.new()
	if cfg.load("user://controls24.cfg") != OK: return
	cam_sensitivity = clampf(float(cfg.get_value("controls", "cam_sensitivity", 1.0)), 0.5, 2.0)
	invert_rotate = bool(cfg.get_value("controls", "invert_rotate", false))
	invert_pan = bool(cfg.get_value("controls", "invert_pan", false))

func _cancel_glide() -> void:
	if g.has_method("cancel_camera_glide24"):
		g.cancel_camera_glide24()
	elif g.camera_tween != null and g.camera_tween.is_running():
		g.camera_tween.kill()

func _pan(delta: Vector2) -> void:
	var right: Vector3 = g.camera.global_basis.x
	var forward: Vector3 = -g.camera.global_basis.z
	forward.y = 0.0; forward = forward.normalized()
	var direction := -1.0 if invert_pan else 1.0
	g.pivot += (-right * delta.x + forward * delta.y) * g.zoom * 0.0015 * cam_sensitivity * direction
	g._update_camera()

func _trace40(kind: String) -> void:
	var entry := {"kind": kind, "ms": Time.get_ticks_msec(), "pivot": [g.pivot.x, g.pivot.y, g.pivot.z], "yaw": g.yaw, "zoom": g.zoom, "fingers": fingers.size(), "serial": g.camera_drag_serial24}
	var view_size: Vector2 = g.get_viewport().get_visible_rect().size
	entry["viewport"] = [view_size.x, view_size.y]
	if kind == "tap":
		entry["touch_point"] = [last_point40.x, last_point40.y]
		entry["board_start"] = board_start
		entry["control"] = pressed_control.name if pressed_control != null else ""
		entry["action"] = g.action
		entry["modal"] = _modal_open28()
		entry["busy"] = g.is_input_busy24() if g.has_method("is_input_busy24") else false
	var selected: Dictionary = g.mission.unit_by_id(g.selected_id) if g.mission != null else {}
	if not selected.is_empty():
		var floor_y: float = float(preload("res://scripts/shot.gd").elevation(g.mission, Vector2i(int(selected.x), int(selected.y)))) * 0.7
		var screen: Vector2 = g.camera.unproject_position(Vector3(float(selected.x), floor_y + 1.0, float(selected.y)))
		entry["selected_screen"] = [screen.x, screen.y]
		entry["selected_tile"] = [int(selected.x), int(selected.y)]
		entry["selected_ap"] = int(selected.ap)
		entry["target"] = g.target_id
	trace40.append(entry)
	if trace40.size() > 256: trace40.pop_front()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.tw_camera40 = " + JSON.stringify(entry))
		print("W40_CAMERA ", JSON.stringify(entry))

func reset40() -> void:
	fingers.clear(); pair_ids.clear()
	moved = false; pinching = false; gesture = ""; blocked_until_release = false
	pressed_control = null; board_start = false; unit_preview_start = false; pinch_distance = 0.0
	if g != null and is_instance_valid(g): g.set_process_unhandled_input.call_deferred(true)

func _pair_points() -> Array[Vector2]:
	if pair_ids.size() != 2 or not fingers.has(pair_ids[0]) or not fingers.has(pair_ids[1]): return []
	return [fingers[pair_ids[0]], fingers[pair_ids[1]]]

func _pair_allowed() -> bool:
	if pressed_control != null or start_on_scroll: return false
	for point in _pair_points():
		if _control_at(g.get_viewport(), point) != null: return false
	return true

func _center_soldier40(id: int) -> void:
	if g.has_method("is_input_busy24") and g.is_input_busy24(): return
	var chosen_zoom: float = g.zoom
	var unit: Dictionary = g.mission.unit_by_id(id)
	if unit.is_empty(): return
	g.cam.framed_move_actor28 = id
	g.cam.framed_move_position28 = Vector2i(int(unit.x), int(unit.y))
	if g.preview_tile.x >= 0: g._cancel_order()
	if g.selected_id != id: g._select(id)
	g._recenter()
	if g.camera_tween != null and g.camera_tween.is_running(): g.camera_tween.kill()
	var target: Vector3 = CameraRules.phone_focus(Vector3(float(unit.x), 0.0, float(unit.y)), g.yaw, 1.55)
	g._glide_to(target, 0.35, chosen_zoom)
	if g.camera_tween != null and g.camera_tween.is_running():
		g.camera_tween.chain().tween_callback(func() -> void:
			if is_instance_valid(g) and g.selected_id == id: g.cam.center_selected_safe40())
	else:
		g.cam.center_selected_safe40()
	_trace40("center")

func _modal_open28() -> bool:
	var hud: Variant = g.get("hud_controls")
	if hud == null: return false
	if hud.phone != null and hud.phone.popup != null and hud.phone.popup.visible: return true
	return hud.night != null and hud.night.pause_back != null and hud.night.pause_back.visible

func handle(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		last_point40 = event.position
		if event.pressed:
			if fingers.has(event.index): reset40()
			fingers[event.index] = event.position
			if fingers.size() == 1:
				_settings()
				start = event.position; moved = false; pinching = false
				gesture = ""
				pressed_control = _control_at(g.get_viewport(), event.position)
				start_on_scroll = _in_scroll(pressed_control)
				board_start = pressed_control == null
				unit_preview_start = g.preview_tile.x >= 0 and not MoveInput28.unit_at(g, event.position).is_empty()
				# The board input owner must not see the emulated press.
				g.set_process_unhandled_input(false)
			elif fingers.size() == 2:
				pinching = true; moved = true; gesture = "two"
				pair_ids = [int(fingers.keys()[0]), int(fingers.keys()[1])]
				pair_ids.sort()
				pinch_distance = _distance()
				pair_start_distance = pinch_distance
				pinch_target = g.zoom
				twist_angle = _angle(); pair_start_angle = twist_angle
				pair_center = _center(); pair_start_center = pair_center
				if _pair_allowed(): _cancel_glide()
				_trace40("two_start")
			else:
				blocked_until_release = true
				_trace40("interrupted")
		else:
			if not fingers.has(event.index): return
			var tap := fingers.size() == 1 and not blocked_until_release and should_click(start, event.position, moved, pinching)
			fingers.erase(event.index)
			suppress_mouse_until_ms = Time.get_ticks_msec() + 700
			if fingers.is_empty():
				_trace40("tap" if tap else "end")
				if tap and g.cam.beat_tween != null and g.cam.beat_tween.is_running():
					g.cam.skip()
					reset40()
					return
				if tap and g.cam.preview_active and g.cam.preview_tween != null and g.cam.preview_tween.is_running():
					g.cam.skip_preview_transition()
					reset40()
					return
				var picked: Dictionary = MoveInput28.unit_at(g, start, UNIT_PICK_RADIUS27) if tap and board_start and g.action in ["free", "move"] else {}
				if tap and board_start and not _modal_open28() and not (g.has_method("is_input_busy24") and g.is_input_busy24()) and not picked.is_empty() and preload("res://scripts/input_controls.gd").unit_screen_distance(g, start, picked) < 10.0:
					_center_soldier40(int(picked.id))
				elif tap and board_start and not _modal_open28() and not (g.has_method("is_input_busy24") and g.is_input_busy24()) and MoveInput28.tap(g, start):
					pass
				elif tap and board_start and not _modal_open28() and not (g.has_method("is_input_busy24") and g.is_input_busy24()) and g.get_viewport().gui_get_hovered_control() == null and g._screen_tile(start).x >= 0:
					# In Move mode, a tap on an empty board tile is a destination even
					# when the larger ally pick halo reaches into that tile.
					if (g.action == "move" and _empty_board(start)) or not _pick_unit27(start):
						var click := InputEventMouseButton.new()
						click.button_index = MOUSE_BUTTON_LEFT; click.pressed = true; click.position = start
						g.input_controls.handle_event(click)
				reset40()
			else:
				pinching = true; moved = true; gesture = "release_pending"; pair_ids.clear()
	elif event is InputEventScreenDrag and fingers.has(event.index):
		var previous: Vector2 = fingers[event.index]
		fingers[event.index] = event.position
		if blocked_until_release: return
		if fingers.size() == 2 and pair_ids.size() == 2:
			var next_distance := _distance()
			var next_angle := _angle()
			var next_center := _center()
			if _pair_allowed():
				if gesture == "two":
					var spread := absf(next_distance - pair_start_distance)
					var rotation := absf(wrapf(next_angle - pair_start_angle, -PI, PI))
					var travel := next_center.distance_to(pair_start_center)
					if rotation >= 0.1 or spread >= 12.0 or travel >= 12.0:
						gesture = "rotate" if rotation / 0.1 >= maxf(spread / 12.0, travel / 12.0) else "pinch" if spread >= travel else "pan"
				# Keep the first deliberate mode for feedback, while supporting W40's
				# combined pinch/twist once the gesture clears the jitter threshold.
				if gesture != "two":
					if pinch_distance > 1.0 and next_distance > 1.0:
						pinch_target = pinched_zoom(pinch_target, pinch_distance, lerpf(pinch_distance, next_distance, cam_sensitivity))
						if g.camera_tween != null and g.camera_tween.is_running(): g.camera_tween.kill()
						g.camera_tween = g.create_tween()
						g.camera_tween.tween_property(g, "zoom", pinch_target, 0.12 / cam_sensitivity).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
					g.yaw = rotate_delta24(g.yaw, wrapf(next_angle - twist_angle, -PI, PI) * cam_sensitivity * (-1.0 if invert_rotate else 1.0))
					_pan(next_center - pair_center)
					_trace40("two_move")
			twist_angle = next_angle
			pinch_distance = next_distance
			pair_center = next_center
		elif not pinching:
			if not moved and start.distance_to(event.position) > THRESHOLD:
				moved = true
				if board_start: _cancel_glide()
			if moved and board_start and not unit_preview_start:
				_pan(event.position - previous)
				_trace40("pan")

func _control_at(node: Node, point: Vector2) -> Control:
	if node == null or not node.is_inside_tree(): return null
	# Descendants outside a clipping container are neither visible nor targets.
	if node is Control:
		if not node.is_visible_in_tree(): return null
		if node.clip_contents and not node.get_global_rect().has_point(point): return null
	var children := node.get_children()
	for i in range(children.size() - 1, -1, -1):
		var hit := _control_at(children[i], point)
		if hit != null: return hit
	if node is Control and node != g.overlay and node.is_visible_in_tree() and node.mouse_filter != Control.MOUSE_FILTER_IGNORE and node.get_global_rect().has_point(point):
		return node
	return null

func _pick_unit27(point: Vector2) -> bool:
	if g.mission.phase != "player" or g.action not in ["free", "move"]: return false
	for enemy in g.mission.living("enemy"):
		if not (bool(enemy.get("spotted", false)) or bool(enemy.get("detected", false)) or bool(enemy.get("awake", false))): continue
		if preload("res://scripts/input_controls.gd").unit_screen_distance(g, point, enemy) < 28.0: return false
	var picked: Dictionary = {}
	var closest := UNIT_PICK_RADIUS27
	for unit in g.mission.living("player"):
		var distance: float = preload("res://scripts/input_controls.gd").unit_screen_distance(g, point, unit)
		if distance < closest:
			closest = distance
			picked = unit
	if picked.is_empty(): return false
	_center_soldier40(int(picked.id))
	return true

func _in_scroll(control: Control) -> bool:
	var ancestor := control
	while ancestor != null:
		if ancestor is ScrollContainer: return true
		ancestor = ancestor.get_parent() as Control
	return false

func _distance() -> float:
	var positions := _pair_points()
	if positions.size() != 2: return 0.0
	return positions[0].distance_to(positions[1])

func _angle() -> float:
	var positions := _pair_points()
	if positions.size() != 2: return 0.0
	return (positions[1] - positions[0]).angle()

func _center() -> Vector2:
	var positions := _pair_points()
	if positions.size() != 2: return Vector2.ZERO
	return (positions[0] + positions[1]) * 0.5

func _empty_board(position: Vector2) -> bool:
	var tile: Vector2i = g._screen_tile(position)
	if tile.x < 0: return false
	for side in ["player", "enemy"]:
		for unit in g.mission.living(side):
			if Vector2i(int(unit.x), int(unit.y)) == tile: return false
	return true
