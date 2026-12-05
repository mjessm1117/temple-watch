extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Scene = preload("res://scenes/temple.tscn")
const Phone = preload("res://scripts/phone_layout.gd")
const Card = preload("res://scripts/w25_temple_ui.gd")
const Badges = preload("res://scripts/campaign/home_badges.gd")
const SHOTS = "res://../docs/w51/taskcard/shots/"
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W51 TASKCARD: " + note)

func frames(n: int = 8) -> void:
	for i in n: await process_frame

func shot(display: SubViewport, name: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args(): return
	await frames(3)
	await RenderingServer.frame_post_draw
	var path := SHOTS + ("before" if "--before" in OS.get_cmdline_user_args() else "after") + "-" + name + ".png"
	check(display.get_texture().get_image().save_png(path) == OK, "saved " + path)

func scenario(size: Vector2i) -> void:
	Phone.test_window_size = size
	Phone.test_scale = 1.0
	Phone.test_touch = 0
	Phone.test_mobile = 0
	root.size = size
	root.content_scale_size = size
	var display := SubViewport.new()
	display.size = size
	display.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(display)
	var flow: Node = root.get_node("CampaignFlow")
	flow.save_path = "user://w51-taskcard-%d.json" % OS.get_process_id()
	var campaign := Campaign.new()
	if not campaign.state.options.is_empty():
		var first: Dictionary = campaign.state.options[0]
		campaign.state.pending_mission = first.duplicate(true)
		campaign.state.pending_mission["mission_id"] = str(first.mission)
		campaign.apply_mission_result({"mission_id":str(first.mission), "win":true, "rewards":{}, "units":[{"id":campaign.state.roster[0].id, "status":"active", "hp":10, "max_hp":10}]})
	campaign.state.wings.archives = 1
	campaign.state.res.credits = 1000
	if not campaign.state.options.is_empty():
		campaign.state.options[0].deadline = int(campaign.state.sith.day) + 4
	flow.campaign = campaign
	flow.story = campaign.story
	flow.active = true
	var home: Control = Scene.instantiate()
	display.add_child(home)
	await frames()
	var rail := home.find_child("TaskRailCard", true, false) as Button
	var caption := home.find_child("PriorityBannerText", true, false) as Label
	check(rail != null and caption != null, "%s has real card nodes" % size)
	if rail == null or caption == null:
		display.queue_free()
		await frames()
		return
	var bounds := Rect2(Vector2.ZERO, Vector2(size))
	check(bounds.encloses(rail.get_global_rect()), "%s card stays on screen" % size)
	check(rail.get_global_rect().encloses(caption.get_global_rect()), "%s caption stays inside card" % size)
	check(rail.size.y <= 64, "%s card uses at most 64 px of top chrome" % size)
	var cases := [
		{"room_id":"war", "label":"Review the board"},
		{"room_id":"war", "label":"Review the threat", "days_left":4},
		{"room_id":"war", "label":"Choose a squad"},
		{"room_id":"works", "label":"Restore Temple power"},
		{"room_id":"works", "label":"Build Archives"},
		{"room_id":"archives", "label":"Review finished study"},
		{"room_id":"archives", "label":"Choose a study"},
		{"room_id":"barracks", "label":"Promote someone"},
		{"room_id":"forge", "label":"Start a Forge project"},
		{"room_id":"", "label":"", "_badges":{"Roster":{"count":1, "action":"Recruit"}}},
		{"room_id":"", "label":"", "_badges":{"Roster":{"count":2, "action":"Recover"}}},
		{"room_id":"", "label":"", "_badges":{}}
	]
	for entry in ([] if "--capture-only" in OS.get_cmdline_user_args() else cases):
		var copy: String = Card.new().call("task_copy", campaign, entry, entry.get("_badges", Badges.collect(campaign)))
		caption.text = copy
		Card.new().call("_fit_caption", caption, rail)
		await frames(2)
		var lines := caption.get_line_count()
		var font := caption.get_theme_font("font")
		var font_size := caption.get_theme_font_size("font_size")
		var text_width := font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		check(not copy.contains("...") and not copy.contains("…"), "%s no ellipsis: %s" % [size, copy])
		check(lines <= (2 if size.x < size.y else 1) and text_width <= (rail.size.x - 20) * (2 if size.x < size.y else 1), "%s text fits: %s (%d lines, %.0f/%.0f)" % [size, copy, lines, text_width, rail.size.x - 20])
	check(rail.get_global_rect().size.y >= 44, "%s tap target" % size)
	home._refresh_shell()
	await frames()
	if home.panel_open:
		home._close_station()
		await frames()
	check(not home.panel_open, "%s home capture has no open panel" % size)
	await shot(display, "home-%dx%d" % [size.x, size.y])
	home._change_page("Roster")
	await frames()
	await shot(display, "people-%dx%d" % [size.x, size.y])
	if size == Vector2i(844, 390):
		home._close_station()
		campaign.state.research.cur = "ataru"
		campaign.state.options.append_array(campaign.state.options.duplicate(true))
		campaign.state.options.append_array(campaign.state.options.duplicate(true))
		home._refresh_shell()
		await frames()
		await shot(display, "busy-home-%dx%d" % [size.x, size.y])
	display.queue_free()
	await frames()

func run() -> void:
	for size in [Vector2i(390, 844), Vector2i(844, 390), Vector2i(956, 440), Vector2i(1180, 830), Vector2i(1366, 768)]:
		await scenario(size)
	print("W51 TASKCARD: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
