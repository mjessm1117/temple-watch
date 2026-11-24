extends SceneTree

const Mission = preload("res://scripts/combat_mission.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const Preview = preload("res://scripts/w27b_decision_preview.gd")
const RouteText = preload("res://scripts/w27c_phone_preview.gd")
const Readability = preload("res://scripts/w33d_readability.gd")
const Shot = preload("res://scripts/shot.gd")
const Targeting = preload("res://scripts/combat_targeting.gd")

const START := Vector2i(5, 10)
const DESTINATION := Vector2i(6, 10)
const ENEMY := Vector2i(11, 10)
const WALL := Vector2i(8, 10)
const AMBER := Color("ffbd59")

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W39 READOUT: " + label)

func fixture(m: RefCounted) -> Array[Dictionary]:
	var actor: Dictionary = m.living("player").filter(func(unit: Dictionary) -> bool: return str(unit.kind) == "soldier")[0]
	var target: Dictionary = m.living("enemy")[0]
	for unit in m.units:
		if unit != actor and unit != target: unit.hp = 0
	for y in range(8, 13):
		for x in range(4, 13):
			m.set_tile(Vector2i(x, y), ".")
	actor.merge({"x": START.x, "y": START.y, "ap": 2, "ammo": 4, "aim": 96, "crit": 10, "range": 8, "damage": [3, 6]}, true)
	target.merge({"x": ENEMY.x, "y": ENEMY.y, "hp": 7, "max_hp": 9, "armor": 3, "range": 8, "defense": 4, "awake": true, "spotted": true, "overwatch": false}, true)
	return [actor, target]

func verify_equation(data: Dictionary, actor: Dictionary, target: Dictionary, card: String, label: String) -> void:
	var displayed := card.split("\n")
	check(card.contains("CAP") and card.contains("FINAL HIT %d%%" % int(data.hit)), label + " final hit and cap")
	check(displayed.has("CRIT %d%% (on hit)" % int(data.crit)), label + " separate crit chance")
	for line in data.lines:
		var title := str(line[0])
		var value := int(line[1])
		match title:
			"Base aim": check(card.contains("BASE %d" % value), label + " base aim")
			"Full cover", "Half cover", "No cover": check(card.contains("COVER %+d" % value), label + " effective cover")
			"High ground", "High ground aim", "Target high ground defense": check(card.contains("HEIGHT %+d" % value), label + " height aim")
			"Range": check(card.contains("RANGE %+d" % value), label + " range")
			"Flank aim": check(card.contains("FLANK %+d" % value), label + " flank aim")
			"Flanking critical chance", "Hunker blocks flank critical": pass
			_:
				if value != 0: check(card.contains("%s %+d" % [title.to_upper(), value]), label + " " + title.to_lower())
	var damage := Shot.damage_preview(actor, target)
	check(card.contains("AFTER ARMOR %d" % int(damage.armor)), label + " armor")
	check(card.contains("NORMAL %d–%d" % damage.normal), label + " normal damage after armor")
	check(card.contains("CRIT DAMAGE %d–%d" % damage.critical), label + " critical damage after armor")
	check(card.contains("TARGET HP %d/%d" % [target.hp, target.max_hp]), label + " target HP")

func verify_shot(m: RefCounted, actor: Dictionary, target: Dictionary, label: String, cover: int, marker: String, legal: bool = true) -> void:
	var data := Shot.calculate(m, actor, target)
	var chip := Targeting.target_chip(data)
	var readout := Targeting.shot_readout(data, actor, target)
	check(int(data.cover) == cover, label + " fixture cover")
	check(bool(data.los and data.range_ok) == legal, label + " fixture legality")
	check(bool(readout.legal) == legal and str(readout.marker) == marker, label + " card marker and legality")
	if not legal:
		check(chip == ("BLOCKED" if not data.los else "OUT OF RANGE"), label + " chip hides exposure marker")
		return
	check(chip.contains("! " + marker) if not marker.is_empty() else not chip.contains("!"), label + " chip exposure marker")
	check(chip.contains("%d%% HIT" % int(data.hit)), label + " chip hit chance")
	verify_equation(data, actor, target, readout.text, label)
	var raw := 0
	var flank_aim := 0
	for line in data.lines:
		var name := str(line[0]).to_lower()
		if "crit" in name: continue
		raw += int(line[1])
		if "flank" in name: flank_aim += int(line[1])
	check(readout.equation.contains("CAP %+d" % (int(data.hit) - raw)), label + " hit cap adjustment")
	check(readout.equation.contains("FLANK %+d" % flank_aim), label + " flank aim displayed separately from crit")

func shot_cases() -> void:
	var m := Mission.new()
	var units := fixture(m)
	var actor := units[0]
	var target := units[1]
	var west := ENEMY + Vector2i.LEFT
	m.set_tile(west, "c")
	verify_shot(m, actor, target, "protected half", 20, "")
	m.set_tile(west, "#")
	verify_shot(m, actor, target, "protected full", 40, "")
	m.set_tile(west, ".")
	verify_shot(m, actor, target, "open target", 0, "FLANKED" if bool(Shot.calculate(m, actor, target).flanked) else "EXPOSED")
	m.set_tile(ENEMY + Vector2i.DOWN, "c")
	verify_shot(m, actor, target, "flanked target", 0, "FLANKED")
	m.set_tile(START, "^")
	verify_shot(m, actor, target, "shooter high ground", 0, "FLANKED")
	m.set_tile(START, ".")
	m.set_tile(WALL, "#")
	verify_shot(m, actor, target, "blocked line", 0, "", false)
	m.set_tile(WALL, ".")
	actor.range = 3
	verify_shot(m, actor, target, "out of range", 0, "", false)

func route_cover(m: RefCounted) -> void:
	m.set_tile(DESTINATION + Vector2i.UP, "c")
	m.set_tile(DESTINATION + Vector2i.DOWN, "#")
	m.set_tile(ENEMY + Vector2i.DOWN, "c")

func move_cases() -> void:
	var m := Mission.new()
	var units := fixture(m)
	var actor := units[0]
	var target := units[1]
	target.overwatch = true
	route_cover(m)
	var preview := Preview.build(m, int(actor.id), DESTINATION)
	var route_text := RouteText.move_text(preview)
	check(preview.incoming_exposed == 1 and route_text.contains("EXPOSED TO 1 ENEMY"), "move labels the incoming threat")
	check(preview.outgoing_flank == str(target.name) and route_text.contains("YOU FLANK " + str(target.name)), "move names the outgoing flank target")
	check(preview.first_danger.tile == DESTINATION and route_text.contains("FIRST DANGER · OVERWATCH " + str(target.name)), "first danger names the overwatch source and route tile")
	check(not route_text.contains("FLANK +"), "move omits ambiguous flank count")
	var reach := m.paths(actor, int(actor.mob))
	var marks := Readability.cover_marks(m, reach.costs, DESTINATION)
	check(marks.half.has(Vector3(DESTINATION.x, 0.58, DESTINATION.y - 0.44)), "half cover shield on destination's north edge")
	check(marks.full.has(Vector3(DESTINATION.x, 0.58, DESTINATION.y + 0.44)), "full cover shield on destination's south edge")
	check(marks.full.size() + marks.half.size() <= 3, "preview caps destination and nearby shields")
	for at in marks.full + marks.half:
		var marked_tile := Vector2i(roundi(at.x), roundi(at.z))
		check(marked_tile == DESTINATION or marked_tile.distance_squared_to(DESTINATION) >= 4, "nearby shield does not crowd destination")
	actor.range = 3
	preview = Preview.build(m, int(actor.id), DESTINATION)
	check(str(preview.outgoing_flank).is_empty() and not RouteText.move_text(preview).contains("YOU FLANK"), "no outgoing flank promise out of range")
	actor.range = 8
	m.set_tile(WALL, "#")
	preview = Preview.build(m, int(actor.id), DESTINATION)
	check(str(preview.outgoing_flank).is_empty() and not RouteText.move_text(preview).contains("YOU FLANK"), "no outgoing flank promise through blocked line")

func frames(count: int) -> void:
	for i in count: await process_frame

func check_bounds(control: Control, bounds: Rect2, label: String) -> void:
	var rect := control.get_global_rect()
	check(control.is_visible_in_tree() and rect.has_area() and bounds.encloses(rect), "%s visible inside safe bounds (%s)" % [label, rect])

func phone_case(size: Vector2i, hud_scale: float = 1.0) -> void:
	DisplayServer.window_set_size(size)
	Phone.test_window_size = size
	root.size = size
	root.content_scale_size = size
	var view := SubViewport.new()
	view.size = Vector2i(Vector2(size) / hud_scale)
	root.add_child(view)
	var game = load("res://scenes/rescue.tscn").instantiate()
	view.add_child(game)
	await frames(10)
	game.demo_mode = true
	game.set_process(false)
	var hud = game.hud_controls.phone
	var label := "%dx%d HUD %.1fx" % [size.x, size.y, hud_scale]
	check(hud != null, label + " phone HUD")
	if hud == null:
		view.queue_free()
		return
	var units := fixture(game.mission)
	var actor := units[0]
	var target := units[1]
	route_cover(game.mission)
	game.selected_id = int(actor.id)
	game.target_id = -1
	game.action = "move"
	game.hovered = Vector2i(-1, -1)
	game.preview_tile = Vector2i(-1, -1)
	game._refresh()
	await frames(2)
	game.preview_tile = DESTINATION
	game._refresh_highlights()
	await frames(6)
	var margins := Phone.safe_margins(Vector2(size))
	var bounds := Rect2(margins.x, margins.y, view.size.x - margins.x - margins.z, view.size.y - margins.y - margins.w)
	check_bounds(hud.odds_plate, bounds, label + " move card")
	check_bounds(hud.end_button, bounds, label + " End Turn")
	check(not hud.odds_plate.get_global_rect().intersects(hud.end_button.get_global_rect()), label + " move card clears End Turn")
	check(hud.odds_badge.text.contains("EXPOSED TO 1 ENEMY") and hud.odds_modifiers.text.contains("FIRST DANGER"), label + " visible move warning")
	game.mission.set_tile(START, "^")
	game.target_id = int(target.id)
	game.action = "shoot"
	game.preview_tile = Vector2i(-1, -1)
	game._refresh()
	await frames(6)
	hud._relayout()
	await frames(3)
	var aim = game.hud_controls.aim_ui
	var chip: Button = null
	for button in aim.targets.get_children():
		if button is Button and button.tooltip_text == str(target.name):
			chip = button
			break
	var data := Shot.calculate(game.mission, actor, target)
	check(chip != null, label + " actual target chip")
	if chip != null:
		check_bounds(chip, bounds, label + " target chip")
		check(chip.text.contains("! FLANKED") and chip.get_theme_color("font_color").is_equal_approx(AMBER), label + " amber flank chip")
	check(hud.odds_badge.text.contains("! FLANKED") and hud.odds_badge.get_theme_color("font_color").is_equal_approx(AMBER), label + " amber aim badge")
	check(hud.odds_title.text.contains(str(actor.name)) and hud.odds_title.text.contains(str(target.name)), label + " shooter and target identity")
	verify_equation(data, actor, target, hud.odds_modifiers.text, label + " aim card")
	check_bounds(hud.odds_plate, bounds, label + " aim card")
	check_bounds(hud.odds_modifiers, hud.odds_scroll.get_global_rect(), label + " complete equation without scrolling")
	var scroll_bar: VScrollBar = hud.odds_scroll.get_v_scroll_bar()
	check(scroll_bar.max_value - scroll_bar.page <= 1, label + " no scrolling required for the decision")
	check_bounds(aim.confirm, bounds, label + " Confirm Fire")
	check(not aim.confirm.disabled, label + " legal Confirm Fire is enabled")
	check(not hud.odds_plate.get_global_rect().intersects(aim.confirm.get_global_rect()), label + " aim card clears Confirm Fire")
	check(not hud.odds_plate.get_global_rect().intersects(aim.target_row.get_global_rect()), label + " aim card clears target row")
	view.queue_free()
	await frames(4)

func run() -> void:
	shot_cases()
	move_cases()
	Phone.test_touch = 1
	Phone.test_mobile = 1
	Phone.test_scale = 1
	await phone_case(Vector2i(844, 390))
	await phone_case(Vector2i(956, 440))
	await phone_case(Vector2i(844, 390), 1.2)
	await phone_case(Vector2i(956, 440), 1.2)
	print("W39 READOUT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
