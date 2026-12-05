extends Label
## Battle-only frame rate display. The URL switch is intentionally session-local.
const Prefs = preload("res://scripts/campaign/strat_preferences.gd")
var query_enabled := false
var elapsed := 0.0

func _ready() -> void:
	name = "FPSReadout50"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place()
	add_theme_font_size_override("font_size", 13)
	add_theme_color_override("font_color", Color("e9ca83"))
	if OS.has_feature("web"):
		query_enabled = bool(JavaScriptBridge.eval("new URLSearchParams(location.search).get('fps') === '1'"))
	configure()

func configure() -> void:
	visible = query_enabled or bool(Prefs.get_value("fps"))
	set_process(visible)
	if visible:
		text = "FPS %d" % Engine.get_frames_per_second()
		_place()

func _process(delta: float) -> void:
	_place()
	elapsed += delta
	if elapsed < 0.5: return
	elapsed = 0.0
	text = "FPS %d" % Engine.get_frames_per_second()

func _place() -> void:
	if not is_inside_tree(): return
	var area := get_viewport_rect().size
	# The top chips keep their own row. FPS occupies the far end of the radio line.
	position = Vector2(maxf(0, area.x - 64), 44)
	size = Vector2(60, 20)
	clip_text = true
	var owner_control := get_parent() as Control
	if owner_control != null and owner_control.has_meta("w52_fps_rect"):
		var box: Rect2 = owner_control.get_meta("w52_fps_rect")
		position = box.position; size = box.size
