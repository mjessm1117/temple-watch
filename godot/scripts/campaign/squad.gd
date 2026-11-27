extends Control
const Layout = preload("res://scripts/campaign/loadout_phone_layout.gd")
const Stats = preload("res://scripts/campaign/loadout_stats.gd")
const S = preload("res://scripts/campaign/loadout_style.gd")
const Details = preload("res://scripts/campaign/loadout_details.gd")
const Stage = preload("res://scripts/campaign/loadout_stage.gd")
const Actor = preload("res://scripts/campaign/loadout_actor.gd")
const Arsenal = preload("res://scripts/campaign/loadout_arsenal.gd")
const Gear = preload("res://scripts/campaign/gear.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const JediModels = preload("res://scripts/characters/jedi_models.gd")
const StoryPortraits = preload("res://scripts/story14_portraits.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const Roster = preload("res://scripts/campaign/strat_roster.gd")
const UI = preload("res://scripts/campaign/ui.gd")
const People25 = preload("res://scripts/w25_roster_people.gd")
var from_temple := false
var temple_soldier_id := ""
var temple_focus := ""
var capacity := 5
var flow: Node
var selected: Array = []
var deploy: Button
var counter: Label
var choices: Dictionary = {}
var cards: Dictionary = {}
var portraits: Dictionary = {}
var portrait_actors: Dictionary = {}
var stage: Node3D
var stage_container: SubViewportContainer
var card_row: HBoxContainer
var card_scroll: ScrollContainer
var footer: HBoxContainer
var footer_bg: ColorRect
var swap_button: Button
var skill_confirm: Button
var header: PanelContainer
var drawer: ColorRect
var drawer_content: Control
var resources: Label
var notice: Label
var focus_index := -1
var drawer_tab := "arsenal"
var hover_index := -1
var audio: AudioStreamPlayer
var hum: AudioStreamPlayer
var arsenal: VBoxContainer
var compact_layout := false
var armory_skills := false
var armory_slot := ""
var layout_bucket := ""
var back_button: Button
var probe_tick := 0
var layout_safe := Vector4(-1, -1, -1, -1)
var review_bar: PanelContainer
var review_confirm: Button
var review_action: Callable
var review_item: Dictionary = {}
var review_model_preview := false
var inventory_scroll: ScrollContainer
var soldier_info: Control
var soldier_tabs: HBoxContainer
var item_detail: VBoxContainer
var lineup_previous: Button
var lineup_next: Button
var lineup_index := 0
var swipe_start := Vector2.ZERO
var swipe_active := false
var hint_first_visit := false

static func open_from_temple(tree: SceneTree, focus: String = "", soldier_id: String = "") -> Control:
	var screen: Control = load("res://scenes/squad.tscn").instantiate()
	screen.from_temple = true
	screen.temple_focus = focus if focus in ["medical", "loadout"] else "loadout"
	screen.temple_soldier_id = soldier_id if soldier_id != "" else "" if focus in ["medical", "loadout"] else focus
	var previous := tree.current_scene
	tree.root.add_child(screen)
	tree.current_scene = screen
	if previous != null and previous != screen: previous.queue_free()
	return screen

func patient_actions25(soldier_id: String) -> Array:
	return People25.patient_actions(flow.session(), soldier_id)

func loadout_delta25(soldier_id: String, item_id: Variant) -> Array:
	return People25.delta(flow.session(), soldier_id, item_id)

func apply_patient_action25(soldier_id: String, action: String) -> bool:
	if not People25.apply_patient(flow.session(), soldier_id, action): return false
	flow.save()
	if focus_index >= 0: _build_drawer()
	return true

func best_ready_fill25() -> void:
	selected = People25.best_ready(flow.session(), capacity)
	focus_index = -1
	drawer.hide()
	_persist_selection()
	_refresh()

func _ready() -> void:
	flow = get_node("/root/CampaignFlow")
	var c = flow.session()
	var option: Dictionary = c.state.pending_mission if not c.state.pending_mission.is_empty() else c.state.get("launch_option",{})
	capacity = mini(c.squad_capacity(),int(preload("res://scripts/mission_fronts.gd").squad_rule(c.state).max))
	selected = c.state.pending_mission.get("squad", c.state.get("loadout_squad", c.default_squad(option).slice(0, capacity))).duplicate()
	selected = selected.filter(func(id): return Details.fit(c.soldier(str(id))) and id not in preload("res://scripts/mission_fronts.gd").squad_rule(c.state).used).slice(0, capacity)
	if not preload("res://scripts/campaign/strat_deployment.gd").validate(c,selected,option): selected = c.default_squad(option)
	for id in c.default_squad(option):
		if selected.size() < capacity and not selected.has(id): selected.append(id)
	if from_temple and temple_soldier_id == "": temple_soldier_id = str(c.state.get("armory_selected_id", ""))
	if from_temple and temple_soldier_id != "" and not c.soldier(temple_soldier_id).is_empty():
		if not selected.has(temple_soldier_id):
			if selected.is_empty(): selected.append(temple_soldier_id)
			else: selected[0] = temple_soldier_id
		focus_index = selected.find(temple_soldier_id)
		c.state.armory_selected_id = temple_soldier_id
		flow.save()
	if from_temple and temple_focus == "medical":
		for r in c.state.roster:
			if int(r.get("wound", 0)) > 0:
				if not selected.has(r.id):
					if selected.is_empty(): selected.append(r.id)
					else: selected[0] = r.id
				focus_index = selected.find(r.id)
				break
	var bg := ColorRect.new(); bg.color = S.BG; bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT); add_child(bg)
	hint_first_visit = not bool(c.state.get("loadout_hint_seen", false)); c.state.loadout_hint_seen = true
	_build_stage(); _build_header(); _build_footer(); _build_review_bar()
	lineup_previous = S.button("‹", navigate_soldier.bind(-1)); lineup_previous.name = "LineupPrevious"; add_child(lineup_previous); wire_button(lineup_previous)
	lineup_next = S.button("›", navigate_soldier.bind(1)); lineup_next.name = "LineupNext"; add_child(lineup_next); wire_button(lineup_next)
	for arrow in [lineup_previous, lineup_next]: arrow.add_theme_color_override("font_color", S.RED)
	swap_button = S.button("SWAP", _tab.bind("roster")); add_child(swap_button); wire_button(swap_button)
	skill_confirm = S.button("CONFIRM", _confirm_skill); skill_confirm.name = "SkillConfirm"; add_child(skill_confirm); wire_button(skill_confirm)
	card_row = HBoxContainer.new(); card_row.add_theme_constant_override("separation", 6)
	card_scroll = preload("res://scripts/touch_scroll.gd").new(); card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	card_scroll.z_index = 1
	add_child(card_scroll); card_scroll.add_child(card_row)
	card_scroll.resized.connect(_sync_roster_visibility)
	drawer = ColorRect.new(); drawer.color = S.PANEL; drawer.clip_contents = true; add_child(drawer); drawer.hide()
	move_child(card_scroll, -1)
	move_child(review_bar, -1)
	for r in c.state.roster: _portrait(r)
	_make_audio()
	resized.connect(_layout)
	_refresh(); _layout(); _layout.call_deferred()
	if from_temple and focus_index >= 0:
		inspect(focus_index)
		if temple_focus == "medical": _tab("medical")

func _build_stage() -> void:
	stage_container = SubViewportContainer.new(); stage_container.stretch = true
	stage_container.mouse_filter = MOUSE_FILTER_IGNORE; add_child(stage_container)
	var viewport := SubViewport.new(); viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS; viewport.msaa_3d = Viewport.MSAA_2X
	stage_container.add_child(viewport); stage = Stage.new(); viewport.add_child(stage)

func _build_header() -> void:
	header = S.panel(); header.add_theme_stylebox_override("panel", S.box(S.PANEL, S.EDGE, 4)); add_child(header)
	resources = UI.label("", 14, S.GOLD); resources.autowrap_mode = TextServer.AUTOWRAP_OFF
	header.add_child(resources)

func _build_footer() -> void:
	footer_bg = ColorRect.new(); footer_bg.color = S.BG; footer_bg.mouse_filter = MOUSE_FILTER_IGNORE; footer_bg.z_index = 10; add_child(footer_bg)
	footer = HBoxContainer.new(); footer.z_index = 11; footer.add_theme_constant_override("separation", 16); add_child(footer)
	back_button = S.button("DONE" if from_temple else "BACK", _back); back_button.custom_minimum_size.x = 72
	footer.add_child(back_button); wire_button(back_button)
	var text := S.column(2); text.size_flags_horizontal = SIZE_EXPAND_FILL; footer.add_child(text)
	counter = UI.label("", 17, S.CYAN); text.add_child(counter)
	notice = UI.label("Tap a soldier to edit" if hint_first_visit else "", 14, S.MUTED); text.add_child(notice)
	notice.autowrap_mode = TextServer.AUTOWRAP_OFF; notice.clip_text = true
	notice.reparent(self); notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deploy = S.button("DEPLOY", _primary_action); deploy.custom_minimum_size = Vector2(210, 48)
	if S.phone(): deploy.custom_minimum_size = Vector2(100, 48)
	deploy.add_theme_font_size_override("font_size", 19)
	deploy.add_theme_stylebox_override("normal", S.box(Color("254651"), S.CYAN, 12)); footer.add_child(deploy); wire_button(deploy)
	if from_temple: deploy.hide()

func _build_review_bar() -> void:
	review_bar = S.panel(); review_bar.name = "PurchaseReview"; review_bar.z_index = 20
	review_bar.add_theme_stylebox_override("panel", S.box(S.PANEL, S.CYAN, 4)); add_child(review_bar); review_bar.hide()
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); review_bar.add_child(row)
	review_confirm = S.button("CONFIRM EQUIP", _accept_review); review_confirm.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(review_confirm); wire_button(review_confirm)
	var cancel := S.button("CANCEL", _cancel_review); cancel.custom_minimum_size.x = 78
	row.add_child(cancel); row.move_child(cancel, 0); wire_button(cancel)

