extends RefCounted
## Standard-issue campaign equipment and its initial tactical charges.

const Classes = preload("res://scripts/class_registry.gd")
const Data = preload("res://scripts/campaign/data.gd")

static func ensure(entry: Dictionary) -> void:
	if Classes.side(str(entry.get("cls", ""))) != "soldier": return
	var gear: Dictionary = entry.gear
	if gear.get("basic") is not Dictionary: gear.basic = {}
	var definitions: Dictionary = Data.get_table("gear", "BASIC")
	for id in definitions:
		if not gear.basic.has(id): gear.basic[id] = int(definitions[id].charges)

static func basic_gear(entry: Dictionary) -> Dictionary:
	var gear: Dictionary = entry.get("gear", {})
	var items: Array[Dictionary] = []
	if Classes.side(str(entry.get("cls", ""))) == "soldier":
		var definitions: Dictionary = Data.get_table("gear", "BASIC")
		var equipped: Dictionary = gear.get("basic", {})
		for id in definitions:
			var definition: Dictionary = definitions[id]
			items.append({"id": id, "label": str(definition.n), "charges": int(equipped.get(id, definition.charges))})
	var utility_id := str(gear.get("util", "none"))
	var utility: Dictionary = Data.get_table("gear", "UTIL").get(utility_id, {})
	var mod: Dictionary = utility.get("mod", {})
	return {"basic": items, "utility": {
		"id": utility_id, "label": str(utility.get("n", "Empty")), "charges": int(mod.get("kits", 0)) + int(mod.get("nades", 0))
	}}

static func seed_deployment(unit: Dictionary, entry: Dictionary) -> void:
	var definitions: Dictionary = Data.get_table("gear", "BASIC")
	for item in basic_gear(entry).basic:
		var definition: Dictionary = definitions[item.id]
		# Campaign issue supplies the starting pool before the campaign bonuses are added.
		unit[definition.pool] = int(item.charges)
		var ability := str(definition.ability)
		if ability == "medpac" and Classes.class_id(str(entry.cls)) == "medic": ability = "heal"
		if ability not in unit.kit: unit.kit.append(ability)
