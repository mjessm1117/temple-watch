extends SceneTree
## W40 HUD acceptance. Fixtures change battle state only inside this test process.
const Phone = preload("res://scripts/phone_layout.gd")
const Classes = preload("res://scripts/class_registry.gd")
const Targeting = preload("res://scripts/combat_targeting.gd")
const Ability = preload("res://scripts/abilities_engine.gd")
const Night = preload("res://scripts/hud_night1.gd")
const Markers = preload("res://scripts/w28d_world_markers.gd")
const Picker = preload("res://scripts/w40_backup_picker.gd")
const Decision = preload("res://scripts/storydelivery22_prompt.gd")
var checks := 0
var failures := 0
var game
var hud
var squad: Array[Dictionary] = []
var enemy: Dictionary
var results: Array[Dictionary] = []

class EndProbe extends "res://scripts/game.gd":
	var end_commits := 0
	var ability_requests := 0
	var attack_requests := 0
	func _end_turn() -> void:
		end_commits += 1; mission.turn += 1
	func _use_ability(id: int = -1, tile: Vector2i = Vector2i(-1,-1)) -> void:
		ability_requests += 1; super._use_ability(id, tile)
	func _attack(id: int, mode: String) -> void:
		attack_requests += 1; super._attack(id, mode)

class BackupMission extends RefCounted:
	var phase := "player"
	var units := [{"id":1,"name":"Caller","side":"player"},{"id":2,"name":"Officer Ally","side":"player"},{"id":3,"name":"Enemy","side":"enemy"}]
	func unit_by_id(id: int) -> Dictionary:
		for unit in units:
			if int(unit.id) == id: return unit
		return {}
class BackupGame extends Node:
	var mission = BackupMission.new()
	var selected_id := 1
	var target_id := 3
	var action := "move"
	var playing_enemy_events := false
	var hud_controls = null
	var commits := 0
	var preview_tile := Vector2i(-1,-1)
	var preview_cancels := 0
	func _cancel_order() -> void:
		preview_cancels += 1;action="move";preview_tile=Vector2i(-1,-1)
	var backup := {"caller_id":1,"available":true,"armed":false,"used":false,"helper_id":-1,"mode":"","reason":""}
	func w40_backup_state() -> Dictionary: return backup.duplicate()
	func w40_backup_helpers(_caller: int, _target: int) -> Array:
		return [{"helper_id":2,"name":"Officer Ally","modes":[{"mode":"damage_boost","label":"Support +1","enabled":bool(backup.available),"reason":str(backup.reason)}]}]
	func w40_arm_backup(_caller: int, helper: int, mode: String, _target: int) -> Dictionary:
		commits += 1; backup.armed = true; backup.helper_id = helper; backup.mode = mode; return {"ok":true}
	func w40_cancel_backup(_caller: int) -> Dictionary:
		backup.armed = false; backup.helper_id = -1; backup.mode = ""; return {"ok":true}

func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	results.append({"ok":ok,"label":label})
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func frames(count: int = 4) -> void:
	for i in count: await process_frame
func settle() -> void:
	var until := Time.get_ticks_msec() + 5000
	while game.player_attack_pending and Time.get_ticks_msec() < until: await process_frame
	await frames()
func tap(at: Vector2, emulate: bool = false) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new(); event.index = 0; event.position = at; event.pressed = down
		root.push_input(event, true)
	if emulate:
		for down in [true,false]:
			var event := InputEventMouseButton.new(); event.button_index = MOUSE_BUTTON_LEFT; event.position = at; event.pressed = down
			root.push_input(event,true)
	await frames(2)
func scroll_drag(at: Vector2) -> void:
	var down := InputEventScreenTouch.new(); down.index = 0; down.pressed = true; down.position = at; root.push_input(down,true)
	for i in 14:
		var drag := InputEventScreenDrag.new(); drag.index = 0; drag.position = at + Vector2(0,-float(i+1)*5); drag.relative = Vector2(0,-5); root.push_input(drag,true)
		await create_timer(0.028).timeout
	var up := InputEventScreenTouch.new(); up.index=0; up.pressed=false; up.position=at+Vector2(0,-70); root.push_input(up,true)
	await frames(3)
func button(id: String) -> Button:
	return game.action_buttons.get(id) as Button