func show_purchase_review(action: Callable, cost: int, kyber: int) -> void:
	review_action = action
	review_confirm.text = "CONFIRM · %d Cr%s" % [cost, " + %d Ky" % kyber if kyber > 0 else ""] if cost > 0 or kyber > 0 else "CONFIRM EQUIP"
	if S.phone():
		review_confirm.text = "CONFIRM" + ("\n%d Cr%s" % [cost, " + %d Ky" % kyber if kyber > 0 else ""] if cost > 0 or kyber > 0 else " EQUIP")
		S.compact_review(review_confirm)
	review_bar.show(); _layout()

func hide_purchase_review() -> void:
	if review_model_preview and is_instance_valid(stage):
		stage.show_squad(selected.map(func(id): return flow.session().soldier(str(id))))
		stage.focus_slot(focus_index); review_model_preview = false
	if is_instance_valid(review_bar) and review_bar.visible:
		review_bar.hide(); review_action = Callable(); review_item.clear(); _layout()

func _accept_review() -> void:
	var action := review_action
	hide_purchase_review()
	if action.is_valid(): action.call()

func _cancel_review() -> void:
	if is_instance_valid(arsenal): arsenal._clear_reviews()
	hide_purchase_review()

func _layout() -> void:
	Layout.layout(self)

