extends RefCounted
## Destination cover describes incoming legal shots. Route and outgoing facts
## share the decision preview used by the board.
const Decision = preload("res://scripts/w27b_decision_preview.gd")
const Preview = preload("res://scripts/w27c_phone_preview.gd")

static func at(m: RefCounted, actor: Dictionary, tile: Vector2i, preview: Dictionary = {}) -> Dictionary:
	var incoming: Dictionary = preview.get("incoming", {})
	if incoming.is_empty(): incoming = Decision.incoming_at(m, actor, tile)
	var cover := int(incoming.cover)
	var seen: int = incoming.sources.size()
	var count: int = incoming.exposed.size()
	var label := Preview.incoming_text(count)
	if label.is_empty():
		label = "⬟ FULL COVER" if cover >= 40 else "◐ HALF COVER" if cover >= 20 else "NO KNOWN FIRE"
	var lines: Array[String] = []
	var outgoing := Preview.outgoing_text(str(preview.get("outgoing_flank", "")))
	if not outgoing.is_empty(): lines.append(outgoing)
	var route := Preview.route_text(preview)
	if not route.is_empty(): lines.append(route)
	if lines.is_empty():
		lines.append("CLEAR ROUTE" if not preview.get("path", []).is_empty() else "%d enemy sightline%s" % [seen, "" if seen == 1 else "s"])
	return {"label":label, "detail":"\n".join(lines), "flanked":not incoming.flanks.is_empty(), "exposed":count > 0, "cover":cover, "seen":seen}
