extends RefCounted
## Concurrent impact accents and safe floating results; never holds the enemy loop.

static func miss_endpoint(from: Vector3, to: Vector3) -> Vector3:
	var direction := (to - from).normalized()
	return to + direction * 1.35 + direction.cross(Vector3.UP).normalized() * 0.55

static func result_kind(event: Dictionary) -> String:
	var outcome := str(event.get("outcome", ""))
	if "deflected" in outcome: return "DEFLECT"
	if bool(event.get("killed", false)): return "KILL"
	if int(event.get("damage", 0)) > 0:
		return "CRIT" if outcome == "crits" else "GRAZE" if outcome == "grazes" else "HIT"
	return "PUSH" if str(event.get("mode", "")) == "push" else "MISS"

static func show_result(game: Node3D, event: Dictionary, at: Vector3) -> void:
	var result := result_kind(event)
	var damage := int(event.get("damage", 0))
	var phone = game.hud_controls.phone if game.hud_controls != null else null
	var has_bar: bool = phone != null and phone.has_method("w38bar_show_impact_result")
	if has_bar:
		var actor: Dictionary = game.mission.unit_by_id(int(event.actor))
		phone.call("w38bar_show_impact_result", str(actor.get("name", "")), result, damage)
	if bool(event.get("killed", false)):
		game.set_meta("w42_kill_impact_ms", Time.get_ticks_msec())
		if game.action_camera and not game.cam.skip_requested and str(event.get("mode", "")) == "shoot" and not game.playing_enemy_events:
			game.set_meta("w42_kill_slow_active", true)
			preload("res://scripts/w42_kill_timing.gd").begin(game)
			game.get_tree().create_timer(0.5, true, false, true).timeout.connect(func() -> void:
				if is_instance_valid(game) and game.has_meta("w42_kill_slow_active"):
					preload("res://scripts/w42_kill_timing.gd").end(game)
					game.remove_meta("w42_kill_slow_active"))
	if damage > 0:
		preload("res://scripts/w42_hp_drain.gd").present(game, event, at)
	var phone_pop := has_bar
	var word := "KILLED" if phone_pop and result == "KILL" else "GRAZED\n%d" % damage if phone_pop and result == "GRAZE" else "%d" % damage if phone_pop and damage > 0 else "%s -%d" % [result, damage] if damage > 0 else "MISSED" if phone_pop and result == "MISS" else result
	var accent := result in ["CRIT", "KILL"]
	var color := Color("ff554f") if phone_pop and result == "KILL" else Color("ffd45b") if result == "CRIT" else Color("a8eaff") if result in ["DEFLECT", "GRAZE"] else Color.WHITE
	var label: Label = game.fx.float_text(at + Vector3.UP * 0.6, word, color, accent, phone_pop)
	if label == null: return
	if phone_pop:
		label.add_theme_font_override("font", preload("res://assets/fonts/NotoSans-Bold.ttf"))
		label.add_theme_font_size_override("font_size", 43 if result == "CRIT" else 39 if result == "KILL" else 36 if damage > 0 else 29)
	label.add_theme_color_override("font_outline_color", Color("101c2a"))
	label.add_theme_constant_override("outline_size", 4)
	label.add_to_group("w42_phone_results" if phone_pop else "w38_impact_results")
	label.set_meta("result", result)
	label.set_meta("damage", damage)
	label.set_meta("actor_id", int(event.actor))
	label.set_meta("target_id", int(event.target))
	position_label(label, label.global_position, game)
	if phone_pop and int(event.get("armor_lost", 0)) > 0:
		var shred: Label = game.fx.float_text(at + Vector3.UP * 0.25, "ARMOR SHREDDED", Color("f0c68b"), false, true)
		if shred != null:
			shred.add_theme_font_override("font", preload("res://assets/fonts/NotoSans-Bold.ttf"))
			shred.add_to_group("w42_phone_results")
			shred.set_meta("target_id", int(event.target))
			position_label(shred, shred.global_position, game)

