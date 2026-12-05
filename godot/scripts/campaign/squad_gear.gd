extends RefCounted

const Gear = preload("res://scripts/campaign/gear.gd")

# Keep gear mutations in one place; the squad owns saves and visual refreshes.
static func change(screen: Control, action: String, kind: String = "", key: String = "") -> bool:
	if screen.focus_index < 0: return false
	var c = screen.flow.session(); var id := str(screen.selected[screen.focus_index]); var r: Dictionary = c.soldier(id)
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
		screen.flow.save()
		screen.remove_child(screen.portraits[id]); screen.portraits[id].queue_free(); screen._portrait(r)
		screen._refresh(); screen.notice.text = "Loadout saved · stats and equipment updated"
	else: screen.notice.text = "Unavailable · check credits, research, wing level and free slots"
	return changed
