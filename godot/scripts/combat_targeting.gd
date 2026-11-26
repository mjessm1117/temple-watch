extends RefCounted
const Shot = preload("res://scripts/shot.gd")
const Concealment = preload("res://scripts/combat_concealment.gd")
var g
var trace_root: Node3D
var detection_root: Node3D

func decision_details24(attacker: Dictionary, target: Dictionary) -> Array:
	if g == null or attacker.is_empty() or target.is_empty(): return []
	var melee: bool = str(g.action) == "strike"
	var modifier: int = int(attacker.get("leap_aim", 0)) if melee else 0
	var data: Dictionary = shot_breakdown(g.mission, attacker, target, melee, modifier)
	var details: Array = []
	var present: Dictionary = {}
	for line in data.get("lines", []) + data.get("crit_lines", []):
		var label: String = "High ground" if str(line[0]) == "High ground aim" else str(line[0])
		details.append({"label": label, "value": int(line[1])})
		present[label] = true
	if not melee and not (present.has("Full cover") or present.has("Half cover") or present.has("No cover")):
		details.append({"label": "No cover", "value": 0})
	for missing in ["High ground", "Flanking critical chance", "Ability", "Range"]:
		if not present.has(missing): details.append({"label": missing, "value": 0})
	for item in data.get("aim_lines", []):
		if str(item[0]) == "Hit chance cap": details.append({"label": "Hit chance cap", "value": int(item[1])})
	return details

static func shot_breakdown(m: RefCounted, actor: Dictionary, target: Dictionary, melee: bool = false, modifier: int = 0) -> Dictionary:
	var data: Dictionary = Shot.calculate(m, actor, target, melee, modifier)
	var aim_lines: Array = []
	var raw := 0
	for item in data.get("hit_lines", data.lines):
		if str(item[0]) in ["Flanking critical chance", "Hunker blocks flank critical"]: continue
		aim_lines.append(item)
		raw += int(item[1])
	if raw != int(data.hit): aim_lines.append(["Hit chance cap", int(data.hit) - raw])
	data.aim_lines = aim_lines
	return data

static func legal_shot(data: Dictionary) -> bool:
	return bool(data.get("los", false)) and bool(data.get("range_ok", false))

static func exposure_marker(data: Dictionary, melee: bool = false) -> String:
	if melee or not legal_shot(data) or int(data.get("cover", 0)) != 0: return ""
	return "FLANKED" if bool(data.get("flanked", false)) else "EXPOSED"

static func target_chip(data: Dictionary, melee: bool = false) -> String:
	var marker := exposure_marker(data, melee)
	if not legal_shot(data): return "BLOCKED" if not bool(data.get("los", false)) else "OUT OF RANGE"
	return ("! " + marker + "\n" if marker != "" else "") + "%d%% HIT" % int(data.get("hit", 0))

static func decision_summary(data: Dictionary, target_name: String, melee: bool = false) -> Dictionary:
	var modifiers: Array[String] = []
	if not melee: modifiers.append("COVER −%d" % int(data.get("cover", 0)) if int(data.get("cover", 0)) > 0 else "NO COVER +0")
	for item in data.get("lines", []):
		if str(item[0]) in ["High ground", "High ground aim", "Target high ground defense"] and int(item[1]) != 0:
			modifiers.append("HEIGHT %+d" % int(item[1]))
	if modifiers.size() < 2:
		for item in data.get("lines", []):
			var label := str(item[0])
			if label in ["Base aim", "Full cover", "Half cover", "No cover", "High ground", "High ground aim", "Target high ground defense", "Flanking critical chance", "Hunker blocks flank critical"] or int(item[1]) == 0: continue
			modifiers.append("%s %+d" % [label.to_upper(), int(item[1])])
			if modifiers.size() == 2: break
	var badge := exposure_marker(data, melee)
	if not legal_shot(data): badge = "LINE BLOCKED" if not bool(data.get("los", false)) else "OUT OF RANGE"
	elif badge == "": badge = "CLOSE QUARTERS" if melee else "IN COVER"
	return {"target": target_name, "hit": int(data.get("hit", 0)), "badge": badge, "modifiers": modifiers}

