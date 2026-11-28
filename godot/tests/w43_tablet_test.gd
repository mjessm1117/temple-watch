extends SceneTree
const Phone = preload("res://scripts/phone_layout.gd")
const Menu = preload("res://scenes/menu.tscn")
const Temple = preload("res://scenes/temple.tscn")
const Campaign = preload("res://scripts/campaign/state.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W43 TABLET: " + message)

func frames(count: int = 4) -> void:
	for i in count: await process_frame

func run() -> void:
	Phone.test_scale = 1.0
	Phone.test_touch = 0
	Phone.test_mobile = 0
	var tablet := Vector2i(1180, 830)
	Phone.test_window_size = tablet
	root.size = tablet
	root.content_scale_size = tablet
	check(Phone.screen_class(tablet) == "tablet", "1180x830 uses tablet layout")
	check(Phone.battle_compact(tablet) and Phone.narrow(tablet), "battle keeps compact rules on tablet")
	check(Phone.battle_compact(Vector2i(1366, 900)), "wider tablets also use compact battle layout")
	var flow := root.get_node("CampaignFlow")
	flow.save_path = "user://w43-tablet-%d.json" % OS.get_process_id()
	var campaign := Campaign.new()
	flow.campaign = campaign
	flow.story = campaign.story
	flow.active = true
	var menu: Control = Menu.instantiate()
	root.add_child(menu)
	await frames()
	var logo := menu.find_child("TabletLogo", true, false) as Label
	var actions := menu.find_child("TabletActions", true, false) as Control
	var starting := menu.find_child("StartButton", true, false) as Button
	check(logo != null and actions != null and starting != null, "tablet title has logo and actions")
	if logo != null and starting != null:
		check(logo.is_visible_in_tree() and starting.is_visible_in_tree(), "both title columns are visible")
		check(starting.global_position.x - logo.global_position.x > 100.0, "title columns are separated")
		check(starting.size.y >= 52.0 and starting.get_theme_font_size("font_size") >= 18, "title action is readable and tappable")
	menu.queue_free()
	await frames(2)
	var home: Control = Temple.instantiate()
	root.add_child(home)
	await frames()
	var caption := home.find_child("StationHeading", true, false) as Label
	check(caption != null and caption.get_theme_font_size("font_size") >= 16, "Temple caption is at least 16px")
	var room := home.find_child("DrawerRoom_barracks", true, false) as Button
	check(room != null and room.custom_minimum_size.y >= 52.0, "tablet room target is enlarged")
	home.queue_free()
	await frames(2)
	check(Phone.screen_class(Vector2i(844, 390)) == "compact", "844x390 stays compact")
	check(Phone.screen_class(Vector2i(1920, 1080)) == "desktop", "1920x1080 stays desktop")
	check(Phone.screen_class(Vector2i(1920, 1200)) == "desktop", "explicit desktop width stays desktop")
	Phone.test_window_size = Vector2i.ZERO
	Phone.test_scale = 0.0
	Phone.test_touch = -1
	Phone.test_mobile = -1
	print("W43 Tablet: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
