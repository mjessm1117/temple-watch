extends Label
## Battle-only frame rate display. The URL switch is intentionally session-local.
const Prefs = preload("res://scripts/campaign/strat_preferences.gd")
var query_enabled := false
var elapsed := 0.0

func _ready() -> void:
	name = "FPSReadout50"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(88, 2)
	add_theme_font_size_override("font_size", 13)
	add_theme_color_override("font_color", Color("e9ca83"))
	if OS.has_feature("web"):
		query_enabled = bool(JavaScriptBridge.eval("new URLSearchParams(location.search).get('fps') === '1'"))
	configure()

func configure() -> void:
	visible = query_enabled or bool(Prefs.get_value("fps"))
	set_process(visible)
	if visible: text = "FPS %d" % Engine.get_frames_per_second()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < 0.5: return
	elapsed = 0.0
	text = "FPS %d" % Engine.get_frames_per_second()
