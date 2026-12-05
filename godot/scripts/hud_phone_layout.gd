extends RefCounted
## Layout is expressed in visible pixels, then converted to the HUD canvas.
const ACTION_MIN_SIZE := Vector2(44, 44)

static func pixel() -> float:
	var tree := Engine.get_main_loop() as SceneTree
	return 1.0 / maxf(1.0, tree.root.content_scale_factor) if tree != null else 1.0

static func place(control: Control, box: Rect2) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	control.position = box.position
	control.size = box.size

static func boxes(area: Vector2, count := 18) -> Dictionary:
	var p := pixel()
	var w := area.x / p
	var h := area.y / p
	var portrait := h > w
	var footer := 112.0 if portrait else 58.0
	var columns := maxi(1, floori((w - 16) / 80.0))
	var rows := maxi(2, ceili(float(count) / columns))
	var band := rows * 52.0
	var plate_width := minf(238, w - 8*44 - 7*3 - 128 - 24)
	var squad_left := plate_width + 16
	var top := 106.0 if portrait else 66.0
	var wide_camera := h - footer - band - top < 152
	var rects := {
		"header": Rect2(0, 0, w, top),
		"plate": Rect2(8, h - 54, plate_width if not portrait else w - 144, 50),
		"tray": Rect2(8, h - footer - band, w - 16, band - 4),
		"end": Rect2(w - 128, h - 54, 120, 50),
		"squad": Rect2(squad_left if not portrait else 8, h - 54 if not portrait else h - 106, w - 136 - squad_left if not portrait else w - 16, 48),
		"camera": Rect2(w - 148 if wide_camera else w - 52, top + 4, 140 if wide_camera else 44, 44 if wide_camera else 144),
		"map": Rect2(8, top + 4, w - 68, maxf(20, h - footer - band - top - 12)),
		"radio": Rect2(8, top - 20, w - 88, 18),
		"fps": Rect2(w - 76, top - 20, 68, 18),
		"footer": Rect2(0, h - footer, w, footer)
	}
	for key in rects:
		rects[key] = Rect2(rects[key].position * p, rects[key].size * p)
	return rects