func _sync_roster_visibility() -> void:
	if is_instance_valid(card_scroll): card_scroll.visible = focus_index < 0 or not S.scrolling_inventory()

func _layout_drawer_children() -> void:
	Layout.drawer_children(self)

func _footer_rect(margin: float, top: float, bottom: float) -> void:
	Layout.footer_rect(self, margin, top, bottom)

func _portrait(r: Dictionary) -> void:
	var viewport := SubViewport.new(); viewport.name = "Portrait_" + str(r.id)
	viewport.size = Vector2i(100, 112); viewport.own_world_3d = true; viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE; add_child(viewport)
	var world := WorldEnvironment.new(); var env := Environment.new(); env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1c303b"); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d4e6ed"); env.ambient_light_energy = 1.0; world.environment = env; viewport.add_child(world)
	var actor := Actor.new(); viewport.add_child(actor); actor.setup(r, true)
	var light := DirectionalLight3D.new(); light.rotation_degrees = Vector3(-25, -25, 0); light.light_energy = 1.5; viewport.add_child(light)
	var camera := Camera3D.new(); camera.position = Vector3(0, 1.85, 2); camera.fov = 27; viewport.add_child(camera)
	camera.look_at(Vector3(0, 1.65, 0))
	portraits[str(r.id)] = viewport; portrait_actors[str(r.id)] = actor

