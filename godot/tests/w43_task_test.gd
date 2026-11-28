extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Scene = preload("res://scenes/temple.tscn")
const Phone = preload("res://scripts/phone_layout.gd")
const Badges = preload("res://scripts/campaign/home_badges.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W43 TASK: " + message)

func frames(count: int = 5) -> void:
	for i in count: await process_frame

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
	flow.save_path = "user://w43-task-%d.json" % OS.get_process_id()
	var campaign := Campaign.new()
	check(not campaign.state.options.is_empty(), "%s has mission offers" % size)
	if campaign.state.options.is_empty():
		display.queue_free()
		await frames()
		return
	campaign.state.options[0].deadline = int(campaign.state.sith.day) + 4
	check(Badges.nearest_mission_deadline_days(campaign) == 4, "%s computes nearest mission expiry" % size)
	flow.campaign = campaign
	flow.story = campaign.story
	flow.active = true
	var home: Control = Scene.instantiate()
	display.add_child(home)
	await frames(8)
	var rail := home.find_child("TaskRailCard", true, false) as Button
	var caption := home.find_child("PriorityBannerText", true, false) as Label
	check(rail != null and rail.size.x > float(size.x) * 0.55, "%s task card exceeds 55%% of screen" % size)
	var text_value := caption.text if caption != null else ""
	var count_pattern := RegEx.new()
	count_pattern.compile("[0-9]+ missions?")
	check(count_pattern.search(text_value) != null and text_value.contains("4d"), "%s card shows count and 4d deadline: %s" % [size, text_value])
	check(caption != null and caption.max_lines_visible == 2 and caption.get_line_count() <= 2 and rail.size.y <= 64, "%s card uses at most two lines and 20px extra height" % size)
	check(rail != null and rail.pressed.get_connections().size() > 0, "%s card has a tap action" % size)
	print("W43 TASK SIZE %s: width=%.1f height=%.1f lines=%d text=%s" % [size, rail.size.x, rail.size.y, caption.get_line_count(), text_value])
	display.queue_free()
	await frames()

func run() -> void:
	for size in [Vector2i(844, 390), Vector2i(956, 440)]: await scenario(size)
	var empty := Campaign.new()
	empty.state.options.clear()
	check(Badges.nearest_mission_deadline_days(empty) == null, "No missions have no deadline")
	print("W43 TASK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
