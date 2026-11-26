extends RefCounted
## Battle HUD coordinates are phone CSS points after Window.content_scale_factor.
const ACTION_MIN_SIZE := Vector2(67, 56)

static func place(control: Control, box: Rect2) -> void:
	control.anchor_left = 0.0; control.anchor_right = 0.0
	control.anchor_top = 0.0; control.anchor_bottom = 0.0
	control.offset_left = box.position.x; control.offset_top = box.position.y
	control.offset_right = box.end.x; control.offset_bottom = box.end.y

static func boxes(size: Vector2) -> Dictionary:
	var w := size.x
	var h := size.y
	if h > w:
		return {"header": Rect2(0,0,w,52), "plate": Rect2(8,h-350,w-16,70),
			"tray": Rect2(8,h-274,w-16,196), "end": Rect2(w-136,h-70,128,62),
			"camera": Rect2(w-52,62,44,148), "map": Rect2(8,62,w-68,maxf(0,h-420))}
	var side := minf(360.0, w * 0.48)
	return {"header": Rect2(0,0,w,48), "plate": Rect2(8,h-72,side,64),
		"tray": Rect2(8,54,side,maxf(44,h-134)), "end": Rect2(w-132,h-64,124,56),
		"camera": Rect2(w-52,56,44,148), "map": Rect2(side+16,54,maxf(0,w-side-76),maxf(0,h-134))}
