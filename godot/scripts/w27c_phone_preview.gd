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