# The fixed battle column keeps camera gestures free. All remaining equipped
# actions are reached through More, including disabled rows under Other.
func displayed_action(id: String) -> Button:
	if hud.open_card != "": hud._close(); await frames()
	var source := button(id)
	if source != null and source.is_visible_in_tree(): return source
	await tap(hud.more_button.get_global_rect().get_center())
	check(hud.open_card == "more", "More opens for " + id)
	var row: Button = hud.popup.find_child("MoreAbility_" + id, true, false) as Button
	if row == null and hud.more_other_button.visible:
		await tap(hud.more_other_button.get_global_rect().get_center())
		row = hud.popup.find_child("MoreAbility_" + id, true, false) as Button
	if row != null:
		hud.detail_scroll.ensure_control_visible(row); await frames(3)
	return row

func action_clip(row: Button) -> Rect2:
	var ancestor := row.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer: return ancestor.get_global_rect()
		ancestor = ancestor.get_parent()
	return hud.popup.get_global_rect() if hud.open_card == "more" else hud.ability_tray.get_global_rect()

func readout() -> String:
	return hud.unit_card_readout.text if hud != null else game.hud_controls.night.vitals_label.text
func resources(actor: Dictionary) -> Array:
	return [actor.ap,actor.get("ammo",-1),actor.get("focus_left",0),actor.get("medpacs",0),actor.get("grenades",0),actor.get("cooldowns",{}).duplicate(true)]
func select(actor: Dictionary) -> void:
	if hud != null and hud.open_card != "": hud._close()
	game.selected_id = int(actor.id); game.action="move"; game.target_id=-1; game.preview_tile=Vector2i(-1,-1)
	game._refresh(); await frames()
func configure_fixture() -> void:
	var m = game.mission
	for y in range(1,20):
		for x in range(1,20): m.set_tile(Vector2i(x,y),"_")
	var old: Array = m.living("player")
	squad.assign(old.slice(0,2))
	m._spawn("medic",4,6,-1); squad.append(m.units.back())
	for i in squad.size():
		var actor: Dictionary = squad[i]
		var cls: String = ["Guardian","Trooper","Medic"][i]
		actor.name = ["Kira","Rhal","Medic"][i]; actor.class_name = cls
		actor.kit = Classes.class_data(cls).get("kit",[]).duplicate()
		var signature := str(Classes.class_data(cls).get("signature",""))
		if m.abilities.has(signature) and not bool(m.abilities[signature].get("passive",false)) and signature not in actor.kit: actor.kit.append(signature)
		if i > 0:
			for id in ["reload","medpac","grenade"]:
				if id not in actor.kit: actor.kit.append(id)
			actor.ammo=4; actor.clip=4; actor.range=7
		actor.ap=8; actor.max_ap=8; actor.hp=10; actor.max_hp=10; actor.armor=2
		actor.focus=20; actor.focus_left=18; actor.medpacs=2; actor.grenades=2; actor.cooldowns={}
		actor.x=4+i; actor.y=5; actor.concealed=false
	enemy=m.living("enemy")[0]
	for other in m.living("enemy"):
		other.x=18; other.y=18
	enemy.x=6; enemy.y=6; enemy.hp=100; enemy.max_hp=100; enemy.awake=true; enemy.spotted=true; enemy.armor=0
	m.phase="player"; m.result=""; m.chain_momentum=0
	game.action_camera=false; game.demo_mode=true; game.set_process(false)

