extends SceneTree
## Phone End Turn timing and busy-state regression at the playtest viewport.
const Phone = preload("res://scripts/phone_layout.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1

func frames(count: int = 4) -> void:
	for i in count: await process_frame

func tap(button: Button) -> void:
	var center := button.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = center; event.pressed = down
		root.push_input(event, true)
	await frames(2)

func case(delay: float) -> void:
	var game = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game); await frames(10)
	game.demo_mode = true; game.set_process(false)
	var hud = game.hud_controls.phone
	var starts := {"count": 0}
	game.battle_event.connect(func(kind: String, _actor: String, _target: String, _payload: Dictionary) -> void:
		if kind == "enemy_turn_start": starts.count += 1)
	var squad: Array = game.mission.living("player")
	for unit in squad: unit.ap = 0
	squad[0].ap = 2
	game.selected_id = int(squad[0].id); game._refresh(); await frames()
	await tap(hud.end_button)
	check(hud.end_confirm and game.end_turn_armed and hud.end_button.text == "END TURN?" and starts.count == 0, "%.1fs first tap arms without ending turn" % delay)
	await create_timer(delay).timeout
	check(hud.end_confirm and game.end_turn_armed and hud.end_button.text == "END TURN?", "%.1fs armed button still accepts confirmation" % delay)
	await tap(hud.end_button)
	check(starts.count == 1 and not hud.end_confirm, "%.1fs one confirm tap starts enemy phase" % delay)
	game.queue_free(); await frames(2)

func busy_case() -> void:
	var game = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game); await frames(10)
	game.demo_mode = true; game.set_process(false)
	var hud = game.hud_controls.phone
	var starts := {"count": 0}
	game.battle_event.connect(func(kind: String, _actor: String, _target: String, _payload: Dictionary) -> void:
		if kind == "enemy_turn_start": starts.count += 1)
	var squad: Array = game.mission.living("player")
	for unit in squad: unit.ap = 0
	squad[0].ap = 2
	game.selected_id = int(squad[0].id); game._refresh(); await frames()
	await tap(hud.end_button)
	game.player_attack_pending = true; await frames()
	check(game.is_input_busy24() and hud.end_button.disabled and hud.end_confirm, "busy state visibly disables armed End Turn")
	await tap(hud.end_button)
	check(starts.count == 0 and hud.end_confirm, "disabled End Turn does not advance during attack")
	game.player_attack_pending = false; await frames()
	check(not hud.end_button.disabled and hud.end_confirm, "armed End Turn re-enables after attack")
	await tap(hud.end_button)
	check(starts.count == 1, "one enabled confirm tap starts enemy phase")
	game.queue_free(); await frames(2)

func run() -> void:
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	Phone.test_window_size = Vector2i(844, 390)
	root.size = Vector2i(844, 390); root.content_scale_size = root.size
	for delay in [0.5, 3.0, 9.0]: await case(delay)
	await busy_case()
	print("W47 ENDTURN: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
