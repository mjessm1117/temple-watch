extends VBoxContainer
## Combo training and earned-rank abilities share the loadout shell's pinned confirmation.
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
	var legacy: bool = not r.get("picks", []).is_empty() or bool(r.get("rank_retraining", false))
	add_child(_label("RANK ABILITIES · unlocked by promotion" if legacy else "RANKS · earn training points by promotion", 14, S.CYAN))
	var locked := bool(host.flow.session().state.get("skill_picks_locked", false))
	var side_name := "jedi" if Progression.is_jedi(r) else "soldier"
	var specs: Dictionary = Classes.legacy_tree(str(r.cls)).get("specs", {})
	var catalog := Classes.ability_catalog()
	var phone := host.size.x < 900
	var ranks: BoxContainer = S.column(7) if phone else HBoxContainer.new()
	ranks.name = "RankColumns"; add_child(ranks)
	var col_width := clampf((maxf(450.0, host.size.x - 215.0) - 14.0) / 3.0, 145.0, 238.0)
	for rank in range(1, Classes.ranks(side_name).size() + 1):
		var column := S.column(4); column.name = "Rank%d" % rank
		column.custom_minimum_size.y = 44
		if phone: ranks.add_child(column)
		elif rank > 3: add_child(column)
		else:
			column.custom_minimum_size.x = col_width; ranks.add_child(column)
		columns[rank] = column; rows[rank] = column
		var tier := str(Classes.rank_data(side_name, rank).get("tier", ""))
		var rank_title := str(Classes.rank_data(side_name, rank).get("tier", ""))
		var tier_text := tier.to_upper() if tier == rank_title else "%s / %s" % [tier.to_upper(), rank_title.to_upper()]
		var picked_id := str(r.get("picks", [])[rank - 1]) if r.get("picks", []).size() >= rank else ""
		var picked_name := str(catalog.get(picked_id, {}).get("name", picked_id)) if picked_id != "" else "None"
		var heading := UI.label("R%d  /  %s" % [rank, tier_text] + ("  ·  Pick: " + picked_name if legacy else ""), 11, S.CYAN)
		heading.name = "Tier"; heading.clip_text = false; heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; column.add_child(heading)
		var description := _label("Automatic class actions" if rank == 1 else "+1 training point · improved battle stats", 12)
		description.name = "Description"; column.add_child(description)
		var reason := _label("REACHED" if rank <= int(r.rank) else "Reach rank %d" % rank, 12, S.MUTED)
		reason.name = "LockReason"; column.add_child(reason)
		if not legacy: continue
		var entries := _rank_entries(r, rank, specs)
		var pair: BoxContainer = HBoxContainer.new() if not phone and rank <= 3 else S.column(4)
		pair.name = "Pair%d" % rank; column.add_child(pair)
		for entry in entries:
			var key := str(entry.id)
			var width := (col_width - 4) * 0.5 if not phone and rank <= 3 else 0.0
			var card := _card(r, rank, key, str(entry.branch), width, locked, catalog)
			pair.add_child(card)
			if not cards.has(key): cards[key] = card
			cards["%d:%s" % [rank, key]] = card

func _rank_entries(r: Dictionary, rank: int, specs: Dictionary) -> Array:
	var result := []
	if rank <= 2:
		for id in Progression.tree_options(r, rank): result.append({"id":id, "branch":"Foundation" if rank == 1 else "Tactics"})
		return result
	if rank == 3:
		for branch in specs:
			var id := str(specs[branch].get("sig", ""))
			if id in Progression.tree_options(r, rank): result.append({"id":id, "branch":str(specs[branch].get("n", branch))})
		return result
	for branch in specs:
		var sample := r.duplicate(); sample.spec = branch
		for id in Progression.tree_options(sample, rank):
			if not result.any(func(entry): return str(entry.id) == str(id)):
				result.append({"id":id, "branch":str(specs[branch].get("n", branch))})
	return result

