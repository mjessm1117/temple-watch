extends RefCounted
## Selectable Temple conversations and their compact home entry.
const UI = preload("res://scripts/campaign/ui.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Arcs = preload("res://scripts/story/arc_night1.gd")
const ChoiceScenes = preload("res://scripts/story/story_choices.gd")
const Scenes11 = preload("res://scripts/story/scenes11_squad.gd")
const DATA = "res://data/story/people44.json"

static func content() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return parsed if parsed is Dictionary else {}

static func _active(s: Dictionary, name: String) -> bool:
	for person in s.get("roster", []):
		if str(person.get("n", "")) == name: return str(person.get("status", "")) == "active"
	return false

static func _arc_scene(row: Dictionary) -> Dictionary:
	return {"kind":"arc_talk", "id":row.id, "name":row.name, "title":row.title,
		"eyebrow":"Temple conversation", "text":row.talk,
		"choices":[{"id":"arc:0", "label":"Listen", "fx":{}}]}

static func _saga_scene(story: RefCounted, s: Dictionary, row: Dictionary) -> Dictionary:
	var choices: Array = []
	for i in row.ch.size():
		var c: Dictionary = row.ch[i]
		var fx: Dictionary = c.get("fx", {})
		if fx.is_empty(): fx = story.table("W10_CHOICE_OVERRIDES").get(row.id, {}).get(str(i), {})
		choices.append({"id":"talk:%d" % i, "label":c.get("l", ""), "text":story._saga_text(s, str(c.get("say", "")), row.who), "fx":fx, "need":c.get("need", [])})
	return {"kind":"talk", "id":row.id, "who":row.who, "name":story._cast_name(s, row.who),
		"title":row.t, "eyebrow":"Temple conversation", "text":story._saga_text(s, row.text, row.who),
		"choices":choices, "forced":bool(row.get("force", false))}

static func _candidate(scene: Dictionary, prompt: String) -> Dictionary:
	return {"id":str(scene.id), "name":str(scene.get("name", "")), "prompt":prompt, "scene":scene}

static func available(story: RefCounted, s: Dictionary) -> Array:
	story.ensure_state(s)
	var result: Array = []
	var data := content()
	var arcs: Array = story.table("N1_ARCS")
	var waiting_starters: Array = []
	for row in arcs:
		if int(s.get("era", 1)) == 1 and int(s.personal_arcs.get(row.id, 0)) == 0:
			waiting_starters.append(str(row.name))
	for entry in data.get("starters", []):
		if int(s.get("era", 1)) != 1 or int(s.story.get("done", 0)) < int(entry.done): continue
		for row in arcs:
			if str(row.id) != str(entry.id) or not _active(s, str(row.name)): continue
			if int(s.personal_arcs.get(row.id, 0)) == 0:
				result.append(_candidate(_arc_scene(row), str(entry.prompt)))
			break
	for row in story.table("TALKS"):
		if bool(row.get("force", false)) or s.saga.seen.has(row.id): continue
		if not story._cast_active(s, str(row.who)) or not story._when(s, row.get("when", {}), str(row.who)): continue
		if waiting_starters.has(story._cast_name(s, str(row.who))): continue
		result.append(_candidate(_saga_scene(story, s, row), str(row.t)))
	var saved: Variant = s.get("pending", null)
	var had_pending := s.has("pending")
	for extra in [ChoiceScenes.pair_talk(s, story.table("W10_PAIR_TALKS")), Scenes11.next(s, story.table("W11_SCENES")), ChoiceScenes.temple_talk(s, story.table("W10_TALKS"))]:
		if extra.is_empty(): continue
		result.append(_candidate(extra, str(extra.get("title", ""))))
	if had_pending: s.pending = saved
	else: s.erase("pending")
	return result

static func select(story: RefCounted, s: Dictionary, id: String) -> Dictionary:
	for entry in available(story, s):
		if str(entry.id) != id: continue
		var scene: Dictionary = entry.scene.duplicate(true)
		s.pending = scene
		return scene
	return {}

static func temple_story(flow: Node, queue: Script) -> void:
	if not flow.active: return
	if flow.suppress_story_once:
		flow.suppress_story_once = false
		if queue.active(flow.campaign.state):
			flow.campaign.state.erase("pending")
			flow.campaign.state.flow_stage = "temple"
			flow.save()
		return
	var s: Dictionary = flow.campaign.state
	flow.screen = {}
	if queue.active(s):
		flow.screen = queue.next(s, flow.story, true)
		s.flow_stage = "return_queue" if not flow.screen.is_empty() else "temple"
	if flow.screen.is_empty():
		flow.screen = s.get("pending", {})
		if flow.screen.get("kind", "") not in ["talk", "event", "vote", "villain11", "scene11", "grief"]: flow.screen = preload("res://scripts/story/rank19_beats.gd").next(s)
		if flow.screen.is_empty(): flow.screen = flow.story.next_villain_beat(s)
		if flow.screen.is_empty() and flow.show_sith_events(): return
		if flow.screen.is_empty(): flow.screen = flow.story.next_story_event(s)
		if flow.screen.is_empty() and int(s.get("vote_month", 0)) < int(s.month):
			flow.screen = flow.story.next_council_vote(s)
			if not flow.screen.is_empty(): s.vote_month = int(s.month)
		if flow.screen.is_empty(): flow.screen = forced(flow.story, s)
	if flow.screen.is_empty(): return
	flow.screen_return = "temple"
	flow.save()
	flow.go("dialogue")

static func open_talk(flow: Node, queue: Script, id: String) -> bool:
	if not flow.active or queue.active(flow.campaign.state) or not flow.campaign.state.get("pending", {}).is_empty(): return false
	flow.screen = select(flow.story, flow.campaign.state, id)
	if flow.screen.is_empty(): return false
	flow.screen_return = "temple"
	flow.campaign.state.flow_stage = "return_queue"
	flow.save()
	flow.go("dialogue")
	return true

static func forced(story: RefCounted, s: Dictionary) -> Dictionary:
	story.ensure_state(s)
	var visit := "%d|%d" % [int(s.step), int(s.story.done)]
	if s.saga.get("visit", "") != visit:
		s.saga.visit = visit
		s.saga.forced_count = 0
	var may_force := int(s.saga.get("forced_count", 0)) < 2
	for row in story.table("TALKS"):
		if not may_force or not bool(row.get("force", false)) or s.saga.seen.has(row.id): continue
		if not story._cast_active(s, str(row.who)) or not story._when(s, row.get("when", {}), str(row.who)): continue
		var scene := _saga_scene(story, s, row)
		s.pending = scene
		return scene
	if int(s.story.get("done", 0)) >= 6 or int(s.era) >= 2:
		for row in story.table("N1_ARCS"):
			if int(s.personal_arcs.get(row.id, 0)) != 2 or not _active(s, str(row.name)): continue
			if Arcs._field_resolution_ready(s, str(row.id)): return Arcs._resolution(s, row)
	return {}

static func advisor_lines(s: Dictionary) -> Array:
	if int(s.get("era", 1)) != 1 or int(s.get("story", {}).get("done", 0)) < 1: return []
	var lines: Dictionary = content().get("advisor", {})
	match str(s.get("flags", {}).get("w44_rescue_choice", "")):
		"protect": return [str(lines.get("protect_reaction", ""))]
		"other": return [str(lines.get("other_reaction", ""))]
		_: return [str(lines.get("protect", "")), str(lines.get("cost", ""))]

static func layout_panel(view: Control) -> void:
	var safe := Phone.safe_margins(view.get_viewport_rect().size)
	view.station_panel.anchor_left = 0.0
	view.station_panel.anchor_top = 0.0
	view.station_panel.offset_left = safe.x + 12
	view.station_panel.offset_right = -safe.z - 12
	view.station_panel.offset_top = safe.y + (58 if Phone.narrow(Phone.window_size()) else 114)
	view.station_panel.offset_bottom = -safe.w - (52 if Phone.narrow(Phone.window_size()) else 100)
	view.page_content.add_theme_constant_override("separation", 5)

static func add_rail(view: Control, story: RefCounted, s: Dictionary, safe: Vector4) -> void:
	var entries := available(story, s)
	var rail := UI.button("", view._change_page.bind("People"))
	rail.name = "People44Rail"
	rail.custom_minimum_size.y = 44
	rail.flat = true
	view.add_child(rail)
	rail.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	rail.offset_left = safe.x + 12
	rail.offset_right = -safe.z - (140 if Phone.narrow(Phone.window_size()) else 12)
	rail.offset_top = safe.y + (102 if Phone.narrow(Phone.window_size()) else 184)
	rail.offset_bottom = rail.offset_top + (44 if Phone.narrow(Phone.window_size()) else 52)
	var names: Array = []
	for entry in entries:
		if names.size() >= 3: break
		var candidate := str(entry.name)
		if candidate == "Jedi Council": continue
		var repeated := names.has(candidate)
		for existing in names:
			if candidate.contains(str(existing)): repeated = true
		if not repeated: names.append(candidate)
	var cue := "No one waiting"
	if not names.is_empty():
		cue = str(names[0]).get_slice(" ", 0)
		if entries.size() == 2 and names.size() > 1:
			cue += ", " + str(names[1]).get_slice(" ", 0)
		elif entries.size() > 1:
			cue += " + %d waiting" % (entries.size() - 1)
	var label := UI.label("PEOPLE · " + cue, 13, UI.TEXT)
	label.name = "People44Summary"
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 10; label.offset_right = -8
	label.offset_top = 8; label.offset_bottom = -8
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_child(label)
	rail.tooltip_text = "People waiting: " + ", ".join(names) if not names.is_empty() else "Open People"

static func fill_page(view: Control, story: RefCounted, s: Dictionary) -> void:
	var entries := available(story, s)
	var lines := advisor_lines(s)
	if not lines.is_empty():
		view.page_content.add_child(UI.label("THE RESCUE · TWO VIEWS" if lines.size() == 2 else "AFTER THE CHOICE", 15, UI.GOLD))
		for line in lines: view.page_content.add_child(UI.label(line, 15, UI.TEXT))
	if not entries.is_empty(): view.page_content.add_child(UI.label("Choose who to hear", 15, UI.MUTED))
	for entry in entries:
		var button := UI.button("%s · %s" % [entry.name, entry.prompt], view.get_node("/root/CampaignFlow").open_people_talk.bind(str(entry.id)))
		button.name = "People44_" + str(entry.id)
		button.custom_minimum_size.y = 64
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.clip_text = false
		button.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		button.tooltip_text = "%s · %s" % [entry.name, entry.prompt]
		view.page_content.add_child(button)
	if entries.is_empty(): view.page_content.add_child(UI.label("No conversations are waiting.", 15, UI.MUTED))
