extends CanvasLayer
## Short turn boundary cue. It lives above the phone HUD, which hides phase_banner.
const PhoneLayout = preload("res://scripts/phone_layout.gd")
const DURATION := 0.60

var root_control: Control
var band: Control
var accent: ColorRect
var title: Label
var motion: Tween
var play_count := 0
var active_title := ""

static func for_game(game: Node3D):
	var existing := game.get_node_or_null("W46TurnSweep")
	if existing != null: return existing
	var sweep := preload("res://scripts/w46_turn_sweep.gd").new()
	sweep.name = "W46TurnSweep"
	game.add_child(sweep)
	return sweep

func _ready() -> void:
	layer = 5
	root_control = Control.new()
	root_control.name = "TurnSweepRoot"
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_control)
	band = Control.new()
	band.name = "TurnSweepBand"
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.add_child(band)
	var background := ColorRect.new()
	background.name = "Background"
	background.color = Color(0.045, 0.08, 0.13, 0.91)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(background)
	accent = ColorRect.new()
	accent.name = "SweepAccent"
	accent.color = Color("e8ac64")
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(accent)
	title = Label.new()
	title.name = "TurnTitle"
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color("fff0d7"))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(title)
	root_control.hide()

func layout(view_size: Vector2) -> void:
	var safe := PhoneLayout.safe_rect(view_size)
	var height := minf(50.0, safe.size.y)
	var top := minf(safe.position.y + safe.size.y * 0.63, safe.end.y - height)
	band.position = Vector2(safe.position.x, top)
	band.size = Vector2(safe.size.x, height)
	accent.position = Vector2.ZERO
	accent.size = Vector2(0.0, 3.0)

func present(game: Node3D, words: String) -> void:
	if motion != null and motion.is_running(): motion.kill()
	play_count += 1
	active_title = words
	layout(game.get_viewport().get_visible_rect().size)
	title.text = words
	root_control.modulate.a = 0.0
	root_control.show()
	motion = create_tween().set_parallel(false)
	motion.tween_property(root_control, "modulate:a", 1.0, 0.18)
	motion.parallel().tween_property(accent, "size:x", band.size.x, 0.18)
	motion.chain().tween_interval(0.24)
	motion.tween_property(root_control, "modulate:a", 0.0, 0.18)
	while motion.is_running() and is_instance_valid(game) and game.is_inside_tree():
		if game.cam.skip_requested:
			motion.kill()
			break
		motion.set_speed_scale(3.0 if game.cam.fast_forward_w34c else 1.0)
		await game.get_tree().process_frame
	root_control.hide()
	active_title = ""
