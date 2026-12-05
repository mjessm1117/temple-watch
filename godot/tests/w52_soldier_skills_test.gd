extends SceneTree
## Exercises the live fixed-tree adapter, including every class and veteran page.
const Campaign = preload("res://scripts/campaign/state.gd")
const SkillTree = preload("res://scripts/campaign/loadout_skill_tree.gd")
const Classes = preload("res://scripts/class_registry.gd")
const Frame = preload("res://scripts/campaign/loadout_soldier_frame.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Preferences = preload("res://scripts/campaign/style21_preferences.gd")
var checks := 0
var failures := 0

class Host extends Control:
	var flow: Node
	var skill_confirm := Button.new()
	var arsenal: Node = self
	func _refresh() -> void: pass
	func _show_skills() -> void: pass

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W52 SKILLS: " + message)

func settle() -> void:
	for i in 4: await process_frame

func contains(outer: Control, inner: Control) -> bool:
	return outer.get_global_rect().grow(0.5).encloses(inner.get_global_rect())

func check_label(text: Label, panel: Control, prefix: String) -> void:
	check(text.get_theme_font_size("font_size") >= 13, prefix + " readable type")
	check(text.get_line_count() == text.get_visible_line_count(), prefix + " full line count")
	check(text.get_line_count() * text.get_line_height() <= text.size.y + 0.5, prefix + " text height fits")
	check(contains(panel, text), "%s bounds %s within %s" % [prefix, text.get_global_rect(), panel.get_global_rect()])

func run() -> void:
	var flow = root.get_node("CampaignFlow")
	flow.campaign = Campaign.new(); flow.active = true
	flow.save_path = "user://w52-skills-test.json"
	Phone.test_touch = 1; Phone.test_mobile = 1
	Preferences.set_value("text_scale", 1.0)
	for dimensions in [Vector2i(844, 390), Vector2i(1334, 750)]:
		root.set_block_signals(true)
		root.content_scale_factor = 1.0; root.content_scale_size = dimensions; root.size = dimensions
		root.set_block_signals(false)
		Phone.test_window_size = dimensions
		await settle()
		for cls in Classes.classes(): await inspect_class(flow, cls, dimensions)
	Phone.test_touch = -1; Phone.test_mobile = -1; Phone.test_window_size = Vector2i.ZERO
	print("W52 SOLDIER SKILLS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func inspect_class(flow: Node, cls: String, dimensions: Vector2i) -> void:
	var r: Dictionary = flow.session().soldier("u3")
	r.cls = cls; r.rank = 2; r.picks = []; r.extra_picks = []; r.spec = ""
	r.rank_retraining = true; r.s2_nodes = []; r.s2_version = 2
	var host := Host.new(); host.flow = flow; host.set_meta("w52_fixed_frame", true)
	root.add_child(host); host.size = dimensions; host.add_child(host.skill_confirm)
	var tree := SkillTree.new(); host.add_child(tree)
	tree.size = Frame.rects(Vector2(dimensions)).content.size
	tree.setup(host, "u3")
	await settle()
	var pages = tree.fixed_pages
	check(pages != null, cls + " uses live fixed-tree adapter")
	if pages == null:
		host.queue_free(); await process_frame; return
	pages.size = tree.size; pages._layout()
	var visited := {}
	for index in pages.pages.size():
		pages.page_index = index; pages._show_page()
		await settle()
		check(pages.toolbar.size.y <= 44.5, cls + " pager never grows")
		for entry in pages.pages[index].entries:
			pages.select(entry)
			await settle()
			var prefix := "%s %s %s" % [dimensions, cls, entry.id]
			visited[str(entry.id)] = true
			for row in pages.card_entries:
				var card: Button = row.card
				var effect: Label = card.get_node("Effect")
				check(card.size.x >= 44 and card.size.y >= 44, prefix + " 44px targets")
				check(contains(pages, card), prefix + " card inside content")
				check(not effect.text.is_empty() and effect.text.length() <= 24, prefix + " short visible effect")
				check_label(effect, card, prefix + " effect")
				check_label(card.get_node("AbilityName"), card, prefix + " name")
				check(card.get_node("AbilityName").get_rect().end.y <= effect.position.y + 0.5, prefix + " name and effect do not overlap")
			for label in [pages.detail_title, pages.description, pages.cost, pages.status]:
				if label.is_visible_in_tree(): check_label(label, pages.detail_panel, prefix + " detail " + str(label.name))
			check(contains(pages, pages.detail_panel), prefix + " detail panel inside content")
			check(pages.description.get_rect().end.y <= pages.cost.position.y + 0.5, prefix + " description never overlaps cost")
			var ability: Dictionary = entry.ability
			var expected := str(ability.get("description", ability.get("desc", tree._effect_line(ability))))
			check(expected in pages.description.text, prefix + " full description retained")
			if ability.has("details"): check(str(ability.details) in pages.description.text, prefix + " full detailed rules retained")
			if entry.kind == "node": check("1 training point" in pages.cost.text and "no AP" in pages.cost.text, prefix + " passive cost visible")
			elif entry.kind in ["starter", "rank"]: check(" AP" in pages.cost.text and "Focus" in pages.cost.text, prefix + " action costs visible")
			for scroll in pages.find_children("*", "ScrollContainer", true, false): check(not scroll.is_visible_in_tree(), prefix + " no scroll")
	check(visited.size() >= 20, cls + " starters, upgrades and veteran ranks all reached")
	check(r.s2_nodes.is_empty() and r.picks.is_empty(), cls + " inspections never spend points or make rank choices")
	var last_page: int = pages.page_index
	var last_id: String = str(pages.inspected.id)
	tree.build(); await settle()
	check(tree.fixed_pages.page_index == last_page and str(tree.fixed_pages.inspected.id) == last_id, cls + " refresh preserves selected rank page and skill")
	host.queue_free(); await process_frame
