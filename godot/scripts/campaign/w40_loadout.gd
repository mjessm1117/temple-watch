extends RefCounted
## Geometry shared by the live layout and its phone acceptance checks.

static func safe_rect(view: Vector2, insets: Vector4) -> Rect2:
	return Rect2(Vector2(insets.x, insets.y), Vector2(maxf(0, view.x - insets.x - insets.z), maxf(0, view.y - insets.y - insets.w)))

static func footer_rect(view: Vector2, insets: Vector4) -> Rect2:
	var safe := safe_rect(view, insets)
	return Rect2(Vector2(safe.position.x + 12, safe.end.y - 58), Vector2(maxf(0, safe.size.x - 24), 50))
