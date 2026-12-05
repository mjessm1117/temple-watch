extends RefCounted
## Logical-pixel layout. Focused soldiers use one fixed workspace on every tab.
const S = preload("res://scripts/campaign/loadout_style.gd")
const Phone = preload("res://scripts/phone_layout.gd")

static func geometry(view: Vector2, safe: Vector4, from_temple: bool = false) -> Dictionary:
	var bounds := Rect2(Vector2(safe.x, safe.y), view - Vector2(safe.x + safe.z, safe.y + safe.w))
	var portrait := view.x < 500
	var content := bounds.grow(-8)
	var footer := Rect2(Vector2(content.position.x, bounds.end.y - 56), Vector2(content.size.x, 52))
	var body_height := footer.position.y - content.position.y - 8
	var left := floorf((content.size.x - 16) * 0.28)
	var middle := floorf((content.size.x - 16) * 0.32)
	var right := content.size.x - left - middle - 16
	var stage := Rect2(Vector2(content.position.x + left + 8, content.position.y), Vector2(middle, body_height))
	var drawer := Rect2(Vector2(stage.end.x + 8, content.position.y), Vector2(right, body_height))
	var inventory := Rect2(content.position, Vector2(left, body_height))
	if portrait:
		stage = Rect2(Vector2(content.position.x, content.position.y + 60), Vector2(content.size.x, ceilf(bounds.size.y * 0.45) if from_temple else floorf(bounds.size.y * 0.28)))
		drawer = Rect2(content.position, Vector2(content.size.x, body_height))
		inventory = Rect2(Vector2(content.position.x, stage.end.y + 108), Vector2(content.size.x, footer.position.y - stage.end.y - 116))
	return {"bounds":bounds, "footer":footer, "stage":stage, "drawer":drawer, "inventory":inventory}

static func place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size

static func layout(h) -> void:
	if not is_instance_valid(h.header): return
	if h.focus_index >= 0:
		preload("res://scripts/campaign/loadout_soldier_frame.gd").place_host(h)
		return
	var compact := S.phone()
	var bucket := "portrait" if h.size.x < 500 else "landscape" if compact else "desktop"
	if compact and not S.scrolling_inventory(): bucket = "compact_armory"
	if h.focus_index >= 0 and h.layout_bucket != "" and bucket != h.layout_bucket:
		h.layout_bucket = bucket
		h._build_drawer()
	h.layout_bucket = bucket
	h.layout_safe = Phone.safe_margins(h.size)
	if compact != h.compact_layout:
		h.compact_layout = compact; h._draw_cards()
	for card in h.cards.values():
		var identity: Control = card.get_node_or_null("RosterContent/RosterIdentity")
		if identity != null: identity.visible = compact and h.size.x < 500 and h.focus_index < 0
	if not compact:
		desktop(h)
		return
	if h.focus_index >= 0 and not S.scrolling_inventory():
		compact_armory(h)
		return
	var rects := geometry(h.size, h.layout_safe, h.from_temple)
	var safe: Rect2 = rects.bounds
	var portrait: bool = h.size.x < 500
	var focused: bool = h.focus_index >= 0
	h.header.visible = not focused
	place(h.header, Rect2(safe.position + Vector2(8, 4), Vector2(safe.size.x - 16, 36)))
	h.footer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	place(h.footer, rects.footer)
	place(h.footer_bg, Rect2(Vector2(0, rects.footer.position.y - 4), Vector2(h.size.x, h.size.y - rects.footer.position.y + 4)))
	h.footer.visible = true
	h.counter.visible = not focused and not portrait
	h.notice.visible = not focused and h.hint_first_visit
	place(h.notice, Rect2(safe.position + Vector2(8, 42), Vector2(safe.size.x - 16, 20)))
	h.back_button.text = "DONE" if h.from_temple else "BACK"
	h.deploy.text = "CONFIRM" if focused else "DEPLOY"
	h.deploy.visible = not h.from_temple
	h.deploy.custom_minimum_size = Vector2(116, 52)
	if focused: h.deploy.disabled = false
	h.skill_confirm.visible = focused and (h.armory_skills or h.from_temple)
	if not h.armory_skills: h.skill_confirm.disabled = false
	if h.skill_confirm.visible: h.deploy.hide()
	place(h.skill_confirm, Rect2(Vector2(rects.footer.end.x - 116, rects.footer.position.y), Vector2(116, 52)))
	h.skill_confirm.z_index = 12
	h.swap_button.visible = focused
	place(h.swap_button, Rect2(Vector2(rects.footer.position.x + 80, rects.footer.position.y), Vector2(72, 52)))
	h.swap_button.z_index = 12
	h.drawer.color = Color.TRANSPARENT
	h.card_scroll.visible = not focused
	if is_instance_valid(h.inventory_scroll): h.inventory_scroll.visible = focused
	h.card_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.lineup_previous.visible = not focused
	h.lineup_next.visible = not focused
	h.stage_container.custom_minimum_size.y = 0
	if focused:
		place(h.stage_container, rects.stage)
		place(h.drawer, rects.drawer)
		if is_instance_valid(h.inventory_scroll):
			var inventory: Rect2 = rects.inventory
			# TEAM and SKILL use the full workspace below tabs; the hero stays in place for GEAR.
			if h.armory_skills or h.drawer_tab != "arsenal":
				if not portrait:
					inventory = Rect2(Vector2(safe.position.x + 8, safe.position.y + 112), Vector2(safe.size.x - 16, rects.footer.position.y - safe.position.y - 120))
					h.stage_container.hide()
			place(h.inventory_scroll, inventory)
		if not h.armory_skills and h.drawer_tab == "arsenal": h.stage_container.show()
		h.stage.camera.keep_aspect = Camera3D.KEEP_HEIGHT
		h.stage.camera.fov = 30
		drawer_children(h)
	else:
		h.stage_container.show()
		var plate_height := 152 if portrait else 104 if h.selected.size() >= 6 else 86
		var plate_y: float = rects.footer.position.y - plate_height - 8
		var band_top: float = safe.position.y + (64 if h.hint_first_visit else 44)
		place(h.stage_container, Rect2(Vector2(safe.position.x + (8 if portrait else 60), band_top), Vector2(safe.size.x - (16 if portrait else 120), plate_y - band_top - 8)))
		place(h.card_scroll, Rect2(Vector2(safe.position.x + 60, plate_y), Vector2(safe.size.x - 120, plate_height)))
		place(h.lineup_previous, Rect2(Vector2(safe.position.x + 4, plate_y + 16), Vector2(52, 52)))
		place(h.lineup_next, Rect2(Vector2(safe.end.x - 56, plate_y + 16), Vector2(52, 52)))
		h.card_row.add_theme_constant_override("separation", 8)
		var width: float = h.card_scroll.size.x if portrait else floorf((h.card_scroll.size.x - 8 * (h.selected.size() - 1)) / maxf(1, h.selected.size()))
		for card in h.cards.values(): card.custom_minimum_size = Vector2(width, plate_height)
		h.card_row.reset_size()
		h.card_scroll.scroll_horizontal = int(h.lineup_index * (width + 8)) if portrait else 0
		h.stage.focus_slot(h.lineup_index if portrait else -1)
		h.stage.camera.keep_aspect = Camera3D.KEEP_HEIGHT
		if not portrait: h.stage.highlight(h.lineup_index)
	if h.review_bar.visible:
		h.swap_button.hide(); h.deploy.hide(); h.skill_confirm.hide()
		place(h.review_bar, Rect2(Vector2(rects.footer.position.x + 80, rects.footer.position.y - 4), Vector2(rects.footer.size.x - 80, 60)))

