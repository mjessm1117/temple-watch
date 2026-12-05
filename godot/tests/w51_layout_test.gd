extends SceneTree
const Campaign = preload("res://scripts/campaign/state.gd")
const Temple = preload("res://scenes/temple.tscn")
const Phone = preload("res://scripts/phone_layout.gd")
const SIZES := [Vector2i(390, 844), Vector2i(844, 390), Vector2i(956, 440), Vector2i(1180, 830), Vector2i(1366, 768)]
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W51 LAYOUT: " + label)

func frames() -> void:
	for i in 8: await process_frame

func capture(display: SubViewport, label: String, size: Vector2i) -> void:
	var path := "res://../docs/w51/layout/shots/%s-%dx%d.jpg" % [label, size.x, size.y]
	var texture := display.get_texture()
	check(texture != null and texture.get_image().save_jpg(path, 0.82) == OK, "capture " + path)

func fixture(busy: bool) -> Campaign:
	var campaign := Campaign.new("normal")
	campaign.state.story.done = 1
	campaign.state.wings.archives = 1
	campaign.state.res.credits = 1000
	if busy:
		campaign.state.story.done = 3
		campaign.state.research.cur = "ataru"
		campaign.state.research.prog = 2.0
		var offers: Array = campaign.state.options.duplicate(true)
		if not offers.is_empty():
			campaign.state.options.append(offers[0].duplicate(true))
			campaign.state.options.append(offers[0].duplicate(true))
	return campaign

func inspect(home: Control, size: Vector2i, people_open: bool) -> void:
	var head: Control = home.find_child("TempleHeader", true, false)
	var task: Control = home.find_child("TaskRailCard", true, false)
	var people: Control = home.find_child("People44Rail", true, false)
	var cutaway: Control = home.temple_view
	var panel: Control = home.station_panel
	check(head != null and task != null and people != null and cutaway != null and panel != null, "regions exist %s" % size)
	if head == null or task == null or people == null or cutaway == null or panel == null: return
	var chrome := [head.get_global_rect()]
	if task.visible: chrome.append(task.get_global_rect())
	if people.visible: chrome.append(people.get_global_rect())
	for i in chrome.size():
		for j in range(i + 1, chrome.size()):
			check(not chrome[i].intersects(chrome[j]), "chrome pieces separate %s %s" % [size, people_open])
		if cutaway.visible:
			check(not chrome[i].intersects(cutaway.get_global_rect()), "chrome clear of cutaway %s %s" % [size, people_open])
	if panel.visible and cutaway.visible:
		check(not panel.get_global_rect().intersects(cutaway.get_global_rect()), "panel clear of cutaway %s %s" % [size, people_open])
	if panel.visible:
		for area in chrome:
			check(not panel.get_global_rect().intersects(area), "panel clear of chrome %s %s" % [size, people_open])
		var footer: Control = home.find_child("TempleNavigation", true, false)
		check(not panel.get_global_rect().intersects(footer.get_global_rect()), "panel clear of footer %s %s" % [size, people_open])
	if people_open:
		check(not task.visible and not people.visible, "rails stay hidden on People %s" % size)
	else:
		check(task.visible and people.visible, "rails visible on home %s" % size)
		var caption: Label = task.find_child("PriorityBannerText", true, false)
		if caption != null:
			var width: float = caption.get_theme_font("font").get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, caption.get_theme_font_size("font_size")).x
			check(width <= caption.size.x and not caption.text.contains("..."), "task text fits %s" % size)
		if size.x < 1000:
			check(task.size.y >= 44.0 and people.size.y >= 44.0, "phone rail targets 44px %s" % size)
		if size.x > size.y and size.x < 1000:
			var bottom := maxf(head.get_global_rect().end.y, maxf(task.get_global_rect().end.y, people.get_global_rect().end.y))
			check(bottom <= 64.0 and cutaway.get_global_rect().position.y <= 72.0, "landscape chrome budget %s" % size)
		if size.x < size.y:
			check(cutaway.get_global_rect().size.y >= size.y * 0.45, "portrait cutaway height %s" % size)
	var readout: Control = home.find_child("TempleReadout", true, false)
	if size.x >= 1100 and not people_open:
		check(readout != null and readout.visible, "desktop/tablet readout reserved %s" % size)
		if readout != null and readout.visible:
			check(not readout.get_global_rect().intersects(cutaway.get_global_rect()), "readout clear of cutaway %s" % size)
			for area in chrome:
				check(not readout.get_global_rect().intersects(area), "readout clear of chrome %s" % size)

func run() -> void:
	var before := "--capture-before" in OS.get_cmdline_user_args()
	var take_shots := before or "--capture-after" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../docs/w51/layout/shots"))
	Phone.test_scale = 1.0
	Phone.test_touch = 0
	Phone.test_mobile = 0
	var flow := root.get_node("CampaignFlow")
	for size in SIZES:
		Phone.test_window_size = size
		var display := SubViewport.new()
		display.size = size
		display.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(display)
		for busy in [false, true]:
			var campaign := fixture(busy)
			flow.campaign = campaign
			flow.story = campaign.story
			flow.active = true
			var home: Control = Temple.instantiate()
			display.add_child(home)
			await frames()
			var prefix := "before" if before else "after"
			if not busy:
				if not before: inspect(home, size, false)
				if take_shots: await capture(display, prefix + "-home", size)
				home._change_page("People")
				await frames()
				if not before: inspect(home, size, true)
				if take_shots: await capture(display, prefix + "-people", size)
				if not before:
					home._close_station()
					await frames()
					check(home.find_child("TaskRailCard", true, false).visible and home.find_child("People44Rail", true, false).visible, "rails restore after close %s" % size)
			else:
				if take_shots: await capture(display, prefix + "-busy", size)
			home.queue_free()
			await frames()
		display.queue_free()
		await frames()
	Phone.test_window_size = Vector2i.ZERO
	Phone.test_scale = 0.0
	Phone.test_touch = -1
	Phone.test_mobile = -1
	print("W51 LAYOUT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