static func shot_readout(data: Dictionary, actor: Dictionary, target: Dictionary, melee: bool = false) -> Dictionary:
	# Presentation only: every addend and the final value come from Shot.calculate.
	# Critical modifiers never enter the hit equation.
	var values := {"base": 0, "cover": 0, "flank": 0, "height": 0, "range": 0, "cap": 0}
	var other: Array[String] = []
	var raw := 0
	for item in data.get("hit_lines", data.get("lines", [])):
		var label := str(item[0])
		var value := int(item[1])
		if label in ["Flanking critical chance", "Hunker blocks flank critical"]: continue
		raw += value
		if label == "Base aim": values.base += value
		elif label in ["Full cover", "Half cover", "No cover"]: values.cover += value
		elif label in ["High ground", "High ground aim", "Target high ground defense"]: values.height += value
		elif label == "Range": values.range += value
		elif "flank" in label.to_lower() and "crit" not in label.to_lower(): values.flank += value
		elif value != 0: other.append("%s %+d" % [label.to_upper(), value])
	values.cap = int(data.get("hit", 0)) - int(data.get("raw_hit", raw))
	var equation := "BASE %d  COVER %+d  FLANK %+d\nHEIGHT %+d  RANGE %+d" % [values.base, values.cover, values.flank, values.height, values.range]
	if not other.is_empty(): equation += "\n" + "  ·  ".join(other)
	equation += "\nCAP %+d (5–95) = FINAL HIT %d%%" % [values.cap, int(data.get("hit", 0))]
	var damage: Dictionary = Shot.damage_preview(actor, target)
	var damage_text := "AFTER ARMOR %d · NORMAL %d–%d\nCRIT DAMAGE %d–%d · TARGET HP %d/%d" % [damage.armor, damage.normal[0], damage.normal[1], damage.critical[0], damage.critical[1], int(target.get("hp", 0)), int(target.get("max_hp", 0))]
	var crit_text := "CRIT %d%% (on hit)" % int(data.get("crit", 0))
	return {"equation": equation, "crit": crit_text, "damage": damage_text, "text": equation + "\n" + crit_text + "\n" + damage_text, "values": values, "marker": exposure_marker(data, melee), "legal": legal_shot(data)}

func clear_trace() -> void:
	if trace_root == null:
		trace_root = Node3D.new(); g.add_child(trace_root)
	g._clear(trace_root)

func detection() -> void:
	if detection_root == null:
		detection_root = Node3D.new(); g.add_child(detection_root)
	g._clear(detection_root)
	if g.mission.get("squad_concealed") == null: return
	for tile in Concealment.detection_tiles(g.mission):
		g.hud_controls._border(detection_root, tile, Color("e65747"), 0.16)

func trace(actor: Dictionary, target: Dictionary) -> void:
	var data := Shot.trace(g.mission, Shot.pos(actor), Shot.pos(target))
	var a: Vector2i = data.origin
	var b: Vector2i = data.end if bool(data.clear) else data.blocker
	var from := Vector3(a.x, Shot.elevation(g.mission, a) * 0.7 + 1, a.y)
	var to := Vector3(b.x, Shot.elevation(g.mission, b) * 0.7 + 1, b.y)
	var color := Color("73dfe9") if bool(data.clear) else Color("ff604d")
	var count := maxi(1, ceili(from.distance_to(to) * 3))
	for i in range(count):
		var at := from.lerp(to, float(i) / count)
		g._box(trace_root, at, Vector3(0.07, 0.07, 0.14), color)
	if not bool(data.clear):
		g.hud_controls._border(trace_root, b, color, 0.3)
		var label := Label3D.new(); label.text = "LINE BLOCKED"; label.font_size = 36
		label.position = to + Vector3.UP * 0.7; label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = color; trace_root.add_child(label)

static func choose_action40(game, mode: String) -> void:
	if mode == "backup":
		if game.hud_controls != null and game.hud_controls.backup_picker40 != null:
			game.hud_controls.backup_picker40.open_picker()
		return
	# HUD-only preparation: resource mutation stays in the existing game/mission API.
	if game.player_attack_pending or game.playing_enemy_events or game.mission.phase != "player" or game.mission.result != "": return
	game.set_meta("w40_preview_serial", int(game.get_meta("w40_preview_serial", 0)) + 1)
	var definition: Dictionary = game.mission.abilities.get(mode, {})
	if str(definition.get("target", "")) != "self" and mode not in ["overwatch", "hunker"]:
		game._choose_action(mode)
		if game.action == mode and mode not in ["move", "free"] and str(definition.get("target", "")).begins_with("tile"):
			game.warning_label.text = "Choose a legal tile, then CONFIRM. CANCEL is free."
		return
	var reason: String = game.mission.ability_reason(game.selected_id, mode)
	if reason != "":
		game.warning_label.text = reason; game._refresh(); return
	game.action = mode; game.target_id = -1; game.preview_tile = Vector2i(-1, -1)
	game.end_turn_armed = false
	game.warning_label.text = "Preview only · CONFIRM to use %s · CANCEL is free" % str(definition.get("name", mode))
	game._refresh_highlights(); game._show_shot(); game._refresh()

static func preview_kind40(game) -> String:
	if game.action in ["move", "free"]: return ""
	var definition: Dictionary = game.mission.abilities.get(game.action, {})
	return "self" if game.action in ["overwatch", "hunker"] else str(definition.get("target", "enemy"))

static func preview_cost40(game) -> String:
	var definition: Dictionary = game.mission.abilities.get(game.action, {})
	var actor: Dictionary = game.mission.unit_by_id(game.selected_id)
	var ap := str(preload("res://scripts/abilities_engine.gd").cost(definition, actor))
	var text := "%s AP" % ap
	if int(definition.get("focus", 0)) > 0: text += " · %d Focus" % int(definition.focus)
	if definition.has("heal"): text += " · Heal %s HP" % str(definition.heal)
	elif definition.has("damage"): text += " · Damage %s" % str(definition.damage)
	elif definition.has("effect"): text += " · " + str(definition.effect).replace("_", " ")
	if bool(definition.get("ends_turn", false)): text += " · ends unit turn"
	return text