func kit_checks(size: Vector2i) -> void:
	for index in [0,1,2,0]:
		var actor: Dictionary = squad[index]; await select(actor)
		var stale_ids: Array[String] = []
		for id in game.action_buttons:
			var source: Button = button(str(id))
			var allowed: bool = str(id) in actor.kit or str(id) in ["move","medpac","revive"] or str(id) == "free" and not game.mission.modern
			if bool(source.get_meta("battle13_available", false)) and not allowed: stale_ids.append(str(id))
		check(stale_ids.is_empty(), "%s %s excludes previous kit metadata: %s" % [size,actor.name,stale_ids])
		for id in actor.kit:
			if not game.mission.abilities.has(id) or bool(game.mission.abilities[id].get("passive",false)): continue
			var source := await displayed_action(str(id))
			check(source != null and source.is_visible_in_tree(), "%s %s equipped %s reachable in column or More" % [size,actor.name,id])
			if source == null: continue
			var box := source.get_global_rect()
			var css_ratio: Vector2 = Vector2(size) / game.get_viewport().get_visible_rect().size
			check(box.size.x*css_ratio.x >= 43.9 and box.size.y*css_ratio.y >= 43.9, "%s %s target >=44 CSS px" % [size,id])
			check(action_clip(source).grow(1).encloses(box), "%s %s entire action reachable after scrolling" % [size,id])
		hud._close(); await frames()
		check(readout().contains(str(actor.name)) and readout().contains("HP") and readout().contains("ARM"), "%s selected %s status shows name/HP/armor" % [size,actor.name])
		var hp_before: int=actor.hp; actor.hp-=2; game._refresh(); await frames()
		check(readout().contains("%d/%d" % [actor.hp,actor.max_hp]), "%s status updates damage" % size)
		actor.hp=hp_before; game._refresh(); await frames()
		check(readout().contains("%d/%d" % [actor.hp,actor.max_hp]), "%s status updates heal" % size)
	var boxes: Array[Rect2]=[]
	var overlapping := false
	for id in game.action_buttons:
		var source:=button(str(id))
		if not source.is_visible_in_tree(): continue
		var box:=source.get_global_rect()
		for prior in boxes:
			if prior.intersects(box): overlapping = true
		boxes.append(box)
	check(not overlapping, "%s persistent commands have no duplicate overlapping rectangles" % size)
	hud.ability_scroll.scroll_vertical=0
	check(game.get_viewport().get_visible_rect().encloses(hud.unit_plate.get_global_rect()), "%s persistent status within viewport" % size)
	var hit_boxes: Array[Rect2] = []
	var conflicts: Array[String] = []
	for control in game.overlay.find_children("*", "Button", true, false):
		if not control.is_visible_in_tree(): continue
		var clipped := false
		var ancestor = control.get_parent()
		while ancestor != null and ancestor != game.overlay:
			if ancestor is ScrollContainer and not ancestor.get_global_rect().encloses(control.get_global_rect()): clipped = true
			ancestor = ancestor.get_parent()
		if clipped: continue
		var box: Rect2 = control.get_global_rect()
		for prior in hit_boxes:
			if prior.intersects(box): conflicts.append(str(control.name))
		hit_boxes.append(box)
	check(conflicts.is_empty(), "%s all visible button hit rectangles are distinct: %s" % [size,conflicts])

