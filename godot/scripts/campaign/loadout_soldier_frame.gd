extends Control
## One fixed workspace for Gear, Team and Skill. Geometry is independent of tab.
const S = preload("res://scripts/campaign/loadout_style.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Gear = preload("res://scripts/campaign/gear.gd")
const Details = preload("res://scripts/campaign/loadout_details.gd")
const Stats = preload("res://scripts/campaign/loadout_stats.gd")
const Arsenal = preload("res://scripts/campaign/loadout_arsenal.gd")
const Data = preload("res://scripts/campaign/data.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
var host: Control
var content: Control
var summary: Control
var team_page := 0
var team_rows: Array[Control] = []
var team_pager: HBoxContainer

static func button(text: String, action: Callable) -> Button:
	var b := S.button(text, action)
	b.custom_minimum_size = Vector2(44, 44)
	b.add_theme_font_size_override("font_size", 13)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := S.box(Color("14232a"), S.EDGE, 4)
		if state in ["hover", "pressed", "focus"]: style.border_color = S.CYAN
		b.add_theme_stylebox_override(state, style)
	b.add_theme_color_override("font_color", S.TEXT)
	b.add_theme_color_override("font_disabled_color", S.MUTED)
	return b

static func label(text: String, color: Color = S.TEXT) -> Label:
	var l := S.label(text, 13, color)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func rects(view: Vector2) -> Dictionary:
	var safe := Phone.safe_rect(view).grow(-8)
	var body := Rect2(safe.position + Vector2(0, 56), Vector2(safe.size.x, safe.size.y - 108))
	var summary_width := floorf(clampf(safe.size.x * 0.186, 146, 220))
	var hero_width := floorf(clampf(safe.size.x * 0.217, 160, 310))
	if safe.size.x >= 700 and safe.size.x < 810:
		summary_width = 132
		hero_width = safe.size.x - summary_width - 16 - 470
	var panel_x := summary_width + hero_width + 16
	return {"header":Rect2(safe.position, Vector2(safe.size.x, 48)),
		"summary":Rect2(body.position, Vector2(summary_width, body.size.y)),
		"hero":Rect2(body.position + Vector2(summary_width + 8, 0), Vector2(hero_width, body.size.y)),
		"content":Rect2(body.position + Vector2(panel_x, 0), Vector2(body.size.x - panel_x, body.size.y)),
		"footer":Rect2(Vector2(safe.position.x, safe.end.y - 44), Vector2(safe.size.x, 44)),
		"tabs":Rect2(Vector2(safe.position.x + (safe.size.x - 270) / 2, safe.end.y - 44), Vector2(270, 44))}

func setup(h: Control) -> void:
	host = h; name = "SoldierFrame"
	host.set_meta("w52_fixed_frame", true)
	mouse_filter = MOUSE_FILTER_IGNORE
	var r: Dictionary = host.flow.session().soldier(str(host.selected[host.focus_index]))
	_build_header(r)
	summary = Control.new(); summary.name = "GearSummary"; add_child(summary)
	_build_summary(r)
	host.soldier_tabs = HBoxContainer.new(); host.soldier_tabs.name = "SoldierTabs"
	host.soldier_tabs.add_theme_constant_override("separation", 6); add_child(host.soldier_tabs)
	for tab in ["arsenal", "roster", "skills"]:
		var b := button({"arsenal":"GEAR", "roster":"TEAM", "skills":"SKILL"}[tab], host._tab_armory_skills if tab == "skills" else host._tab.bind(tab))
		b.name = "Tab_" + tab; b.size_flags_horizontal = SIZE_EXPAND_FILL
		if (tab == "skills" and host.armory_skills) or ((tab == host.drawer_tab or tab == "roster" and host.drawer_tab == "medical") and not host.armory_skills):
			b.add_theme_stylebox_override("normal", S.box(Color("213a42"), S.CYAN, 4))
			b.add_theme_color_override("font_color", S.CYAN)
		host.soldier_tabs.add_child(b); host.wire_button(b)
	content = Control.new(); content.name = "SoldierContent"; add_child(content)
	# Compatibility handle for callers that inspected the old extra detail column.
	host.item_detail = VBoxContainer.new(); host.item_detail.name = "SelectedItemDetail"
	add_child(host.item_detail); host.item_detail.hide()
	if host.drawer_tab == "arsenal":
		host.inventory_scroll = preload("res://scripts/touch_scroll.gd").new(); host.inventory_scroll.name = "FixedInventory"
		host.inventory_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		host.inventory_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		content.add_child(host.inventory_scroll)
		host.arsenal = Arsenal.new(); host.inventory_scroll.add_child(host.arsenal)
		host.arsenal.size_flags_horizontal = SIZE_EXPAND_FILL
		host.arsenal.size_flags_vertical = SIZE_EXPAND_FILL
		host.arsenal.setup(host, str(r.id))
		if host.armory_skills: host.arsenal._show_skills()
	else:
		_build_team(r)
	layout()

func _build_header(r: Dictionary) -> void:
	host.soldier_info = Control.new(); host.soldier_info.name = "SelectedSoldier"
	add_child(host.soldier_info)
	var prev := button("‹", host.navigate_soldier.bind(-1)); prev.name = "PreviousSoldier"
	host.soldier_info.add_child(prev)
	var identity := label("%s\nRank %d · %s" % [r.n, int(r.rank), r.cls], S.GOLD)
	identity.name = "SoldierName"; identity.custom_minimum_size.x = 200
	identity.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; host.soldier_info.add_child(identity)
	var stats := Gear.battle_stats(host.flow.session(), str(r.id))
	var block := GridContainer.new(); block.name = "SoldierStats"; block.columns = 5
	block.add_theme_constant_override("h_separation", 8); block.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(block)
	for key in ["hp", "aim", "mob", "will", "armor"]:
		var item := label("%s\n%d" % [{"hp":"HP", "aim":"AIM", "mob":"MOB", "will":"WILL", "armor":"DEF"}[key], int(stats.get(key, 0))])
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		item.size_flags_horizontal = SIZE_EXPAND_FILL; block.add_child(item)
	var next := button("›", host.navigate_soldier.bind(1)); next.name = "NextSoldier"
	host.soldier_info.add_child(next)

func _build_summary(r: Dictionary) -> void:
	var jedi := Progression.is_jedi(r)
	var weapons: Array = Data.get_table("gear", "SABERS" if jedi else "WEAPONS")
	var armor: Dictionary = Data.get_table("gear", "ARMOR").get(str(r.gear.armor), {})
	var kit := Details.basic_kit(r)
	var basic_names := []
	for item in kit.basic: basic_names.append("%s ×%d" % [str(item.label).replace("Frag grenade", "Frag"), int(item.charges)])
	var entries := [
		["weapon", "SABER" if jedi else "WEAPON", str(weapons[int(r.gear.saber if jedi else r.gear.w)].n), "strike" if jedi else "shoot"],
		["armor", "ARMOR", str(armor.get("n", "Light armor")), "armor_jedi" if jedi else "armor_troop"],
		["utility", "UTILITY", str(kit.utility.get("label", "Empty slot")), "st_hp"],
		["basic", "BASIC GEAR", "\n".join(basic_names) if not basic_names.is_empty() else "None issued", "grenade"]]
	for entry in entries:
		var b := button("", _select_summary.bind(str(entry[0]))); b.name = "Summary_" + str(entry[0]); summary.add_child(b)
		var icon := TextureRect.new(); icon.name = "GearIcon"; icon.texture = S.icon(str(entry[3]))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = MOUSE_FILTER_IGNORE; b.add_child(icon)
		icon.position = Vector2(5, 19); icon.size = Vector2(24, 24)
		var text := label(str(entry[1]) + "\n" + str(entry[2])); text.name = "GearName"; b.add_child(text)
		text.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		text.offset_left = 34; text.offset_right = -4; text.offset_top = 2; text.offset_bottom = -2
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _select_summary(slot: String) -> void:
	host.armory_slot = slot
	if host.drawer_tab != "arsenal" or host.armory_skills: host._tab("arsenal")
	if is_instance_valid(host.arsenal): host.arsenal._select_slot(slot)

func _build_team(r: Dictionary) -> void:
	var title := label("TEAM · " + str(r.n), S.CYAN); title.name = "TeamTitle"; content.add_child(title)
	title.position = Vector2(0, 0); title.size = Vector2(400, 20)
	var bonds: Dictionary = host.flow.session().state.get("bonds", {})
	var partners := 0
	for key in bonds:
		if str(r.id) in str(key).split("|"): partners += 1
	var bond := label("%d bonds · Shared missions strengthen this soldier’s team." % partners)
	bond.name = "BondSummary"; content.add_child(bond); bond.position = Vector2(0, 22); bond.size = Vector2(460, 36)
	for member in ([] if host.drawer_tab == "medical" else host.flow.session().state.roster):
		var fit := Details.fit(member)
		var suffix := " · IN SQUAD" if member.id in host.selected else " · SWAP IN"
		var pair: Dictionary = bonds.get(preload("res://scripts/campaign/legacy.gd").bond_key(str(r.id), str(member.id)), {})
		var bond_text := " · Bond %d (%d pts)" % [int(pair.get("lvl", 0)), int(pair.get("n", 0))] if member.id != r.id else " · Selected soldier"
		var row := button("%s · %s%s\n%s%s" % [member.n, member.cls, suffix, Details.status(host.flow.session(), member), bond_text], host._select_roster_entry.bind(str(member.id)))
		row.name = "Teammate_" + str(member.id); row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.disabled = not fit or (member.id in host.selected and host.selected.size() <= 1)
		content.add_child(row); team_rows.append(row); host.choices[member.id] = row
	if host.drawer_tab == "medical":
		title.text = "TEAM · PATIENT CARE"
		bond.text = "Choose care for a wounded soldier."
		for patient in preload("res://scripts/w25_roster_people.gd").groups(host.flow.session()).Wounded:
			for action in host.patient_actions25(patient.id):
				var row := button("%s · %s · %d days\n%s" % [patient.name, action.label, int(action.days), action.effect], host.apply_patient_action25.bind(patient.id, action.id))
				row.disabled = not bool(action.enabled)
				content.add_child(row); team_rows.append(row)
		if team_rows.is_empty(): bond.text = "No wounded soldiers. Your team is ready for duty."
	team_pager = HBoxContainer.new(); team_pager.name = "TeamPages"; content.add_child(team_pager)
	var previous := button("‹ TEAM", _team_page.bind(-1)); previous.name = "PreviousTeamPage"; team_pager.add_child(previous)
	var page_label := label(""); page_label.name = "Page"; page_label.size_flags_horizontal = SIZE_EXPAND_FILL
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	team_pager.add_child(page_label)
	team_pager.add_child(button("BEST READY", host.best_ready_fill25))
	if host.from_temple: team_pager.add_child(button("TEAM" if host.drawer_tab == "medical" else "CARE", host._tab.bind("roster" if host.drawer_tab == "medical" else "medical")))
	var next := button("TEAM ›", _team_page.bind(1)); next.name = "NextTeamPage"; team_pager.add_child(next)

func _team_page(direction: int) -> void:
	team_page += direction; layout()

func layout() -> void:
	if not is_instance_valid(host): return
	var boxes := rects(host.size)
	position = Vector2.ZERO; size = host.size
	for pair in [[host.soldier_info, "header"], [summary, "summary"], [host.stage_container, "hero"], [host.soldier_tabs, "tabs"], [content, "content"]]:
		pair[0].position = boxes[pair[1]].position; pair[0].size = boxes[pair[1]].size
	var head: Rect2 = boxes.header
	host.soldier_info.get_node("PreviousSoldier").position = Vector2.ZERO
	host.soldier_info.get_node("PreviousSoldier").size = Vector2(44, 48)
	host.soldier_info.get_node("SoldierName").position = Vector2(52, 0)
	host.soldier_info.get_node("SoldierName").size = Vector2(200, 48)
	host.soldier_info.get_node("NextSoldier").position = Vector2(head.size.x - 44, 0)
	host.soldier_info.get_node("NextSoldier").size = Vector2(44, 48)
	get_node("SoldierStats").position = head.position + Vector2(260, 0)
	get_node("SoldierStats").size = Vector2(head.size.x - 312, 48)
	for i in summary.get_child_count():
		var row: Control = summary.get_child(i)
		row.position = Vector2(0, i * (summary.size.y + 6) / 4)
		row.size = Vector2(summary.size.x, (summary.size.y - 18) / 4)
	if host.drawer_tab == "arsenal" and is_instance_valid(host.arsenal):
		if is_instance_valid(host.inventory_scroll): host.inventory_scroll.position = Vector2.ZERO; host.inventory_scroll.size = content.size
		host.arsenal.position = Vector2.ZERO; host.arsenal.size = content.size
		if host.arsenal.has_method("layout_fixed"): host.arsenal.layout_fixed()
	elif team_pager != null:
		var count := maxi(1, floori((content.size.y - 108) / 52))
		var pages := maxi(1, ceili(float(team_rows.size()) / count))
		team_page = posmod(team_page, pages)
		for i in team_rows.size():
			team_rows[i].visible = i / count == team_page
			team_rows[i].position = Vector2(0, 58 + (i % count) * 52)
			team_rows[i].size = Vector2(content.size.x, 48)
		team_pager.position = Vector2(0, content.size.y - 44); team_pager.size = Vector2(content.size.x, 44)
		team_pager.get_node("Page").text = "%d / %d" % [team_page + 1, pages]

static func place_host(h) -> void:
	# The global menu zoom spends 20% of the phone workspace. This screen
	# supplies its own >=13px type and >=44px targets in logical pixels.
	var window: Window = h.get_tree().root
	if not h.has_meta("soldier_previous_scale"):
		h.set_meta("soldier_previous_scale", window.content_scale_factor)
	if not is_equal_approx(window.content_scale_factor, 1.0):
		window.set_block_signals(true)
		window.content_scale_factor = 1.0
		window.set_block_signals(false)
	if h.size != window.get_visible_rect().size: h.size = window.get_visible_rect().size
	var boxes := rects(h.size)
	h.header.hide(); h.notice.hide(); h.counter.hide(); h.card_scroll.hide()
	h.lineup_previous.hide(); h.lineup_next.hide(); h.swap_button.hide()
	h.stage_container.show(); h.stage_container.custom_minimum_size = Vector2.ZERO
	h.stage_container.position = boxes.hero.position; h.stage_container.size = boxes.hero.size
	h.stage.camera.keep_aspect = Camera3D.KEEP_HEIGHT; h.stage.camera.fov = 30
	h.drawer.color = Color.TRANSPARENT; h.drawer.clip_contents = false
	h.drawer.position = Vector2.ZERO; h.drawer.size = h.size
	h.footer.set_anchors_preset(PRESET_TOP_LEFT)
	h.footer.position = boxes.footer.position; h.footer.size = boxes.footer.size; h.footer.show()
	h.footer.mouse_filter = MOUSE_FILTER_IGNORE
	h.footer_bg.position = Vector2(0, boxes.footer.position.y - 4); h.footer_bg.size = Vector2(h.size.x, h.size.y - boxes.footer.position.y + 4)
	h.back_button.custom_minimum_size = Vector2(76, 44); S.compact_review(h.back_button)
	h.back_button.text = "DONE" if h.from_temple else "BACK"
	h.deploy.hide()
	h.skill_confirm.visible = h.armory_skills
	h.skill_confirm.custom_minimum_size = Vector2(116, 44); S.compact_review(h.skill_confirm)
	h.skill_confirm.position = Vector2(boxes.footer.end.x - 116, boxes.footer.position.y); h.skill_confirm.size = Vector2(116, 44)
	h.skill_confirm.z_index = 12
	if is_instance_valid(h.soldier_tabs): h.soldier_tabs.z_index = 12
	if h.review_bar.visible:
		h.skill_confirm.hide()
		h.review_bar.add_theme_stylebox_override("panel", S.box(S.PANEL, S.CYAN, 0))
		for b in h.review_bar.find_children("*", "Button", true, false):
			b.custom_minimum_size.y = 44
			S.compact_review(b)
		h.review_bar.position = Vector2(boxes.footer.end.x - 272, boxes.footer.position.y)
		h.review_bar.size = Vector2(272, 44)
	if h.drawer_content != null and h.drawer_content.has_method("layout"): h.drawer_content.layout()

static func restore_scale(h) -> void:
	if h.has_meta("soldier_previous_scale"):
		var window: Window = h.get_tree().root
		window.set_block_signals(true)
		window.content_scale_factor = float(h.get_meta("soldier_previous_scale"))
		window.set_block_signals(false)
		h.remove_meta("soldier_previous_scale")
