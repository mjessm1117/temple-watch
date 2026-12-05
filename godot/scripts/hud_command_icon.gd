extends Control
## A full label, order number and drawn glyph on each bounded command target.
var source: Button

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _draw() -> void:
	if not is_instance_valid(source): return
	var p := preload("res://scripts/hud_phone_layout.gd").pixel()
	var ink := Color("eef5f7") if not source.disabled else Color("83939e")
	var edge := Color("f5d68b") if source.active else Color("47606f")
	draw_style_box(_style(edge), Rect2(Vector2.ZERO, size))
	var font := ThemeDB.fallback_font
	var id := str(source.ability_id)
	var marks := {"move":"→", "shoot":"◎", "overwatch":"⌖", "reload":"↻", "hunker":"⬟", "strike":"╱", "free":"◇", "interact":"◇"}
	draw_string(font, Vector2(4, 14) * p, str(source.get_meta("w52_order", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, roundi(10 * p)), edge)
	draw_string(font, Vector2(0, 15) * p, marks.get(id, "✦"), HORIZONTAL_ALIGNMENT_CENTER, size.x, maxi(10, roundi(14 * p)), ink)
	var title := str(source.display_name)
	var lines := title.split(" ")
	if font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(14*p)).x <= size.x - 4: lines = PackedStringArray([title])
	if lines.size() > 2: lines = PackedStringArray([lines[0], " ".join(lines.slice(1))])
	for i in lines.size():
		draw_string(font, Vector2(2*p, (36 if lines.size() == 1 else 29 + i * 14)*p), lines[i], HORIZONTAL_ALIGNMENT_CENTER, size.x - 4*p, maxi(8, roundi(14*p)), ink)

func _style(edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("1c3949") if source.active else Color("101f2c")
	box.border_color = edge; box.set_border_width_all(1); box.set_corner_radius_all(3)
	return box
