extends VBoxContainer
const S = preload("res://scripts/campaign/loadout_style.gd")
const UI = preload("res://scripts/campaign/ui.gd")
const Gear = preload("res://scripts/campaign/gear.gd")
const Data = preload("res://scripts/campaign/data.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const Base = preload("res://scripts/campaign/strat_base.gd")
const Preview = preload("res://scripts/campaign/armory12_preview.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Preview15 = preload("res://scripts/campaign/armory15_preview.gd")
const Art16 = preload("res://scripts/campaign/armory16_art.gd")
const SkillTree = preload("res://scripts/campaign/loadout_skill_tree.gd")
const Details = preload("res://scripts/campaign/loadout_details.gd")
const Fixed = preload("res://scripts/campaign/loadout_fixed_arsenal.gd")
var fixed_panel: Control
var host: Control
var soldier_id := ""
var offers: Array[Dictionary] = []
var offer_cards: Array[Dictionary] = []
var active_slot := ""
var picker: VBoxContainer
var slot_row: GridContainer
var slot_prompt: Label
var preview_card: PanelContainer
var hangar_sign: Label
var feature_row: BoxContainer
var skill_view := false
var jedi_actor := false
var actor_color := "#62b3ff"
var secondary_open := false
var secondary_button: Button
var review_rows: Array[Control] = []
var kit_bar: HBoxContainer
var previewing_model := false

func setup(owner_screen: Control, id: String) -> void:
	host = owner_screen; soldier_id = id; active_slot = host.armory_slot
	if active_slot == "" and host.from_temple: active_slot = "weapon"; host.armory_slot = active_slot
	add_theme_constant_override("separation", 7)
	var c = host.flow.session(); var r: Dictionary = c.soldier(id)
	var jedi := Progression.is_jedi(r)
	jedi_actor = jedi; actor_color = str(r.get("col", actor_color))
	var scrolling_inventory := S.scrolling_inventory()
	feature_row = VBoxContainer.new() if scrolling_inventory or host.size.x < 600 else HBoxContainer.new()
	feature_row.add_theme_constant_override("separation", 6); add_child(feature_row)
	slot_row = GridContainer.new()
	slot_row.columns = 1 if scrolling_inventory else 2 if host.size.x < 500 else 3 if host.size.x < 720 else 4
	slot_row.size_flags_horizontal = SIZE_EXPAND_FILL
	slot_row.add_theme_constant_override("h_separation", 8 if S.phone() else 5)
	slot_row.add_theme_constant_override("v_separation", 8 if S.phone() else 4)
	feature_row.add_child(slot_row)
	_build_slots(r, jedi)
	kit_bar = HBoxContainer.new(); kit_bar.name = "BasicKit"; kit_bar.add_theme_constant_override("separation", 12)
	add_child(kit_bar)
	for line in Details.kit_lines(r):
		var label := UI.label(line, 14, S.GOLD if not line.begins_with("Utility") else S.CYAN)
		label.name = "Kit_" + str(kit_bar.get_child_count()); label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.clip_text = true; label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		kit_bar.add_child(label)
	kit_bar.visible = not S.phone()
	secondary_button = S.button("MORE SLOTS +", _toggle_secondary)
	secondary_button.name = "SecondarySlots"; secondary_button.custom_minimum_size.y = 44
	secondary_button.add_theme_color_override("font_disabled_color", Color("e5eff1"))
	add_child(secondary_button)
	secondary_button.visible = S.phone() and not scrolling_inventory
	_apply_secondary()
	_update_preview()
	hangar_sign = UI.label("HANGAR 07", 14, S.CYAN)
	hangar_sign.add_theme_color_override("font_shadow_color", Color("00131b"))
	hangar_sign.add_theme_constant_override("shadow_offset_x", 1)
	hangar_sign.add_theme_constant_override("shadow_offset_y", 2)
	hangar_sign.position = Vector2(10 if S.phone() else host.size.x - 676, 8)
	hangar_sign.size = Vector2(148, 24)
	hangar_sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.stage_container.add_child(hangar_sign)
	picker = S.column(6); add_child(picker)
	slot_prompt = UI.label("SELECT A GEAR SLOT TO COMPARE EQUIPMENT", 14, S.CYAN); picker.add_child(slot_prompt)
	var color_row := HFlowContainer.new(); picker.add_child(color_row)
	for color in (Data.get_table("gear", "CRYSTALS").values() if jedi else ["#e0bd78", "#d9a05b", "#9fc6d6", "#c9d27a", "#d6a3a3"]):
		var b := S.button("●", host.change_gear.bind("color", "", color)); b.modulate = Color(color); b.custom_minimum_size = Vector2(48, 44)
		b.tooltip_text = "Crystal color" if jedi else "Armor accent"; color_row.add_child(b); host.wire_button(b)
	offer_cards.append({"slot":"color", "node":color_row})
	var pool: Array = Data.get_table("gear", "SABERS" if jedi else "WEAPONS")
	var tier := int(r.gear.saber if jedi else r.gear.w)
	section("SABER" if jedi else "WEAPON")
	var base_kind := "s" if jedi else "w"
	var base_lv := int(r.gear.mk.get(base_kind, 1))
	if base_lv < 3:
		var base_res: String = Data.get_table("gear", "MK_RES")[base_kind][base_lv - 1]
		var base_cost := Gear.price(c, int(Data.get_table("gear", "MK_COST")[base_lv]))
		var base_reason := "Powered Forge required" if not Base.operational(c.state, "forge") else lock_reason(c, {"res":base_res}, base_cost)
		offer("base_mark", base_kind, "", "Forge to Mk " + ["I", "II", "III"][base_lv], base_reason, base_cost, 0, Gear.preview(c, id, "base_mark", base_kind))
	if tier + 1 < pool.size():
		var item: Dictionary = pool[tier + 1]
		var kyber := maxi(1, int(item.get("kyber", 0)) - (1 if c.state.staff.has("forge") else 0) - (1 if c.researched("kyberLore") else 0)) if jedi else 0
		var cost := int(item.cost) if jedi else Gear.price(c, int(item.cost))
		var action := "saber" if jedi else "weapon"
		offer(action, "", "", "Craft " + str(item.n), lock_reason(c, item, cost, kyber), cost, kyber, Gear.preview(c, id, action))
	section("ARMOR")
	var armor_keys: Array = Data.get_table("gear", "ARMOR").keys()
	if str(r.gear.armor) in armor_keys:
		armor_keys.erase(str(r.gear.armor))
		armor_keys.push_front(str(r.gear.armor))
	for key in armor_keys:
		var item: Dictionary = Data.get_table("gear", "ARMOR")[key]
		if item.get("who", "any") not in ["any", "jedi" if jedi else "troop"]: continue
		var cost := Gear.price(c, int(item.get("cost", 0)))
		offer("armor", "", key, str(item.n), "Equipped" if r.gear.armor == key else lock_reason(c, item, cost), cost, 0, Gear.preview(c, id, "armor", "", str(key)))
	if Data.get_table("gear", "ARMOR").get(str(r.gear.armor), {}).has("mk"):
		var armor_lv := int(r.gear.mk.get("armor:" + str(r.gear.armor), 1))
		if armor_lv < 3:
			var armor_res: String = Data.get_table("gear", "MK_RES").a[armor_lv - 1]
			var armor_cost := Gear.price(c, int(Data.get_table("gear", "MK_COST")[armor_lv]))
			var armor_reason := "Powered Forge required" if not Base.operational(c.state, "forge") else lock_reason(c, {"res":armor_res}, armor_cost)
			offer("armor_mark", "", "", "Forge armor to Mk " + ["I", "II", "III"][armor_lv], armor_reason, armor_cost, 0, Gear.preview(c, id, "armor_mark"))
	section("UTILITY")
	for key in Data.get_table("gear", "UTIL"):
		var item: Dictionary = Data.get_table("gear", "UTIL")[key]; var cost := Gear.price(c, int(item.get("cost", 0)))
		offer("utility", "", key, str(item.n), "Equipped" if r.gear.get("util", "none") == key else lock_reason(c, item, cost), cost, 0, str(item.get("desc", "")))
	if jedi:
		section("SABER FORM")
		for key in Data.get_table("gear", "FORMS"):
			var item: Dictionary = Data.get_table("gear", "FORMS")[key]
			var form_reason := Gear.form_lock_reason(c, r, key)
			var reason := form_reason if form_reason == "Knight rank 3 required" else lock_reason(c, item, 0)
			offer("form", "", key, str(item.n), "Equipped" if r.gear.get("form", "shiiCho") == key else reason, 0, 0, str(item.get("desc", "")))
	for kind in (["s", "a"] if jedi else ["w", "a"]):
		var installed: Array = r.gear.get(Gear.MOD_KEY[kind], [])
		var slots := Gear.slots(r, kind)
		section("%s MODULES · %d/%d" % [{"w":"WEAPON", "s":"SABER", "a":"ARMOR"}[kind], installed.size(), slots])
		for key in Data.get_table("gear", Gear.POOL_KEY[kind]):
			var item: Dictionary = Data.get_table("gear", Gear.POOL_KEY[kind])[key]
			if item.get("who", "any") not in ["any", "jedi" if jedi else "troop"]: continue
			if key in installed:
				var lv := int(r.gear.mk.get(kind + "." + key, 1))
				offer("remove", kind, key, "%s · Mk %s · remove" % [item.n, ["I", "II", "III"][lv - 1]], "", 0, 0, "Remove module; no refund.")
				if lv < 3:
					var res: String = Data.get_table("gear", "MK_RES")[kind][lv - 1]
					var cost := Gear.price(c, int(Data.get_table("gear", "MK_COST")[lv]))
					offer("upgrade", kind, key, "Upgrade to Mk " + ["I", "II", "III"][lv], lock_reason(c, {"res":res}, cost), cost, 0, Gear.preview(c, id, "upgrade", kind, str(key)))
			else:
				var cost := Gear.price(c, int(item.cost))
				var reason := lock_reason(c, item, cost)
				if slots <= installed.size(): reason = "No free slots"
				offer("fit", kind, key, str(item.n), reason, cost, 0, str(item.get("tip", "")))

	var evolution: Dictionary = Data.get_table("gear", "EVO").get(str(r.cls), {})
	if not evolution.is_empty():
		section("EVOLUTION")
		var reason := "Evolved" if r.get("evo", false) else lock_reason(c, {"res":"mastery" if jedi else "eliteProgram"}, int(Data.get_table("gear", "EVO_COST").credits))
		if not r.get("evo", false) and int(r.rank) < int(Data.get_table("gear", "EVO_RANK")): reason = "Rank %d required" % int(Data.get_table("gear", "EVO_RANK"))
		if not r.get("evo", false) and int(c.state.res.intel) < int(Data.get_table("gear", "EVO_COST").intel): reason = "Requires %d Intel" % int(Data.get_table("gear", "EVO_COST").intel)
		offer("evolve", "", "", str(evolution.n), reason, int(Data.get_table("gear", "EVO_COST").credits), 0, str(evolution.get("desc", "")))
	_filter()
	if host.has_meta("w52_fixed_frame"): Fixed.attach(self)

func _toggle_secondary() -> void:
	secondary_open = not secondary_open
	_apply_secondary()

func _apply_secondary() -> void:
	if slot_row == null: return
	var collapse_secondary := S.phone() and not S.scrolling_inventory() and not secondary_open
	for slot in slot_row.get_children():
		if slot is Control: slot.visible = not collapse_secondary or slot.name in ["Slot_weapon", "Slot_armor", "Slot_utility"]

func _build_slots(r: Dictionary, jedi: bool) -> void:
	var primary := "SABER" if jedi else "WEAPON"
	var base_kind := "s" if jedi else "w"
	var pool: Array = Data.get_table("gear", "SABERS" if jedi else "WEAPONS")
	var tier := int(r.gear.saber if jedi else r.gear.w)
	_slot("weapon", primary, str(pool[tier].n), int(r.gear.mk.get(base_kind, 1)), "strike" if jedi else "shoot")
	var armor: Dictionary = Data.get_table("gear", "ARMOR").get(str(r.gear.armor), {})
	_slot("armor", "ARMOR", str(armor.get("n", "Empty")), int(r.gear.mk.get("armor:" + str(r.gear.armor), 1)), "armor_jedi" if jedi else "armor_troop")
	var utility: Dictionary = Details.basic_kit(r).get("utility", {})
	_slot("utility", "UTILITY", Details.kit_lines(r)[-1] if utility.is_empty() else str(utility.label), 1, "utility_empty" if utility.is_empty() else "st_hp")
	if S.scrolling_inventory():
		var kit_lines := Details.kit_lines(r)
		var basics: Array = Details.basic_kit(r).get("basic", [])
		for i in basics.size():
			_phone_slot("basic_" + str(basics[i].id), "BASIC GEAR", kit_lines[i], 1, "st_hp" if basics[i].id == "medpac" else "grenade")
		if jedi:
			var backup: Array = Data.get_table("gear", "WEAPONS")
			_phone_slot("backup", "WEAPON · BACKUP", str(backup[int(r.gear.w)].n), int(r.gear.mk.get("w", 1)), "shoot")
		else: _phone_slot("saber", "SABER", "Not trained", 1, "strike")
	var mods: Array = r.gear.smods if jedi else r.gear.mods
	var mod_name := "Empty"
	var mod_mark := 1
	if not mods.is_empty():
		mod_name = str(Data.get_table("gear", Gear.POOL_KEY[base_kind]).get(str(mods[0]), {}).get("n", mods[0]))
		mod_mark = int(r.gear.mk.get(base_kind + "." + str(mods[0]), 1))
	_slot("base_mod", "SABER MOD" if jedi else "WEAPON MOD", mod_name, mod_mark, "kyber" if jedi else "st_power")
	var armor_mod_name := "Empty"
	var armor_mod_mark := 1
	if not r.gear.amods.is_empty():
		armor_mod_name = str(Data.get_table("gear", Gear.POOL_KEY.a).get(str(r.gear.amods[0]), {}).get("n", r.gear.amods[0]))
		armor_mod_mark = int(r.gear.mk.get("a." + str(r.gear.amods[0]), 1))
	_slot("armor_mod", "ARMOR MOD", armor_mod_name, armor_mod_mark, "st_armor")
	if jedi: _slot("form", "SABER FORM", str(Data.get_table("gear", "FORMS").get(str(r.gear.get("form", "shiiCho")), {}).get("n", "Shii-Cho")), 1, "strike")
	var color_name := "Accent"
	if jedi:
		color_name = "Kyber"
		for color_key in Data.get_table("gear", "CRYSTALS"):
			if str(Data.get_table("gear", "CRYSTALS")[color_key]) == str(r.get("col", "")):
				color_name = str(color_key).capitalize(); break
	_slot("color", "CRYSTAL" if jedi else "ACCENT", color_name, 1, "kyber" if jedi else "st_armor")
	_slot("evolution", "PATH", "Rank %d" % int(r.rank), 1, "st_will")

func _slot(key: String, title: String, value: String, mark: int, icon: String) -> void:
	if S.scrolling_inventory():
		_phone_slot(key, title, value, mark, icon)
		return
	var compact := S.phone()
	var portrait := compact and host.size.x < 500
	var b := S.button("", _select_slot.bind(key)); b.name = "Slot_" + key
	b.custom_minimum_size = Vector2(84 if compact else 116, 88 if portrait else 68)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.tooltip_text = value
	var art_key: String = str({"weapon":"saber" if icon == "strike" else "blaster", "armor":icon, "utility":"utility", "base_mod":"module", "armor_mod":"armor_mod", "form":"form", "color":"crystal", "evolution":"path"}.get(key, "module"))
	var glyph := TextureRect.new(); glyph.name = "GearArt"
	var source: Texture2D = _baked_icon(str(host.flow.session().soldier(soldier_id).cls).to_lower()) if key == "evolution" else _baked_icon("strike") if key == "form" else load("res://assets/loadout/icons13/saber.png") if key == "weapon" and jedi_actor else Art16.tile_for(key, jedi_actor, mark, actor_color, art_key)
	var cropped := AtlasTexture.new()
	cropped.atlas = source
	cropped.region = source.get_image().get_used_rect()
	glyph.texture = cropped
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; glyph.stretch_mode = TextureRect.STRETCH_SCALE
	var art_height := 40.0 if compact else 48.0
	var narrow_tile := compact and get_tree().root.size.x < 900 and key in ["weapon", "form"]
	var art_width := minf(art_height * cropped.region.size.x / cropped.region.size.y, 14.0 if narrow_tile else 24.0 if compact else 42.0)
	glyph.position = Vector2(2.0 if narrow_tile else 3.0 + ((30.0 if compact else 42.0) - art_width) * 0.5, 37 if portrait else 26 if compact else 10)
	glyph.size = Vector2(art_width, art_height)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(glyph)
	var short_title: String = {"SABER MOD":"SAB MOD", "WEAPON MOD":"WPN MOD", "ARMOR MOD":"ARMOR", "SABER FORM":"FORM"}.get(title, title) if compact else title
	var name_label := UI.label(short_title, 14 if compact else 10, S.CYAN)
	name_label.name = "SlotLabel"
	name_label.position = Vector2(4 if compact else 51, 4 if portrait else 2 if compact else 5)
	name_label.size = Vector2(76 if compact else 62, 23 if portrait else 19 if compact else 16)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.clip_text = true
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(name_label)
	var display_value := value.get_slice(" (", 0) if key == "form" else value
	display_value = display_value.trim_suffix(" saber").trim_suffix(" robes")
	var item_label := UI.label(display_value, 14)
	var item_left := 17 if narrow_tile else 31 if compact else 51
	item_label.name = "ItemName"; item_label.position = Vector2(item_left, 29 if portrait else 20 if compact else 24)
	item_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	item_label.clip_text = true
	item_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_label.size = Vector2(maxf(51, b.custom_minimum_size.x - item_left - 4), 23 if portrait else 19)
	var fit_item := func() -> void:
		item_label.size.x = maxf(51, b.size.x - item_left - 4)
		var full_width := ThemeDB.fallback_font.get_string_size(display_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		item_label.text = display_value if full_width <= item_label.size.x else display_value.get_slice(" ", 0)
	b.resized.connect(fit_item)
	fit_item.call()

	b.add_child(item_label)
	var tier := UI.label("Mk " + _mark(mark), 14, _tier_color(mark))
	tier.name = "Tier"; tier.position = Vector2(31 if compact else 51, 55 if portrait else 39 if compact else 45)
	if portrait: tier.size = Vector2(48, 22)
	tier.autowrap_mode = TextServer.AUTOWRAP_OFF
	tier.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(tier)
	for i in 3:
		var pip := ColorRect.new(); pip.name = "TierPip%d" % i
		pip.color = _tier_color(mark) if i < mark else Color("2b3d44")
		pip.position = Vector2((31 if compact else 51) + i * 14, 82 if portrait else 63 if compact else 61)
		pip.size = Vector2(10, 3); pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pip)
	slot_row.add_child(b); host.wire_button(b)

func _baked_icon(key: String) -> Texture2D:
	var image := S.icon(key).get_image()
	image.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)

func _tier_color(mark: int) -> Color:
	return S.GOLD if mark >= 3 else S.CYAN if mark == 2 else S.MUTED

func _mark(level: int) -> String:
	return ["I", "II", "III"][clampi(level - 1, 0, 2)]

func _select_slot(slot: String) -> void:
	_clear_reviews()
	active_slot = slot; host.armory_slot = slot; skill_view = false; _filter()
	if is_instance_valid(fixed_panel): return
	if S.scrolling_inventory():
		update_phone_detail()
		if host.size.x < 500 and not slot.begins_with("basic_") and slot not in ["saber", "backup"]: _show_slot_offers()
		return
	_update_preview()
	# One owner for the list position: the container's scroll value, set once per tap.
	if get_parent() is ScrollContainer:
		var scroll := get_parent() as ScrollContainer
		if not is_inside_tree() or is_queued_for_deletion(): return
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(scroll): return
		scroll.scroll_vertical = maxi(0, int(picker.position.y) - 20) if S.phone() else 0
		scroll.notification(Container.NOTIFICATION_SORT_CHILDREN)
		for entry in offers:
			if entry.slot != slot or not entry.card.visible: continue
			var deltas: Control = entry.card.find_child("Deltas", true, false)
			if deltas != null:
				scroll.ensure_control_visible(deltas)
				var overshoot := deltas.get_global_rect().end.y - scroll.get_global_rect().end.y + 4.0
				if overshoot > 0: scroll.scroll_vertical += ceili(overshoot)
				scroll.notification(Container.NOTIFICATION_SORT_CHILDREN)
				break

func _update_preview() -> void:
	if S.scrolling_inventory(): return
	if is_instance_valid(preview_card):
		preview_card.get_parent().remove_child(preview_card); preview_card.queue_free()
	var key := active_slot if active_slot != "" else "weapon"
	var tile := slot_row.get_node_or_null("Slot_" + key) as Button
	if tile == null: return
	var phone := S.phone()
	preview_card = Preview15.make(host.flow.session(), host.flow.session().soldier(soldier_id), tile, phone)
	feature_row.add_child(preview_card)
	if feature_row is HBoxContainer: feature_row.move_child(preview_card, 0)

func _exit_tree() -> void:
	if is_instance_valid(preview_card) and preview_card.get_parent() != self:
		preview_card.queue_free()
	if is_instance_valid(hangar_sign): hangar_sign.queue_free()

func _show_gear() -> void:
	host.armory_skills = false
	skill_view = false; feature_row.visible = true; kit_bar.visible = not S.phone()
	secondary_button.visible = S.phone() and not S.scrolling_inventory()
	_filter()
	if get_parent() is ScrollContainer: get_parent().scroll_vertical = 0

func _show_skills() -> void:
	host.armory_skills = true
	skill_view = true; feature_row.visible = false; kit_bar.visible = false; secondary_button.visible = false; _filter()
	if get_parent() is ScrollContainer: get_parent().scroll_vertical = 0

func _filter() -> void:
	if is_instance_valid(fixed_panel):
		Fixed.filter(self); return
	if is_instance_valid(slot_prompt): slot_prompt.visible = not skill_view and active_slot == ""
	for entry in offer_cards: entry.node.visible = not skill_view and entry.slot == active_slot
	if is_instance_valid(picker):
		for child in picker.get_children():
			if child.name == "SkillTree": child.visible = skill_view
	var existing := picker.get_node_or_null("SkillTree")
	if skill_view and existing == null: _build_skills()

func _build_skills() -> void:
	var tree := SkillTree.new(); picker.add_child(tree); tree.setup(host, soldier_id)

func _choose_skill(key: String) -> void:
	# Legacy direct action used by promotion tests; tree taps use preview then confirm.
	var r: Dictionary = host.flow.session().soldier(soldier_id)
	if Progression.choose(r, key):
		host.flow.save(); host._refresh(); host.arsenal._show_skills()

func section(title: String) -> void:
	# Slot tiles carry the section names; the picker shows one group at a time.
	pass

func lock_reason(c, item: Dictionary, cost: int, kyber: int = 0) -> String:
	if not c.researched(str(item.get("res", ""))):
		var research: Dictionary = Data.get_table("research", "RESEARCH").get(str(item.res), {})
		return "Research: " + str(research.get("n", item.res))
	var need: Array = item.get("need", [])
	if not need.is_empty() and int(c.state.wings.get(need[0], 0)) < int(need[1]): return "%s level %d required" % [str(need[0]).capitalize(), int(need[1])]
	if int(c.state.res.credits) < cost: return "Insufficient credits"
	if int(c.state.res.kyber) < kyber: return "Insufficient Kyber"
	return ""

func offer(action: String, kind: String, key: String, title: String, reason: String, cost: int, kyber: int = 0, tip: String = "") -> void:
	var slot := _offer_slot(action, kind)
	var compact := S.phone()
	var scrolling_inventory := S.scrolling_inventory()
	var equipped := reason == "Equipped"
	var card := S.panel(); card.add_theme_stylebox_override("panel", S.box(Color("14232a"), S.EDGE, 3 if compact else 5))
	picker.add_child(card); offer_cards.append({"slot":slot, "node":card})
	var column := S.column(2); card.add_child(column)
	var heading: BoxContainer = VBoxContainer.new() if scrolling_inventory else HBoxContainer.new(); heading.add_theme_constant_override("separation", 8 if scrolling_inventory else 5); column.add_child(heading)
	var icon := TextureRect.new(); icon.texture = Art16.tile_for(slot, jedi_actor, _offer_mark(action, kind, key), actor_color, {"weapon":"saber" if jedi_actor else "blaster", "armor":"armor", "utility":"utility", "base_mod":"module", "armor_mod":"armor_mod", "form":"form", "evolution":"path"}.get(slot, "module"))
	icon.custom_minimum_size = Vector2(42, 42); icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; heading.add_child(icon); icon.visible = not scrolling_inventory
	var info := S.column(0); info.size_flags_horizontal = SIZE_EXPAND_FILL; heading.add_child(info)
	var upgrade := action in ["upgrade", "base_mark", "armor_mark"]
	var mark := _offer_mark(action, kind, key)
	var item_name := title
	if upgrade: item_name = "Forge to Mk " + _mark(mark)
	if action == "utility" and key == "none": item_name = "Utility slot: empty"
	var name_label := UI.label(item_name, 14)
	name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if scrolling_inventory else TextServer.OVERRUN_TRIM_ELLIPSIS; info.add_child(name_label)
	var tier_label := UI.label(("OPTIONAL SLOT" if action == "utility" else "Mk " + _mark(mark)) + ("  ·  %d Cr" % cost if cost > 0 else "") + (" + %d Ky" % kyber if kyber > 0 else ""), 14, _tier_color(mark))
	info.add_child(tier_label)
	var callback: Callable = host.change_gear.bind(action, kind, key)
	var b := S.button("EQUIPPED" if equipped else "REVIEW", _review_offer.bind(card), reason == "")
	b.custom_minimum_size = Vector2(72 if compact else 86, 52 if compact else 44)
	b.tooltip_text = tip; heading.add_child(b); host.wire_button(b)
	var delta: Array = host.loadout_delta25(soldier_id, {"action":action, "kind":kind, "key":key})
	var details := VBoxContainer.new(); details.add_theme_constant_override("separation", 2); column.add_child(details)
	var stat_line := UI.label(tip.get_slice("\n", 0) if tip != "" else "Stats unchanged" if delta.is_empty() else "STAT CHANGE", 14, S.MUTED)
	stat_line.clip_text = true; stat_line.autowrap_mode = TextServer.AUTOWRAP_OFF; stat_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; details.add_child(stat_line)
	if not delta.is_empty():
		var stats := HFlowContainer.new(); stats.name = "Deltas"; stats.add_theme_constant_override("separation", 9); details.add_child(stats)
		for change in delta:
			var gain := int(change.after[0]) >= int(change.before[0]) if change.after is Array else int(change.after) >= int(change.before)
			var delta_label := UI.label("%s %s to %s" % [change.stat, str(change.before), str(change.after)], 14, S.GREEN if gain else S.RED)
			delta_label.autowrap_mode = TextServer.AUTOWRAP_OFF
			stats.add_child(delta_label)
	if reason != "" and not equipped:
		var why := UI.label("LOCKED  ·  " + reason, 14, S.RED); why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; column.add_child(why)
	var review := HBoxContainer.new(); review.name = "ReviewActions"; review.visible = false; column.add_child(review)
	var confirm := S.button("CONFIRM · %d Cr%s" % [cost, " + %d Ky" % kyber if kyber > 0 else ""] if cost > 0 or kyber > 0 else "CONFIRM EQUIP", callback)
	confirm.custom_minimum_size.y = 44; confirm.size_flags_horizontal = SIZE_EXPAND_FILL; review.add_child(confirm); host.wire_button(confirm)
	var cancel := S.button("CANCEL", _clear_reviews); cancel.custom_minimum_size = Vector2(76, 44); review.add_child(cancel); host.wire_button(cancel)
	review_rows.append(review)
	offers.append({"action":action, "kind":kind, "key":key, "slot":slot, "enabled":reason == "", "button":b, "card":card, "delta":delta,
		"callback":callback, "cost":cost, "kyber":kyber, "title":item_name, "description":tip.get_slice("\n", 0)})

func _review_offer(card: PanelContainer) -> void:
	_clear_reviews()
	for entry in offers:
		if entry.card != card: continue
		if S.phone() or is_instance_valid(fixed_panel):
			host.review_item = {"title":entry.title, "description":entry.description}
			update_phone_detail(entry)
			host.show_purchase_review(entry.callback, int(entry.cost), int(entry.kyber))
		var action := str(entry.action)
		if action in ["weapon", "saber", "armor", "color"]:
			var c = host.flow.session()
			var replacement: Dictionary = c.soldier(soldier_id).duplicate(true)
			match action:
				"weapon": replacement.gear.w = int(replacement.gear.w) + 1
				"saber": replacement.gear.saber = int(replacement.gear.saber) + 1
				"armor": replacement.gear.armor = str(entry.key)
				"color": replacement.col = str(entry.key)
			var roster: Array = host.selected.map(func(id): return c.soldier(str(id)))
			roster[host.focus_index] = replacement
			host.stage.show_squad(roster); host.stage.focus_slot(host.focus_index)
			previewing_model = true; host.review_model_preview = true
		break
	var row := card.get_node_or_null("%s/ReviewActions" % card.get_child(0).name)
	if row == null: row = card.find_child("ReviewActions", true, false)
	if row != null and not S.phone():
		row.visible = true
		if get_parent() is ScrollContainer:
			(get_parent() as ScrollContainer).ensure_control_visible(row)

func _clear_reviews() -> void:
	for row in review_rows:
		if is_instance_valid(row): row.visible = false
	if is_instance_valid(host):
		host.hide_purchase_review()
		if S.scrolling_inventory(): update_phone_detail()
	previewing_model = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_SCROLL_BEGIN and not S.phone(): _clear_reviews()

func _offer_slot(action: String, kind: String) -> String:
	if action in ["weapon", "saber", "base_mark"]: return "weapon"
	if action in ["armor", "armor_mark"]: return "armor"
	if action == "utility": return "utility"
	if action == "form": return "form"
	if action == "evolve": return "evolution"
	return "armor_mod" if kind == "a" else "base_mod"

func _offer_icon(action: String, kind: String) -> String:
	if action in ["weapon", "saber", "base_mark"]: return "strike" if kind == "s" or action == "saber" else "shoot"
	if action in ["armor", "armor_mark"] or kind == "a": return "st_armor"
	if action == "utility": return "st_hp"
	if action == "form": return "strike"
	return "kyber" if kind == "s" else "st_power"

func _offer_mark(action: String, kind: String, key: String) -> int:
	var r: Dictionary = host.flow.session().soldier(soldier_id)
	if action == "upgrade": return int(r.gear.mk.get(kind + "." + key, 1)) + 1
	if action == "base_mark": return int(r.gear.mk.get(kind, 1)) + 1
	if action == "armor_mark": return int(r.gear.mk.get("armor:" + str(r.gear.armor), 1)) + 1
	if action == "remove": return int(r.gear.mk.get(kind + "." + key, 1))
	if action == "armor": return int(r.gear.mk.get("armor:" + key, 1))
	return 1

func armor_upgrade() -> void:
	var c = host.flow.session()
	if Gear.upgrade_armor(c, soldier_id):
		host.flow.save()
		host._refresh()

func base_upgrade(kind: String) -> void:
	var c = host.flow.session()
	if Gear.upgrade_base(c, soldier_id, kind):
		host.flow.save()
		host._refresh()

func _phone_slot(key: String, title: String, value: String, mark: int, icon: String) -> void:
	var button := S.button("", _select_slot.bind(key)); button.name = "Slot_" + key
	button.custom_minimum_size = Vector2(0, 84)
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.tooltip_text = value
	button.set_meta("item_name", value)
	button.set_meta("slot_title", title)
	button.set_meta("description", _slot_description(key) + (" · Melee weapon" if jedi_actor else " · Ranged weapon") if key == "weapon" else _slot_description(key))
	slot_row.add_child(button); host.wire_button(button)
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	var art := TextureRect.new(); art.name = "GearArt"
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.position = Vector2(4, 28); art.size = Vector2(44, 44)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon != "utility_empty":
		var source: Texture2D = _baked_icon(icon)
		if key in ["weapon", "armor", "base_mod", "armor_mod", "color"]:
			source = load("res://assets/loadout/icons13/saber.png") if key == "weapon" and jedi_actor else Art16.tile_for(key, jedi_actor, mark, actor_color, "blaster" if key == "weapon" else "module")
		elif key == "basic_medpac": source = load("res://assets/loadout/icons13/utility.png")
		var cropped := AtlasTexture.new(); cropped.atlas = source; cropped.region = source.get_image().get_used_rect()
		art.texture = cropped
	else:
		var empty := UI.label("+", 28, S.MUTED); empty.position = Vector2(14, 34); button.add_child(empty)
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(art)
	var heading := UI.label(title, 14, S.CYAN); heading.name = "SlotLabel"; heading.position = Vector2(6, 2)
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF; heading.mouse_filter = Control.MOUSE_FILTER_IGNORE; button.add_child(heading)
	var item := UI.label(value, 14); item.name = "ItemName"; item.position = Vector2(52, 26)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; item.mouse_filter = Control.MOUSE_FILTER_IGNORE; button.add_child(item)
	var tier := UI.label(_slot_description(key) + " · Mk " + _mark(mark) if key in ["weapon", "armor"] else "Mk " + _mark(mark) if not key.begins_with("basic_") and key != "utility" else "STANDARD ISSUE" if key.begins_with("basic_") else "OPTIONAL SLOT", 14, S.GOLD)
	tier.autowrap_mode = TextServer.AUTOWRAP_OFF
	tier.name = "Tier"; tier.position = Vector2(52, 76); tier.mouse_filter = Control.MOUSE_FILTER_IGNORE; button.add_child(tier)
	for i in 3:
		var pip := ColorRect.new(); pip.name = "TierPip%d" % i
		pip.color = _tier_color(mark) if i < mark else Color("2b3d44")
		pip.visible = key not in ["utility", "saber"] and not key.begins_with("basic_") and value != "Empty"
		pip.size = Vector2(10, 3); pip.mouse_filter = Control.MOUSE_FILTER_IGNORE; button.add_child(pip)
	var fit := _fit_phone_slot.bind(weakref(button))
	button.resized.connect(fit)
	item.minimum_size_changed.connect(fit)
	fit.call_deferred()

func _fit_phone_slot(reference: WeakRef) -> void:
	var button := reference.get_ref() as Button
	if button == null or button.is_queued_for_deletion(): return
	var item := button.get_node("ItemName") as Label
	var tier := button.get_node("Tier") as Label
	item.size = Vector2(maxf(1, button.size.x - 58), 0)
	tier.position.y = maxf(62, item.position.y + item.get_minimum_size().y + 4)
	button.custom_minimum_size.y = maxf(88, tier.position.y + tier.get_minimum_size().y + 8)
	for i in 3: button.get_node("TierPip%d" % i).position = Vector2(52 + 14 * i, button.custom_minimum_size.y - 4)

func _slot_description(key: String) -> String:
	var stats := Gear.battle_stats(host.flow.session(), soldier_id)
	match key:
		"weapon":
			var damage: Array = stats.get("dmg", [0, 0])
			return "DMG %d–%d" % [int(damage[0]), int(damage[1])]
		"armor": return "AC %d" % int(stats.get("armor", 0))
		"basic_medpac", "basic_frag": return "Standard issue · charges reset each mission."
		"utility": return "Optional gear in addition to basic kit."
		"backup": return "Backup firearm for ranged attacks."
		"saber": return "Saber training is required."
	return "Review equipment for this slot."

func update_phone_detail(entry: Dictionary = {}) -> void:
	if not S.scrolling_inventory() or not is_instance_valid(host.item_detail): return
	S.clear(host.item_detail)
	host.item_detail.add_theme_constant_override("separation", 2)
	var key := active_slot if active_slot != "" else "weapon"
	var tile := slot_row.get_node_or_null("Slot_" + key) as Button
	if tile == null: return
	var item_name: String = str(entry.get("title", tile.get_meta("item_name", "")))
	if item_name.begins_with("Utility slot: empty"): item_name = "Utility slot: empty"
	var title := UI.label(item_name, 14, S.GOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; host.item_detail.add_child(title)
	var description := UI.label(str(entry.get("description", tile.get_meta("description", ""))), 14)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; host.item_detail.add_child(description)
	if not entry.is_empty(): return
	var review := S.button("REVIEW OPTIONS", _show_slot_offers, not key.begins_with("basic_") and key not in ["saber", "backup"])
	host.item_detail.add_child(review); host.wire_button(review)

func _show_slot_offers() -> void:
	if is_instance_valid(fixed_panel):
		fixed_panel.refresh(); return
	if not is_inside_tree() or is_queued_for_deletion(): return
	if active_slot == "": active_slot = "weapon"; host.armory_slot = active_slot; _filter()
	var scroll := get_parent() as ScrollContainer
	await get_tree().process_frame
	if not is_inside_tree() or is_queued_for_deletion(): return
	if is_instance_valid(scroll): scroll.scroll_vertical = int(picker.position.y)

func layout_fixed() -> void:
	Fixed.layout(self)