func _refresh() -> void:
	var c = flow.session()
	_draw_cards()
	var roster: Array = selected.map(func(id): return c.soldier(str(id)))
	stage.show_squad(roster); stage.focus_slot(focus_index)
	UI.ensure_phone_type(stage)
	counter.text = "%d / %d IN SQUAD" % [selected.size(), capacity] if from_temple else "%d / %d READY FOR DEPLOYMENT" % [selected.size(), capacity]
	if S.phone():
		counter.text = "%d/%d SQUAD" % [selected.size(), capacity] if from_temple else "%d/%d READY" % [selected.size(), capacity]
		counter.autowrap_mode = TextServer.AUTOWRAP_OFF
	deploy.disabled = not preload("res://scripts/campaign/strat_deployment.gd").validate(c, selected, c.state.get("launch_option",{}))
	resources.text = "%d Cr   /   %d Intel   /   %d Kyber" % [c.state.res.credits, c.state.res.intel, c.state.res.kyber]
	if S.phone(): resources.text = "SQUAD · Cr %d · Intel %d · Ky %d" % [c.state.res.credits, c.state.res.intel, c.state.res.kyber]
	if focus_index >= selected.size(): focus_index = -1
	if is_instance_valid(back_button): back_button.text = "DONE" if from_temple else "BACK" if focus_index >= 0 else "TEMPLE"
	if focus_index >= 0: counter.text = "%s · %d/%d" % [str(c.soldier(str(selected[focus_index])).n).get_slice(" ", 0), selected.size(), capacity]
	if focus_index >= 0: _build_drawer()
	_layout()
	UI.ensure_phone_type(self)


func _draw_cards() -> void:
	var c = flow.session()
	S.clear(card_row); cards.clear()
	for i in selected.size():
		var r: Dictionary = c.soldier(str(selected[i]))
		var card := Stats.name_plate(c, r, inspect.bind(i)) if S.phone() else Details.card(c, r, inspect.bind(i), _portrait_texture(r)); card_row.add_child(card); cards[str(r.id)] = card
		if focus_index == i: card.add_theme_stylebox_override("panel", S.box(Color("213a42"), S.CYAN, 8))
		var button: Button = card.get_child(0).get_child(0); wire_button(button)
		button.mouse_entered.connect(func(): stage.highlight(i))
		button.mouse_exited.connect(func(): stage.highlight(-1))

static func decorate_roster_card(card: PanelContainer, r: Dictionary) -> void:
	card.custom_minimum_size = Vector2(160, 138)
	var content: VBoxContainer = card.get_child(0)
	var class_label: Label = content.get_child(1)
	class_label.name = "ClassName"
	class_label.text = str(r.get("cls", ""))
	class_label.clip_text = false
	class_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	class_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var tier := UI.label("R%d · %s" % [int(r.get("rank", 1)), Roster.rank_tier_label(r)], 14, S.GOLD)
	tier.name = "RankTier"; tier.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(tier)
	var tag := Roster.chain_tag_label(r)
	var chain := UI.label("CHAIN · %s" % (tag if tag != "" else "—"), 14, S.CYAN)
	chain.name = "ChainTag"; chain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(chain)

func inspect(index: int) -> void:
	if index < 0 or index >= selected.size(): return
	hide_purchase_review()
	flow.session().state.loadout_hint_seen = true; hint_first_visit = false
	focus_index = index; drawer_tab = "arsenal"; armory_skills = false; armory_slot = ""
	if from_temple:
		flow.session().state.armory_selected_id = str(selected[index])
		flow.save()
	drawer.show(); stage.focus_slot(index); _draw_cards(); _layout(); _build_drawer(); _layout()
	counter.text = "%s · %d/%d" % [str(flow.session().soldier(str(selected[index])).n).get_slice(" ", 0), selected.size(), capacity]
	back_button.text = "DONE" if from_temple else "BACK"
	drawer.modulate.a = 0.0; create_tween().tween_property(drawer, "modulate:a", 1.0, 0.22)

func close_inspector() -> void:
	hide_purchase_review()
	focus_index = -1; drawer.hide(); stage.focus_slot(-1); _clear_phone_drawer(); _draw_cards(); _refresh()

func _back() -> void:
	if from_temple: flow.go("temple")
	elif focus_index >= 0:
		close_inspector()
	else: flow.back_from_squad()

func _clear_phone_drawer() -> void:
	if is_instance_valid(inventory_scroll):
		remove_child(inventory_scroll); inventory_scroll.queue_free()
	inventory_scroll = null

