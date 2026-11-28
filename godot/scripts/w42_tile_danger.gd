extends RefCounted
## Destination-only cover and incoming fire, using the same shot odds as combat.
const Shot = preload("res://scripts/shot.gd")

class Overlay extends Control:
	var data: Dictionary = {"cover": 0, "flanked": false, "threats": []}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(170, 86)
		size = custom_minimum_size

	func set_report(value: Dictionary) -> void:
		data = value
		queue_redraw()

	func _draw() -> void:
		var cover := int(data.get("cover", 0))
		var flank := bool(data.get("flanked", false))
		var shield_color := Color("ff675b") if flank or cover == 0 else Color("e9fbff") if cover >= 40 else Color("ffde81")
		var points := PackedVector2Array([Vector2(4, 3), Vector2(32, 3), Vector2(30, 24), Vector2(18, 35), Vector2(6, 24)])
		draw_colored_polygon(points, Color("162431"))
		draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[4], points[0]]), shield_color, 2.5)
		if cover >= 40:
			draw_colored_polygon(PackedVector2Array([Vector2(9, 7), Vector2(27, 7), Vector2(25, 21), Vector2(18, 28), Vector2(11, 21)]), shield_color)
		elif cover >= 20:
			draw_colored_polygon(PackedVector2Array([Vector2(9, 7), Vector2(18, 7), Vector2(18, 28), Vector2(11, 21)]), shield_color)
		if flank: draw_line(Vector2(8, 29), Vector2(28, 7), Color("ff675b"), 3)
		var font := ThemeDB.fallback_font
		var state := "FLANKED" if flank else "FULL" if cover >= 40 else "HALF" if cover >= 20 else "OPEN"
		_text(font, Vector2(0, 0), state, 13, shield_color)
		var threats: Array = data.get("threats", [])
		for i in threats.size():
			var threat: Dictionary = threats[i]
			var column := i / 3
			var row := i % 3
			var at := Vector2(59 + column * 75, 6 + row * 23)
			var helmet := PackedVector2Array([at + Vector2(-9, 3), at + Vector2(-7, -4), at + Vector2(-3, -8), at + Vector2(4, -8), at + Vector2(9, -2), at + Vector2(8, 5), at + Vector2(4, 9), at + Vector2(-6, 9)])
			draw_colored_polygon(helmet, Color("ff514d"))
			draw_rect(Rect2(at + Vector2(-6, -2), Vector2(12, 4)), Color("182532"))
			_text(font, at + Vector2(15, 6), "%d%%" % int(threat.hit), 15, Color("ffe5df"))

	func _text(font: Font, at: Vector2, value: String, size_value: int, tint: Color) -> void:
		draw_string_outline(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_value, 4, Color("162431"))
		draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_value, tint)

static func report(m: RefCounted, actor: Dictionary, tile: Vector2i) -> Dictionary:
	var result := {"cover": 0, "flanked": false, "threats": []}
	if actor.is_empty() or not m.in_bounds(tile): return result
	var probe := actor.duplicate()
	probe.x = tile.x; probe.y = tile.y
	var weakest := 40
	for enemy in m.living("enemy"):
		if not bool(enemy.get("awake", false)) or not (bool(enemy.get("spotted", false)) or bool(enemy.get("detected", false))): continue
		var shot: Dictionary = Shot.calculate(m, enemy, probe)
		if not bool(shot.los) or not bool(shot.range_ok): continue
		weakest = mini(weakest, int(shot.cover))
		result.flanked = bool(result.flanked) or bool(shot.flanked)
		result.threats.append({"id": int(enemy.id), "hit": int(shot.hit), "flanked": bool(shot.flanked)})
	if not result.threats.is_empty():
		result.cover = weakest
	else:
		for direction in Shot.DIRS: result.cover = maxi(int(result.cover), Shot.cover(m, tile, tile + direction * 2))
	return result