static func marker(camera: Camera3D, at: Vector3, result: String) -> Line2D:
	if camera == null or not is_instance_valid(camera) or camera.is_position_behind(at): return null
	var line := Line2D.new()
	line.name = "W38" + result.capitalize() + "Accent"
	line.width = 2.5
	line.antialiased = true
	line.default_color = Color("ffca70") if result == "CRIT" else Color("a8eaff") if result == "DEFLECT" else Color("e8d4af")
	# Open chevron = passed shot; bent spark = deflection; diamond = critical contact.
	line.points = PackedVector2Array([Vector2(-8, -6), Vector2(0, 0), Vector2(-8, 6)])
	if result == "DEFLECT": line.points = PackedVector2Array([Vector2(-10, 5), Vector2(-2, -5), Vector2(3, 2), Vector2(11, -8)])
	elif result == "CRIT": line.points = PackedVector2Array([Vector2(0, -14), Vector2(12, 0), Vector2(0, 14), Vector2(-12, 0), Vector2(0, -14)])
	line.position = camera.unproject_position(at)
	line.set_meta("world_pos", at)
	line.set_meta("result", result)
	camera.get_viewport().add_child(line)
	line.add_to_group("w38_impact_marks")
	var tween := line.create_tween().set_parallel(true)
	tween.tween_property(line, "scale", Vector2.ONE * 1.3, 0.24)
	tween.tween_property(line, "modulate:a", 0.0, 0.16).set_delay(0.14)
	tween.chain().tween_callback(line.queue_free)
	return line

static func dodge(view: Node3D, shooter: Vector3, camera: Camera3D, deflect: bool) -> void:
	if not view.alive or view.downed or view.model == null: return
	if view.motion != null and view.motion.is_running(): return
	# Retain the near-miss flinch while translating away from the missed path.
	view.flinch24()
	if view.impact_motion35 != null and view.impact_motion35.is_running(): return
	var direction := (view.global_position - shooter).normalized()
	var away := -direction.cross(Vector3.UP).normalized()
	if away.length_squared() < 0.01: away = Vector3.RIGHT
	var pixel_world := 0.02
	if camera != null:
		var height := maxf(1.0, camera.get_viewport().get_visible_rect().size.y)
		pixel_world = camera.size / height if camera.projection == Camera3D.PROJECTION_ORTHOGONAL else 2.0 * camera.global_position.distance_to(view.global_position) * tan(deg_to_rad(camera.fov) * 0.5) / height
	var origin: Vector3 = view.model.position
	var local_away: Vector3 = view.global_basis.inverse() * away
	view.impact_motion35 = view._paced_tween()
	view.impact_motion35.tween_property(view.model, "position", origin + local_away * pixel_world * (5.0 if deflect else 10.0), 0.07).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	view.impact_motion35.tween_property(view.model, "position", origin, 0.18).set_trans(Tween.TRANS_SINE)

static func _block(control: Variant, blocks: Array[Rect2]) -> void:
	if control is Control and is_instance_valid(control) and control.is_visible_in_tree() and control.modulate.a > 0.01:
		blocks.append(control.get_global_rect().grow(6.0))

