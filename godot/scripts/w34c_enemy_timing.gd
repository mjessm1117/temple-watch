extends RefCounted
## Enemy presentation timing and visibility; combat decisions stay in the mission.
## Wall-clock readability floors, measured AFTER the outcome appears. Tap removes
## travel/ordinary waits but retains a readable result, including decisive hits.
const MIN_DRAMA := 0.4
const RESULT_HOLD := 0.38
const MISS_HOLD := 0.20
const DECISIVE_HOLD := 0.58
const FAST_RESULT_HOLD := 0.22
const FAST_DECISIVE_HOLD := 0.45
const FAST_MISS_HOLD := 0.12
const MOVE_SPEED := 1.5
const QUIET_WAIT_SCALE := 0.5

static func result_hold(event: Dictionary, fast: bool) -> float:
	var outcome := str(event.get("outcome", ""))
	var decisive := bool(event.get("killed", false)) or outcome == "crits" or "deflected" in outcome
	if decisive: return FAST_DECISIVE_HOLD if fast else DECISIVE_HOLD
	if "miss" in outcome: return FAST_MISS_HOLD if fast else MISS_HOLD
	return FAST_RESULT_HOLD if fast else RESULT_HOLD

static func move_speed_scale() -> float:
	return float(preload("res://scripts/campaign/strat_preferences.gd").get_value("speed")) * RescueSettings.enemy_speed() * MOVE_SPEED

static func on_screen(game: Node3D, point: Vector3) -> bool:
	if game.camera == null or game.camera.is_position_behind(point + Vector3.UP): return false
	var screen: Vector2 = game.camera.unproject_position(point + Vector3.UP)
	var size: Vector2 = game.get_viewport().get_visible_rect().size
	return screen.x >= 0.0 and screen.y >= 0.0 and screen.x <= size.x and screen.y <= size.y

static func visible_move(game: Node3D, from: Vector3, points: Array[Vector3]) -> bool:
	if on_screen(game, from): return true
	for point in points:
		if on_screen(game, point): return true
	return false
