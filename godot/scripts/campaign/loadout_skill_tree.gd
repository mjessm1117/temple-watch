extends VBoxContainer
## Optional S2 training. The loadout shell owns its pinned CONFIRM button and scrolling.
const S = preload("res://scripts/campaign/loadout_style.gd")
const UI = preload("res://scripts/campaign/ui.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const Classes = preload("res://scripts/class_registry.gd")
var host: Control
var soldier_id := ""
var selected_key := ""
var selected_rank := 0
var cards: Dictionary = {}
var columns: Dictionary = {}
var rows: Dictionary = {}
var confirm: Button
var comparison: Label
var cancel: Button
var proof_elapsed := 0.0

func setup(owner_screen: Control, id: String) -> void:
	host = owner_screen; soldier_id = id; name = "SkillTree"
	add_theme_constant_override("separation", 10)
	build()

static func starter_rows(r: Dictionary) -> Array:
	var out := []
	var catalog := Classes.ability_catalog()
	for id in Classes.class_data(str(r.get("cls", ""))).get("starter_kit", []):
		var row: Dictionary = catalog[id].duplicate(true)
		row.id = id
		out.append(row)
	return out

static func _icon(ability: Dictionary) -> String:
	match str(ability.get("effect", "")):
		"attack", "backup": return "strike" if bool(ability.get("melee", false)) else "shoot"
		"blast", "wave", "area_attack": return "grenade"
		"heal", "mass_heal": return "stabilize"
		"buff", "area_buff", "aura", "guard", "hunker", "hold_line": return "barrier"
		"status": return "mark"
		"displace": return "push"
		"ap", "handoff", "leap", "shadow": return "dash"
		"focus": return "meditate"
	return "sense"

func _label(text: String, font_size: int = 13, color: Color = S.TEXT) -> Label:
	var label := UI.label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func build() -> void:
	S.clear(self); cards.clear(); columns.clear(); rows.clear()
	selected_key = ""; selected_rank = 0
	var r: Dictionary = host.flow.session().soldier(soldier_id)
	Progression.migrate(r)
	add_child(_label("BUILD A COMBO · %s" % str(r.cls).to_upper(), 17, S.GOLD))
	add_child(_label("%d training point%s saved · 1 per rank after the first" % [Progression.training_points(r), "" if Progression.training_points(r) == 1 else "s"], 14, S.CYAN))
	add_child(_label("Training points are separate from AP and Focus. Save them and deploy now."))
	comparison = _label("Preview an upgrade, then CONFIRM to spend 1 training point.", 14, S.CYAN)
	comparison.name = "SkillPreview"; comparison.custom_minimum_size.y = 44; add_child(comparison)
	cancel = S.button("CANCEL PREVIEW", _cancel, false)
	cancel.name = "CancelSkillPreview"; cancel.custom_minimum_size.y = 44; cancel.hide(); add_child(cancel)
	confirm = host.skill_confirm
	confirm.disabled = true
	var starter_group := S.column(6); starter_group.name = "AutomaticStarters"
	var starter_names := []
	for action in starter_rows(r): starter_names.append(str(action.name))
	add_child(_label("Automatic: " + " · ".join(starter_names), 13, S.GREEN))
	var starter_toggle := S.button("STARTER DETAILS", func(): starter_group.visible = not starter_group.visible)
	starter_toggle.name = "StarterDetails"; starter_toggle.custom_minimum_size.y = 44; add_child(starter_toggle)
	add_child(starter_group); starter_group.hide()
	starter_group.add_child(_label("AUTOMATIC · READY FOR MISSION 1", 14, S.GREEN))
	for row in starter_rows(r):
		var panel := S.panel(); panel.name = "Starter_" + str(row.id); starter_group.add_child(panel)
		var contents := S.column(4); panel.add_child(contents)
		contents.add_child(_label(str(row.name), 15, S.GOLD))
		var limit := "%d own-turn cooldown" % int(row.get("cooldown", 0))
		if int(row.get("charges_per_mission", 0)) > 0: limit = "%d charge%s per mission" % [int(row.charges_per_mission), "" if int(row.charges_per_mission) == 1 else "s"]
		if bool(row.get("once_turn", false)): limit = "Once per turn"
		contents.add_child(_label("%d AP · %d Focus · %s" % [int(row.get("ap", row.get("cost", 1))), int(row.get("focus", 0)), limit], 13, S.CYAN))
		contents.add_child(_label(str(row.get("description", row.get("desc", "")))))
		if row.has("details"): contents.add_child(_label(str(row.details)))
	var grid := GridContainer.new(); grid.name = "ComboGrid"; grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6); grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = SIZE_EXPAND_FILL; add_child(grid)
	for column in ["Setup", "Finish", "Rescue"]:
		var title := _label(column.to_upper(), 14, S.CYAN)
		title.size_flags_horizontal = SIZE_EXPAND_FILL; grid.add_child(title); columns[column] = title
	var nodes := Progression.nodes()
	for tier in range(1, 4):
		for column in ["setup", "finish", "rescue"]:
			var id := "%s_%d" % [column, tier]
			var cell := _node_card(r, id, nodes[id]); grid.add_child(cell)
	add_child(_node_card(r, "partner_mastery", nodes.partner_mastery))
	var capstones: Array = Classes.class_data(str(r.cls)).get("tree", {}).get("capstones", [])
	var retained := Progression.effective_picks(r)
	for id in capstones:
		if id not in retained: continue
		add_child(_label("Retained veteran capstone: " + str(Classes.ability_catalog().get(id, {}).get("name", id)), 14, S.GOLD))
	var price := "FREE" if int(r.rank) <= 3 else "30 Cr + 1 day"
	var blocker := Progression.respec_blocker(r, host.flow.session())
	var respec := S.button("RESPEC · " + price, _preview_respec, blocker == "")
	respec.name = "RespecSkills"; respec.custom_minimum_size.y = 44; add_child(respec)
	if blocker != "" and not r.s2_nodes.is_empty(): add_child(_label(blocker, 12, S.MUTED))
	add_child(_label("Respec refunds S2 training points. Free through rank 3, then 30 Cr and 1 day. Between missions only; veteran powers are retained.", 12, S.MUTED))
	_rank_overview(r)

