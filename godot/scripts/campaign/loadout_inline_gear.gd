extends Control
## Fixed slot rail and paged inline swaps. Purchasing still uses the armory's
## existing preview/confirm transaction, so inspection never spends resources.
const S = preload("res://scripts/campaign/loadout_style.gd")
const Data = preload("res://scripts/campaign/data.gd")
const Gear = preload("res://scripts/campaign/gear.gd")
const Details = preload("res://scripts/campaign/loadout_details.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
var arsenal: Control
var slot_page := 0
var option_page := 0
var slots: Array = []
var slot_controls: Array[Control] = []
var option_controls: Array[Control] = []
var slots_previous: Button
var slots_next: Button
var slots_page_label: Label
var options_previous: Button
var options_next: Button
var options_page_label: Label
var option_count := 0
var last_slot := ""

func setup(source: Control) -> void:
	arsenal = source
	name = "InlineGear"
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(_layout)
	refresh()

static func summary_entries(c, r: Dictionary) -> Array:
	var jedi := Progression.is_jedi(r)
	var pool: Array = Data.get_table("gear", "SABERS" if jedi else "WEAPONS")
	var weapon: Dictionary = pool[int(r.gear.saber if jedi else r.gear.w)]
	var armor: Dictionary = Data.get_table("gear", "ARMOR").get(str(r.gear.armor), {})
	var utility: Dictionary = Data.get_table("gear", "UTIL").get(str(r.gear.get("util", "none")), {})
	var stats := Gear.battle_stats(c, str(r.id))
	var damage: Array = stats.get("dmg", [0, 0])
	var basics: Array = Details.basic_kit(r).get("basic", [])
	var basic_names: Array[String] = []
	for item in basics:
		basic_names.append("%s ×%d" % [str(item.get("label", item.id)).replace("Frag grenade", "Frag"), int(item.get("charges", 0))])
	return [
		{"key":"weapon", "title":"SABER" if jedi else "WEAPON", "name":str(weapon.n), "effect":"DMG %d–%d" % [damage[0], damage[1]], "icon":"strike" if jedi else "shoot"},
		{"key":"armor", "title":"ARMOR", "name":str(armor.get("n", "No armor")), "effect":"Armor %d" % int(stats.get("armor", 0)), "icon":"armor_jedi" if jedi else "armor_troop"},
		{"key":"utility", "title":"UTILITY", "name":str(utility.get("n", "Empty")), "effect":_modifiers(utility.get("mod", {})) if not utility.get("mod", {}).is_empty() else "No utility equipped", "icon":"st_hp"},
		{"key":"basic", "title":"BASIC GEAR", "name":" · ".join(basic_names) if not basic_names.is_empty() else "Class kit", "effect":"Refresh each mission", "icon":"grenade"}
	]

func _all_slots() -> Array:
	var r: Dictionary = arsenal.host.flow.session().soldier(arsenal.soldier_id)
	var result := summary_entries(arsenal.host.flow.session(), r)
	# Every secondary slot remains reachable by explicit pages.
	for tile in arsenal.slot_row.get_children():
		var key := str(tile.name).trim_prefix("Slot_")
		if key in ["weapon", "armor", "utility"] or key.begins_with("basic_"): continue
		var value := str(tile.get_meta("item_name", tile.tooltip_text))
		var title := str(tile.get_meta("slot_title", key.replace("_", " ").to_upper()))
		result.append({"key":key, "title":title, "name":value, "effect":_slot_effect(key), "icon":str({"backup":"shoot", "saber":"strike", "form":"strike", "color":"kyber", "evolution":"st_will", "armor_mod":"st_armor"}.get(key, "st_power"))})
	return result

func refresh() -> void:
	if not is_instance_valid(arsenal): return
	if arsenal.active_slot == "": arsenal.active_slot = "weapon"; arsenal.host.armory_slot = "weapon"
	if last_slot != arsenal.active_slot: option_page = 0
	last_slot = arsenal.active_slot
	slots = _all_slots()
	for child in get_children(): remove_child(child); child.queue_free()
	slot_controls.clear(); option_controls.clear()
	var page_count := ceili(slots.size() / 4.0)
	slot_page = clampi(slot_page, 0, maxi(0, page_count - 1))
	for entry in slots.slice(slot_page * 4, slot_page * 4 + 4):
		var tile := _slot_tile(entry)
		add_child(tile); slot_controls.append(tile)
	slots_previous = _button("‹", _page_slots.bind(-1)); slots_previous.name = "PreviousSlots"
	slots_next = _button("›", _page_slots.bind(1)); slots_next.name = "NextSlots"
	slots_page_label = _label("Slots %d/%d" % [slot_page + 1, page_count], S.MUTED)
	slots_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(slots_previous); add_child(slots_page_label); add_child(slots_next)
	var entries := _options()
	option_count = entries.size()
	var option_pages := maxi(1, ceili(option_count / 2.0))
	option_page = clampi(option_page, 0, option_pages - 1)
	for entry in entries.slice(option_page * 2, option_page * 2 + 2):
		var card := _option_card(entry)
		add_child(card); option_controls.append(card)
	if entries.is_empty():
		var empty := _label(_empty_message(), S.TEXT)
		empty.name = "NoSwapOptions"; empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.minimum_size_changed.connect(_layout)
		add_child(empty); option_controls.append(empty)
	options_previous = _button("‹", _page_options.bind(-1)); options_previous.name = "PreviousOptions"
	options_next = _button("›", _page_options.bind(1)); options_next.name = "NextOptions"
	options_previous.disabled = option_page == 0; options_next.disabled = option_page >= option_pages - 1
	options_page_label = _label("%s · %d/%d" % ["Options", option_page + 1, option_pages], S.CYAN)
	options_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(options_previous); add_child(options_page_label); add_child(options_next)
	_layout()

func _options() -> Array:
	if arsenal.active_slot == "basic":
		var r: Dictionary = arsenal.host.flow.session().soldier(arsenal.soldier_id)
		var out := []
		for item in Details.basic_kit(r).get("basic", []):
			out.append({"title":"%s ×%d" % [item.get("label", item.id), int(item.get("charges", 0))], "description":"Heal an ally" if str(item.id) == "medpac" else "Area damage", "delta":[], "status":"Issued · refills each mission", "enabled":false})
		return out
	if arsenal.active_slot == "color":
		var r: Dictionary = arsenal.host.flow.session().soldier(arsenal.soldier_id)
		var colors: Dictionary = Data.get_table("gear", "CRYSTALS") if Progression.is_jedi(r) else {"Sand":"#e0bd78", "Amber":"#d9a05b", "Ice":"#9fc6d6", "Olive":"#c9d27a", "Rose":"#d6a3a3"}
		var out := []
		for title in colors:
			out.append({"title":str(title).capitalize(), "description":"Crystal color" if Progression.is_jedi(r) else "Armor accent color", "delta":[], "cost":0, "kyber":0, "enabled":true, "color":str(colors[title])})
		return out
	return arsenal.offers.filter(func(entry): return str(entry.slot) == arsenal.active_slot)

func _slot_tile(entry: Dictionary) -> Button:
	var button := _button("", _select.bind(str(entry.key)))
	button.name = "InlineSlot_" + str(entry.key)
	button.tooltip_text = "%s · %s\n%s" % [entry.title, entry.name, entry.effect]
	button.set_meta("slot", entry.key)
	if str(entry.key) == arsenal.active_slot:
		button.add_theme_stylebox_override("normal", S.box(Color("19343d"), S.CYAN, 2))
	var icon := TextureRect.new(); icon.name = "GearIcon"; icon.texture = S.icon(str(entry.icon))
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = MOUSE_FILTER_IGNORE; icon.position = Vector2(5, 5); icon.size = Vector2(20, 20)
	button.add_child(icon)
	var title := _label("Basic gear" if str(entry.key) == "basic" else str(entry.name), S.TEXT); title.name = "ItemName"
	button.add_child(title)
	var effect := _label(str(entry.name) if str(entry.key) == "basic" else str(entry.effect), S.CYAN); effect.name = "Effect"
	button.add_child(effect)
	button.resized.connect(func():
		title.position = Vector2(29, 4); title.size = Vector2(button.size.x - 33, 19)
		effect.position = Vector2(5, button.size.y - 19); effect.size = Vector2(button.size.x - 10, 17)
	)
	return button

func _option_card(entry: Dictionary) -> Button:
	var button := _button("", _review.bind(entry)); button.name = "InlineOption_" + str(option_controls.size())
	button.set_meta("offer", entry)
	# Locked/equipped options remain inspectable through their visible reason.
	button.disabled = not bool(entry.get("enabled", false))
	var title := _label(str(entry.title), S.GOLD); title.name = "OptionName"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var effect := _label(_offer_effect(entry), S.TEXT); effect.name = "OptionEffect"
	var delta := _label(_delta_text(entry.get("delta", [])), S.GREEN); delta.name = "StatDelta"
	var status := _label(_status(entry), S.MUTED); status.name = "Availability"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.tooltip_text = "%s\n%s\n%s\n%s" % [entry.title, entry.get("description", ""), delta.text, status.text]
	for label in [title, effect, delta, status]: button.add_child(label)
	button.resized.connect(_fit_option.bind(button))
	for label in [title, effect, delta, status]:
		label.minimum_size_changed.connect(_fit_option.bind(button))
	return button

func _fit_option(button: Button) -> void:
	if not is_instance_valid(button) or button.is_queued_for_deletion(): return
	var width := maxf(1.0, button.size.x - 12)
	var title: Label = button.get_node("OptionName")
	var effect: Label = button.get_node("OptionEffect")
	var delta: Label = button.get_node("StatDelta")
	var status: Label = button.get_node("Availability")
	title.position = Vector2(6, 3); title.size = Vector2(width, 34)
	effect.position = Vector2(6, 36); effect.size = Vector2(width, 17)
	delta.position = Vector2(6, 54); delta.size = Vector2(width, 17)
	status.position = Vector2(6, 72); status.size = Vector2(width, 32)

func _review(entry: Dictionary) -> void:
	if not bool(entry.get("enabled", false)): return
	if entry.has("color"):
		arsenal.host.show_purchase_review(arsenal.host.change_gear.bind("color", "", str(entry.color)), 0, 0)
	else:
		arsenal._review_offer(entry.card)

func _select(key: String) -> void:
	arsenal._select_slot(key)
	refresh()

func _page_slots(direction: int) -> void:
	slot_page = posmod(slot_page + direction, maxi(1, ceili(slots.size() / 4.0)))
	refresh()

func _page_options(direction: int) -> void:
	option_page = clampi(option_page + direction, 0, maxi(0, ceili(option_count / 2.0) - 1))
	refresh()

func _layout() -> void:
	if slots_previous == null: return
	var rail := clampf(size.x * 0.34, 150, 215)
	var gap := 6.0
	var row_height := (size.y - 48.0) / 4.0
	for index in slot_controls.size():
		slot_controls[index].position = Vector2(0, index * row_height)
		slot_controls[index].size = Vector2(rail, row_height - 3)
	var options_x := rail + gap
	var options_width := size.x - options_x
	var option_height := (size.y - 48.0) / 2.0
	for index in option_controls.size():
		option_controls[index].position = Vector2(options_x, index * option_height)
		option_controls[index].size = Vector2(options_width, option_height - 4)
	var bottom := size.y - 44.0
	_place(slots_previous, Rect2(0, bottom, 44, 44)); _place(slots_next, Rect2(rail - 44, bottom, 44, 44))
	_place(slots_page_label, Rect2(44, bottom + 12, rail - 88, 20))
	_place(options_previous, Rect2(options_x, bottom, 44, 44)); _place(options_next, Rect2(size.x - 44, bottom, 44, 44))
	_place(options_page_label, Rect2(options_x + 44, bottom + 12, options_width - 88, 20))

func _empty_message() -> String:
	match arsenal.active_slot:
		"saber": return "Saber training is required. This soldier uses the equipped firearm."
		"backup": return "Backup firearm is issued automatically. Primary weapon upgrades are on the Weapon page."
		"basic": return "This class deploys with its automatic class kit. See Skill for each action and its effect."
	return "This slot has no further upgrades."

func _status(entry: Dictionary) -> String:
	if entry.has("status"): return str(entry.status)
	if bool(entry.get("enabled", false)):
		return "Equip · %d Cr%s" % [int(entry.get("cost", 0)), " + %d Ky" % int(entry.kyber) if int(entry.get("kyber", 0)) > 0 else ""]
	if entry.has("button") and entry.button.text == "EQUIPPED": return "Equipped"
	if entry.has("card"):
		for label in entry.card.find_children("*", "Label", true, false):
			if label.text.begins_with("LOCKED"): return label.text.replace("LOCKED  ·  ", "Locked · ")
	return "Unavailable"

static func _modifiers(values: Dictionary) -> String:
	var parts: Array[String] = []
	for key in values:
		var title: String = {"armor":"ARM", "mob":"MOVE", "nades":"GRENADE", "kits":"MEDKIT"}.get(key, str(key).to_upper())
		parts.append("%+d %s" % [int(values[key]), title])
	return " · ".join(parts)

static func _short_effect(text: String) -> String:
	var result := text.get_slice("\n", 0).get_slice(";", 0).strip_edges()
	if result == "": return "Equipment upgrade"
	result = result.replace("every hit does 1 less (min 1)", "reduce damage by 1")
	if result.length() > 34:
		result = result.get_slice(". ", 0).get_slice(":", 0)
	if result.length() > 34: result = result.left(31).rsplit(" ", true, 1)[0] + "…"
	return result

static func _delta_text(changes: Array) -> String:
	var parts: Array[String] = []
	for change in changes:
		var key := str(change.stat).to_upper().replace("DAMAGE", "DMG").replace("ARMOR", "ARM").replace("MOBILITY", "MOB")
		if change.before is Array:
			var low := int(change.after[0]) - int(change.before[0])
			var high := int(change.after[1]) - int(change.before[1])
			parts.append("%s %+d" % [key, low] if low == high else "%s %+d–%+d" % [key, low, high])
		else: parts.append("%s %+d" % [key, int(change.after) - int(change.before)])
	return " · ".join(parts) if not parts.is_empty() else "Stats unchanged"

func _offer_effect(entry: Dictionary) -> String:
	match str(entry.get("action", "")):
		"base_mark": return "Improve weapon stats"
		"armor_mark": return "Improve armor stats"
		"weapon", "saber": return "Higher-tier primary weapon"
		"armor":
			return _short_effect(str(Data.get_table("gear", "ARMOR").get(str(entry.key), {}).get("desc", "Armor protection")))
		"utility":
			return _short_effect(str(Data.get_table("gear", "UTIL").get(str(entry.key), {}).get("desc", "Optional equipment")))
		"fit": return "Add equipment module"
		"remove": return "Remove equipped module"
		"upgrade": return "Improve module stats"
		"form": return "Change saber combat style"
		"evolve": return "Unlock class specialization"
	return _short_effect(str(entry.get("description", "")))

func _slot_effect(key: String) -> String:
	return str({"base_mod":"Weapon attachments", "armor_mod":"Armor attachments", "form":"Combat stance", "color":"Appearance", "evolution":"Class evolution", "backup":"Ranged attack", "saber":"Requires training"}.get(key, "Equipment"))

func _button(text: String, action: Callable) -> Button:
	var button := Button.new(); button.text = text
	button.custom_minimum_size = Vector2(44, 44)
	button.add_theme_font_size_override("font_size", 13)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, S.box(Color("122229") if state != "hover" else Color("203c46"), S.CYAN if state == "focus" else S.EDGE, 2))
	button.add_theme_color_override("font_color", S.TEXT)
	button.add_theme_color_override("font_disabled_color", S.MUTED)
	button.pressed.connect(action)
	return button

func _label(text: String, color: Color) -> Label:
	var label := Label.new(); label.text = text
	label.add_theme_font_size_override("font_size", 13); label.add_theme_color_override("font_color", color)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	return label

func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position; control.size = rect.size
