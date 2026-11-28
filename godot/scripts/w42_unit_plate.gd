extends Node3D
## Compact, camera-sized battle marker. The texture is rebuilt only when unit state changes.

const ALLY := Color("00d4ff")
const ENEMY := Color("ff3030")
const ARMOR := Color("efc66e")
const STATUS := ["concealed", "hunkered", "stunned", "disarmed", "rooted", "suppressed", "marked", "tricked"]

var pips: Sprite3D
var name_label: Label3D
var unit_name := ""
var side := "ally"
var hp := 0
var max_hp := 0
var armor := 0
var cover := 0
var overwatch := false
var flags: Array[String] = []
var signature := ""
var width_px := 0.0

func _ready() -> void:
	pips = Sprite3D.new()
	pips.name = "Pips"
	pips.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pips.no_depth_test = true
	pips.render_priority = 2
	add_child(pips)
	name_label = Label3D.new()
	name_label.name = "FocusName"
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.no_depth_test = true
	name_label.render_priority = 3
	name_label.font_size = 16
	name_label.outline_size = 3
	name_label.fixed_size = false
	name_label.visible = false
	add_child(name_label)

func set_unit(u: Dictionary, cover_value: int) -> void:
	unit_name = str(u.get("name", ""))
	side = "enemy" if str(u.get("side", "")) == "enemy" else "ally"
	hp = maxi(0, int(u.get("hp", 0)))
	max_hp = maxi(1, int(u.get("max_hp", hp)))
	armor = maxi(0, int(u.get("armor", 0)))
	cover = clampi(cover_value, 0, 2)
	overwatch = bool(u.get("overwatch", false))
	flags.clear()
	for key in STATUS:
		if bool(u.get(key, false)): flags.append(key)
	var next := str([unit_name, side, hp, max_hp, armor, cover, overwatch, flags])
	if next == signature: return
	signature = next
	if pips == null: return
	pips.texture = make_texture(side, hp, max_hp, armor, cover, overwatch, flags)
	width_px = float(pips.texture.get_width()) * 0.5
	pips.modulate = Color.WHITE
	name_label.text = unit_name
	name_label.modulate = ENEMY if side == "enemy" else ALLY

func set_cover_level(level: int) -> void:
	if cover == level: return
	cover = level
	signature = ""
	var data := {"name": unit_name, "side": side, "hp": hp, "max_hp": max_hp, "armor": armor, "overwatch": overwatch}
	for effect in flags: data[effect] = true
	set_unit(data, level)

func _process(_delta: float) -> void:
	var unit := get_parent() as Node3D
	var figures := unit.get_parent() if unit != null else null
	var game := figures.get_parent() if figures != null else null
	if game == null or game.get("camera") == null: return
	var camera := game.get("camera") as Camera3D
	if camera == null: return
	var bounds := Rect2(Vector2.ZERO, game.get_viewport().get_visible_rect().size)
	if game.get("hud_controls") != null and game.hud_controls.has_method("hud_safe_rect28"):
		bounds = game.hud_controls.hud_safe_rect28()
	var id := int(unit.get("unit_id"))
	var selected_id := int(game.get("selected_id"))
	var target_id := int(game.get("target_id"))
	update_camera(camera, bounds, id == selected_id, id == target_id)
	if not pips.visible or game.get("views") == null: return
	var own_box := _screen_box(camera, unit, width_px)
	var own_rank := _rank(id, selected_id, target_id)
	for other_id in game.views:
		if int(other_id) == id: continue
		var other: Node3D = game.views[other_id]
		if other == null or other.get("unit_plate42") == null: continue
		var other_plate = other.get("unit_plate42")
		if other_plate.hp <= 0: continue
		if _rank(int(other_id), selected_id, target_id) >= own_rank: continue
		if own_box.intersects(_screen_box(camera, other, other_plate.width_px).grow(2.0)):
			pips.visible = false
			name_label.visible = false
			break

static func _rank(id: int, selected_id: int, target_id: int) -> int:
	if id == selected_id: return 0
	if id == target_id: return 1
	return 2 + id

static func _screen_box(camera: Camera3D, unit: Node3D, width: float) -> Rect2:
	var top := camera.unproject_position(unit.global_position + Vector3.UP * 2.3)
	return Rect2(top - Vector2(width * 0.5, 24.0), Vector2(width, 18.0))

