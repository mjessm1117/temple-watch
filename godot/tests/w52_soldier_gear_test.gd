extends SceneTree
## Exhaustive fixed-panel gear coverage: all classes, slots and option pages.
const Campaign = preload("res://scripts/campaign/state.gd")
const Classes = preload("res://scripts/class_registry.gd")
const Arsenal = preload("res://scripts/campaign/loadout_arsenal.gd")
const Gear = preload("res://scripts/campaign/gear.gd")
const Data = preload("res://scripts/campaign/data.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const People = preload("res://scripts/w25_roster_people.gd")
var checks := 0
var failures := 0

class Host extends Control:
	var flow: Node
	var armory_slot := ""
	var armory_skills := false
	var from_temple := false
	var stage_container := Control.new()
	var skill_confirm := Button.new()
	var item_detail: VBoxContainer
	var review_item: Dictionary = {}
	var review_model_preview := false
	var review_action: Callable
	var review_visible := false
	var arsenal: Control
	func wire_button(_button: Button) -> void: pass
	func loadout_delta25(id: String, item: Variant) -> Array:
		return preload("res://scripts/w25_roster_people.gd").delta(flow.session(), id, item)
	func change_gear(action: String, _kind: String, key: String) -> bool:
		if action == "utility": return preload("res://scripts/campaign/gear.gd").buy_utility(flow.session(), "u3", key)
		return false
	func hide_purchase_review() -> void:
		review_visible = false; review_action = Callable(); review_item.clear()
	func show_purchase_review(action: Callable, _cost: int, _kyber: int) -> void:
		review_action = action; review_visible = true
	func accept() -> void:
		var action := review_action
		hide_purchase_review()
		if action.is_valid(): action.call()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W52 GEAR: " + message)

func settle() -> void:
	for i in 3: await process_frame

func luminance(color: Color) -> float:
	var linear := color.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b

func contrast(a: Color, b: Color) -> float:
	var left := luminance(a); var right := luminance(b)
	return (maxf(left, right) + 0.05) / (minf(left, right) + 0.05)

func label_check(label: Label, parent: Control, context: String) -> void:
	check(label.is_visible_in_tree(), context + " visible")
	check(label.text.strip_edges() != "", context + " nonempty")
	check(label.get_theme_font_size("font_size") >= 13, context + " font >=13")
	check(parent.get_global_rect().grow(0.5).encloses(label.get_global_rect()), "%s inside card label=%s card=%s text=%s" % [context, label.get_global_rect(), parent.get_global_rect(), label.text])
	check(label.get_minimum_size().y <= label.size.y + 0.5, context + " all content height visible")
	check(label.get_visible_line_count() == label.get_line_count(), context + " all lines visible")
	check(not label.clip_text and label.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, context + " no truncation")
	if label.autowrap_mode == TextServer.AUTOWRAP_OFF:
		var text_width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		check(text_width <= label.size.x + 0.5, context + " full line width visible")
	var bg: Color = parent.get_theme_stylebox("normal").bg_color if parent is Button else Color("122229")
	check(contrast(label.get_theme_color("font_color"), bg) >= 4.5, context + " WCAG AA text contrast")

func panel_check(panel: Control, prefix: String) -> void:
	for slot in panel.slot_controls:
		check(panel.get_global_rect().grow(0.5).encloses(slot.get_global_rect()), prefix + " slot inside panel")
		check(slot.size.x >= 44 and slot.size.y >= 44, prefix + " slot touch target")
		label_check(slot.get_node("ItemName"), slot, prefix + " slot name")
		label_check(slot.get_node("Effect"), slot, prefix + " slot effect")
	for option in panel.option_controls:
		check(panel.get_global_rect().grow(0.5).encloses(option.get_global_rect()), prefix + " option inside panel")
		if not option is Button: continue
		check(option.size.x >= 44 and option.size.y >= 44, prefix + " option target")
		for key in ["OptionName", "OptionEffect", "StatDelta", "Availability"]:
			label_check(option.get_node(key), option, prefix + " " + key)
		check(option.get_node("OptionEffect").get_line_count() == 1, prefix + " effect is one visible line")
		check(option.get_node("StatDelta").get_line_count() == 1, prefix + " delta is one visible line")
	for button in [panel.slots_previous, panel.slots_next, panel.options_previous, panel.options_next]:
		check(panel.get_global_rect().grow(0.5).encloses(button.get_global_rect()) and button.size.x >= 44 and button.size.y >= 44, prefix + " paging target inside panel")

func inspect_class(class_id: String, dimensions: Vector2) -> void:
	var flow = root.get_node("CampaignFlow")
	flow.campaign = Campaign.new(); flow.active = true
	var soldier: Dictionary = flow.session().soldier("u3")
	soldier.cls = class_id.capitalize(); soldier.rank = 8; soldier.skill_rank = 8
	var jedi := Progression.is_jedi(soldier)
	soldier.gear.w = 1; soldier.gear.saber = 1
	soldier.gear.armor = "armoredRobes" if jedi else "heavy"
	soldier.gear.util = "shield"
	for kind in ["s" if jedi else "w", "a"]:
		var pool: Dictionary = Data.get_table("gear", Gear.POOL_KEY[kind])
		var installed: Array = []
		for key in pool:
			if pool[key].get("who", "any") not in ["any", "jedi" if jedi else "troop"]: continue
			if installed.size() < 2: installed.append(key)
		soldier.gear[Gear.MOD_KEY[kind]] = installed
	var host := Host.new(); host.flow = flow
	host.set_meta("w52_fixed_frame", true)
	root.add_child(host); host.size = Vector2(844, 390)
	host.add_child(host.stage_container); host.add_child(host.skill_confirm)
	var arsenal := Arsenal.new(); host.arsenal = arsenal; host.add_child(arsenal)
	arsenal.size = dimensions; arsenal.setup(host, "u3")
	await settle(); arsenal.size = dimensions; arsenal.layout_fixed(); await settle()
	var panel = arsenal.fixed_panel
	check(panel.size.is_equal_approx(dimensions), "%s %s requested fixed panel size" % [class_id, dimensions])
	var visited: Dictionary = {}
	for slot_index in panel.slots.size():
		var slot: Dictionary = panel.slots[slot_index]
		panel.slot_page = slot_index / 4
		arsenal._select_slot(str(slot.key)); panel.refresh()
		await settle()
		var pages := maxi(1, ceili(panel.option_count / 2.0))
		for page in pages:
			panel.option_page = page; panel.refresh(); await settle()
			panel_check(panel, "%s %s %s page%d" % [class_id, dimensions, slot.key, page])
			for option in panel.option_controls:
				if option is Button: visited[str(option.get_meta("offer").get("title", "")) + str(slot.key)] = true
	check(visited.size() >= 10, class_id + " all equipment choices remain reachable")
	if class_id == "trooper": await transaction_check(host, arsenal)
	host.queue_free(); await settle()

func transaction_check(host: Host, arsenal: Control) -> void:
	var campaign = host.flow.session()
	var soldier: Dictionary = campaign.soldier("u3")
	soldier.gear.util = "none"; campaign.state.res.credits = 1000
	# Refreshing the rules model after setting the fixture removes stale Equipped flags.
	var replacement := Arsenal.new(); host.add_child(replacement)
	replacement.size = arsenal.size; replacement.setup(host, "u3")
	arsenal.hide()
	replacement._select_slot("utility"); await settle(); replacement.layout_fixed()
	var panel = replacement.fixed_panel
	var candidate: Dictionary = {}
	for offer in replacement.offers:
		if offer.action == "utility" and offer.key == "frag" and offer.enabled: candidate = offer; break
	check(not candidate.is_empty(), "fixture has affordable utility offer")
	if candidate.is_empty(): return
	var before: int = campaign.state.res.credits
	var saved_gear: Dictionary = soldier.gear.duplicate(true)
	replacement._review_offer(candidate.card)
	check(host.review_visible and campaign.state.res.credits == before and soldier.gear == saved_gear, "preview spends nothing and changes no gear")
	host.hide_purchase_review()
	check(not host.review_visible and campaign.state.res.credits == before and soldier.gear == saved_gear, "cancel preserves gear and credits")
	replacement._review_offer(candidate.card); host.accept()
	check(soldier.gear.util == "frag" and campaign.state.res.credits == before - int(candidate.cost), "confirm equips and spends exact quoted cost")
	host.accept()
	check(campaign.state.res.credits == before - int(candidate.cost), "second confirm cannot spend twice")
	var summaries: Array = preload("res://scripts/campaign/loadout_inline_gear.gd").summary_entries(campaign, soldier)
	check(summaries.size() == 4 and summaries[3].name.contains("Medkit ×2") and summaries[3].name.contains("Frag ×1"), "summary preserves base kit counts after optional utility equip")

func run() -> void:
	var flow = root.get_node("CampaignFlow")
	flow.save_path = "user://w52-soldier-gear-test.json"
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1.0
	root.set_block_signals(true)
	root.content_scale_factor = 1.0; root.content_scale_size = Vector2i(1334, 750); root.size = Vector2i(1334, 750)
	root.set_block_signals(false)
	for dimensions in [Vector2(478, 266), Vector2(780, 560)]:
		for class_id in (["trooper"] if "quick" in OS.get_cmdline_user_args() else Classes.classes()):
			await inspect_class(str(class_id), dimensions)
	Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_scale = 0.0
	print("W52 SOLDIER GEAR: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