func targeting_checks(size: Vector2i) -> void:
	var actor: Dictionary=squad[1]; await select(actor)
	actor.ammo=0; game._refresh(); await frames()
	check(button("shoot").visible and button("shoot").disabled and button("shoot").disabled_reason=="Reload first", "%s empty Shoot visible with Reload first" % size)
	var order_before: int=button("reload").get_index()
	var aim=game.hud_controls.aim_ui
	for mode in ["reload","medpac","grenade","suppress"]:
		actor.ap=8; actor.ammo=0 if mode=="reload" else 4; actor.hp=8; actor.medpacs=2; actor.grenades=2; actor.cooldowns={}
		game._refresh(); await frames()
		var before:=resources(actor)
		Targeting.choose_action40(game,mode); await frames()
		check(aim.panel.visible and resources(actor)==before, "%s %s selection previews without cost" % [size,mode])
		var ends_unit_turn: bool = bool(game.mission.abilities[mode].get("ends_turn", false))
		check(Targeting.preview_cost40(game).contains("ends unit turn")==ends_unit_turn, "%s %s cost preview states ends-unit-turn rule" % [size,mode])
		check(hud.odds_plate.is_visible_in_tree() and hud.odds_badge.text.contains("ENDS UNIT TURN")==ends_unit_turn, "%s %s compact preview shows accurate unit-turn consequence" % [size,mode])
		check(hud.unit_plate.is_visible_in_tree() and readout().contains("ARM"), "%s %s targeting retains HP/armor" % [size,mode])
		check(not hud.unit_plate.get_global_rect().intersects(aim.panel.get_global_rect()), "%s %s status and confirmation do not overlap" % [size,mode])
		check(aim.target_row.is_visible_in_tree() and game.get_viewport().get_visible_rect().encloses(aim.target_row.get_global_rect()), "%s %s target list remains reachable" % [size,mode])
		check(not hud.end_button.is_visible_in_tree() or not hud.end_button.get_global_rect().intersects(aim.confirm.get_global_rect()), "%s %s End Turn cannot share confirm" % [size,mode])
		check(game.get_viewport().get_visible_rect().encloses(aim.confirm.get_global_rect()) and game.get_viewport().get_visible_rect().encloses(aim.cancel.get_global_rect()), "%s %s confirm/cancel in viewport" % [size,mode])
		if mode=="grenade": aim._cycle40(1); await frames()
		elif mode!="reload": aim._cycle40(1); await frames()
		check(resources(actor)==before, "%s %s target changes free" % [size,mode])
		if mode in ["reload","medpac","grenade"]:
			hud._toggle("target");await frames()
			var popup_rect: Rect2=hud.popup.get_global_rect()
			check(game.get_viewport().get_visible_rect().encloses(popup_rect),"%s %s details remain within viewport" % [size,mode])
			check(not popup_rect.intersects(hud.unit_plate.get_global_rect()) and not popup_rect.intersects(aim.panel.get_global_rect()) and not popup_rect.intersects(aim.target_row.get_global_rect()),"%s %s details clear status/confirm/targets" % [size,mode])
			var close_button: Button=null
			for control in hud.popup_body.find_children("*","Button",true,false):
				if control.text=="CLOSE": close_button=control;break
			check(close_button!=null,"%s %s details have explicit close" % [size,mode])
			if close_button!=null:
				hud.detail_scroll.ensure_control_visible(close_button);await frames()
				check(hud.detail_scroll.get_global_rect().encloses(close_button.get_global_rect()),"%s %s detail close reachable" % [size,mode])
				await tap(close_button.get_global_rect().get_center())
			check(hud.open_card=="" and resources(actor)==before,"%s %s closing details preserves preview resources" % [size,mode])
		game._cancel_order(); await frames()
		check(resources(actor)==before and not aim.panel.visible, "%s %s cancel free" % [size,mode])
	# A legal ordinary melee attack remains available independently of empty Shoot/Momentum.
	actor.ap=8; actor.ammo=0; actor.kit.append("strike"); enemy.x=actor.x; enemy.y=actor.y+1
	game._refresh(); await frames()
	var strike := await displayed_action("strike")
	check(strike != null and strike.is_visible_in_tree() and not strike.disabled and game.mission.chain_momentum==0, "%s ordinary Strike available without Shoot/Momentum" % size)
	hud._close(); Targeting.choose_action40(game,"strike"); await frames()
	check(hud.odds_badge.is_visible_in_tree() and hud.odds_badge.text.contains("ENDS UNIT TURN"), "%s Strike preview warns it ends the unit turn" % size)
	check(game.shot_label.text.contains("1 AP") and game.shot_label.text.contains("ends unit turn") and not game.shot_label.text.contains("2 AP"), "%s detailed Strike cost agrees with compact preview" % size)
	var before_attacks: int=game.attack_requests
	aim._confirm(); aim._confirm(); await settle()
	check(game.attack_requests==before_attacks+1 and actor.ap<8, "%s Strike confirms exactly once" % size)
	actor.kit.erase("strike"); game._cancel_order(); actor.ap=8; actor.ammo=4; game._refresh(); await frames()
	check(button("reload").get_index()==order_before, "%s stable reload position" % size)

func reload_edges() -> void:
	var actor: Dictionary=squad[1]; await select(actor)
	for after_scroll in [false,true]:
		for edge in ["center","left","right","top","bottom"]:
			actor.ap=8; actor.ammo=0; actor.cooldowns={}; game._refresh(); await frames()
			var row := await displayed_action("reload")
			check(row != null, "Reload has an overflow row")
			if row == null: continue
			if after_scroll:
				hud.detail_scroll.scroll_vertical=0; await frames()
				await scroll_drag(hud.detail_scroll.get_global_rect().get_center())
				hud.detail_scroll.ensure_control_visible(row); await frames(3)
			check(action_clip(row).encloses(row.get_global_rect()), "Reload row fully exposed before edge tap")
			var box:=row.get_global_rect(); var at:=box.get_center()
			if edge=="left": at.x=box.position.x+6
			if edge=="right": at.x=box.end.x-6
			if edge=="top": at.y=box.position.y+6
			if edge=="bottom": at.y=box.end.y-6
			var before: int=game.ability_requests
			await tap(at,true)
			check(game.action=="reload" and actor.ammo==0 and actor.ap==8, "Reload %s scroll=%s tap opens free preview" % [edge,after_scroll])
			var aim=game.hud_controls.aim_ui
			await tap(aim.confirm.get_global_rect().get_center(),true); await settle()
			check(game.ability_requests==before+1 and actor.ammo==actor.clip and actor.ap==7, "Reload %s scroll=%s commits refill/AP exactly once" % [edge,after_scroll])
			game._cancel_order(); game._refresh(); await frames()
			check(button("shoot").disabled_reason!="Reload first" and not readout().contains("Reload first") and readout().contains("7/8"), "Reload %s scroll=%s ammo/AP/reasons refresh together" % [edge,after_scroll])

