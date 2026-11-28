extends SceneTree

const Campaign = preload("res://scripts/campaign/state.gd")
const Battle = preload("res://scripts/campaign/battle_bridge.gd")
const Early = preload("res://scripts/story/w29e_early_story.gd")
const Details = preload("res://scripts/campaign/galaxy_details.gd")
const Bot = preload("res://tests/campaign_bot.gd")
var checks := 0
var failures := 0

class CardView:
	extends RefCounted
	var detail := VBoxContainer.new()
	var campaign: RefCounted
	var selected := 0
	var excerpt := false
	var phone_more := false

func card_text(c: RefCounted, compact: bool = false) -> String:
	c.state.options = [{"mission":"envoy", "story":true, "adv":true}]
	var view := CardView.new()
	view.campaign = c
	view.excerpt = compact
	Details.mission_panel(view)
	var text := ""
	for label in view.detail.find_children("*", "Label", true, false): text += str(label.text) + "\n"
	view.detail.free()
	return text

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func envoy_battle(c: RefCounted, seed_value: int = 44):
	c.state.options = [{"mission":"envoy", "story":true, "adv":false, "map_variant":0}]
	check(not c.select_mission(0).is_empty(), "envoy deploys")
	return Battle.create(c, seed_value)

func run() -> void:
	var old := Campaign.new()
	check(not old.state.flags.has("w44_rescue_choice"), "new and old saves leave choice unset")
	check(Early.envoy_consequence(old.state).is_empty(), "unset choice has no consequence")
	check(not old.story.start_briefing("envoy").text.contains("Because you"), "unset briefing stays as before")
	check(not card_text(old).contains("Because you"), "unset mission card stays as before")
	var old_battle = envoy_battle(old)
	check(old_battle != null, "unset envoy battle builds")
	var old_players: int = old_battle.living("player").size()
	var old_enemies: int = old_battle.living("enemy").size()
	var old_aim := int(old_battle.living("enemy")[0].aim)
	var original_aim := {}
	for unit in old_battle.living("enemy"): original_aim[unit.id] = unit.aim

	var protect := Campaign.new()
	var rescue_brief: Dictionary = protect.story.start_briefing("rescue")
	check(rescue_brief.text.contains("evacuation costs the scouts"), "rescue choice states the cost")
	var rescue_debrief: Dictionary = protect.story.start_debrief({"mission_id":"rescue", "won":true, "units":[]})
	check(protect.state.flags.get("w44_rescue_choice") == "protect", "rescue publishes protect")
	check(rescue_debrief.text.contains("delay cost your scouts their window"), "rescue debrief names immediate cost")
	check(protect.story.start_briefing("envoy").text.contains("Because you protected the refugees"), "protect briefing cause and effect")
	check(card_text(protect, true).contains("Because you protected the refugees") and card_text(protect, true).contains("+5 aim"), "protect phone card shows cause and cost")
	var protect_battle = envoy_battle(protect)
	check(protect_battle != null, "protect envoy battle builds")
	check(protect_battle.living("player").size() == old_players + 1, "Mira escort joins battle")
	check(protect_battle.living("player").any(func(u): return str(u.get("name", "")) == "Mira's evac escort"), "escort named in battle")
	check(int(protect_battle.living("enemy")[0].aim) == old_aim + 5, "lost scouting raises guard aim")
	check(protect.story.start_debrief({"mission_id":"envoy", "won":true, "units":[]}).text.begins_with("Because you protected the refugees"), "protect debrief opens with cause and effect")
	var path := "user://w44-consequence-save.json"
	check(protect.save(path), "save protect choice")
	var reloaded := Campaign.new()
	check(reloaded.load_save(path) and reloaded.state.flags.get("w44_rescue_choice") == "protect", "load protect choice")

	var other := Campaign.new()
	check(other.story.start_briefing("archive").text.contains("Mira Tal's convoy leaves"), "archive choice states its cost")
	var archive_debrief: Dictionary = other.story.start_debrief({"mission_id":"archive", "won":true, "units":[]})
	check(other.state.flags.get("w44_rescue_choice") == "other", "archive publishes other")
	check(archive_debrief.text.contains("Mira's convoy left"), "archive debrief names people left behind")
	check(other.story.start_briefing("envoy").text.contains("Because you followed the records"), "other briefing cause and effect")
	check(card_text(other, true).contains("Because you followed the records") and card_text(other, true).contains("one guard"), "other phone card shows cause and benefit")
	var other_battle = envoy_battle(other)
	check(other_battle != null, "other envoy battle builds")
	check(other_battle.living("enemy").size() == old_enemies - 1, "records remove one guard")
	check(other_battle.living("enemy").all(func(unit): return int(unit.aim) == int(original_aim.get(unit.id, -999)) - 5), "records lower remaining guard aim")
	check(other_battle.living("player").size() == old_players, "archive has no escort")
	check(other.story.start_debrief({"mission_id":"envoy", "won":false, "units":[]}).text.begins_with("Because you followed the records"), "other loss debrief opens with cause and effect")

	var lost := Campaign.new()
	lost.story.start_debrief({"mission_id":"rescue", "won":false, "units":[]})
	check(lost.state.flags.get("w44_rescue_choice") == "protect", "failed rescue still records choice")
	check(Early.envoy_consequence(lost.state).get("fx", {}).get("ally", "") == "", "lost Mira cannot send escort")
	var legacy := Campaign.new()
	legacy.state.flags.erase("w44_rescue_choice")
	legacy.state.w29e_events.rescue_saved = true
	check(legacy.save(path), "save legacy state")
	check(reloaded.load_save(path) and not reloaded.state.flags.has("w44_rescue_choice"), "load legacy state without inferred choice")
	check(reloaded.story.start_briefing("envoy").text.contains("captive heard the envoy") and Early.envoy_consequence(reloaded.state).is_empty(), "old rescue save keeps original envoy briefing")
	var legacy_battle = envoy_battle(reloaded)
	check(legacy_battle.living("player").size() == old_players and legacy_battle.living("enemy").size() == old_enemies and int(legacy_battle.living("enemy")[0].aim) == old_aim, "old rescue save keeps original envoy units and aim")
	if OS.get_cmdline_user_args().has("--bot"):
		for name in ["protect", "other"]:
			var wins := 0
			for seed_value in range(1, 11):
				var campaign := Campaign.new()
				campaign.story.start_debrief({"mission_id":"rescue" if name == "protect" else "archive", "won":true, "units":[]})
				var battle = envoy_battle(campaign, seed_value)
				for turn in 60:
					if battle.result != "": break
					Bot.turn(battle)
				if battle.result == "win": wins += 1
			print("W44 BOT %s %d/10" % [name, wins])
			check(wins > 0, "%s envoy route can win" % name)
	if OS.get_cmdline_user_args().has("--capture"): await captures()
	print("W44 CONSEQUENCE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func captures() -> void:
	var sizes := [Vector2i(844, 390), Vector2i(956, 440), Vector2i(1180, 830)]
	for size in sizes:
		root.size = size
		DisplayServer.window_set_size(size)
		for branch in ["before", "protect", "other"]:
			var c := Campaign.new()
			if branch != "before":
				c.story.start_debrief({"mission_id":"rescue" if branch == "protect" else "archive", "won":true, "units":[]})
			var page: Control = preload("res://scenes/briefing.tscn").instantiate()
			root.add_child(page)
			current_scene = page
			page.show_scene(c.story.start_briefing("envoy"))
			page._reveal()
			if branch != "before":
				for index in page.dialogue_lines.size():
					if not str(page.dialogue_lines[index]).contains("Because you"): continue
					page.dialogue_index = index - 1
					page._advance_dialogue()
					page._reveal()
					break
			for frame in 8: await process_frame
			var line: String = str(Early.envoy_consequence(c.state).get("card", ""))
			if line != "": check(str(page.dialogue_lines[page.dialogue_index]).contains("Because you") and str(page.narrative.text).contains("guard"), "capture %s text present" % branch)
			await RenderingServer.frame_post_draw
			var file := "/home/jess/projects/tw-logs/w44/consequence/%s-envoy-%dx%d.png" % [branch, size.x, size.y]
			check(root.get_texture().get_image().save_png(file) == OK, "capture " + file)
			page.queue_free()
			await process_frame
			var card := Control.new()
			card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			root.add_child(card)
			current_scene = card
			var background := ColorRect.new()
			background.color = Color("0a1113")
			background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			card.add_child(background)
			var scroll := ScrollContainer.new()
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			scroll.offset_left = 16
			scroll.offset_top = 12
			scroll.offset_right = -16
			scroll.offset_bottom = -12
			card.add_child(scroll)
			var view := CardView.new()
			c.state.options = [{"mission":"envoy", "story":true, "adv":true}]
			view.campaign = c
			view.excerpt = true
			view.detail.custom_minimum_size.x = size.x - 48
			scroll.add_child(view.detail)
			Details.mission_panel(view)
			for frame in 5: await process_frame
			await RenderingServer.frame_post_draw
			file = "/home/jess/projects/tw-logs/w44/consequence/%s-card-%dx%d.png" % [branch, size.x, size.y]
			check(root.get_texture().get_image().save_png(file) == OK, "capture " + file)
			card.queue_free()
			await process_frame
