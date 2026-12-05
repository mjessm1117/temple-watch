extends RefCounted
## Readout data is retained for details; the compact aim bar owns its presentation.
var owner_ref: WeakRef
var h:
	get: return owner_ref.get_ref()
	set(value): owner_ref = weakref(value)
func _refresh_odds() -> void:
	if h.odds_plate == null: return
	if h.g.hud_controls != null and h.g.hud_controls.preview_card26 != null:
		h.g.hud_controls.preview_card26.hide()
	var actor: Dictionary = h.g.mission.unit_by_id(h.g.selected_id)
	var target: Dictionary = h.g.mission.unit_by_id(h.g.target_id)
	var kind: String = h.Targeting22.preview_kind40(h.g)
	var active: bool = kind != "" and h.g.mission.phase == "player" and h.g.mission.result == "" and not actor.is_empty()
	var move_preview: Dictionary = h.g.hud_controls.move_decision
	var moving: bool = not active and h.g.action == "move" and not move_preview.is_empty()
	h.odds_plate.visible = false
	h.unit_plate.visible = true
	if not active and not moving:
		h.feedback.refresh_odds(); return
	h.odds_hit.add_theme_color_override("font_color", Color("f2d99a"))
	h.odds_badge.add_theme_color_override("font_color", Color("e0bd78"))
	if moving:
		h.odds_title.text = "DESTINATION %d, %d" % [h.g.hud_controls.move_destination.x, h.g.hud_controls.move_destination.y]
		h.odds_hit.text = "1 ACTION" if int(move_preview.ap) == 1 else "DASH · 2 AP"
		h.odds_hit.add_theme_color_override("font_color", Color("60b9ff") if int(move_preview.ap) == 1 else Color("ffd16a"))
		var tactical: Dictionary = h.g.hud_controls.move_tactical27
		var cue: Dictionary = preload("res://scripts/w29a_move_cue.gd").at(h.g.mission, actor, h.g.hud_controls.move_destination, tactical)
		h.odds_badge.text = str(cue.label)
		h.odds_badge.add_theme_color_override("font_color", Color("ffbd59") if cue.flanked or cue.exposed else Color("e0bd78"))
		h.odds_modifiers.text = str(cue.detail)
	elif h.g.action in ["shoot", "strike"] and not target.is_empty():
		var data: Dictionary = h.Targeting22.shot_breakdown(h.g.mission, actor, target, h.g.action == "strike", int(actor.get("leap_aim", 0)) if h.g.action == "strike" else 0)
		var decision: Dictionary = h.Targeting22.decision_summary(data, str(target.name), h.g.action == "strike")
		var readout: Dictionary = h.Targeting22.shot_readout(data, actor, target, h.g.action == "strike")
		var damage: Dictionary = preload("res://scripts/shot.gd").damage_preview(actor, target)
		var cost: int = preload("res://scripts/abilities_engine.gd").cost(h.g.mission.abilities[h.g.action], actor)
		h.odds_title.text = "%s > %s" % [str(actor.name), str(target.name)]
		h.odds_hit.text = "%d%% HIT · %d–%d DMG · %d AP" % [int(data.hit), int(damage.normal[0]), int(damage.normal[1]), cost] if readout.legal else str(decision.badge)
		h.odds_badge.text = ("ENDS UNIT TURN · " if bool(h.g.mission.abilities[h.g.action].get("ends_turn", false)) else "") + ("! " if readout.marker != "" else "") + str(decision.badge)
		if h.overlay.size.y > h.overlay.size.x:
			h.odds_hit.text = "%d%% HIT" % int(data.hit) if readout.legal else str(decision.badge)
			h.odds_badge.text += " · %d AP · %d–%d DMG" % [cost, int(damage.normal[0]), int(damage.normal[1])]
		h.odds_modifiers.text = str(readout.text) if readout.legal else "No legal shot from this position."
		h.odds_badge.add_theme_color_override("font_color", Color("ffbd59") if readout.marker != "" else Color("e0bd78"))
	else:
		var definition: Dictionary = h.g.mission.abilities.get(h.g.action, {})
		var destination := str(actor.get("name", "Self")) if kind == "self" else str(target.get("name", "Choose target"))
		if kind.begins_with("tile"):
			destination = "Choose tile" if h.g.preview_tile.x < 0 else "Tile %d,%d" % [h.g.preview_tile.x, h.g.preview_tile.y]
		h.odds_title.text = "%s > %s" % [str(definition.get("name", h.g.action)), destination]
		h.odds_hit.text = h.Targeting22.preview_cost40(h.g).trim_suffix(" · ends unit turn")
		var charge := str(definition.get("charges", ""))
		var note := "%d charges · " % int(actor.get(charge, 0)) if charge != "" else ""
		if bool(definition.get("friendly_fire", false)): note += "ALLIES CAN BE HIT · "
		if bool(definition.get("ends_turn", false)):
			h.odds_badge.text = "ENDS UNIT TURN" + (" · FRIENDLY FIRE" if bool(definition.get("friendly_fire", false)) else " · %d charges" % int(actor.get(charge, 0)) if charge != "" else "")
		else: h.odds_badge.text = note + "CANCEL IS FREE"
		h.odds_modifiers.text = h.g.shot_label.text
	h._layout_readout39()
	h.feedback.refresh_odds()
	h.odds_scroll.show(); h.feedback.details_button.hide()

func _layout_readout39() -> void:
	if is_instance_valid(h.odds_plate): h.odds_plate.hide()

func _readout_input40(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		h.odds_plate.set_meta("last_touch40", Time.get_ticks_msec())
		if event.pressed:
			h.odds_plate.set_meta("touch_start40", event.position)
			h.odds_plate.set_meta("touch_down40", true); h.odds_plate.set_meta("touch_drag40", false)
		else:
			var tap: bool = bool(h.odds_plate.get_meta("touch_down40", false)) and not bool(h.odds_plate.get_meta("touch_drag40", false)) and event.position.distance_to(h.odds_plate.get_meta("touch_start40", event.position)) < 10
			h.odds_plate.set_meta("touch_down40", false)
			if tap: h._toggle("target")
	elif event is InputEventScreenDrag:
		if event.position.distance_to(h.odds_plate.get_meta("touch_start40", event.position)) >= 10: h.odds_plate.set_meta("touch_drag40", true)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and Time.get_ticks_msec() - int(h.odds_plate.get_meta("last_touch40", -1000)) > 700:
		h._toggle("target")