func _rank_overview(r: Dictionary) -> void:
	var ranks := S.column(6)
	ranks.name = "RankColumns"
	add_child(ranks)
	ranks.add_child(_label("RANK PROGRESSION", 14, S.CYAN))
	var side := "jedi" if Progression.is_jedi(r) else "soldier"
	for definition in Classes.ranks(side):
		var rank := int(definition.level)
		var row := S.column(4)
		row.name = "Rank%d" % rank
		row.custom_minimum_size.y = 44
		ranks.add_child(row); rows[rank] = row
		var title := _label("RANK %d · %s" % [rank, str(definition.tier).to_upper()], 13, S.GOLD)
		title.name = "Tier"; row.add_child(title)
		var benefit := "Automatic class actions" if rank == 1 else "+1 training point"
		match rank:
			2: benefit += " · Tier 1 upgrades"
			3: benefit += " · Tier 2 upgrades"
			5: benefit += " · Tier 3 upgrades"
			7: benefit += " · Partner Mastery"
		var description := _label(benefit, 12)
		description.name = "Description"; row.add_child(description)
		var state := _label("REACHED" if rank <= int(r.rank) else "Reach rank %d" % rank, 12, S.MUTED)
		state.name = "LockReason"; row.add_child(state)

func _node_card(r: Dictionary, id: String, node: Dictionary) -> PanelContainer:
	var panel := S.panel(); panel.name = "Node_" + id; panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", S.box(S.PANEL, S.EDGE, 6))
	var content := S.column(6); content.size_flags_horizontal = SIZE_EXPAND_FILL; panel.add_child(content)
	var learned: bool = id in r.s2_nodes
	var reason := Progression.can_learn(r, id)
	content.add_child(_label("TIER %d · RANK %d" % [int(node.tier), int(node.rank)], 12, S.MUTED))
	var title := _label(str(node.name), 14, S.GOLD); title.name = "AbilityName"; content.add_child(title)
	var effect := _label(str(node.description), 12); effect.name = "Description"; content.add_child(effect)
	content.add_child(_label("1 training point", 12, S.CYAN))
	var requirement := "Rank %d" % int(node.rank)
	if node.has("requires"): requirement += " + " + str(Progression.nodes()[node.requires].name)
	if id == "partner_mastery": requirement += " + any Tier 3"
	content.add_child(_label(requirement, 12, S.MUTED))
	var state := _label("LEARNED" if learned else reason if reason != "" else "AVAILABLE", 12, S.GREEN if learned else S.MUTED if reason != "" else S.CYAN)
	state.name = "LockReason"; content.add_child(state)
	var button := S.button("LEARNED" if learned else "PREVIEW", _preview.bind(int(node.rank), id), reason == "")
	button.name = "Skill_" + id; button.custom_minimum_size = Vector2(44, 44)
	button.add_theme_font_size_override("font_size", 12)
	button.mouse_filter = Control.MOUSE_FILTER_PASS; content.add_child(button); cards[id] = button
	return panel