static func compact_armory(h) -> void:
	# A compact mouse inspector keeps gear comparisons and the squad carousel
	# together. The touch inventory has its own three-column/portrait workspace.
	var safe: Rect2 = Phone.safe_rect(h.size)
	var footer := Rect2(Vector2(safe.position.x + 8, safe.end.y - 60), Vector2(safe.size.x - 16, 52))
	var stage_width := clampf(safe.size.x * 0.23, 130, 250)
	h.header.hide(); h.notice.hide(); h.counter.hide()
	h.lineup_previous.hide(); h.lineup_next.hide(); h.swap_button.hide()
	h.footer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	place(h.footer, footer)
	h.footer.show()
	place(h.footer_bg, Rect2(Vector2(0, footer.position.y - 4), Vector2(h.size.x, h.size.y - footer.position.y + 4)))
	h.deploy.visible = not h.from_temple
	h.deploy.text = "DEPLOY"
	h.skill_confirm.visible = h.armory_skills
	place(h.skill_confirm, Rect2(Vector2(footer.position.x + 80, footer.position.y), Vector2(116, 52)))
	h.stage_container.show()
	h.stage_container.custom_minimum_size.y = 0
	place(h.stage_container, Rect2(safe.position + Vector2(0, 4), Vector2(stage_width, maxf(160, safe.size.y - 160))))
	h.stage.camera.keep_aspect = Camera3D.KEEP_HEIGHT
	h.stage.camera.fov = 30
	h.card_scroll.show()
	h.card_scroll.process_mode = Node.PROCESS_MODE_INHERIT
	h.card_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	place(h.card_scroll, Rect2(Vector2(safe.position.x + 6, footer.position.y - 90), Vector2(stage_width - 6, 86)))
	h.card_row.add_theme_constant_override("separation", 8)
	for card in h.cards.values(): card.custom_minimum_size = Vector2(120, 86)
	h.card_row.reset_size()
	h.drawer.color = S.PANEL
	h.drawer.clip_contents = true
	place(h.drawer, Rect2(safe.position + Vector2(stage_width + 6, 4), Vector2(safe.size.x - stage_width - 12, footer.position.y - safe.position.y - 8)))
	drawer_children(h)
	if h.review_bar.visible:
		h.deploy.hide(); h.skill_confirm.hide()
		place(h.review_bar, Rect2(Vector2(footer.position.x + 80, footer.position.y - 4), Vector2(footer.size.x - 80, 60)))

