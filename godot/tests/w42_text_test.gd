extends SceneTree
const Bridge = preload("res://scripts/campaign_bridge.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const OUT := "/home/jess/projects/tw-logs/w42/text/"
var checks := 0
var failures := 0
class BarkGame extends Node:
	var mission := {"turn":1,"units":[{"id":1,"name":"Sgt. Rhal Dax","side":"player"},{"id":2,"name":"Enemy","side":"enemy"}]}
class BarkComms extends RefCounted:
	var pending: Array[String] = ["flanked|Sgt. Rhal Dax"]

func _initialize() -> void: run.call_deferred()
func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W42 TEXT: " + note)
func frames(n: int = 10) -> void:
	for i in n: await process_frame
func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await process_frame
	check(root.get_texture().get_image().save_png(OUT + name + ".png") == OK, "capture " + name)
func legacy_place(hud, card: Control) -> void:
	# W41 placement replayed on the same rendered battle before the new placement.
	var blocked: Array[Rect2] = []
	for control in [hud.ability_tray, hud.unit_plate, hud.camera_rail, hud.end_button]:
		if control.is_visible_in_tree(): blocked.append(control.get_global_rect().grow(4))
	var board: Rect2 = preload("res://scripts/hud_phone_layout.gd").boxes(hud.overlay.size).map
	board.position += hud.overlay.global_position
	card.custom_minimum_size.x = minf(312.0, board.size.x)
	for label in card.find_children("*", "Label", true, false):
		label.max_lines_visible = -1
	card.size = Vector2(card.custom_minimum_size.x, card.get_combined_minimum_size().y)
	card.global_position = preload("res://scripts/w38hit_feedback.gd").safe_position(Vector2(12,12), card.size, board, blocked)

func run() -> void:
	var player := {"side":"player", "hp":2, "max_hp":10}
	var enemy := {"side":"enemy", "hp":4, "max_hp":10}
	for row in [["kill",player,enemy,"kill"], ["miss",player,enemy,"miss"], ["flank",enemy,player,"flanked"], ["flank",player,enemy,"flank"], ["reveal",enemy,{},"reveal"], ["hurt",enemy,player,"low_hp"], ["overwatch",player,enemy,"overwatch"], ["hit",player,enemy,""]]:
		check(Bridge.event_bark_kind(row[0],row[1],row[2]) == row[3], "event maps " + row[0] + " to " + row[3])
	check(Bridge.event_bark_kind("hurt",enemy,{"side":"player","hp":5,"max_hp":10}).is_empty(), "ordinary wound stays quiet")
	var bridge = Bridge.new()
	var bark_game := BarkGame.new()
	var bark_comms := BarkComms.new()
	root.add_child(bridge); root.add_child(bark_game)
	bark_game.set_meta("story_comms", bark_comms)
	bridge.battle_game = bark_game; bridge.campaign = RefCounted.new()
	bridge.last_bark_at = Time.get_ticks_msec()
	bridge._battle_event("flank", "1", "2", {})
	check(bark_comms.pending.is_empty(), "offensive flank cannot queue rear-contact line")
	bridge.queue_free(); bark_game.queue_free()
	var tutorial: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/tutorial.json"))
	var rows: Array = tutorial.records.TUT_CARD
	check(rows.size() == 7, "seven tutorial cards")
	var copy := " ".join(rows.map(func(row: Array): return str(row[1])))
	for phrase in ["2 actions", "Firing ends", "Tap a tile", "Tap it again", "Pinch", "twist", "Overwatch", "cover", "flank", "backup shot"]:
		check(copy.to_lower().contains(phrase.to_lower()), "tutorial teaches " + phrase)
	for stale in ["3 AP", "Click", "Space", "press Tab", "does not end"]:
		check(not copy.contains(stale), "tutorial omits " + stale)
	DirAccess.make_dir_recursive_absolute(OUT)
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1.0
	for size in [Vector2i(844,390), Vector2i(956,440), Vector2i(1180,830)]:
		Phone.test_window_size = size
		root.size = size; root.content_scale_size = size
		var game: Node = load("res://scenes/rescue.tscn").instantiate()
		root.add_child(game)
		await frames(18)
		var hud = game.hud_controls.phone
		check(hud != null, "%s phone HUD exists" % size)
		if hud == null:
			game.queue_free(); await frames(2); continue
		var comms = game.get_meta("story_comms")
		comms.show_radio("Sgt. Rhal Dax", "Sgt. Rhal Dax", "Target down. Check the second exit.", 1)
		await frames(3)
		var card: Control = comms.card
		legacy_place(hud, card)
		await capture("before-%dx%d" % [size.x,size.y])
		hud.place_radio40(card)
		await frames(2)
		await capture("after-%dx%d" % [size.x,size.y])
		var rect := card.get_global_rect()
		check(rect.position.y >= hud.overlay.global_position.y + 58, "%s card sits in top battlefield margin" % size)
		for control in [hud.ability_tray,hud.unit_plate,hud.end_button,hud.camera_rail,hud.menu_button,hud.threat_chip]:
			check(not rect.intersects(control.get_global_rect()), "%s card clears %s" % [size,control.name])
		for button in hud.overlay.find_children("*", "Button", true, false):
			if button.is_visible_in_tree(): check(not rect.intersects(button.get_global_rect()), "%s card clears button %s" % [size,button.name])
		check(root.get_visible_rect().encloses(rect), "%s card fits viewport" % size)
		await create_timer(2.7).timeout
		check(not card.visible, "%s card fades after about 2.5 seconds" % size)
		game.queue_free(); await frames(3)
	print("W42 TEXT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
