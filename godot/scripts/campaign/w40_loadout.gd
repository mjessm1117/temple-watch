extends RefCounted
## Geometry shared by the live layout and its phone acceptance checks.

static func safe_rect(view: Vector2, insets: Vector4) -> Rect2:
	return Rect2(Vector2(insets.x, insets.y), Vector2(maxf(0, view.x - insets.x - insets.z), maxf(0, view.y - insets.y - insets.w)))

static func footer_rect(view: Vector2, insets: Vector4) -> Rect2:
	return preload("res://scripts/campaign/loadout_phone_layout.gd").geometry(view, insets).footer