func decision_checks(size: Vector2i) -> void:
	await select(squad[1]); squad[1].ammo=4; squad[1].ap=8; game._refresh()
	var chosen: Array[String]=[]
	var decision:=Decision.new()
	decision.present(game,{"name":"Gate orders","text":"Hold the line while reinforcements arrive.","choices":[{"id":"hold","label":"Hold position"},{"id":"advance","label":"Advance carefully"}]},func(id: String): chosen.append(id))
	await frames()
	var snapshot:=decision.snapshot40()
	check(snapshot.observed and snapshot.visible and snapshot.ready, "%s decision probe explicitly observes readiness" % size)
	for option in decision.choices:
		check(option.is_visible_in_tree() and option.size.y>=44 and game.get_viewport().get_visible_rect().encloses(option.get_global_rect()), "%s decision choice reachable" % size)
	Targeting.choose_action40(game,"shoot"); await frames()
	check(not decision.visible and decision.snapshot40().deferred and game.hud_controls.aim_ui.panel.visible, "%s Turn Decision defers during Shoot/Aim" % size)
	check(hud.unit_plate.is_visible_in_tree() and game.hud_controls.aim_ui.confirm.is_visible_in_tree(), "%s deferred decision leaves targeting/status visible" % size)
	game._cancel_order(); await frames()
	check(decision.visible and decision.snapshot40().ready, "%s cancel restores ready decision" % size)
	await tap(decision.choices[0].get_global_rect().get_center()); await frames()
	check(chosen.size()==1 and not decision.visible, "%s decision resolves once through choice tap" % size)
	decision.close(); await frames()

func end_turn_check() -> void:
	await select(squad[1]); squad[1].ap=2; game._refresh(); await frames()
	var before: int=game.end_commits
	await tap(hud.end_button.get_global_rect().get_center())
	check(hud.end_confirm and hud.bar_flow.end_notice.visible, "End Turn arm has visible notice")
	var before_resources:=resources(squad[1])
	await tap(hud.bar_flow.end_cancel40.get_global_rect().get_center())
	check(not hud.end_confirm and game.end_commits==before and resources(squad[1])==before_resources,"explicit End Turn cancel is free")
	await tap(hud.end_button.get_global_rect().get_center())
	await create_timer(6.1).timeout
	check(not hud.end_confirm and not game.end_turn_armed and not hud.bar_flow.end_notice.visible and not hud.bar_flow.end_cancel40.is_visible_in_tree(), "End Turn confirmation expires and hides its warning")
	await tap(hud.end_button.get_global_rect().get_center()); await frames()
	check(hud.end_confirm and game.end_commits==before and hud.end_button.text=="END TURN?", "Expired confirmation requires a fresh first tap")
	await tap(hud.end_button.get_global_rect().get_center()); await frames()
	check(game.end_commits==before+1 and not hud.end_confirm, "End Turn fresh confirm commits once")

