extends Control
## A short world-anchored damage meter using the target's resolved HP.

var camera: Camera3D
var world_point := Vector3.ZERO
var fill: ColorRect
var flash: ColorRect

static func present(game: Node3D, event: Dictionary, at: Vector3) -> void:
	var overlay: Control = game.get("overlay")
	var view: Camera3D = game.get("camera")
	if overlay == null or view == null: return
	var target: Dictionary = game.mission.unit_by_id(int(event.get("target", -1)))
	if target.is_empty(): return
	var max_hp := maxf(1.0, float(target.get("max_hp", 1)))
	var after := clampf(float(target.get("hp", 0)) / max_hp, 0.0, 1.0)
	var before := clampf((float(target.get("hp", 0)) + float(event.get("damage", 0))) / max_hp, 0.0, 1.0)
	var meter := preload("res://scripts/w42_hp_drain.gd").new()
	meter.camera = view
	meter.world_point = at + Vector3.UP * 0.95
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.size = Vector2(80, 9)
	meter.z_index = 10
	overlay.add_child(meter)
	meter.add_to_group("w42_hp_drain")
	var back := ColorRect.new()
	back.color = Color("141b24")
	back.size = meter.size
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_child(back)
	meter.fill = ColorRect.new()
	meter.fill.color = Color("ff5550")
	meter.fill.size = Vector2(78.0 * before, 7)
	meter.fill.position = Vector2.ONE
	meter.fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_child(meter.fill)
	meter.flash = ColorRect.new()
	meter.flash.color = Color("fff0d6")
	meter.flash.size = Vector2(78, 7)
	meter.flash.position = Vector2.ONE
	meter.flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_child(meter.flash)
	meter._process(0.0)
	var tween := meter.create_tween().set_parallel(true)
	tween.tween_property(meter.fill, "size:x", 78.0 * after, 0.24).set_delay(0.07).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(meter.flash, "modulate:a", 0.0, 0.13)
	tween.tween_property(meter, "modulate:a", 0.0, 0.20).set_delay(0.58)
	tween.chain().tween_callback(meter.queue_free)

func _process(_delta: float) -> void:
	if camera == null or not is_instance_valid(camera): return
	visible = not camera.is_position_behind(world_point)
	if visible:
		position = camera.unproject_position(world_point) - Vector2(size.x * 0.5, 0)
