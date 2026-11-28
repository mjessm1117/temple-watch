extends RefCounted
## Phone layout uses CSS/logical pixels; window_size() remains physical pixels.
static var test_scale := 0.0
static var test_touch := -1
static var test_mobile := -1
static var test_window_size := Vector2i.ZERO
static var test_safe_css := Vector4(-1, -1, -1, -1)

static func window_size() -> Vector2i:
	if test_window_size != Vector2i.ZERO: return test_window_size
	if OS.has_feature("web"):
		var width: Variant = JavaScriptBridge.eval("document.getElementById('canvas')?.width || 0")
		var height: Variant = JavaScriptBridge.eval("document.getElementById('canvas')?.height || 0")
		if width != null and height != null and int(width) > 0 and int(height) > 0:
			return Vector2i(int(width), int(height))
	var tree := Engine.get_main_loop() as SceneTree
	if DisplayServer.get_name() == "headless" and tree != null: return tree.root.size
	var physical := DisplayServer.window_get_size()
	if physical.x > 0 and physical.y > 0: return physical
	return tree.root.size if tree != null else Vector2i.ZERO

static func device_scale() -> float:
	if test_scale > 0.0: return test_scale
	if OS.has_feature("web"):
		var ratio: Variant = JavaScriptBridge.eval("window.devicePixelRatio || 1")
		return maxf(1.0, float(ratio)) if ratio != null else 1.0
	return maxf(1.0, DisplayServer.screen_get_scale())

static func logical_size(size: Vector2i) -> Vector2:
	return Vector2(size) / device_scale()

static func logical_viewport() -> Vector2:
	return logical_size(window_size())

static func touch_device() -> bool:
	if test_touch >= 0: return test_touch == 1
	if DisplayServer.is_touchscreen_available() or mobile_device(): return true
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("navigator.maxTouchPoints > 0 || matchMedia('(pointer: coarse)').matches"))
	return false

static func mobile_device() -> bool:
	if test_mobile >= 0: return test_mobile == 1
	return OS.has_feature("web_ios") or OS.has_feature("web_android") or OS.has_feature("mobile")

static func safe_margins(view_size: Vector2) -> Vector4:
	var backing := window_size()
	if backing.x <= 0 or backing.y <= 0: return Vector4.ZERO
	var css := Vector4.ZERO
	if test_safe_css.x >= 0.0:
		css = test_safe_css
	elif OS.has_feature("web"):
		css = Vector4(float(JavaScriptBridge.eval("window.templeSafeArea?.left || 0")),
			float(JavaScriptBridge.eval("window.templeSafeArea?.top || 0")),
			float(JavaScriptBridge.eval("window.templeSafeArea?.right || 0")),
			float(JavaScriptBridge.eval("window.templeSafeArea?.bottom || 0")))
	else:
		var safe := DisplayServer.get_display_safe_area()
		if safe.size.x > 0 and safe.size.y > 0:
			css = Vector4(maxi(0, safe.position.x), maxi(0, safe.position.y),
				maxi(0, backing.x - safe.end.x), maxi(0, backing.y - safe.end.y)) / device_scale()
	return margins_in_rect(css, logical_size(backing), view_size)

static func margins_in_rect(css: Vector4, logical: Vector2, view_size: Vector2) -> Vector4:
	if logical.x <= 0.0 or logical.y <= 0.0: return Vector4.ZERO
	var left := clampf(css.x, 0.0, logical.x * 0.5)
	var top := clampf(css.y, 0.0, logical.y * 0.5)
	var right := clampf(css.z, 0.0, logical.x - left)
	var bottom := clampf(css.w, 0.0, logical.y - top)
	return Vector4(left * view_size.x / logical.x, top * view_size.y / logical.y,
		right * view_size.x / logical.x, bottom * view_size.y / logical.y)

static func safe_rect(view_size: Vector2) -> Rect2:
	var m := safe_margins(view_size)
	return Rect2(Vector2(m.x, m.y), view_size - Vector2(m.x + m.z, m.y + m.w))

static func narrow(size: Vector2i) -> bool:
	var logical := logical_size(size)
	if logical.x <= 0.0 or logical.y <= 0.0: return false
	# Compact windows need phone controls even before a touch device is detected.
	# FRAME also keeps touch controls reachable on larger tablets and laptops.
	var compact := minf(logical.x, logical.y) < 900.0 and maxf(logical.x, logical.y) < 1200.0
	return compact or mobile_device() or touch_device()

static func screen_class(size: Vector2i) -> String:
	var logical := logical_size(size)
	if logical.x <= 0.0 or logical.y <= 0.0: return "desktop"
	var aspect := logical.x / logical.y
	if logical.x <= 900.0 or aspect < 1.0: return "compact"
	if aspect > 1.6 or logical.x >= 1600.0: return "desktop"
	if logical.x >= 900.0 and aspect >= 1.3 and aspect <= 1.6: return "tablet"
	return "compact" if minf(logical.x, logical.y) < 900.0 and maxf(logical.x, logical.y) < 1200.0 else "desktop"

static func battle_compact(size: Vector2i) -> bool:
	return narrow(size) or screen_class(size) == "tablet"

static func battle_board_fraction(size: Vector2) -> float:
	# Conservative area budget for the scaled top, tray and two collapsed cards.
	var covered := size.x * (42.0 + 64.0) * 1.2 + minf(size.x, 436.0 * 1.2) * 38.0 * 1.2
	return 1.0 - covered / maxf(1.0, size.x * size.y)