static func blockers(game: Node, label: Label) -> Array[Rect2]:
	var blocks: Array[Rect2] = []
	if game == null: return blocks
	# Newer results yield to older ones, so rapid shots cannot stack their numbers.
	for other in label.get_tree().get_nodes_in_group("w38_impact_results"):
		if other.get_instance_id() < label.get_instance_id(): _block(other, blocks)
	for other in label.get_tree().get_nodes_in_group("w42_phone_results"):
		if other != label and other.get_instance_id() < label.get_instance_id(): _block(other, blocks)
	var comms = game.get_meta("story_comms") if game.has_meta("story_comms") else null
	if comms != null: _block(comms.card, blocks)
	_block(game.get("objective_label"), blocks)
	var controls = game.get("hud_controls")
	var phone = controls.phone if controls != null else null
	if phone != null:
		for key in ["objective_summary", "ability_tray", "unit_card", "target_card", "end_button", "menu_button", "popup", "enemy_card"]:
			_block(phone.get(key), blocks)
		if phone.get("alerts") != null: _block(phone.alerts.card, blocks)
	if game.has_meta("w31e_actor_card"): _block(game.get_meta("w31e_actor_card"), blocks)
	var overlay: Control = game.get("overlay")
	var camera: Camera3D = game.get("camera")
	if overlay != null and camera != null:
		var cue := overlay.get_node_or_null("ObjectiveCue36")
		if cue != null:
			var value: Dictionary = cue.get("cue")
			if not value.is_empty():
				# Match the edge objective's drawn text bounds (it is not a Label control).
				var font := ThemeDB.fallback_font
				var width := font.get_string_size("^^ %s %d TILES" % [value.title, int(value.distance)], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
				var pos: Vector2 = value.point - value.direction * 22.0 - Vector2(width * 0.5, -5.0)
				var size := overlay.get_viewport_rect().size
				pos.x = clampf(pos.x, 8.0, size.x - width - (8.0 if size.x < size.y else 74.0))
				if size.x < size.y: pos.x = maxf(pos.x, size.x * 0.43)
				pos.y = clampf(pos.y, 75.0, size.y - 130.0)
				blocks.append(Rect2(pos - Vector2(0, 20), Vector2(width, 25)).grow(6))
			var world: Label3D = cue.get("world_label")
			if world != null and world.is_visible_in_tree():
				var center := camera.unproject_position(world.global_position)
				blocks.append(Rect2(center - Vector2(70, 16), Vector2(140, 32)))
		for key in ["actor_id", "target_id"]:
			var id := int(label.get_meta(key, -1))
			var views = game.get("views")
			if views is Dictionary and views.has(id) and is_instance_valid(views[id]):
				var point := camera.unproject_position(views[id].global_position + Vector3.UP)
				blocks.append(Rect2(point - Vector2(16, 24), Vector2(32, 48)))
	return blocks

static func position_label(label: Label, preferred: Vector2, game: Node) -> void:
	var viewport := label.get_viewport_rect().size
	var margins := preload("res://scripts/phone_layout.gd").safe_margins(viewport)
	var bounds := Rect2(Vector2(margins.x + 8, margins.y + 8), viewport - Vector2(margins.x + margins.z + 16, margins.y + margins.w + 16))
	var size := label.get_combined_minimum_size()
	label.size = size
	var blocks := blockers(game, label)
	var position := safe_position(preferred, size, bounds, blocks)
	label.global_position = position

static func safe_position(preferred: Vector2, size: Vector2, bounds: Rect2, blocks: Array[Rect2]) -> Vector2:
	var limit := bounds.end - size
	var base := preferred.clamp(bounds.position, limit)
	if not blocks.any(func(block: Rect2) -> bool: return block.intersects(Rect2(base, size))): return base
	var xs := [base.x, bounds.position.x, limit.x]
	var ys := [base.y, bounds.position.y, limit.y]
	for block in blocks:
		xs.append(clampf(block.position.x - size.x, bounds.position.x, limit.x))
		xs.append(clampf(block.end.x, bounds.position.x, limit.x))
		ys.append(clampf(block.position.y - size.y, bounds.position.y, limit.y))
		ys.append(clampf(block.end.y, bounds.position.y, limit.y))
	var best := base
	var best_score := INF
	for x in xs:
		for y in ys:
			var point := Vector2(x, y)
			var score := point.distance_squared_to(preferred)
			if score >= best_score: continue
			var rect := Rect2(point, size)
			if blocks.any(func(block: Rect2) -> bool: return block.intersects(rect)): continue
			best = point
			best_score = score
	return best
