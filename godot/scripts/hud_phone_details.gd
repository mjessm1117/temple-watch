extends RefCounted
## Optional inspection fits the available battle region without a scroll gesture.
const Layout = preload("res://scripts/hud_phone_layout.gd")

static func label(h, value: String, font_size := 14) -> Label:
	var item: Label = h.night.label(value, roundi(font_size * Layout.pixel()))
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.popup_body.add_child(item)
	return item

static func refresh(h) -> void:
	if h.open_card == "settings": return
	for child in h.popup_body.get_children():
		h.popup_body.remove_child(child); child.queue_free()
	var p := Layout.pixel()
	var boxes: Dictionary = h.command_deck.boxes
	var top: float = boxes.header.end.y + 4*p
	Layout.place(h.popup, Rect2(8*p,top,h.overlay.size.x-16*p,boxes.footer.position.y-top-4*p))
	var style: StyleBoxFlat = h.popup.get_theme_stylebox("panel").duplicate()
	style.set_content_margin_all(8*p); h.popup.add_theme_stylebox_override("panel",style)
	h.popup_body.add_theme_constant_override("separation", roundi(6*p))
	h.more_other_button.hide()
	h.more_back_button.text = "BACK TO BATTLE"
	h.more_back_button.show()
	h.more_back_button.custom_minimum_size = Vector2(132,44)*p
	var unit: Dictionary = h.g.mission.unit_by_id(h.g.selected_id)
	match h.open_card:
		"objective":
			label(h, h.objective_summary.text)
		"threat":
			label(h, "THREAT & REINFORCEMENTS", 16)
			label(h, preload("res://scripts/w28d_phone_labels.gd").detail(h.last_threat))
		"unit":
			label(h, "%s · %s" % [unit.get("name",""),unit.get("class_name","")],16)
			label(h, "HP %d/%d · Armor %d · AP %d\nAmmo %d/%d · Medpacs %d" % [unit.get("hp",0),unit.get("max_hp",0),unit.get("armor",0),unit.get("ap",0),unit.get("ammo",0),unit.get("clip",0),unit.get("medpacs",0)])
			label(h, "HUNKERED" if bool(unit.get("hunkered",false)) else "OVERWATCH" if bool(unit.get("overwatch",false)) else "Tap a squad member after closing to switch soldiers.")
		"target":
			label(h, h.odds_title.text,16)
			label(h, h.odds_hit.text + "\n" + h.odds_modifiers.text,12)
		"ability_detail":
			h.bar_flow.build_detail()
		"more":
			h._close()
		_:
			var grid := GridContainer.new(); grid.columns = 2 if h.overlay.size.y>h.overlay.size.x else 3
			grid.add_theme_constant_override("h_separation",4); grid.add_theme_constant_override("v_separation",4)
			h.popup_body.add_child(grid)
			var options := [
				["RESUME",h._close], ["SETTINGS",h._show_settings],
				["SAVE / LOAD",func() -> void: h.g.get_node("/root/CampaignFlow").open_saves("rescue")],
				["ACTION CAM: %s" % ("ON" if h.g.action_camera else "OFF"),func() -> void: h.g.action_camera=not h.g.action_camera; h.refresh()],
				["SOUND: %s" % ("OFF" if h.g.sound.muted else "ON"),func() -> void: h.g.sound.muted=not h.g.sound.muted; h.refresh()],
				["NUMBERS: %s" % ("ON" if bool(h.g.Prefs.get_value("numbers")) else "OFF"),func() -> void: h.g.Prefs.set_value("numbers",not bool(h.g.Prefs.get_value("numbers"))); h.g._refresh()],
				["RESTART MISSION",func() -> void: h.g.get_tree().reload_current_scene()],
				["MAIN MENU",func() -> void: h.g.get_node("/root/CampaignFlow").go("menu")]]
			for option in options:
				var button: Button = h._button(option[0],option[1])
				button.custom_minimum_size = Vector2(44,44)*p
				button.add_theme_font_size_override("font_size",roundi(12*p))
				button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				grid.add_child(button)