static func drawer_children(h) -> void:
	if not is_instance_valid(h.drawer_content) or h.drawer_content.get_parent() != h.drawer: return
	if S.scrolling_inventory():
		if not is_instance_valid(h.soldier_info) or h.soldier_info.get_parent() != h.drawer_content: return
		place(h.drawer_content, Rect2(Vector2.ZERO, h.drawer.size))
		var portrait: bool = h.size.x < 500
		var width: float = h.drawer.size.x
		h.soldier_info.custom_minimum_size.y = 60 if portrait else 52
		place(h.soldier_info, Rect2(0, 0, width, 60 if portrait else 52))
		var stats_top: float = h.stage_container.position.y + h.stage_container.size.y - h.drawer.position.y + 4 if portrait else 52
		place(h.drawer_content.get_node("SoldierStats"), Rect2(0, stats_top, width, 44 if portrait else 40))
		place(h.soldier_tabs, Rect2(0, stats_top + (52 if portrait else 44), width, 52))
		if not portrait and (h.armory_skills or h.drawer_tab != "arsenal"):
			place(h.soldier_tabs, Rect2(Vector2(h.layout_safe.x + 8 - h.drawer.position.x, 0), Vector2(h.drawer.position.x - h.layout_safe.x - 16, 52)))
			h.drawer.clip_contents = false
		else: h.drawer.clip_contents = true
		if is_instance_valid(h.item_detail):
			h.item_detail.visible = not portrait and not h.armory_skills and h.drawer_tab == "arsenal"
			place(h.item_detail, Rect2(0, 152, width, maxf(0, h.drawer.size.y - 152)))
		return
	h.drawer_content.position = Vector2(12, 12)
	h.drawer_content.size = h.drawer.size - Vector2(24, 24)
	var top := 0.0
	for child in h.drawer_content.get_children():
		child.position = Vector2(0, top)
		if child is ScrollContainer:
			child.size = Vector2(h.drawer_content.size.x, maxf(44, h.drawer_content.size.y - top - (56 if h.review_bar.visible else 0)))
		else:
			var height := 28.0 if child.name == "SelectedSoldier" else 44.0
			if S.phone(): height = maxf(height, child.get_combined_minimum_size().y)
			child.size = Vector2(h.drawer_content.size.x, height)
			top += height + (8 if S.phone() and child is HBoxContainer else 2)

static func footer_rect(h, margin: float, top: float, bottom: float) -> void:
	h.footer.anchor_left = 0.0; h.footer.anchor_right = 1.0
	h.footer.anchor_top = 1.0; h.footer.anchor_bottom = 1.0
	h.footer.offset_left = margin; h.footer.offset_right = -margin
	h.footer.offset_top = top; h.footer.offset_bottom = bottom

static func desktop(h) -> void:
	h.lineup_previous.hide(); h.lineup_next.hide()
	h.drawer.color = S.PANEL
	h.drawer.clip_contents = true
	h.deploy.visible = not h.from_temple
	h.deploy.text = "DEPLOY"
	h.stage_container.show()
	h.card_row.add_theme_constant_override("separation", 6)
	h.header.visible = true
	h.counter.visible = true
	h.card_scroll.modulate.a = 1.0
	h.card_scroll.process_mode = Node.PROCESS_MODE_INHERIT
	h.header.position = Vector2(24, 16); h.header.size = Vector2(h.size.x - 48, 100)
	h._footer_rect(24, -80, -12)
	h.footer.visible = true
	h.swap_button.visible = h.focus_index >= 0
	h.swap_button.position = Vector2(24, 132); h.swap_button.size = Vector2(92, 44)
	h.skill_confirm.visible = h.focus_index >= 0 and h.armory_skills
	h.skill_confirm.position = Vector2(24, 182); h.skill_confirm.size = Vector2(110, 44)
	h.footer_bg.position = Vector2(0, h.size.y - 84); h.footer_bg.size = Vector2(h.size.x, 84)
	var stage_width: float = 480.0 if h.focus_index >= 0 else h.size.x
	h.stage_container.position = Vector2(0, 120)
	h.stage_container.custom_minimum_size.y = 0
	h.stage_container.size = Vector2(stage_width, maxf(160, h.size.y - 310))
	h.stage_container.custom_minimum_size.y = maxf(160, h.size.y - 310)
	h.card_scroll.visible = true
	h.card_scroll.position = Vector2(24, h.size.y - 180)
	h.card_scroll.size = Vector2(h.size.x - 48, 94)
	h.drawer.position = Vector2(492, 128)
	h.drawer.size = Vector2(h.size.x - 516, h.size.y - 312)
	if h.review_bar.visible:
		h.review_bar.position = Vector2(h.drawer.position.x, h.drawer.position.y + h.drawer.size.y - 52)
		h.review_bar.size = Vector2(h.drawer.size.x, 52)
	h.card_row.reset_size(); h.card_row.size.x = h.size.x - 48
	h._layout_drawer_children()
