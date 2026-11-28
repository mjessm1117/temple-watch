extends RefCounted
## Compact route facts from lane B's guarded decision_preview27 contract.

static func move_text(preview: Dictionary) -> String:
	if preview.is_empty(): return ""
	var cover := cover_text(str(preview.get("cover", "none")))
	var height := int(preview.get("height", 0))
	var lines: Array[String] = ["%s  ·  HEIGHT %+d" % [cover, height] if height != 0 else cover]
	var incoming := incoming_text(int(preview.get("incoming_exposed", 0)))
	var outgoing := outgoing_text(str(preview.get("outgoing_flank", "")))
	var route := route_text(preview)
	for line in [incoming, outgoing, route]:
		if not line.is_empty(): lines.append(line)
	return "\n".join(lines)

static func cover_text(cover: String) -> String:
	return "NO COVER" if cover == "none" else cover.to_upper() + " COVER"

static func incoming_text(count: int) -> String:
	if count <= 0: return ""
	return "EXPOSED TO %d ENEMY" % count if count == 1 else "EXPOSED TO %d ENEMIES" % count

static func outgoing_text(target: String) -> String:
	return "" if target.is_empty() else "YOU FLANK " + target

static func route_text(preview: Dictionary) -> String:
	var first: Dictionary = preview.get("first_danger", {})
	var events: Array = preview.get("events", [])
	if first.is_empty() and not events.is_empty(): first = events[0]
	if first.is_empty(): return ""
	var kind := str(first.get("kind", ""))
	var tile: Vector2i = first.get("tile", Vector2i(-1, -1))
	var source := str(first.get("source_name", ""))
	var label: String
	match kind:
		"overwatch": label = "OVERWATCH " + source
		"exposure", "flank": label = "EXPOSED TO " + source
		"sightline": label = "SEEN BY " + source
		"reveal": label = "REVEAL GROUP %s" % str(first.get("source", ""))
		"wave_entry": label = "WAVE ENTRY"
		_: label = "ENEMY FIRE"
	return "FIRST DANGER · %s AT %d,%d" % [label.strip_edges(), tile.x, tile.y]

static func compact_line(preview: Dictionary) -> String:
	var action := "1 ACTION" if int(preview.get("ap", 1)) == 1 else "DASH · 2 ACTIONS"
	var first: Dictionary = preview.get("first_danger", {})
	var danger := "CLEAR"
	match str(first.get("kind", "")):
		"overwatch": danger = "OVERWATCH"
		"exposure": danger = "EXPOSED"
		"flank": danger = "FLANKED"
		"sightline": danger = "SPOTTED"
		"reveal": danger = "REVEAL"
		"wave_entry": danger = "WAVE"
	if first.is_empty():
		var incoming: Dictionary = preview.get("incoming", {})
		if int(preview.get("incoming_exposed", 0)) > 0: danger = "EXPOSED"
		elif not incoming.get("sources", []).is_empty(): danger = "SPOTTED"
	return action + " · " + danger

static func apply_phone(game: Node) -> void:
	if not is_instance_valid(game) or game.get("hud_controls") == null: return
	var hud = game.hud_controls.phone
	if hud == null or not is_instance_valid(hud.get("odds_plate")): return
	var active: bool = game.action == "move" and game.preview_tile.x >= 0 and hud.odds_plate.visible and hud.open_card == "" and game.hud_controls.move_destination == game.preview_tile
	if not active:
		if bool(hud.odds_plate.get_meta("w42_compact", false)):
			hud.odds_plate.set_meta("w42_compact", false)
			hud.odds_title.show(); hud.odds_badge.show(); hud.odds_scroll.show()
			hud._refresh_odds()
		return
	hud.odds_plate.set_meta("w42_compact", true)
	hud.odds_title.hide(); hud.odds_badge.hide(); hud.odds_scroll.hide()
	hud.odds_hit.text = compact_line(game.hud_controls.move_tactical27.merged({"ap": game.hud_controls.move_decision.get("ap", 1)}))
	hud.odds_hit.add_theme_font_size_override("font_size", 16)
	hud.odds_hit.custom_minimum_size = Vector2.ZERO
	hud.odds_hit.autowrap_mode = TextServer.AUTOWRAP_OFF
	hud.odds_hit.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hud.odds_plate.custom_minimum_size = Vector2.ZERO
	hud.odds_plate.size.y = 36.0
