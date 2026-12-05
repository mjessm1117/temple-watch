extends RefCounted
static func place_tags(h) -> void:
	var tags = h.g.hud_controls.combo_overlay
	if not is_instance_valid(tags): return
	var blocked: Array[Rect2] = []
	for control in [h.overlay.get_node("PhoneTopStrip"), h.ability_tray, h.unit_plate, h.camera_rail, h.odds_plate, h.popup, h.enemy_card, h.end_button]:
		if control.is_visible_in_tree(): blocked.append(control.get_global_rect().grow(2))
	var bounds: Rect2 = h.overlay.get_global_rect().grow(-4)
	for icons in tags.icons.values():
		if icons.is_empty() or not icons[0].visible: continue
		var row: Rect2 = icons[0].get_global_rect()
		for icon in icons: row = row.merge(icon.get_global_rect())
		var above_head := Rect2(bounds.position, Vector2(bounds.size.x, minf(bounds.end.y, row.end.y) - bounds.position.y))
		if above_head.size.y < row.size.y:
			for icon in icons: icon.hide()
			continue
		var at := preload("res://scripts/w38hit_feedback.gd").safe_position(row.position, row.size, above_head, blocked)
		var shifted := Rect2(at, row.size)
		var fits: bool = bounds.encloses(shifted) and not blocked.any(func(box: Rect2) -> bool: return box.intersects(shifted))
		for icon in icons:
			icon.visible = fits
			icon.global_position += at - row.position
		if fits: blocked.append(shifted.grow(2))
