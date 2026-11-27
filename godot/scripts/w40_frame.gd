extends Node
## CSS pixels are the game coordinate system; the canvas backing is render only.
signal viewport_changed(logical_size: Vector2, safe_rect: Rect2, touch_layout: bool)
const Phone = preload("res://scripts/phone_layout.gd")
var logical_size := Vector2.ZERO
var backing_size := Vector2i.ZERO
var safe_rect := Rect2()
var touch_layout := false
var active_scene := ""
var serial := 0
var _last_safe := Vector4(-1, -1, -1, -1)
var _elapsed := 0.0

func _ready() -> void:
	if OS.has_feature("web"):
		set_process(true)
		_update_web()
	else:
		set_process(false)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 0.20: return
	_elapsed = 0.0
	_update_web()

func _update_web() -> void:
	var raw: Variant = JavaScriptBridge.eval("JSON.stringify(window.twViewport || null)")
	if raw == null: return
	var data: Variant = JSON.parse_string(str(raw))
	if not data is Dictionary: return
	var css := Vector2(float(data.get("width", 0)), float(data.get("height", 0)))
	if css.x <= 0.0 or css.y <= 0.0: return
	var pixels := Vector2i(int(data.get("backingWidth", 0)), int(data.get("backingHeight", 0)))
	var mode := Phone.narrow(pixels)
	var margins := Phone.safe_margins(css)
	var scene := _scene_name()
	var changed := css != logical_size or pixels != backing_size or margins != _last_safe or mode != touch_layout
	if changed:
		logical_size = css
		backing_size = pixels
		_last_safe = margins
		touch_layout = mode
		var view := get_tree().root
		view.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		view.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		view.content_scale_size = Vector2i(roundi(css.x), roundi(css.y))
		safe_rect = Rect2(Vector2(margins.x, margins.y), css - Vector2(margins.x + margins.z, margins.y + margins.w))
		viewport_changed.emit(logical_size, safe_rect, touch_layout)
	var scene_changed := scene != active_scene
	if scene_changed:
		active_scene = scene
		serial += 1
		if active_scene != "rescue":
			JavaScriptBridge.eval("if(window.tw_hud_data) { window.tw_hud_data.stale = true; window.tw_hud_data.activeScene = " + JSON.stringify(active_scene) + "; }")
	_publish()

func _scene_name() -> String:
	var scene := get_tree().current_scene
	if scene == null: return ""
	if scene.scene_file_path != "": return scene.scene_file_path.get_file().get_basename()
	return scene.name.to_snake_case()

func _publish() -> void:
	var view := get_tree().root
	var root_size := view.get_visible_rect().size
	var controls: Array[Dictionary] = []
	var scene := get_tree().current_scene
	if scene != null:
		for node in scene.find_children("*", "Button", true, false):
			var button := node as Button
			if not button.is_visible_in_tree(): continue
			var rect := button.get_global_rect()
			controls.append({"name": button.name, "text": button.text, "enabled": not button.disabled,
				"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y]})
	var data := {"logical": [logical_size.x, logical_size.y],
		"backing": [backing_size.x, backing_size.y], "root": [root_size.x, root_size.y],
		"gameToCss": [logical_size.x / maxf(1.0, root_size.x), logical_size.y / maxf(1.0, root_size.y)],
		"safeRect": [safe_rect.position.x, safe_rect.position.y, safe_rect.size.x, safe_rect.size.y],
		"touchLayout": touch_layout, "mode": "touch" if touch_layout else "desktop",
		"scene": active_scene, "sceneSerial": serial, "controls": controls}
	JavaScriptBridge.eval("window.tw_frame_data = " + JSON.stringify(data))
