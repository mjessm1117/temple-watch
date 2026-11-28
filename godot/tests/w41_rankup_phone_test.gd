extends SceneTree
## Phone matrix deliberately sets actual root geometry after every profile change.
## Older suites change the root themselves, so command-line resolution is insufficient.
const Campaign = preload("res://scripts/campaign/state.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const Promotion = preload("res://scripts/campaign/promotion_screen.gd")
const SkillCard = preload("res://scripts/campaign/skill_card.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Prefs = preload("res://scripts/campaign/style21_preferences.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W41 RANKUP: " + message)

func resize_to(value: Vector2i) -> void:
	# The graphics autoload treats headless portrait windows as an absent display.
	# Block its resize callback while assigning the test viewport explicitly.
	root.set_block_signals(true)
	DisplayServer.window_set_size(value)
	root.content_scale_factor = 1.0
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = value
	root.size = value
	Phone.test_window_size = value
	root.set_block_signals(false)
	for i in 3: await process_frame

func run() -> void:
	var previous_scale: float = Prefs.get_value("text_scale")
	for scale in [1.0, 1.15, 1.3]:
		Prefs.set_value("text_scale", scale)
		for value in [Vector2i(844, 390), Vector2i(390, 844), Vector2i(956, 440), Vector2i(667, 375)]:
			await resize_to(value)
			for level in [3, 5]:
				var c = Campaign.new()
				var r: Dictionary = c.soldier("u1")
				r.rank = level
				r.skill_rank = level
				r.picks = []
				r.spec = ""
				for earned in range(1, level):
					check(Progression.choose(r, str(Progression.tree_options(r, earned)[0])), "prepare rank %d" % earned)
				r.pick = Progression.pending_rank(r)
				var flow = root.get_node("CampaignFlow")
				flow.campaign = c
				flow.active = true
				flow.save_path = "user://w41-rankup-test.json"
				var screen := Promotion.new()
				root.add_child(screen)
				screen.setup(c, "u1")
				for i in 8: await process_frame
				var context := "%s %d%% R%d" % [value, roundi(scale * 100), level]
				var viewport := Rect2(Vector2.ZERO, Vector2(value))
				var bounds := screen.scroll.get_global_rect()
				var grid: GridContainer = screen.rank_rows[level].get_node("ChoiceGrid")
				check(root.size == value and screen.size == Vector2(value), context + " uses actual requested geometry root=%s screen=%s viewport=%s" % [root.size, screen.size, screen.get_viewport_rect()])
				check(viewport.encloses(screen.confirm.get_global_rect()) and viewport.encloses(screen.done_button.get_global_rect()), context + " action buttons in viewport")
				check(screen.confirm.size.y >= 44.0 and screen.done_button.size.y >= 44.0, context + " touch targets")
				check(absf(grid.get_global_rect().position.y - bounds.position.y) <= 1.0, context + " scroll focuses choices below heading")
				for card in screen.cards.values():
					var rect: Rect2 = card.get_global_rect()
					check(card.get_script() == SkillCard and card.icon_rect.texture != null, context + " shared icon card")
					check(rect.position.x >= bounds.position.x - 1.0 and rect.end.x <= bounds.end.x + 1.0, context + " card fits horizontally")
					# Wider views show paired paths; narrow portrait keeps full names.
					if grid.columns == 2 or value.y > value.x:
						check(rect.position.y >= bounds.position.y - 1.0 and rect.end.y <= bounds.end.y + 1.0, context + " both choices fully visible")
					for label in card.find_children("*", "Label", true, false):
						if not label.visible: continue
						check(label.get_global_rect().end.y <= rect.end.y - 3.0, context + " " + str(label.name) + " inside card")
					var effect: Label = card.find_child("Effect_*", true, false)
					if value.y < 480:
						check(effect.autowrap_mode == TextServer.AUTOWRAP_OFF and effect.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS, context + " compact effect ellipsizes")
				var before: Array = r.picks.duplicate()
				screen.preview_choice(level, 0)
				check(r.picks == before and not screen.confirm.disabled, context + " preview does not spend")
				screen.cancel_preview()
				check(r.picks == before and screen.confirm.disabled, context + " cancel preserves picks")
				screen.preview_choice(level, 0)
				screen._confirm()
				check(r.picks.size() == level and r.pick == 0, context + " confirm commits once")
				print("W41 RANKUP GEOMETRY %s scroll=%s card=%s" % [context, bounds.size, grid.get_child(0).size])
				screen.queue_free()
				await process_frame
	Prefs.set_value("text_scale", previous_scale)
	Phone.test_window_size = Vector2i.ZERO
	print("W41 RANKUP: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
