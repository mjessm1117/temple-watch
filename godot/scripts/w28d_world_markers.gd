extends RefCounted
## Screen-sized world pips: camera zoom and DPR do not enlarge HUD collisions.
const Phone = preload("res://scripts/phone_layout.gd")
const PIP_CSS := Vector2(24, 10)
const HOLD_CSS := Vector2(92, 20)

static func css_to_view(game) -> Vector2:
	var logical := Phone.logical_size(Phone.window_size())
	var viewport: Vector2 = game.get_viewport().get_visible_rect().size
	return Vector2(viewport.x / maxf(1, logical.x), viewport.y / maxf(1, logical.y))

static func marker_rect(point: Vector2, css_size: Vector2, css_scale: Vector2) -> Rect2:
	var size := css_size * css_scale
	return Rect2(point - size * 0.5, size)

static func inside_map(box: Rect2, map: Rect2, occupied: Array[Rect2] = []) -> bool:
	if not map.encloses(box): return false
	for used in occupied:
		if used.grow(2).intersects(box): return false
	return true

static func pixels_per_world(camera: Camera3D, point: Vector3) -> float:
	return maxf(0.01, camera.unproject_position(point + camera.global_basis.x.normalized()).distance_to(camera.unproject_position(point)))

static func update(game, hud) -> void:
	if not is_instance_valid(game.camera): return
	var map: Rect2 = hud.hud_safe_rect28()
	var scale := css_to_view(game)
	var occupied: Array[Rect2] = []
	# Revisit generated map labels after presentation rebuilds; a one-shot flag left
	# replacement labels at their original oversized dimensions.
	for node in game.find_children("*", "Label3D", true, false):
		var hold: bool = node.text == "HOLD ZONE"
		if not hold and str(node.name) not in ["MoveCost28", "EvacMarker28", "ObjectiveWorld36"]: continue
		var world: Vector3 = node.global_position
		var point: Vector2 = game.camera.unproject_position(world)
		var font: Font = node.font if node.font != null else ThemeDB.fallback_font
		var glyph_width := font.get_string_size(str(node.text), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 8
		var box := marker_rect(point, Vector2(glyph_width, 22), scale)
		node.fixed_size = false; node.font_size = 16; node.outline_size = 2
		node.pixel_size = (14.0 * scale.y) / (16.0 * pixels_per_world(game.camera, world))
		# Dynamic label owners restore their own visibility every frame. HOLD is
		# static and must be reconsidered after every camera move ourselves.
		node.visible = (hold or node.visible) and not game.camera.is_position_behind(world) and inside_map(box, map)
		if node.visible: occupied.append(box)
	var ids: Array = game.views.keys()
	ids.sort_custom(func(a, b): return a == game.selected_id or (b != game.selected_id and int(a) < int(b)))
	var geometry: Array[Dictionary] = []
	for id in ids:
		var view = game.views[id]
		if view.status_label != null: view.status_label.hide()
		if view.side_badge26 == null: continue
		var pip: Sprite3D = view.side_badge26
		pip.fixed_size = false
		pip.position = Vector3(-0.06, 2.18, 0)
		var world: Vector3 = pip.global_position
		var point: Vector2 = game.camera.unproject_position(world)
		var box := marker_rect(point, PIP_CSS, scale)
		var texture_width := float(pip.texture.get_width()) if pip.texture != null else 120.0
		pip.pixel_size = PIP_CSS.x * scale.x / (texture_width * pixels_per_world(game.camera, world))
		var unit: Dictionary = game.mission.unit_by_id(int(id))
		var free: bool = not game.camera.is_position_behind(world) and int(unit.get("hp", 0)) > 0 and inside_map(box, map, occupied)
		pip.visible = free
		if free: occupied.append(box)
		if view.watch_eye != null and view.watch_eye.visible:
			var eye: Sprite3D = view.watch_eye
			eye.fixed_size = false
			var eye_point: Vector2 = game.camera.unproject_position(eye.global_position)
			var eye_box := marker_rect(eye_point, Vector2(16, 10), scale)
			eye.pixel_size = 16.0 * scale.x / (32.0 * pixels_per_world(game.camera, eye.global_position))
			eye.visible = inside_map(eye_box, map)
		geometry.append({"id":id, "visible":free, "rect":box, "css_size":PIP_CSS, "map":map})
	_update_cover_markers(game, map, scale, occupied)
	game.set_meta("w40_marker_geometry", geometry)

static func _update_cover_markers(game, map: Rect2, css_scale: Vector2, occupied: Array[Rect2]) -> void:
	# Range-grid shields are world meshes rather than unit sprites. Scale each
	# billboard at its own camera depth and cull the complete glyph near the HUD.
	for node in game.find_children("*Cover33", "MultiMeshInstance3D", true, false):
		if not node.visible or node.multimesh == null or node.multimesh.mesh == null: continue
		if node.material_override is StandardMaterial3D:
			node.material_override.billboard_keep_scale = true
		var mesh: MultiMesh = node.multimesh
		var bounds: AABB = mesh.mesh.get_aabb()
		for i in mesh.instance_count:
			var transform := mesh.get_instance_transform(i)
			var world: Vector3 = node.global_transform * transform.origin
			var point: Vector2 = game.camera.unproject_position(world)
			var box := marker_rect(point, Vector2(16, 18), css_scale)
			var fits: bool = not game.camera.is_position_behind(world) and inside_map(box, map, occupied)
			var world_scale := cover_scale(game.camera, world, bounds.size.x, css_scale.x) if fits else 0.0
			transform.basis = Basis.from_scale(Vector3.ONE * world_scale)
			mesh.set_instance_transform(i, transform)
			if fits: occupied.append(box)

static func cover_scale(camera: Camera3D, world: Vector3, mesh_width: float, css_scale: float) -> float:
	return 16.0 * css_scale / (maxf(0.01, mesh_width) * pixels_per_world(camera, world))
