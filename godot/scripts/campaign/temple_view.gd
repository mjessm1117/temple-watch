extends Control
## A persistent 3D viewport with projected, keyboard-accessible room hit targets.
class NameInk extends Control:
	var rows: Array[Dictionary] = []
	func _draw() -> void:
		for row in rows:
			draw_rect(row.area, Color(0.018, 0.045, 0.057, 0.82))
			draw_string(row.font, row.area.position + Vector2(5, 2 + row.font.get_ascent(14)), row.title,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("e5f6fa"))

signal room_selected(id: String, tab: String)
signal room_hovered(description: String)
const Prefs = preload("res://scripts/campaign/strat_preferences.gd")
const Rooms = preload("res://scripts/campaign/temple_rooms.gd")
const Geometry = preload("res://scripts/campaign/temple_geometry.gd")
const Plates = preload("res://scripts/campaign/home13_room_plates.gd")
const PhoneNames = preload("res://scripts/home14_room_names.gd")
const RoomNames = preload("res://scripts/campaign/home14_room_names.gd")
const UI = preload("res://scripts/campaign/ui.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Show16Rooms = preload("res://scripts/show16_rooms.gd")
const Stage25 = preload("res://scripts/w25_temple_stage.gd")
var viewport: SubViewport
var camera: Camera3D
var world: Node3D
var temple: Node3D
var galaxy: Node3D
var art: RefCounted
var rooms: Dictionary = {}
var buttons: Dictionary = {}
var cutaway_labels: Dictionary = {}
var name_ink: NameInk
var cell_nodes: Dictionary = {}
var time := 0.0
var hovered := ""
var sound: AudioStreamPlayer
var phone_names: Control
var state: Dictionary
var badges: Dictionary = {}
var priority_key := ""
var focused_room := ""
var highlighted_room := ""
var last_highlight_usec := 0
var camera_tween: Tween
var camera_home := Vector3(0, 17.3, 42)
var camera_home_size := 21.0
var ui_safe_rect := Rect2()
var stage25: RefCounted

func set_ui_safe_rect(rect: Rect2) -> void:
	if ui_safe_rect == rect: return
	ui_safe_rect = rect
	if camera == null: return
	if focused_room != "": focus_room(focused_room)
	else: restore_camera()

func _clear_area() -> Rect2:
	var area := Rect2(Vector2.ZERO, size)
	if ui_safe_rect.size.x <= 0 or ui_safe_rect.size.y <= 0: return area
	var covered := area.intersection(ui_safe_rect)
	if not covered.has_area(): return area
	var strips := [Rect2(Vector2.ZERO, Vector2(size.x, covered.position.y)),
		Rect2(Vector2(0, covered.end.y), Vector2(size.x, size.y - covered.end.y)),
		Rect2(Vector2.ZERO, Vector2(covered.position.x, size.y)),
		Rect2(Vector2(covered.end.x, 0), Vector2(size.x - covered.end.x, size.y))]
	var best := Rect2()
	for strip in strips:
		if strip.get_area() > best.get_area(): best = strip
	return best if best.has_area() else area

func _framed_position(at: Vector3, framing_size: float) -> Vector3:
	var area := _clear_area()
	var center := area.get_center() / size if size.x > 0 and size.y > 0 else Vector2(0.5, 0.5)
	var aspect := size.x / maxf(size.y, 1.0)
	var base := Vector3(at.x, camera_home.y + (at.y - 5.8), camera_home.z)
	return base - camera.global_transform.basis.x * ((center.x - 0.5) * framing_size * aspect) + camera.global_transform.basis.y * ((center.y - 0.5) * framing_size)

func setup(save_state: Dictionary, room_badges: Dictionary = {}) -> void:
	state = save_state
	badges = room_badges
	for key in ["Galaxy", "Research", "Roster", "Build", "Command"]:
		if badges.has(key): priority_key = key; break
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var container := SubViewportContainer.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true; container.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(container)
	viewport = SubViewport.new(); viewport.size = Vector2i(1366, 768)
	viewport.own_world_3d = true; viewport.msaa_3d = Viewport.MSAA_2X; container.add_child(viewport)
	world = Node3D.new(); viewport.add_child(world)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("060e14")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("a6bfc9"); env.environment.ambient_light_energy = 0.32
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled = true; env.environment.glow_intensity = 0.6
	world.add_child(env)
	var key := DirectionalLight3D.new(); key.rotation_degrees = Vector3(-42, -28, 0)
	key.light_color = Color("b5d7e6"); key.light_energy = 1.0; world.add_child(key)
	var rim := DirectionalLight3D.new(); rim.rotation_degrees = Vector3(-15, 155, 0)
	rim.light_color = Color("d6b68a"); rim.light_energy = 0.6; world.add_child(rim)
	camera = Camera3D.new(); camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = (76.0 if size.x < size.y else 21.0) if Phone.narrow(Phone.window_size()) else 31.5; camera_home_size = camera.size
	world.add_child(camera); camera.current = true
	camera.position = camera_home; camera.look_at(Vector3(0, 5.8, 0))
	art = Geometry.new(); galaxy = art.galaxy(world, false)
	temple = Node3D.new(); temple.name = "TempleCutaway"; world.add_child(temple)
	art.architecture(temple)
	for row in Rooms.ROOMS:
		if row[0] == "war" and state.get("slots", {}).has("t0"): continue
		if row[3] != "" and preload("res://scripts/campaign/strat_base.gd").slot_of(state, row[3]) == "":
			var home: String = preload("res://scripts/campaign/data.gd").get_table("temple", "WING_HOME")[row[3]]
			if state.get("slots", {}).has(home) and state.slots[home] != row[3]: continue
		var info: Dictionary = Rooms.describe(row, state); rooms[info.id] = info
		if info.id in ["a0", "a1"] and state.get("slots", {}).has(info.id):
			rooms.erase(info.id); continue
		if Prefs.get_value("cb"): info.color = Color("70baff") if info.built else Color("eeac65")
		cell_nodes[info.id] = art.room(temple, info)
		_make_button(info)
	if Phone.narrow(Phone.window_size()):
		phone_names = PhoneNames.new(); phone_names.buttons = buttons; phone_names.rooms = rooms; add_child(phone_names)
		phone_names.hide()
	if Phone.narrow(Phone.window_size()) and size.x < 1100:
		name_ink = NameInk.new()
		name_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(name_ink)
		name_ink.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.batch_static(temple)
	var jedi_actors: Array[Node3D] = Show16Rooms.populate(cell_nodes, rooms, state, RenderingServer.get_current_rendering_method() == "gl_compatibility")
	stage25 = Stage25.new()
	stage25.setup(art, cell_nodes, rooms, state, jedi_actors)
	if Phone.narrow(Phone.window_size()):
		for actor in jedi_actors:
			var room_id := actor.get_parent().name
			var portrait := TextureRect.new()
			portrait.name = "JediFace_" + str(actor.get_meta("show16_jedi"))
			portrait.texture = load("res://assets/portraits/jedi/%s.png" % actor.get_meta("show16_jedi"))
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			portrait.position = Vector2(2, 0)
			portrait.size = Vector2(19, 23)
			buttons[room_id].add_child(portrait)
	sound = AudioStreamPlayer.new(); sound.volume_db = -30; add_child(sound)
	var synth := preload("res://scripts/audio.gd").new()
	sound.stream = synth._synthesize("click"); synth.free()
	resized.connect(_project_rooms)
	_project_rooms()

func _make_button(info: Dictionary) -> void:
	var b := Button.new(); b.name = "Room_" + str(info.id); b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if Phone.narrow(Phone.window_size()): b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.tooltip_text = "%s\n%s%s\nOpen %s" % [info.name, info.detail, " · " + str(info.module) if info.module != "" else "", info.tab]
	if not Prefs.get_value("tips"): b.tooltip_text = ""
	for style_name in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new(); style.bg_color = Color(0.1, 0.4, 0.46, 0.16 if style_name != "normal" else 0)
		style.border_color = Color("7bdce4") if style_name != "normal" else Color("a68c64" if not info.built else "386873")
		style.set_border_width_all(1); style.set_corner_radius_all(2); b.add_theme_stylebox_override(style_name, style)
	add_child(b); buttons[info.id] = b
	if not info.built: b.add_child(preload("res://scripts/campaign/home_room_outline.gd").new())
	var name_label := Label.new(); name_label.text = str(PhoneNames.SHORT.get(str(info.id), str(info.name).to_upper())) if Phone.narrow(Phone.window_size()) else str(info.name).to_upper()
	name_label.add_theme_font_size_override("font_size", 12 if Phone.narrow(Phone.window_size()) else 10 if info.kind in ["spire", "council"] else 11)
	name_label.add_theme_color_override("font_color", info.color if info.built else Color("e0c49a"))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	name_label.offset_top = 2; name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(name_label)
	var line := Label.new()
	line.text = str(info.status) if info.built else "BUILDING" if info.status == "Under construction" else "SEALED · EXCAVATE" if info.kind == "vault" else "BUILD HERE" if info.kind in ["spire", "annex"] or info.wing != "" else str(info.status)
	if info.wing != "" and info.built: line.text += " · %d staff" % int(info.staff)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size", 10)
	line.add_theme_color_override("font_color", Color("e3c384") if info.built else Color("c5ae88"))
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	line.offset_top = -17
	line.offset_bottom = -1; line.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(line)
	if info.built and str(info.battle_plate) != "":
		var battle_line := Label.new(); battle_line.name = "BattleBonus"
		battle_line.text = str(info.battle_plate)
		battle_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		battle_line.add_theme_font_size_override("font_size", 9)
		battle_line.add_theme_color_override("font_color", Color("88dfbd"))
		battle_line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		battle_line.offset_top = -32; battle_line.offset_bottom = -17
		var battle_plate := StyleBoxFlat.new(); battle_plate.bg_color = Color(0.018, 0.045, 0.057, 0.96)
		battle_plate.set_corner_radius_all(2); battle_line.add_theme_stylebox_override("normal", battle_plate)
		battle_line.add_theme_color_override("font_shadow_color", Color("02090c"))
		battle_line.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(battle_line)
		battle_line.hide()
	for label in [name_label, line]:
		var plate := StyleBoxFlat.new(); plate.bg_color = Color(0.018, 0.045, 0.057, 0.82)
		plate.set_corner_radius_all(2); label.add_theme_stylebox_override("normal", plate)
	for label in [name_label, line]:
		label.add_theme_color_override("font_shadow_color", Color("02090c"))
		label.add_theme_constant_override("shadow_offset_x", 1); label.add_theme_constant_override("shadow_offset_y", 1)
	name_label.name = "RoomName"; line.name = "RoomDetail"
	if not info.built and str(info.status) != "Under construction":
		line.text = ""
		line.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	if Phone.narrow(Phone.window_size()) and size.x < size.y and info.built:
		# Portrait's Rooms list hides room targets, but the cutaway still needs names.
		var cutaway_name := Label.new()
		cutaway_name.name = "CutawayName_" + str(info.id)
		cutaway_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cutaway_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cutaway_name.add_theme_stylebox_override("normal", name_label.get_theme_stylebox("normal"))
		cutaway_name.add_theme_color_override("font_shadow_color", Color("02090c"))
		cutaway_name.add_theme_constant_override("shadow_offset_x", 1)
		cutaway_name.add_theme_constant_override("shadow_offset_y", 1)
		add_child(cutaway_name)
		cutaway_labels[info.id] = cutaway_name
	if str(info.id) == "war" or "NO POWER" in str(info.status) or "construction" in str(info.status):
		var alert := Label.new(); alert.name = "RoomAlert"
		alert.text = str(state.options.size()) if str(info.id) == "war" else "!"
		alert.add_theme_font_size_override("font_size", 12)
		alert.add_theme_color_override("font_color", Color("f6bf67"))
		alert.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		alert.offset_left = -20; alert.offset_right = -2
		alert.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(alert)
	var key := badge_key(str(info.id))
	if badges.has(key):
		if key == priority_key:
			for style_name in ["normal", "hover", "pressed", "focus"]:
				var focus_style: StyleBoxFlat = b.get_theme_stylebox(style_name).duplicate()
				focus_style.border_color = Color("ffe2a0"); focus_style.set_border_width_all(3)
				focus_style.bg_color = Color(0.28, 0.20, 0.06, 0.32)
				b.add_theme_stylebox_override(style_name, focus_style)
		var badge := Label.new(); badge.name = "ActionBadge"
		badge.text = "%d %s" % [int(badges[key].count), {"Galaxy":"G", "Research":"R", "Build":"B", "Roster":"P", "Command":"C"}.get(key, "!")]
		badge.add_theme_font_size_override("font_size", 14)
		badge.autowrap_mode = TextServer.AUTOWRAP_OFF
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_theme_color_override("font_color", Color("102126") if key == priority_key else Color("ffe4a4"))
		var badge_style := StyleBoxFlat.new(); badge_style.bg_color = Color("ffe2a0") if key == priority_key else Color("183039"); badge_style.border_color = Color("ffe2a0") if key == priority_key else Color("e3bd72")
		badge_style.set_border_width_all(1); badge_style.set_content_margin_all(3)
		badge.add_theme_stylebox_override("normal", badge_style)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(badge)
	name_label.visible = info.built and not Phone.narrow(Phone.window_size())
	line.visible = not Phone.narrow(Phone.window_size())
	b.mouse_entered.connect(_hover.bind(str(info.id)))
	b.focus_entered.connect(_hover.bind(str(info.id)))
	b.mouse_exited.connect(_unhover.bind(str(info.id)))
	b.focus_exited.connect(_unhover.bind(str(info.id)))
	b.pressed.connect(activate_room.bind(str(info.id)))

func activate_room(id: String) -> void:
	if rooms.has(id): room_selected.emit(id, str(rooms[id].tab))

static func badge_key(id: String) -> String:
	return {"war":"Galaxy", "archives":"Research", "works":"Build", "barracks":"Roster", "council":"Command"}.get(id, "")

func focus_room(id: String) -> void:
	if not rooms.has(id): return
	_set_highlight(id)
	focused_room = id
	if camera_tween != null: camera_tween.kill()
	var at: Vector3 = rooms[id].position
	var focus_size := 15.0 if Phone.narrow(Phone.window_size()) else 14.0
	if Phone.narrow(Phone.window_size()) and size.x > 0 and size.y > 0:
		var area := _clear_area()
		focus_size = maxf(maxf(focus_size, 6.0 * size.y / maxf(area.size.x, 1.0)), 3.5 * size.y / maxf(area.size.y, 1.0))
	var target := _framed_position(at, focus_size)
	if size.x < size.y: target += camera.global_transform.basis.y * (focus_size * 0.16)
	if not Phone.narrow(Phone.window_size()) and ui_safe_rect.size == Vector2.ZERO: target.x += 4.5
	if ui_safe_rect.has_area() and cell_nodes.has(id):
		var worker := cell_nodes[id].get_node_or_null("FocalWorker_" + id) as Node3D
		if worker != null:
			var previous_position := camera.position
			var previous_size := camera.size
			camera.position = target; camera.size = focus_size
			var center := _clear_area().get_center() * Vector2(viewport.size) / size
			var depth := -camera.to_local(worker.global_position).z
			target += worker.global_position - camera.project_position(center, depth)
			camera.position = previous_position; camera.size = previous_size
	# Full-width pages reserve their space before fading in; do not fly through it.
	if ui_safe_rect.size.x > size.x * 0.85:
		camera.position = target; camera.size = focus_size; return
	if Prefs.get_value("motion"):
		camera.position = target; camera.size = focus_size; return
	camera_tween = create_tween().set_parallel(true)
	camera_tween.tween_property(camera, "position", target, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	camera_tween.tween_property(camera, "size", focus_size, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func restore_camera() -> void:
	_set_highlight("")
	focused_room = ""
	if camera_tween != null: camera_tween.kill()
	var home := _framed_position(Vector3(0, 5.8, 0), camera_home_size)
	if Prefs.get_value("motion"):
		camera.position = home; camera.size = camera_home_size; return
	camera_tween = create_tween().set_parallel(true)
	camera_tween.tween_property(camera, "position", home, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	camera_tween.tween_property(camera, "size", camera_home_size, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func _set_highlight(id: String) -> void:
	if highlighted_room == id: return
	if stage25 != null: stage25.focus(id, cell_nodes, rooms)
	last_highlight_usec = Time.get_ticks_usec()
	for room_id in [highlighted_room, id]:
		if room_id == "" or not buttons.has(room_id): continue
		var button: Button = buttons[room_id]
		for kind in ["normal", "hover", "pressed", "focus"]:
			var style: StyleBoxFlat = button.get_theme_stylebox(kind).duplicate()
			style.border_color = Color("ffe2a0") if room_id == id else Color("a68c64") if not rooms[room_id].built else Color("386873")
			style.set_border_width_all(3 if room_id == id else 1)
			button.add_theme_stylebox_override(kind, style)
	highlighted_room = id

func _hover(id: String) -> void:
	hovered = id
	buttons[id].get_node("RoomName").visible = bool(rooms[id].built) and (size.x >= 1100 or not Phone.narrow(Phone.window_size()))
	buttons[id].get_node("RoomDetail").visible = not Phone.narrow(Phone.window_size())
	var info: Dictionary = rooms[id]
	room_hovered.emit("%s  /  %s%s  →  %s" % [info.name, info.detail, " · " + str(info.module) if info.built and info.module != "" else "", info.tab])
	if sound != null: sound.play()

func _unhover(id: String) -> void:
	if hovered == id:
		buttons[id].get_node("RoomName").visible = bool(rooms[id].built) and (size.x >= 1100 or not Phone.narrow(Phone.window_size()))
		buttons[id].get_node("RoomDetail").visible = not Phone.narrow(Phone.window_size())
		hovered = ""; room_hovered.emit("Select a room to manage the Order.  •  Gold: module ready  •  Dark: awaiting construction")

func _process(delta: float) -> void:
	if not is_instance_valid(camera) or not camera.is_inside_tree(): return
	if get_parent() != null and get_parent().get("selected_room") == "forge":
		preload("res://scripts/campaign/forge_screen.gd").render(get_parent())
	if Prefs.get_value("motion"):
		_project_rooms(); return
	time += delta * float(Prefs.get_value("speed"))
	galaxy.rotation.y = time * 0.012
	art.animate(time)
	if stage25 != null: stage25.animate(time)
	if focused_room == "" and (camera_tween == null or not camera_tween.is_running()):
		camera.position = _framed_position(Vector3(0, 5.8, 0), camera_home_size) + Vector3(sin(time * 0.12) * 0.3, sin(time * 0.16) * 0.12, 0)
	_project_rooms()

func _project_rooms() -> void:
	if not is_instance_valid(camera) or not camera.is_inside_tree() or size.x < 1: return
	var portrait := size.x < size.y
	var picker: Control = get_parent().get("room_picker") if get_parent() != null else null
	var stage_open := not portrait or picker == null or not picker.visible
	for id in rooms:
		var info: Dictionary = rooms[id]
		var at: Vector3 = info.position
		var width := 3.5 if info.kind in ["spire", "council"] else 4.9
		var height := 1.8 if info.kind == "vault" else 2.5
		var a := camera.unproject_position(at + Vector3(-width / 2, height, 1.8))
		var b := camera.unproject_position(at + Vector3(width / 2, 0.0, 1.8))
		var ratio := size / Vector2(viewport.size)
		var projected_size := (b - a) * ratio
		var target_size := projected_size.max(Vector2(44, 44)) if Phone.narrow(Phone.window_size()) else projected_size
		buttons[id].position = a * ratio - (target_size - projected_size) * 0.5
		buttons[id].size = target_size
		Plates.layout(buttons[id], info, Phone.narrow(Phone.window_size()))
		if not info.built and str(info.status) != "Under construction":
			buttons[id].get_node("RoomDetail").text = ""
		buttons[id].visible = stage_open
		var key := badge_key(str(id))
		var name_label: Label = buttons[id].get_node("RoomName")
		if size.x >= 1100: name_label.text = str(info.name).to_upper()
		name_label.visible = buttons[id].visible and info.built and (size.x >= 1100 or not Phone.narrow(Phone.window_size()))
		if size.x >= 1100 and ui_safe_rect.has_area() and name_label.get_global_rect().intersects(ui_safe_rect):
			name_label.hide()
		buttons[id].get_node("RoomDetail").visible = buttons[id].visible and not Phone.narrow(Phone.window_size())
		if buttons[id].has_node("RoomAlert"): buttons[id].get_node("RoomAlert").hide()
		if buttons[id].has_node("ActionBadge"):
			var badge: Label = buttons[id].get_node("ActionBadge")
			badge.visible = false
			if buttons[id].has_node("RoomAlert"): buttons[id].get_node("RoomAlert").hide()
	if size.x < 1100 and Phone.narrow(Phone.window_size()): _layout_phone_room_names()

func _layout_phone_room_names() -> void:
	if name_ink != null: name_ink.rows.clear()
	var host := get_parent() as Control
	var constants: Dictionary = host.get_script().get_script_constant_map() if host != null else {}
	var safe_top := minf(float(constants.get("CUTAWAY_SAFE_TOP", 72.0)), 72.0)
	var safe := Phone.safe_margins(size)
	var footer_top := size.y - safe.w - 64.0
	var footer: Control = host.find_child("TempleNavigation", true, false) as Control if host != null else null
	if footer != null: footer_top = minf(footer_top, footer.get_global_rect().position.y - global_position.y - 4.0)
	var chrome_bottom := safe.y + safe_top
	for node_name in ["TaskRailCard", "People44Rail"]:
		var node: Control = host.find_child(node_name, true, false) as Control if host != null else null
		if node != null and node.visible:
			var area := node.get_global_rect()
			area.position -= global_position
			chrome_bottom = maxf(chrome_bottom, area.end.y + 4.0)
	var occupied: Array[Rect2] = []
	if ui_safe_rect.has_area():
		var panel := ui_safe_rect
		panel.position -= global_position
		occupied.append(panel)
		if size.x < size.y: footer_top = minf(footer_top, panel.position.y - 4.0)
	for button in buttons.values():
		if not button.visible: continue
		var target: Rect2 = button.get_rect()
		target.position -= (Vector2(52, 52) - target.size).max(Vector2.ZERO) * 0.5
		target.size = target.size.max(Vector2(52, 52))
		occupied.append(target)
	var bounds := Rect2(Vector2(4, chrome_bottom), Vector2(size.x - 8, maxf(0.0, footer_top - chrome_bottom)))
	var order: Array[String] = []
	var selected := str(host.get("selected_room")) if host != null else focused_room
	if rooms.has(selected): order.append(selected)
	for id in ["council", "archives", "training", "medical"]:
		if rooms.has(id) and not order.has(id): order.append(id)
	for id in rooms:
		if id != selected and str(rooms[id].wing) != "" and not order.has(str(id)): order.append(str(id))
	for id in rooms:
		if not order.has(str(id)): order.append(str(id))
	var placed: Array[Rect2] = []
	for id in order:
		var info: Dictionary = rooms[id]
		var overlay := cutaway_labels.has(id)
		var label: Label = cutaway_labels[id] if overlay else buttons[id].get_node("RoomName")
		label.hide()
		var title: Variant = str(info.name) if id == selected else RoomNames.SHORT.get(str(id), str(info.name).left(10)) if info.built else null
		if title == null or (not overlay and not buttons[id].visible) or not bounds.has_area(): continue
		label.text = str(title)
		label.add_theme_font_size_override("font_size", 14)
		label.add_theme_color_override("font_color", Color("e5f6fa"))
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		label.modulate.a = 0.0
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10.0
		label.size = Vector2(width, 22)
		var room: Rect2 = buttons[id].get_rect()
		var chosen := Rect2()
		for area in RoomNames.candidates(room, label.size, bounds):
			if _name_area_free(area, bounds, occupied, placed):
				chosen = area
				break
		if not chosen.has_area():
			var nearest := INF
			var y := bounds.position.y
			while y + label.size.y <= bounds.end.y:
				var x := bounds.position.x
				while x + label.size.x <= bounds.end.x:
					var area := Rect2(Vector2(x, y), label.size)
					var distance := area.get_center().distance_squared_to(room.get_center())
					if distance < nearest and _name_area_free(area, bounds, occupied, placed):
						nearest = distance
						chosen = area
					x += 12.0
				y += 12.0
		if chosen.has_area():
			label.position = chosen.position if overlay else chosen.position - buttons[id].position
			label.show()
			placed.append(chosen)
			if name_ink != null:
				name_ink.rows.append({"area":chosen, "title":label.text, "font":label.get_theme_font("font")})
	if name_ink != null: name_ink.queue_redraw()

func _name_area_free(area: Rect2, bounds: Rect2, occupied: Array[Rect2], placed: Array[Rect2]) -> bool:
	if not bounds.encloses(area): return false
	for chrome in occupied:
		if area.intersects(chrome): return false
	for previous in placed:
		if area.intersects(previous.grow(3.0)): return false
	return true