func _card(r: Dictionary, rank: int, key: String, branch: String, width: float, locked: bool, catalog: Dictionary) -> Button:
	var ability: Dictionary = catalog.get(key, {})
	var picked: bool = r.get("picks", []).size() >= rank and str(r.get("picks", [])[rank - 1]) == key
	var options: Array = Progression.tree_options(r, rank)
	var available: bool = Progression.set_choice(r.duplicate(true), rank, key, not locked)
	var reason := ""
	if rank > Progression.skill_rank(r): reason = "Reach " + str(Classes.rank_data("jedi" if Progression.is_jedi(r) else "soldier", rank).get("tier", "rank %d" % rank))
	elif key not in options: reason = "Choose %s at rank 3" % branch
	elif rank > r.get("picks", []).size() + 1: reason = "Choose earlier rank"
	elif locked and rank <= r.get("picks", []).size() and not picked: reason = "Already chosen"
	var card := S.button("", _preview.bind(rank, key), available)
	card.name = "Skill_" + key; card.custom_minimum_size = Vector2(maxf(width, 44.0), 136 if width > 0 else 144)
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	UI.style_button(card)
	card.add_theme_stylebox_override("normal", S.box(Color("22434b") if picked else Color("172b32"), S.GOLD if picked else S.EDGE, 4))
	card.add_theme_stylebox_override("disabled", S.box(Color("142025"), Color("344047"), 4))
	card.tooltip_text = str(ability.get("description", "")); card.mouse_filter = Control.MOUSE_FILTER_PASS
	var info := S.column(0)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE; card.add_child(info)
	info.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	info.offset_left = 4; info.offset_right = -4; info.offset_top = 2; info.offset_bottom = -2
	var top := HBoxContainer.new(); top.mouse_filter = Control.MOUSE_FILTER_IGNORE; info.add_child(top)
	var icon := TextureRect.new(); icon.name = "SkillIcon"
	icon.texture = S.icon(_icon(ability)); icon.custom_minimum_size = Vector2(18, 18)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(icon)
	var state := UI.label("PICKED" if picked else reason if reason != "" else "OPEN", 10, S.GOLD if picked else S.MUTED if reason != "" else S.GREEN)
	state.name = "LockReason"
	state.clip_text = true; state.autowrap_mode = TextServer.AUTOWRAP_OFF
	state.size_flags_horizontal = SIZE_EXPAND_FILL; state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; top.add_child(state)
	var name_label := UI.label(str(ability.get("name", key)).to_upper() + "  ·  " + branch, 10, S.TEXT)
	name_label.name = "AbilityName"; name_label.clip_text = true; name_label.autowrap_mode = TextServer.AUTOWRAP_OFF; info.add_child(name_label)
	var description := UI.label(str(ability.get("description", _effect_line(ability))), 9, S.TEXT)
	description.name = "Description"
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.max_lines_visible = 3
	description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	description.custom_minimum_size.y = 46 if width <= 0 else 34
	info.add_child(description)
	var chain: Label = UI.label("", 8, S.GREEN)
	chain.name = "Chain"; chain.mouse_filter = Control.MOUSE_FILTER_IGNORE; info.add_child(chain)
	var chain_data: Dictionary = ability.get("chain", {}) if ability.get("chain", {}) is Dictionary else {}
	var chip_names := []
	for kind in ["apply", "consume"]:
		var tags: Variant = chain_data.get(kind, [])
		if not tags is Array: continue
		for tag in tags:
			if not tag is Dictionary or str(tag.get("tag", "")) == "": continue
			chip_names.append(("+" if kind == "apply" else "↳") + str(tag.tag))
	chain.text = "  ".join(chip_names)
	chain.clip_text = false; chain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chain.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	return card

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
	if not Progression.nodes().has(key):
		_preview_rank(rank, key)
		return
	var r: Dictionary = host.flow.session().soldier(soldier_id)
	if Progression.can_learn(r, key) != "": return
	selected_key = key; selected_rank = rank
	var node: Dictionary = Progression.nodes()[key]
	comparison.text = "%s · %s\nCONFIRM: spend 1 training point (%d to %d)." % [node.name, node.description, Progression.training_points(r), Progression.training_points(r) - 1]
	confirm.disabled = false; cancel.disabled = false; cancel.show()
	_show_preview.call_deferred()
	for id in cards: cards[id].modulate = S.GOLD if id == key else Color.WHITE

