extends RefCounted
## The action grid and board share one source of geometry.
static func box(area: Vector2, _plate: Rect2) -> Rect2:
	return preload("res://scripts/hud_phone_layout.gd").boxes(area).tray
