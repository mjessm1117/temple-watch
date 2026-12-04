extends RefCounted
## Normal difficulty gives a downed soldier a rescue window before death.

static func on_down(m: RefCounted, soldier: Dictionary) -> void:
	var turns := int(m.difficulty.get("bleedout_turns", 0))
	if turns <= 0: return
	soldier.bleedout = turns
	soldier.stable = false

static func player_turn(m: RefCounted) -> void:
	if int(m.difficulty.get("bleedout_turns", 0)) <= 0: return
	for soldier in m.units:
		if str(soldier.get("side", "")) != "player" or str(soldier.get("status", "")) != "down" or bool(soldier.get("stable", false)): continue
		soldier.bleedout = maxi(0, int(soldier.get("bleedout", 0)) - 1)
		if int(soldier.bleedout) == 0:
			soldier.status = "dead"
			m.message("%s bled out before rescue." % soldier.name)
		else:
			m.message("%s is bleeding out: %d turns to rescue." % [soldier.name, int(soldier.bleedout)])
