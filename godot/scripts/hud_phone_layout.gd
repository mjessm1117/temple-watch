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
		var plate_y := h - 150.0
		return {"header": Rect2(0,0,w,52), "plate": Rect2(8,plate_y,w-16,70),
			"tray": Rect2(8,76,132,minf(276,plate_y-84)), "end": Rect2(w-136,h-70,128,62),
			"camera": Rect2(w-52,76,44,148), "map": Rect2(148,76,maxf(0,w-208),maxf(0,plate_y-84))}
	var side := clampf(w * 0.24, 220, 246)
	var plate_height := 52.0 if h < 300 else 64.0
	var top := 48.0 if h < 300 else 54.0
	return {"header": Rect2(0,0,w,52), "plate": Rect2(8,h-plate_height,side,plate_height),
		"tray": Rect2(8,top,132,maxf(44,h-plate_height-8-top)), "end": Rect2(w-132,h-64,124,56),
		"camera": Rect2(w-52,62,44,148), "map": Rect2(148,62,maxf(0,w-208),maxf(0,h-plate_height-70))}
