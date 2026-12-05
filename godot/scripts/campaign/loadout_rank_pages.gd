extends Control
## Fixed rank pages: one complete rank of choices and a permanently reserved
## detail strip. No ScrollContainer is created, including for veteran choices.
const S = preload("res://scripts/campaign/loadout_style.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const Classes = preload("res://scripts/class_registry.gd")
const SHORT_EFFECTS = {
	"setup_1":"+1 setup range/move", "finish_1":"+1 damage vs tags",
	"rescue_1":"Support adds 1 shield", "setup_2":"Setup also Marks",
	"finish_2":"Kill: next move −1 AP", "rescue_2":"Revive gives 3 shield",
	"setup_3":"Combo: Focus/shield", "finish_3":"Ally combo: +10 aim",
	"rescue_3":"Return support +1", "partner_mastery":"Next class effect +2"
}
var tree: Control
var pages: Array[Dictionary] = []
var page_index := 0
var inspected: Dictionary = {}
var toolbar: HBoxContainer
var page_label: Label
var previous: Button
var next: Button
var grid: HBoxContainer
var detail_panel: Panel
var detail_title: Label
var description: Label
var cost: Label
var status: Label
var card_entries: Array[Dictionary] = []
var display_cards: Dictionary = {}

func setup(owner_tree: Control) -> void:
	tree = owner_tree; name = "FixedRankPages"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r: Dictionary = tree.host.flow.session().soldier(tree.soldier_id)
	Progression.migrate(r)
	_make_pages(r)
	toolbar = HBoxContainer.new(); toolbar.name = "RankPager"
	toolbar.add_theme_constant_override("separation", 4); add_child(toolbar)
	previous = button("‹", change_page.bind(-1)); previous.name = "PreviousRankPage"
	toolbar.add_child(previous)
	page_label = label("", S.CYAN); page_label.name = "RankPageTitle"
	page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toolbar.add_child(page_label)
	tree.cancel = button("CANCEL", tree._cancel); tree.cancel.name = "CancelSkillPreview"
	tree.cancel.custom_minimum_size.x = 64; toolbar.add_child(tree.cancel); tree.cancel.hide()
	var help := button("?", tree._show_help); help.name = "TrainingHelp"; toolbar.add_child(help)
	next = button("›", change_page.bind(1)); next.name = "NextRankPage"; toolbar.add_child(next)
	grid = HBoxContainer.new(); grid.name = "RankGrid"
	grid.add_theme_constant_override("separation", 5); add_child(grid)
	detail_panel = Panel.new(); detail_panel.name = "SkillDetailPanel"
	detail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_panel.add_theme_stylebox_override("panel", S.box(S.PANEL, S.CYAN, 4)); add_child(detail_panel)
	detail_title = label("", S.GOLD); detail_title.name = "SelectedSkillName"; detail_panel.add_child(detail_title)
	description = label(""); description.name = "Description"; detail_panel.add_child(description)
	cost = label("", S.CYAN); cost.name = "SkillCostCooldown"; detail_panel.add_child(cost)
	status = label("", S.TEXT); status.name = "SkillPrerequisites"; detail_panel.add_child(status)
	tree.comparison = description
	tree.confirm = tree.host.skill_confirm; tree.confirm.disabled = true
	resized.connect(_layout)
	for text in [detail_title, description, cost, status]: text.minimum_size_changed.connect(_layout.call_deferred)
	# Start at the first earned training rank; automatic actions remain one tap away.
	var saved_pages: Dictionary = tree.host.get_meta("w52_skill_pages", {})
	page_index = clampi(int(saved_pages.get(tree.soldier_id, 1 if pages.size() > 1 else 0)), 0, pages.size() - 1)
	_show_page()

static func label(text: String, color: Color = S.TEXT) -> Label:
	var result := Label.new(); result.text = text
	result.add_theme_font_size_override("font_size", 13)
	result.add_theme_color_override("font_color", color)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

static func button(text: String, action: Callable) -> Button:
	var result := Button.new(); result.text = text
	result.custom_minimum_size = Vector2(44, 44)
	result.add_theme_font_size_override("font_size", 13)
	for state in ["normal", "hover", "pressed", "disabled"]:
		result.add_theme_stylebox_override(state, S.box(Color("172a31") if state != "disabled" else S.PANEL, S.EDGE, 3))
		result.add_theme_color_override("font_" + state + "_color" if state != "normal" else "font_color", S.TEXT)
	result.add_theme_stylebox_override("focus", S.box(Color.TRANSPARENT, S.GOLD, 3))
	result.pressed.connect(action)
	return result

func _make_pages(r: Dictionary) -> void:
	var starters: Array = []
	for ability in tree.starter_rows(r):
		starters.append({"id":str(ability.id), "rank":1, "kind":"starter", "ability":ability})
	pages.append({"title":"RANK 1 · CLASS ACTIONS", "entries":starters})
	var nodes := Progression.nodes()
	for tier in range(1, 4):
		var entries: Array = []
		for column in ["setup", "finish", "rescue"]:
			var id := "%s_%d" % [column, tier]
			entries.append({"id":id, "rank":int(nodes[id].rank), "kind":"node", "ability":nodes[id]})
		pages.append({"title":"RANK %d · SETUP / FINISH / RESCUE" % int(nodes["setup_%d" % tier].rank), "entries":entries})
	pages.append({"title":"RANK 7 · PARTNER MASTERY", "entries":[{"id":"partner_mastery", "rank":7, "kind":"node", "ability":nodes.partner_mastery}]})
	if not r.get("picks", []).is_empty() or bool(r.get("rank_retraining", false)):
		var side := "jedi" if Progression.is_jedi(r) else "soldier"
		var specs: Dictionary = Classes.legacy_tree(str(r.cls)).get("specs", {})
		var catalog := Classes.ability_catalog()
		for rank in range(1, Classes.ranks(side).size() + 1):
			var entries: Array = []
			for entry in tree._rank_entries(r, rank, specs):
				entries.append({"id":str(entry.id), "rank":rank, "kind":"rank", "ability":catalog.get(str(entry.id), {})})
			# Some retained ranks offer more than three powers. Keep every choice reachable.
			for start in range(0, entries.size(), 3):
				pages.append({"title":"RANK %d · VETERAN CHOICES" % rank, "entries":entries.slice(start, start + 3)})
	pages.append({"title":"TRAINING · RESPEC", "entries":[{"id":"respec", "rank":0, "kind":"respec", "ability":{"name":"Respec upgrades", "description":"Refund all S2 training points. Veteran powers are retained. Free through rank 3; later ranks cost 30 Cr and advance one campaign day. Between missions only."}}]})

func change_page(direction: int) -> void:
	page_index = posmod(page_index + direction, pages.size())
	tree._set_pending()
	_show_page()

func _show_page() -> void:
	var saved_pages: Dictionary = tree.host.get_meta("w52_skill_pages", {})
	saved_pages[tree.soldier_id] = page_index; tree.host.set_meta("w52_skill_pages", saved_pages)
	S.clear(grid); display_cards.clear(); card_entries.clear()
	var r: Dictionary = tree.host.flow.session().soldier(tree.soldier_id)
	page_label.text = "%s\n%d / %d · %d training points" % [pages[page_index].title, page_index + 1, pages.size(), Progression.training_points(r)]
	for entry in pages[page_index].entries:
		var card := _make_card(entry, r); grid.add_child(card)
		display_cards[str(entry.id)] = card
		card_entries.append({"entry":entry, "card":card})
	if not pages[page_index].entries.is_empty():
		# Selecting a rank page previews its first action; spending still requires CONFIRM.
		var selected: Dictionary = pages[page_index].entries[0]
		var saved: Dictionary = tree.host.get_meta("w52_skill_selection", {})
		for entry in pages[page_index].entries:
			if str(entry.id) == str(saved.get(tree.soldier_id, "")): selected = entry
		select(selected, false)
	_layout.call_deferred()

func _make_card(entry: Dictionary, r: Dictionary) -> Button:
	var card := button("", select.bind(entry))
	card.name = "Skill_" + str(entry.id); card.custom_minimum_size.y = 44 if entry.kind == "starter" else 64
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.tooltip_text = str(entry.ability.get("name", entry.id))
	var icon := TextureRect.new(); icon.name = "SkillIcon"
	icon.texture = S.icon(tree._icon(entry.ability)); icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE; card.add_child(icon)
	icon.position = Vector2(5, 5); icon.size = Vector2(17, 17)
	var title := label(str(entry.ability.get("name", entry.id)), S.GOLD)
	title.name = "AbilityName"; card.add_child(title)
	var effect := label(short_effect(entry), S.TEXT)
	effect.name = "Effect"; effect.autowrap_mode = TextServer.AUTOWRAP_OFF; card.add_child(effect)
	card.set_meta("effect_label", effect)
	card.set_meta("entry", entry)
	var arrange := func() -> void:
		title.position = Vector2(24, 2); title.size = Vector2(maxf(0, card.size.x - 28), 17 if entry.kind == "starter" else 34)
		effect.position = Vector2(5, 23 if entry.kind == "starter" else 43); effect.size = Vector2(maxf(0, card.size.x - 10), 17)
	card.resized.connect(arrange)
	title.minimum_size_changed.connect(arrange.call_deferred)
	effect.minimum_size_changed.connect(arrange.call_deferred)
	arrange.call_deferred()
	var locked: bool = entry.kind == "node" and int(entry.rank) > int(r.rank)
	if entry.kind == "rank": locked = int(entry.rank) > Progression.skill_rank(r)
	card.set_meta("rank_locked", locked)
	card.set_meta("learned", str(entry.id) in r.get("s2_nodes", []) or str(entry.id) in r.get("picks", []))
	return card

func short_effect(entry: Dictionary) -> String:
	if SHORT_EFFECTS.has(str(entry.id)): return SHORT_EFFECTS[str(entry.id)]
	if entry.kind == "respec": return "Refund training points"
	var effect: String = tree._effect_line(entry.ability)
	var metric: String = tree._main_number(entry.ability)
	var full := metric + " " + effect
	return full if full.length() <= 24 else effect.left(24)

func select(entry: Dictionary, pending: bool = true) -> void:
	inspected = entry
	var saved: Dictionary = tree.host.get_meta("w52_skill_selection", {})
	saved[tree.soldier_id] = str(entry.id); tree.host.set_meta("w52_skill_selection", saved)
	if entry.kind == "node": tree._preview(int(entry.rank), str(entry.id))
	elif entry.kind == "rank": tree._preview_rank(int(entry.rank), str(entry.id))
	elif entry.kind == "respec" and pending: tree._preview_respec()
	else: tree._set_pending()
	if not pending: tree._set_pending()
	refresh_detail()

func refresh_detail() -> void:
	if inspected.is_empty(): return
	var r: Dictionary = tree.host.flow.session().soldier(tree.soldier_id)
	var entry := inspected
	var ability: Dictionary = entry.ability
	detail_title.text = str(ability.get("name", entry.id))
	description.text = str(ability.get("description", ability.get("desc", tree._effect_line(ability))))
	if ability.has("details") and not str(ability.details).is_empty(): description.text += " " + str(ability.details)
	if entry.kind == "node":
		cost.text = "1 training point · passive · no AP or cooldown"
		var reason := Progression.can_learn(r, str(entry.id))
		status.text = "Unlocked · CONFIRM to learn" if reason == "" else "Owned" if reason == "Learned" else "Locked · " + reason
		if ability.has("requires"):
			status.text += " · Requires " + str(Progression.nodes()[str(ability.requires)].name)
	elif entry.kind == "respec":
		cost.text = "FREE" if int(r.rank) <= 3 else "30 Cr · 1 campaign day"
		status.text = Progression.respec_blocker(r, tree.host.flow.session())
		if status.text == "": status.text = "CONFIRM to refund %d training points" % r.s2_nodes.size()
	else:
		var limit := "%d turn cooldown" % int(ability.get("cooldown", 0))
		if int(ability.get("charges_per_mission", 0)) > 0: limit = "%d charges / mission" % int(ability.charges_per_mission)
		if bool(ability.get("once_turn", false)): limit = "Once per turn"
		cost.text = "%d AP · %d Focus · %s" % [int(ability.get("ap", ability.get("cost", 1))), int(ability.get("focus", 0)), limit]
		status.text = "Automatic class action · available every mission" if entry.kind == "starter" else "Rank %d · choose earlier ranks first" % int(entry.rank)
		if entry.kind == "rank" and str(entry.id) in r.get("picks", []): status.text = "Owned · Rank %d" % int(entry.rank)
		elif entry.kind == "rank" and int(entry.rank) > int(r.rank): status.text = "Locked · reach Rank %d" % int(entry.rank)
		elif entry.kind == "rank" and tree.has_pending(): status.text = "Available · CONFIRM rank choice"
	for item in card_entries:
		var current := str(item.entry.id) == str(entry.id)
		var locked: bool = item.card.get_meta("rank_locked", false)
		# Dim the plate, not its text: the label contrast stays above WCAG AA.
		var background := Color("0c1418") if locked else Color("172a31")
		item.card.modulate = Color.WHITE
		var edge: Color = S.GOLD if current else S.GREEN if bool(item.card.get_meta("learned", false)) else S.EDGE
		item.card.add_theme_stylebox_override("normal", S.box(background, edge, 3))
		item.card.add_theme_stylebox_override("hover", S.box(Color("243e47"), S.CYAN, 3))
	_layout.call_deferred()

func _layout() -> void:
	if toolbar == null: return
	toolbar.position = Vector2.ZERO; toolbar.size = Vector2(size.x, 44)
	var starter_page: bool = not inspected.is_empty() and inspected.kind == "starter"
	var row_height := 44.0 if starter_page else 64.0
	var detail_top := 50.0 + row_height
	grid.position = Vector2(0, 46); grid.size = Vector2(size.x, row_height)
	detail_panel.position = Vector2(0, detail_top); detail_panel.size = Vector2(size.x, maxf(0, size.y - detail_top))
	var inner_width := maxf(0, detail_panel.size.x - 12)
	detail_title.position = Vector2(6, 2); detail_title.size = Vector2(inner_width, 17)
	description.position = Vector2(6, 21)
	description.size = Vector2(inner_width, maxf(0, detail_panel.size.y - (42 if starter_page else 59)))
	cost.position = Vector2(6, detail_panel.size.y - (19 if starter_page else 36)); cost.size = Vector2(inner_width, 18)
	status.visible = not starter_page
	status.position = Vector2(6, detail_panel.size.y - 19); status.size = Vector2(inner_width, 18)