func _preview_rank(rank: int, key: String) -> void:
	var r: Dictionary = host.flow.session().soldier(soldier_id)
	var locked := bool(host.flow.session().state.get("skill_picks_locked", false))
	if locked and rank <= r.get("picks", []).size(): return
	if not Progression.set_choice(r.duplicate(true), rank, key, not locked): return
	if selected_key == key and selected_rank == rank:
		_confirm(); return
	selected_key = key; selected_rank = rank
	var catalog := Classes.ability_catalog()
	var current: Dictionary = catalog.get(key, {})
	var options: Array = Progression.tree_options(r, rank)
	var other := str(options[0] if str(options[0]) != key else options[1]) if options.size() > 1 else ""
	var rival: Dictionary = catalog.get(other, {})
	comparison.text = "%s  %s %s   VS   %s  %s %s" % [str(current.get("name", key)), _main_number(current), _metric(current), str(rival.get("name", other)), _main_number(rival), _metric(rival)] if other != "" else "%s  ·  %s" % [str(current.get("name", key)), str(current.get("description", _effect_line(current)))]
	confirm.disabled = false
	cancel.disabled = false; cancel.show()
	_show_preview.call_deferred()
	var selected_card: Control = rows[rank].get_node("Pair%d/Skill_%s" % [rank, key])
	for id in cards:
		cards[id].modulate = S.GOLD if cards[id] == selected_card else Color.WHITE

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
	elif Progression.nodes().has(selected_key):
		if not Progression.learn(r, selected_key): return
	elif not Progression.set_choice(r, selected_rank, selected_key, not bool(c.state.get("skill_picks_locked", false))): return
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

static func _main_number(ability: Dictionary) -> String:
	if ability.is_empty(): return "—"
	if ability.get("damage", null) is Array: return "%d–%d" % [int(ability.damage[0]), int(ability.damage[1])]
	for field in ["heal", "defense", "shots", "damage_mod", "aim", "chance", "distance", "amount", "range", "cooldown"]:
		if ability.has(field) and ability[field] is int or ability.has(field) and ability[field] is float:
			var value := float(ability[field])
			return (str(value) if not is_equal_approx(value, float(int(value))) else str(int(value))) + ("%" if field in ["chance", "aim", "defense"] else "")
	return "+1"

static func _metric(ability: Dictionary) -> String:
	if ability.is_empty(): return ""
	if ability.get("damage", null) is Array: return "damage"
	for field in ["heal", "defense", "shots", "damage_mod", "aim", "chance", "distance", "amount", "range", "cooldown"]:
		if ability.has(field) and ability[field] is int or ability.has(field) and ability[field] is float:
			return {"defense":"defense", "chance":"hit", "distance":"tiles", "amount":"actions", "damage_mod":"damage", "cooldown":"turn cooldown"}.get(field, field)
	return str(ability.get("effect", "effect")).replace("_", " ")

static func _effect_line(ability: Dictionary) -> String:
	var kind := str(ability.get("effect", "skill"))
	match kind:
		"attack": return "weapon hit" if ability.get("damage", null) is String else "target damage"
		"blast", "wave", "area_attack": return "area damage"
		"heal": return "heal one ally"
		"mass_heal": return "heal squad"
		"buff", "area_buff", "aura": return "boost allies"
		"guard", "hunker", "hold_line": return "guard position"
		"status": return str(ability.get("status", "mark")).trim_suffix("ed") + " foe"
		"displace": return "push target"
		"handoff", "ap": return "grant action"
		"shadow", "leap": return "reposition"
		"focus": return "restore Focus"
	return kind.replace("_", " ")