func _preview(rank: int, key: String) -> void:
	var r: Dictionary = host.flow.session().soldier(soldier_id)
	if Progression.can_learn(r, key) != "": return
	selected_key = key; selected_rank = rank
	var node: Dictionary = Progression.nodes()[key]
	comparison.text = "%s · %s\nCONFIRM: spend 1 training point (%d to %d)." % [node.name, node.description, Progression.training_points(r), Progression.training_points(r) - 1]
	confirm.disabled = false; cancel.disabled = false; cancel.show()
	_show_preview.call_deferred()
	for id in cards: cards[id].modulate = S.GOLD if id == key else Color.WHITE

func _preview_respec() -> void:
	var campaign = host.flow.session()
	var r: Dictionary = campaign.soldier(soldier_id)
	var blocker := Progression.respec_blocker(r, campaign)
	if blocker != "":
		_cancel()
		comparison.text = blocker
		_show_preview.call_deferred()
		return
	selected_key = "respec"; selected_rank = 0
	for card in cards.values(): card.modulate = Color.WHITE
	comparison.text = "Refund %d S2 training points. %s. CONFIRM to respec; cancel to keep your build." % [r.s2_nodes.size(), "Free at this rank" if int(r.rank) <= 3 else "Spend 30 Cr and advance 1 campaign day"]
	confirm.disabled = false; cancel.disabled = false; cancel.show()
	_show_preview.call_deferred()

func _cancel() -> void:
	selected_key = ""; selected_rank = 0
	comparison.text = "Preview cancelled. No training points, credits or days spent."
	confirm.disabled = true; cancel.disabled = true; cancel.hide()
	for card in cards.values(): card.modulate = Color.WHITE

func _show_preview() -> void:
	var scroll: Node = get_parent()
	while scroll != null and not scroll is ScrollContainer: scroll = scroll.get_parent()
	if scroll != null:
		scroll.scroll_vertical = maxi(0, int(comparison.get_global_rect().position.y - get_global_rect().position.y))

func _confirm() -> void:
	if selected_key == "": return
	var c = host.flow.session()
	var r: Dictionary = c.soldier(soldier_id)
	if selected_key == "respec":
		var result := Progression.respec(r, c)
		if not result.ok: comparison.text = str(result.reason); return
	elif not Progression.learn(r, selected_key): return
	selected_key = ""; selected_rank = 0
	host.flow.save(); host._refresh(); host.arsenal._show_skills()

# Read-only geometry/state telemetry for real-export phone proof; never injects gameplay input.
func _process(delta: float) -> void:
	if not OS.has_feature("web") or not is_visible_in_tree(): return
	proof_elapsed += delta
	if proof_elapsed < 0.2: return
	proof_elapsed = 0.0
	if not bool(JavaScriptBridge.eval("new URLSearchParams(location.search).has('w40_proof')")): return
	var controls := []
	for node in host.find_children("*", "Button", true, false):
		if not node.is_visible_in_tree(): continue
		var rect: Rect2 = node.get_global_rect()
		controls.append({"name":str(node.name), "text":node.text, "x":rect.position.x, "y":rect.position.y, "w":rect.size.x, "h":rect.size.y, "disabled":node.disabled})
	var rect := confirm.get_global_rect()
	controls.append({"name":"SkillConfirm", "text":confirm.text, "x":rect.position.x, "y":rect.position.y, "w":rect.size.x, "h":rect.size.y, "disabled":confirm.disabled})
	var labels := []
	for label in find_children("*", "Label", true, false):
		if not label.is_visible_in_tree(): continue
		var label_rect: Rect2 = label.get_global_rect()
		labels.append({"name":str(label.name), "text":label.text, "x":label_rect.position.x, "y":label_rect.position.y, "w":label_rect.size.x, "h":label_rect.size.y, "font_size":label.get_theme_font_size("font_size")})
	var r: Dictionary = host.flow.session().soldier(soldier_id)
	var scroll: Node = get_parent()
	while scroll != null and not scroll is ScrollContainer: scroll = scroll.get_parent()
	var bounds: Rect2 = scroll.get_global_rect() if scroll != null else get_global_rect()
	var data := {"scroll":scroll.scroll_vertical if scroll != null else 0, "bounds":[bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y], "screen":"skills", "root":[get_viewport_rect().size.x, get_viewport_rect().size.y], "controls":controls, "labels":labels, "selected":selected_key, "nodes":r.s2_nodes, "points":Progression.training_points(r), "preview":comparison.text}
	JavaScriptBridge.eval("window.tw_w40_skill = " + JSON.stringify(data))

func _exit_tree() -> void:
	if OS.has_feature("web"): JavaScriptBridge.eval("delete window.tw_w40_skill")