func _build_drawer() -> void:
	_clear_phone_drawer()
	S.clear(drawer); choices.clear()
	if S.scrolling_inventory():
		_build_phone_drawer()
		return
	drawer_content = Control.new(); drawer.add_child(drawer_content)
	var r: Dictionary = flow.session().soldier(str(selected[focus_index]))
	var compact := S.phone()
	var name_label := UI.label(str(r.n) + " · " + str(r.cls), 18 if compact else 22)
	name_label.name = "SelectedSoldier"; name_label.clip_text = true; drawer_content.add_child(name_label)
	var tabs := HBoxContainer.new(); tabs.add_theme_constant_override("separation", 8 if compact else 4); drawer_content.add_child(tabs)
	for tab in (["arsenal", "roster", "medical", "skills"] if from_temple else ["arsenal", "roster", "skills"]):
		var label: String = ({"arsenal":"GEAR", "roster":"TEAM", "medical":"CARE", "skills":"SKILL"} if compact else {"arsenal":"GEAR", "roster":"SQUAD", "medical":"MEDICAL", "skills":"SKILLS"})[tab]
		var b := S.button(label, _tab_armory_skills if tab == "skills" else _tab.bind(tab)); b.size_flags_horizontal = SIZE_SHRINK_BEGIN
		b.custom_minimum_size.y = 44
		b.modulate = S.CYAN if (tab == "skills" and armory_skills) or (drawer_tab == tab and not armory_skills) else Color.WHITE
		tabs.add_child(b); wire_button(b)
	var scroll := preload("res://scripts/touch_scroll.gd").new(); scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; drawer_content.add_child(scroll)
	_fill_drawer(scroll, r)

func _build_phone_drawer() -> void:
	var r: Dictionary = flow.session().soldier(str(selected[focus_index]))
	drawer_content = Control.new(); drawer.add_child(drawer_content)
	soldier_info = Stats.header(self, r); drawer_content.add_child(soldier_info)
	drawer_content.add_child(Stats.grid(flow.session(), r, size.x < 500))
	soldier_tabs = HBoxContainer.new(); soldier_tabs.name = "SoldierTabs"
	soldier_tabs.add_theme_constant_override("separation", 8); drawer_content.add_child(soldier_tabs)
	for tab in ["arsenal", "roster", "skills"]:
		var b := S.button({"arsenal":"GEAR", "roster":"TEAM", "skills":"SKILL"}[tab], _tab_armory_skills if tab == "skills" else _tab.bind(tab))
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.modulate = S.CYAN if (tab == "skills" and armory_skills) or (drawer_tab == tab and not armory_skills) else Color.WHITE
		soldier_tabs.add_child(b); wire_button(b)
	inventory_scroll = preload("res://scripts/touch_scroll.gd").new(); inventory_scroll.name = "InventoryScroll"
	inventory_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(inventory_scroll)
	_fill_drawer(inventory_scroll, r)
	item_detail = S.column(4); item_detail.name = "SelectedItemDetail"; drawer_content.add_child(item_detail)
	if drawer_tab == "arsenal" and not armory_skills: arsenal.update_phone_detail(review_item if review_bar.visible else {})

func _fill_drawer(scroll: ScrollContainer, r: Dictionary) -> void:
	if drawer_tab == "arsenal":
		arsenal = Arsenal.new(); arsenal.size_flags_horizontal = SIZE_EXPAND_FILL; scroll.add_child(arsenal); arsenal.setup(self, str(r.id))
		if armory_skills: arsenal._show_skills()
	elif drawer_tab == "medical":
		var list := S.column(8); list.size_flags_horizontal = SIZE_EXPAND_FILL; scroll.add_child(list)
		list.add_child(UI.label("PATIENTS  /  RECOVERY", 14, S.CYAN))
		for entry in People25.groups(flow.session()).Wounded:
			var line := S.panel(); list.add_child(line)
			var body := S.column(5); line.add_child(body)
			body.add_child(UI.label("%s · return in about %d days" % [entry.name, entry.eta], 14, S.GOLD))
			for action in patient_actions25(entry.id):
				var button_text := "%s · %d days" % [action.label, int(action.days)] if bool(action.enabled) else "%s unavailable" % action.label
				var button := S.button(button_text, apply_patient_action25.bind(entry.id, action.id), bool(action.enabled))
				button.custom_minimum_size.y = 44; body.add_child(button); wire_button(button)
				var effect := UI.label(str(action.effect), 14, S.MUTED)
				effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; body.add_child(effect)
	else:
		var list := S.column(8); list.size_flags_horizontal = SIZE_EXPAND_FILL; scroll.add_child(list)
		var fill := S.button("BEST READY SQUAD", best_ready_fill25); fill.custom_minimum_size.y = 44; list.add_child(fill); wire_button(fill)
		if from_temple:
			var care := S.button("PATIENT CARE", _tab.bind("medical")); list.add_child(care); wire_button(care)
		for group_name in ["Ready", "Tired", "Wounded"]:
			var entries: Array = People25.groups(flow.session())[group_name]
			list.add_child(UI.label("%s  /  %d" % [group_name.to_upper(), entries.size()], 14, S.CYAN))
			for entry in entries: _roster_row(list, flow.session().soldier(entry.id))
	UI.ensure_phone_type(drawer)
	if S.phone():
		for button in scroll.find_children("*", "Button", true, false): button.custom_minimum_size = button.custom_minimum_size.max(Vector2(52, 52))