func objective_marker_checks() -> void:
	var m=game.mission
	var saved_spec: Dictionary=m.spec.duplicate(true); var saved_state: Dictionary=m.objective_state.duplicate(true)
	m.spec.family="defend"; m.spec.first_mission=true; m.spec.objective={"points":[[5,5]],"zone_radius":2,"hold_turns":6,"name":"Gate"}
	m.objective_state={"phase":"primary","relay_hp":16,"held":2,"overrun":1,"clock_start":0,"evac_start":0}
	for u in m.living("player"): u.x=18; u.y=18
	for u in m.living("enemy"): u.x=18; u.y=18
	squad[0].x=5;squad[0].y=5
	var enemies: Array=m.living("enemy"); enemies[0].x=5;enemies[0].y=6;enemies[1].x=6;enemies[1].y=5
	var cue:=Night.objective_cue(m)
	check(cue.contested and cue.allies==1 and cue.hostiles==2 and cue.held==2, "opening contested count uses hostiles > allies and >=2")
	check(cue.summary.contains("16 HP") and cue.summary.contains("2/6") and cue.detail.contains("6 uncontested enemy-phase endings") and cue.detail.contains("3 consecutive"), "objective explains HOLD/gate HP/stall/loss grace")
	squad[1].x=4;squad[1].y=5
	check(not Night.objective_cue(m).contested, "opening equal numbers are uncontested")
	preload("res://scripts/mission_objectives.gd").enemy_end(m)
	check(int(m.objective_state.held)==3 and int(m.objective_state.overrun)==0,"uncontested enemy ending advances HOLD and clears streak")
	squad[1].x=18;squad[1].y=18
	preload("res://scripts/mission_objectives.gd").enemy_end(m)
	check(int(m.objective_state.held)==3 and int(m.objective_state.overrun)==1,"contested enemy ending stalls HOLD")
	preload("res://scripts/mission_objectives.gd").enemy_end(m)
	preload("res://scripts/mission_objectives.gd").enemy_end(m)
	check(m.result=="loss","third consecutive contested ending loses opening gate")
	m.result=""
	m.spec=saved_spec;m.objective_state=saved_state
	var camera_transform: Transform3D = game.camera.global_transform
	var selected_view: Node3D = game.views[int(squad[0].id)]
	var focus: Vector3 = selected_view.global_position + Vector3.UP
	var ray: Vector3 = (game.camera.global_position - focus).normalized()
	var cover := MultiMeshInstance3D.new(); cover.name="TestFullCover33"
	cover.material_override = preload("res://scripts/w33d_readability.gd").shield_material()
	cover.multimesh=MultiMesh.new();cover.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	cover.multimesh.mesh=preload("res://scripts/w33d_readability.gd").shield_mesh(true,1.10);cover.multimesh.instance_count=1
	game.add_child(cover)
	for dpr in [2,3]:
		Phone.test_scale=dpr; Phone.test_window_size=Vector2i(844,390)*dpr
		var prior_projected_scale := 0.0
		for distance in [12.0,28.0]:
			game.camera.global_position=focus+ray*distance;game.camera.look_at(focus)
			var projected_scale:=Markers.pixels_per_world(game.camera,focus)
			if prior_projected_scale>0: check(not is_equal_approx(projected_scale,prior_projected_scale),"DPR%d near/far camera changes actual projected scale" % dpr)
			prior_projected_scale=projected_scale
			var safe: Rect2=hud.hud_safe_rect28()
			cover.multimesh.set_instance_transform(0,Transform3D(Basis.IDENTITY,game.camera.project_position(safe.get_center(),10)))
			Markers.update(game,hud)
			var css_scale:=Markers.css_to_view(game)
			for marker in game.get_meta("w40_marker_geometry",[]):
				var view=game.views[marker.id]
				var projected_css: float=view.side_badge26.pixel_size*view.side_badge26.texture.get_width()*Markers.pixels_per_world(game.camera,view.side_badge26.global_position)/css_scale.x
				check(is_equal_approx(projected_css,24.0),"DPR%d distance%s projected pip is24 CSS px" % [dpr,distance])
				if marker.visible: check(marker.map.encloses(marker.rect),"DPR%d distance%s complete pip stays outside HUD" % [dpr,distance])
			Markers._update_cover_markers(game,safe,css_scale,[])
			# Dummy renderer does not retain MultiMesh transforms. Validate the CPU
			# transform against real perspective projection; WebKit proves rendering.
			var world: Vector3=game.camera.project_position(safe.get_center(),10)
			var mesh_width: float=cover.multimesh.mesh.get_aabb().size.x
			var scale_value:=Markers.cover_scale(game.camera,world,mesh_width,css_scale.x)
			var width: float=scale_value*mesh_width*Markers.pixels_per_world(game.camera,world)/css_scale.x
			check(cover.material_override.billboard_keep_scale and absf(width-16.0)<0.1,"DPR%d distance%s CPU cover transform projects16 CSS px (%.2f, map %s)" % [dpr,distance,width,safe])
	cover.queue_free();game.camera.global_transform=camera_transform
	var map:=Rect2(10,10,300,200)
	check(not Markers.inside_map(Markers.marker_rect(Vector2(10,40),Vector2(24,10),Vector2.ONE),map), "partial marker at HUD boundary is culled")

