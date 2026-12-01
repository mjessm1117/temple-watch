extends RefCounted
const UI = preload("res://scripts/campaign/ui.gd")
const Badges = preload("res://scripts/campaign/home_badges.gd")
const Base = preload("res://scripts/campaign/strat_base.gd")

static func add_task_rail(view, compact: bool, safe: Vector4) -> void:
	var badges: Dictionary = Badges.collect(view.campaign)
	var priority: Dictionary = {}
	if view.campaign.has_method("strategic_snapshot25"):
		var snapshot: Dictionary = view.campaign.call("strategic_snapshot25")
		priority = snapshot.get("top_priority", {})
	view.priority_room = str(priority.get("room_id", ""))
	var label := str(priority.get("label", ""))
	var reason := str(priority.get("reason", ""))
	if view.priority_room == "" or label == "":
		for key in ["Galaxy", "Research", "Roster", "Build", "Command"]:
			if badges.has(key):
				view.priority_room = {"Galaxy":"war", "Research":"archives", "Roster":"barracks", "Build":"works", "Command":"council"}[key]
				label = str(badges[key].action)
				reason = str(badges[key].why)
				break
	if view.priority_room == "": return
	var missions: int = view.campaign.state.options.size()
	var nearest: Variant = Badges.nearest_mission_deadline_days(view.campaign)
	var words := label.strip_edges().split(" ", false)
	var action := "Mission"
	for word in words:
		var clean := word.strip_edges().trim_prefix("·").trim_suffix(":")
		if clean.is_valid_int() or clean.to_lower() in ["a", "an", "the", "next"]: continue
		if clean.to_lower() in ["mission", "missions"]: break
		action = clean
		break
	var parts := PackedStringArray([action])
	if nearest != null and int(nearest) <= 1:
		parts.append("URGENT")
	elif missions > 0:
		parts.append("%d %s" % [missions, "mission" if missions == 1 else "missions"])
	if nearest != null:
		parts.append("%d days" % int(nearest) if int(nearest) > 1 else "%dh" % (maxi(0, int(nearest)) * 24))
	var destination: String = Badges.task_destination(view.campaign)
	if destination != "": parts.append(destination)
	var task_text := " · ".join(parts)
	var rail := UI.button("", func(): view.temple_view.activate_room(view.priority_room))
	rail.name = "TaskRailCard"; rail.tooltip_text = reason
	rail.custom_minimum_size.y = 60
	view.add_child(rail)
	rail.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	rail.offset_left = safe.x + 12
	rail.offset_right = -safe.z - 12
	if compact and view.size.x > view.size.y:
		# Leave the separate Galaxy target clear at the right edge.
		rail.offset_right = minf(-safe.z - 140, -(view.size.x - safe.x - safe.z - 24) * 0.35 - safe.z - 12)
	rail.offset_top = safe.y + (64 if compact else 114); rail.offset_bottom = rail.offset_top + 60
	var caption := UI.label(task_text, 14, UI.TEXT); caption.name = "PriorityBannerText"
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.offset_left = 10; caption.offset_right = -10
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	caption.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_child(caption)
	rail.resized.connect(func(): _fit_caption(caption, rail))
	_fit_caption.call_deferred(caption, rail)

static func _fit_caption(caption: Label, rail: Control) -> void:
	if not is_instance_valid(caption) or not is_instance_valid(rail): return
	var width := maxf(1.0, rail.size.x - 20.0)
	var font := caption.get_theme_font("font")
	for size in range(14, 9, -1):
		caption.add_theme_font_size_override("font_size", size)
		if font.get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width: return

static func medical_status(campaign: RefCounted) -> String:
	return medical_status_state(campaign.state)

static func defer_story_route(view, id: String, target: String) -> bool:
	if not bool(view.room_story_played.get(id, false)): return false
	var scene: Node = view.get_tree().current_scene
	if scene == null: return false
	var story := scene.find_child("RoomStory25", true, false)
	if story == null: return false
	story.tree_exited.connect(func():
		if is_instance_valid(view) and view.is_inside_tree(): view._open_room(id, target), CONNECT_ONE_SHOT)
	return true

static func medical_status_state(state: Dictionary) -> String:
	var count := 0; var soonest := 999
	for soldier in state.roster:
		if str(soldier.status) != "active" or int(soldier.wound) <= 0: continue
		count += 1
		if str(soldier.assign).begins_with("field:") or state.pending_mission.get("squad", []).has(soldier.id) or soldier.id in state.strategy.team_deployed: continue
		var left := int(soldier.wound); var days := 0
		while left > 0 and days < 120:
			days += 1
			var healing := 1
			if Base.operational(state, "medical") and (int(state.elapsed_days) + days) % 3 == 0: healing += Base.staff_count(state, "medical")
			if "bacta" in state.strategy.projects: healing += 1
			if "relief" in state.strategy.edict: healing += 2
			left -= healing * (2 if str(soldier.assign) == "rest" else 1)
		soonest = mini(soonest, days)
	return "%d wounded · soonest return %s" % [count, "%d days" % soonest if soonest < 999 else "pending"]
