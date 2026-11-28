extends RefCounted
## Coordinate the kill slowdown with FX hit-stop so both restore game speed.

static func begin(game: Node3D) -> void:
	var fx: Node3D = game.fx
	if fx._kill_slow_active: return
	fx._kill_slow_before = fx._time_scale_before if fx._hit_stop_serial != 0 else Engine.time_scale
	fx._kill_slow_active = true
	if fx._hit_stop_serial != 0: fx._time_scale_before = 0.35
	else: Engine.time_scale = 0.35

static func end(game: Node3D) -> void:
	var fx: Node3D = game.fx
	if not fx._kill_slow_active: return
	fx._kill_slow_active = false
	if fx._hit_stop_serial != 0: fx._time_scale_before = fx._kill_slow_before
	else: Engine.time_scale = fx._kill_slow_before