func backup_checks() -> void:
	var probe:=BackupGame.new(); root.add_child(probe)
	var host: Control=hud.overlay
	probe.hud_controls=game.hud_controls
	var picker:=Picker.new(); host.add_child(picker); picker.setup(probe,host); probe.action="shoot";picker.open_picker(); await frames()
	check(probe.preview_cancels==1 and probe.action=="move","backup picker first cancels targeting freely")
	var helper: Button=picker.choices.get_child(0)
	picker.scroll.ensure_control_visible(helper);await frames()
	var base_map: Rect2=preload("res://scripts/hud_phone_layout.gd").boxes(host.size).map
	base_map.position+=host.global_position
	check(base_map.encloses(picker.panel.get_global_rect()),"backup sheet fits map without covering status/confirm")
	check(picker.scroll.get_global_rect().encloses(helper.get_global_rect()) and helper.size.y>=44,"backup named helper row reachable at44px after scroll (row %s, scroll %s)" % [helper.get_global_rect(),picker.scroll.get_global_rect()])
	check(picker.badge.visible and picker.badge.text == "BACKUP\nREADY" and picker.badge.get_meta("caller_id") == 1 and picker.badge.tooltip_text.begins_with("Caller ·"), "backup badge shows readiness and identifies the scheduled caller")
	picker._choose(1,2,"damage_boost"); picker._choose(1,2,"damage_boost")
	check(probe.commits==1 and picker.snapshot().chosen_text.contains("Officer Ally") and picker.snapshot().chosen_text.contains("+1"), "backup explicit helper/support bonus and duplicate guard")
	probe.backup.reason="Helper no longer has sight";probe.backup.available=false;probe.backup.armed=false;probe.backup.last_reason="Helper invalidated";picker.refresh()
	check(picker.feedback.text.contains("Helper invalidated"), "backup helper invalidation preserves exact reason")
	probe.backup.caller_id=2;picker.refresh()
	check(picker.badge.get_meta("caller_id") == 2 and picker.badge.tooltip_text.begins_with("Officer Ally ·") and picker.badge.tooltip_text.contains("Helper no longer has sight"), "backup caller invalidation follows API rotation and exposes the reason")
	probe.preview_tile=Vector2i(4,5);picker._process(0.2)
	check(not picker.is_open,"new tile preview closes helper sheet")
	picker.open_picker()
	probe.selected_id=2;picker._process(0.2)
	check(not picker.is_open, "backup picker closes on selection context change")
	picker.badge.queue_free();picker.panel.queue_free();picker.queue_free();probe.queue_free();await frames()

func resize_to(size: Vector2i,dpr: int) -> void:
	Phone.test_touch=1;Phone.test_mobile=1;Phone.test_scale=dpr;Phone.test_window_size=size*dpr
	root.size=size;root.content_scale_size=size;root.content_scale_factor=1.0
	await frames(10)
	if game!=null:
		game.hud_controls._resize40(); await frames(10); hud=game.hud_controls.phone

func desktop_safe_checks() -> void:
	var controls = game.hud_controls
	var actor: Dictionary = squad[1]
	await select(actor)
	for state in ["toolbar", "aim", "decision", "helper"]:
		var prompt = null
		if state == "aim":
			actor.ammo = 0; actor.ap = 8; Targeting.choose_action40(game, "reload")
		elif state == "decision":
			game._cancel_order()
			prompt = Decision.new()
			prompt.present(game,{"name":"Desktop","text":"Choose a safe position.","choices":[{"id":"hold","label":"Hold position"}]},func(_id): pass)
		elif state == "helper": controls.backup_picker40.open_picker()
		await frames(6)
		if state == "toolbar":
			# Exercise safe board calculations with an oversized bottom panel.
			controls.desktop_bottom.offset_top = -268
			check(controls.desktop_bottom.size.y > 250, "desktop fixture expands toolbar beyond old fixed exclusion")
		var safe: Rect2 = controls.hud_safe_rect28()
		check(safe.has_area() and game.get_viewport().get_visible_rect().encloses(safe), "desktop %s safe board is nonempty and inside viewport" % state)
		var occupied: Array = [controls.left_panel, controls.right_panel, controls.desktop_bottom, controls.bar.row, controls.aim_ui.panel, controls.aim_ui.target_row, controls.backup_picker40.panel, prompt]
		for control in occupied:
			if is_instance_valid(control) and control.is_visible_in_tree():
				check(not safe.intersects(control.get_global_rect()), "desktop %s safe board clears %s" % [state,control.name])
		if is_instance_valid(prompt): prompt.close(); await frames()
	controls.backup_picker40.close_picker()
	game._cancel_order(); await frames()