func _primary_action() -> void:
	if focus_index < 0: _deploy()
	elif not S.scrolling_inventory(): _deploy()
	elif armory_skills: _confirm_skill()
	elif review_bar.visible: _accept_review()
	else: _back()

func navigate_soldier(direction: int) -> void:
	if selected.is_empty(): return
	if focus_index >= 0: inspect(posmod(focus_index + direction, selected.size()))
	else:
		lineup_index = posmod(lineup_index + direction, selected.size())
		card_scroll.velocity = Vector2.ZERO; card_scroll.finger_down = false; card_scroll.touch_dragging = false
		_layout()

func _confirm_skill() -> void:
	if not is_instance_valid(arsenal): return
	var tree = arsenal.picker.get_node_or_null("SkillTree")
	if tree != null: tree._confirm()

func _tab(tab: String) -> void:
	hide_purchase_review()
	drawer_tab = tab; armory_skills = false; _layout(); _build_drawer(); _layout()
	drawer_content.modulate.a = 0.3; create_tween().tween_property(drawer_content, "modulate:a", 1.0, 0.16)

func _tab_armory_skills() -> void:
	hide_purchase_review()
	drawer_tab = "arsenal"; armory_skills = true; _layout(); _build_drawer(); _layout()

func _roster_row(parent: VBoxContainer, r: Dictionary) -> void:
	var id := str(r.id); var fit := Details.fit(r)
	var row := HBoxContainer.new(); parent.add_child(row)
	var portrait := TextureRect.new(); portrait.texture = _portrait_texture(r)
	portrait.custom_minimum_size = Vector2(56, 70); portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; row.add_child(portrait)
	if not fit: portrait.modulate = Color("69747a")
	var col := S.column(3); col.size_flags_horizontal = SIZE_EXPAND_FILL; row.add_child(col)
	var label := str(r.n) + ("  ✓ REMOVE" if selected.has(id) else "  SWAP" if selected.size() >= capacity else "  ADD")
	var b := S.button(label, _select_roster_entry.bind(id), fit and (not selected.has(id) or selected.size() > 1))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.icon = S.icon(str(r.cls).to_lower()); b.clip_text = true
	col.add_child(b); choices[id] = b; wire_button(b)
	var update_name := func() -> void:
		var suffix := "  ✓ REMOVE" if selected.has(id) else "  SWAP" if selected.size() >= capacity else "  ADD"
		b.text = Details.visible_name(str(r.n), maxf(12.0, b.size.x - 50.0 - ThemeDB.fallback_font.get_string_size(suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)) + suffix
	b.resized.connect(update_name)
	update_name.call_deferred()
	var identity := UI.label("%s · R%d · %s" % [r.cls, int(r.rank), Roster.rank_tier_label(r)], 14, S.MUTED)
	identity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(identity)
	var tag := Roster.chain_tag_label(r)
	if tag != "": col.add_child(UI.label("CHAIN · " + tag, 14, S.CYAN))
	var status_text := "WOUNDED · return ~%d days" % People25.eta(flow.session(), r) if int(r.get("wound", 0)) > 0 else Details.status(flow.session(), r) + (" · fully ready ~%d days" % People25.eta(flow.session(), r) if People25.eta(flow.session(), r) > 0 else "")
	var status := UI.label(status_text, 14, S.GREEN if fit else S.RED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(status)

func _portrait_texture(r: Dictionary) -> Texture2D:
	if JediModels.id_for({"name":str(r.n)}) != "" and Progression.is_jedi(r):
		return StoryPortraits.display_texture(str(r.n))
	return portraits[str(r.id)].get_texture()

func swap_soldier(id: String) -> bool:
	if focus_index < 0 or selected.has(id) or not Details.fit(flow.session().soldier(id)): return false
	selected[focus_index] = id; _persist_selection(); _refresh()
	notice.text = "Squad updated · %s ready" % flow.session().soldier(id).n
	return true

func _select_roster_entry(id: String) -> void:
	if selected.has(id) or selected.size() < capacity:
		_toggle(id)
	else:
		swap_soldier(id)

func _toggle(id: String) -> void:
	# Preserve the existing automation/API contract, including remove then add.
	if selected.has(id): selected.erase(id)
	elif selected.size() < capacity and Details.fit(flow.session().soldier(id)): selected.append(id)
	focus_index = -1; drawer.hide(); _persist_selection(); _refresh()

func _persist_selection() -> void:
	var c = flow.session()
	if from_temple:
		if focus_index >= 0: c.state.armory_selected_id = str(selected[focus_index])
		flow.save()
		return
	c.state.loadout_squad = selected.duplicate()
	if not c.state.pending_mission.is_empty(): c.state.pending_mission.squad = selected.duplicate()
	flow.save()

func change_gear(action: String, kind: String = "", key: String = "") -> bool:
	if focus_index < 0: return false
	var c = flow.session(); var id := str(selected[focus_index]); var r: Dictionary = c.soldier(id)
	var changed := false
	match action:
		"base_mark": changed = Gear.upgrade_base(c, id, kind)
		"armor_mark": changed = Gear.upgrade_armor(c, id)
		"weapon": changed = Gear.buy_weapon(c, id)
		"saber": changed = Gear.craft_saber(c, id)
		"armor": changed = Gear.buy_armor(c, id, key)
		"utility": changed = Gear.buy_utility(c, id, key)
		"form": changed = Gear.set_form(c, id, key)
		"evolve": changed = Gear.evolve(c, id)
		"fit": changed = Gear.fit_module(c, id, kind, key)
		"upgrade": changed = Gear.upgrade_module(c, id, kind, key)
		"remove":
			if Gear.MOD_KEY.has(kind) and key in r.gear.get(Gear.MOD_KEY[kind], []):
				r.gear[Gear.MOD_KEY[kind]].erase(key); r.gear.mk.erase(kind + "." + key); changed = true
		"color":
			if key in (preload("res://scripts/campaign/data.gd").get_table("gear", "CRYSTALS").values() if preload("res://scripts/campaign/progression.gd").is_jedi(r) else ["#e0bd78", "#d9a05b", "#9fc6d6", "#c9d27a", "#d6a3a3"]): r.col = key; changed = true
	if changed:
		flow.save()
		remove_child(portraits[id]); portraits[id].queue_free(); _portrait(r)
		_refresh(); notice.text = "Loadout saved · stats and equipment updated"
	else: notice.text = "Unavailable · check credits, research, wing level and free slots"
	return changed

func wire_button(button: Button) -> void:
	UI.style_button(button)
	if S.phone(): button.custom_minimum_size = button.custom_minimum_size.max(Vector2(52, 52))
	button.mouse_entered.connect(func(): if audio and not button.disabled: audio.play())
	button.pressed.connect(func(): if is_instance_valid(audio) and audio.is_inside_tree(): audio.play())

func _make_audio() -> void:
	audio = AudioStreamPlayer.new(); audio.volume_db = -28; add_child(audio)
	var synth := preload("res://scripts/audio.gd").new(); audio.stream = synth._synthesize("click"); synth.free()
	hum = AudioStreamPlayer.new(); hum.volume_db = -36; add_child(hum)
	var wav := AudioStreamWAV.new(); wav.format = AudioStreamWAV.FORMAT_16_BITS; wav.mix_rate = 22050
	var samples := PackedByteArray(); samples.resize(22050 * 2)
	for i in 22050:
		var t := float(i) / 22050.0
		samples.encode_s16(i * 2, int((sin(TAU * 110 * t) * 0.5 + sin(TAU * 221 * t) * 0.15) * 10000))
	wav.data = samples; wav.loop_mode = AudioStreamWAV.LOOP_FORWARD; wav.loop_end = 22050; hum.stream = wav; hum.play()

func _process(_delta: float) -> void:
	# Graphics reapplies legacy squad geometry each frame; this screen owns its phone layout.
	if S.phone(): Layout.layout(self)
	if not Phone.safe_margins(size).is_equal_approx(layout_safe):
		_layout()
	if OS.has_feature("web"):
		probe_tick += 1
		if probe_tick % 12 == 0: _publish_probe()
	if not is_instance_valid(stage_container) or focus_index >= 0: return
	var mouse := get_local_mouse_position()
	var index := -1
	if stage_container.get_rect().has_point(mouse): index = clampi(int(mouse.x / (size.x / maxf(1, selected.size()))), 0, selected.size() - 1)
	if index != hover_index:
		hover_index = index; stage.highlight(index)
		if index >= 0 and audio: audio.play()

func _probe_rect(control: Control) -> Array:
	var rect := control.get_global_rect()
	var origin := get_global_rect().position
	return [rect.position.x - origin.x, rect.position.y - origin.y, rect.size.x, rect.size.y]

func _publish_probe() -> void:
	var buttons: Array = []
	for node in find_children("*", "Button", true, false):
		var button := node as Button
		if not button.is_visible_in_tree(): continue
		buttons.append({"name": button.name, "text": button.text, "rect": _probe_rect(button), "enabled": not button.disabled})
	var kit: Array = []
	if focus_index >= 0 and focus_index < selected.size(): kit = Details.kit_lines(flow.session().soldier(str(selected[focus_index])))
	var roster_names: Array = []
	for soldier in flow.session().state.roster: roster_names.append({"id": str(soldier.id), "name": str(soldier.n)})
	var drawer_scroll: ScrollContainer = inventory_scroll if focus_index >= 0 and is_instance_valid(inventory_scroll) else null
	if drawer_scroll == null and focus_index >= 0 and drawer.visible and is_instance_valid(drawer_content):
		for child in drawer_content.get_children():
			if child is ScrollContainer:
				drawer_scroll = child
				break
	var data := {"size": [size.x, size.y], "origin": [get_global_rect().position.x, get_global_rect().position.y],
		"safe": [Phone.safe_margins(size).x, Phone.safe_margins(size).y, Phone.safe_margins(size).z, Phone.safe_margins(size).w],
		"selected": selected.duplicate(), "roster": roster_names, "focus": focus_index, "tab": drawer_tab, "skills": armory_skills,
		"credits": int(flow.session().state.res.credits), "kit": kit,
		"footer": _probe_rect(footer), "deploy": _probe_rect(deploy), "drawer": _probe_rect(drawer),
		"footerLocal": [footer.position.x, footer.position.y, footer.size.x, footer.size.y],
		"deployLocal": [footer.position.x + deploy.position.x, footer.position.y + deploy.position.y, deploy.size.x, deploy.size.y],
		"reviewBar": _probe_rect(review_bar) if review_bar.visible else [],
		"rosterScroll": _probe_rect(card_scroll), "drawerScroll": _probe_rect(drawer_scroll) if drawer_scroll != null else [],
		"rosterOffset": card_scroll.scroll_horizontal, "gearOffset": drawer_scroll.scroll_vertical if drawer_scroll != null else 0,
		"buttons": buttons}
	JavaScriptBridge.eval("window.tw_loadout_data = " + JSON.stringify(data))

func _exit_tree() -> void:
	if OS.has_feature("web"): JavaScriptBridge.eval("window.tw_loadout_data = null")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_back(); get_viewport().set_input_as_handled()
	var down: bool = event is InputEventScreenTouch and event.pressed or event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	var up: bool = event is InputEventScreenTouch and not event.pressed or event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed
	if down:
		swipe_start = event.position
		swipe_active = (stage_container.is_visible_in_tree() and stage_container.get_global_rect().has_point(swipe_start)) or (focus_index < 0 and card_scroll.get_global_rect().has_point(swipe_start)) or (focus_index >= 0 and is_instance_valid(soldier_info) and soldier_info.get_global_rect().has_point(swipe_start))
	if up and swipe_active:
		swipe_active = false
		var delta: Vector2 = event.position - swipe_start
		if absf(delta.x) >= 48 and absf(delta.x) > absf(delta.y) * 1.5:
			navigate_soldier(-1 if delta.x > 0 else 1); get_viewport().set_input_as_handled()
		elif focus_index < 0 and delta.length() < 16 and stage_container.get_global_rect().has_point(swipe_start):
			inspect(lineup_index if S.phone() and size.x < 500 else clampi(int((event.position.x - stage_container.position.x) / (stage_container.size.x / maxf(1, selected.size()))), 0, selected.size() - 1))
	if down and not S.phone() and focus_index < 0 and stage_container.get_global_rect().has_point(event.position):
		inspect(clampi(int(event.position.x / (size.x / maxf(1, selected.size()))), 0, selected.size() - 1)); get_viewport().set_input_as_handled()

func _deploy() -> void:
	var c = flow.session()
	var was_locked := bool(c.state.get("skill_picks_locked", false))
	c.state.skill_picks_locked = true
	for soldier in c.state.roster: soldier.skill_picks_locked = true
	if not flow.launch_squad(selected):
		c.state.skill_picks_locked = was_locked
		for soldier in c.state.roster: soldier.skill_picks_locked = was_locked
		notice.text = "Deployment unavailable; review squad readiness and mission requirements."
