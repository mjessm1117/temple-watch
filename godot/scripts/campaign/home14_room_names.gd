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
	return SHORT.get(str(info.id), str(info.name).left(10))