func rebuild_checks() -> void:
	for iteration in 2:
		game._cancel_order()
		Phone.test_touch=0;Phone.test_mobile=0;Phone.test_scale=1;Phone.test_window_size=Vector2i(1426,1003)
		root.size=Vector2i(1426,1003);root.content_scale_size=root.size
		game.hud_controls._resize40();await frames(12)
		check(game.hud_controls.phone==null,"rotation cycle %d returns to desktop" % iteration)
		await resize_to(Vector2i(844,390),3)
		check(hud!=null and game.overlay.find_children("PhoneBattleHUD","Control",true,false).size()==1,"rotation cycle %d creates exactly one phone HUD" % iteration)
		var lighting_owners := 0
		for node in game.get_children():
			if node.get_script()==preload("res://scripts/cine15_lighting.gd"): lighting_owners+=1
		check(lighting_owners==1,"rotation cycle %d has one aim-lighting owner (%d)" % [iteration,lighting_owners])
		check(game.overlay.find_children("HudMonitor40","Timer",true,false).size()==1,"rotation cycle %d has one refresh timer" % iteration)

func radio_checks() -> void:
	game._cancel_order()
	for size in [Vector2i(844,390), Vector2i(390,844)]:
		await resize_to(size,3)
		var comms = game.get_meta("story_comms")
		if hud.alerts != null: hud.alerts.queue.clear(); hud.alerts.remaining = 0
		comms.show_radio("Kira", "Kira", "Hold here. The squad has a clear path to the extraction zone.", 2)
		await frames(6)
		var card: Control = hud.alerts.card if size.y > size.x and hud.alerts != null else comms.card
		check(card.is_visible_in_tree(), "%s radio stays visible" % size)
		check(game.get_viewport().get_visible_rect().encloses(card.get_global_rect()), "%s radio fits viewport after orientation change" % size)
		for control in [hud.ability_tray,hud.unit_plate,hud.end_button,hud.camera_rail]:
			check(not card.get_global_rect().intersects(control.get_global_rect()), "%s radio clears %s" % [size,control.name])
		for label in card.find_children("*","Label",true,false):
			check(card.get_global_rect().encloses(label.get_global_rect()), "%s radio text remains inside its card" % size)
		card.hide()

func run() -> void:
	for connection in root.size_changed.get_connections():
		if connection.callable.get_object()==root.get_node_or_null("Graphics"): root.size_changed.disconnect(connection.callable)
	preload("res://scripts/campaign/strat_preferences.gd").set_value("motion",false)
	RescueSettings.set_battle_value("auto_select",false)
	await resize_to(Vector2i(1426,1003),2)
	Phone.test_touch=0;Phone.test_mobile=0
	game=load("res://scenes/rescue.tscn").instantiate();game.set_script(EndProbe);root.add_child(game);await frames(12)
	configure_fixture()
	check(game.hud_controls.phone==null,"1426x1003 non-touch desktop smoke chooses desktop")
	await desktop_safe_checks()
	await resize_to(Vector2i(1426,1003),2)
	hud=game.hud_controls.phone
	check(hud!=null,"touch fold gets phone HUD")
	if hud==null: print("W40 HUD: %d checks, %d failures" % [checks,failures]);quit(1);return
	for size in [Vector2i(1426,1003),Vector2i(844,390),Vector2i(956,440),Vector2i(390,844)]:
		await resize_to(size,3 if size.x in [844,390] else 2)
		check(game.overlay.find_children("PhoneBattleHUD","Control",true,false).size()==1,"%s exactly one phone subtree after rotation" % size)
		await kit_checks(size);await targeting_checks(size)
		if size.x in [1426,844]: await decision_checks(size)
	await resize_to(Vector2i(844,390),3)
	await reload_edges();await end_turn_check();await rebuild_checks();objective_marker_checks();await backup_checks();await radio_checks()
	game.queue_free();hud=null;game=null;squad.clear();enemy={};await frames()
	print("W40 HUD: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
