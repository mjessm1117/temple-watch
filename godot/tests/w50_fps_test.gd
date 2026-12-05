extends SceneTree
const Prefs = preload("res://scripts/campaign/strat_preferences.gd")
const Readout = preload("res://scripts/w50_fps_readout.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var previous: bool = bool(Prefs.get_value("fps"))
	Prefs.set_value("fps", false)
	var readout: Label = Readout.new()
	root.add_child(readout)
	await process_frame
	check(not readout.visible, "FPS hidden by default")
	check(readout.mouse_filter == Control.MOUSE_FILTER_IGNORE, "FPS readout ignores taps")
	Prefs.set_value("fps", true)
	readout.configure()
	check(readout.visible and readout.text.begins_with("FPS "), "settings switch shows readout")
	Prefs.set_value("fps", false)
	readout.configure()
	check(not readout.visible, "settings switch hides readout")
	Prefs.set_value("fps", previous)
	readout.queue_free()
	print("W50 FPS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
