extends RefCounted
## Short cutaway names sourced from the room descriptions in temple_rooms.gd.
const SHORT := {
	"council": "Council", "war": "War Room", "archives": "Archives",
	"armory": "Armory", "comms": "Comms Hub", "gardens": "Gardens",
	"training": "Training", "barracks": "Barracks", "medical": "Medical",
	"forge": "Forge", "hangar": "Hangar", "works": "Works",
	"under": "Undercity", "u0": "Vault", "u1": "Holocron",
	"u2": "Memorial", "sp0": "Knowledge", "sp1": "Reassure",
	"sp2": "Reconcile", "sp3": "Guidance"
}

static func display_name(info: Dictionary) -> Variant:
	if not bool(info.get("built", false)): return null
	if str(info.id) in ["council", "archives", "training", "medical"]:
		return str(info.name)
	return SHORT.get(str(info.id), str(info.name).left(10))

static func candidates(room: Rect2, label_size: Vector2, safe_area: Rect2) -> Array[Rect2]:
	var center := room.get_center()
	var positions := [
		Vector2(center.x - label_size.x * 0.5, room.position.y - label_size.y - 4),
		Vector2(center.x - label_size.x * 0.5, room.end.y + 4),
		Vector2(center.x - label_size.x * 0.5, room.end.y - label_size.y - 2),
		Vector2(center.x - label_size.x * 0.5, center.y - label_size.y * 0.5),
		Vector2(room.position.x - label_size.x - 4, center.y - label_size.y * 0.5),
		Vector2(room.end.x + 4, center.y - label_size.y * 0.5)
	]
	var result: Array[Rect2] = []
	for position in positions:
		# Keep the fallback near the projected room while respecting the cutaway band.
		var clamped := Vector2(clampf(position.x, safe_area.position.x, safe_area.end.x - label_size.x),
			clampf(position.y, safe_area.position.y, safe_area.end.y - label_size.y))
		var area := Rect2(clamped, label_size)
		if not result.has(area): result.append(area)
	return result
