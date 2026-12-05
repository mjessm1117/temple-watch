extends Control
## Draw against the live touch boxes so canvas scaling cannot displace icons.
var buttons: Array[Node] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var p := preload("res://scripts/hud_phone_layout.gd").pixel()
	for index in buttons.size():
		var button: Control = buttons[index]
		if not button.is_visible_in_tree(): continue
		var box := Rect2(button.global_position - global_position, button.size)
		var chip := StyleBoxFlat.new()
		chip.bg_color = Color("101b26f5"); chip.set_corner_radius_all(roundi(9*p))
		draw_style_box(chip, box)
		var center := box.get_center()
		var color := Color("f2d99a")
		if index == 1:
			draw_arc(center, 9*p, 0, TAU, 24, color, 2*p)
			draw_line(center + Vector2(-15,0)*p, center + Vector2(-5,0)*p, color, 2*p)
			draw_line(center + Vector2(5,0)*p, center + Vector2(15,0)*p, color, 2*p)
		else:
			draw_arc(center, 11*p, -PI*0.65 if index == 0 else -PI*0.35, PI*0.65 if index == 0 else PI*1.35, 18, color, 2*p)
			var tip := center + (Vector2(-11,0) if index == 0 else Vector2(11,0))*p
			draw_line(tip, tip + Vector2(0,-6)*p, color, 2*p)
			draw_line(tip, tip + Vector2(-5 if index == 0 else 5,0)*p, color, 2*p)