static func make_texture(unit_side: String, current: int, maximum: int, plates: int, shield: int, watch: bool, effects: Array[String]) -> Texture2D:
	var slots := maxi(1, maximum)
	var icon_count := (1 if shield > 0 else 0) + (1 if watch else 0) + effects.size()
	var width := maxi(slots * 12 - 2, maxi(plates * 12 - 2, icon_count * 20)) + 4
	var image := Image.create(width, 36, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	var color := ENEMY if unit_side == "enemy" else ALLY
	for index in slots:
		var x := 2 + index * 12
		image.fill_rect(Rect2i(x, 2, 10, 7), color if index < current else Color(color.r, color.g, color.b, 0.23))
		image.fill_rect(Rect2i(x, 9, 10, 1), Color(0, 0, 0, 0.7))
	for index in plates:
		image.fill_rect(Rect2i(2 + index * 12, 12, 10, 5), ARMOR)
	var icon := 0
	if shield > 0:
		_draw_icon(image, icon, ARMOR if shield == 1 else color, 0)
		icon += 1
	if watch:
		_draw_icon(image, icon, Color("faf4df"), 1)
		icon += 1
	for effect in effects:
		_draw_icon(image, icon, _effect_color(effect), 2)
		icon += 1
	return ImageTexture.create_from_image(image)

static func _effect_color(effect: String) -> Color:
	match effect:
		"concealed": return Color("93dfad")
		"hunkered": return Color("86a9f4")
		"stunned", "suppressed": return Color("ffc366")
		"disarmed", "rooted": return Color("ff8c8c")
		_: return Color("d8a4ee")

static func _draw_icon(image: Image, index: int, color: Color, kind: int) -> void:
	var x := 2 + index * 20
	if kind == 0: # Tapered shield.
		for row in 10:
			var inset := row / 3
			image.fill_rect(Rect2i(x + 2 + inset, 21 + row, 12 - inset * 2, 1), color)
	elif kind == 1: # Overwatch reticle.
		image.fill_rect(Rect2i(x + 7, 20, 2, 12), color)
		image.fill_rect(Rect2i(x + 2, 25, 12, 2), color)
		image.fill_rect(Rect2i(x + 5, 23, 6, 6), Color(0.08, 0.11, 0.16, 1))
	else: # Status diamond, colored by effect.
		for row in 10:
			var span := 5 - absi(row - 5)
			image.fill_rect(Rect2i(x + 8 - span, 21 + row, span * 2 + 1, 1), color)

func update_camera(camera: Camera3D, viewport: Rect2, selected: bool, target: bool) -> void:
	if pips == null or pips.texture == null: return
	var parent_unit := get_parent() as Node3D
	var top := camera.unproject_position(parent_unit.global_position + Vector3.UP * 2.3)
	var higher := camera.unproject_position(parent_unit.global_position + Vector3.UP * 3.3)
	var pixels_y := maxf(1.0, top.y - higher.y)
	position.y = 2.3 + 15.0 / pixels_y
	var world := pips.global_position
	var right := camera.unproject_position(world + camera.global_basis.x)
	var center := camera.unproject_position(world)
	var pixels_world := maxf(0.01, right.distance_to(center))
	pips.pixel_size = 0.5 / pixels_world
	name_label.pixel_size = 11.0 / (16.0 * pixels_world)
	var box := Rect2(center - Vector2(width_px * 0.5, 9), Vector2(width_px, 18))
	var show := hp > 0 and not camera.is_position_behind(world) and viewport.encloses(box)
	pips.visible = show
	name_label.visible = show and (selected or target)
	if name_label.visible:
		var name_width := float(unit_name.length()) * 6.0 + 6.0
		var offset := (width_px + name_width) * 0.5 + 4.0
		var left := center.x - offset - name_width * 0.5 >= viewport.position.x
		name_label.global_position = world + camera.global_basis.x * ((-offset if left else offset) / pixels_world)
		var name_point := camera.unproject_position(name_label.global_position)
		name_label.visible = viewport.encloses(Rect2(name_point - Vector2(name_width * 0.5, 7), Vector2(name_width, 13)))
