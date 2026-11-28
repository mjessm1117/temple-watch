extends SceneTree
const Combat = preload("res://scripts/combat_mission.gd")
const Shot = preload("res://scripts/shot.gd")
const Phone = preload("res://scripts/phone_layout.gd")
const TileDanger = preload("res://scripts/w42_tile_danger.gd")
const OUT := "/home/jess/projects/tw-logs/w42/preview/"
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("W42_PREVIEW: " + label)

func frames(count: int = 5) -> void:
	for i in count: await process_frame

func scenario(size: Vector2i, capture_stage: String) -> void:
	root.size = size; root.content_scale_size = size
	DisplayServer.window_set_size(size)
	Phone.test_touch = 1; Phone.test_mobile = 1; Phone.test_scale = 1
	var game = load("res://scenes/rescue.tscn").instantiate()
	root.add_child(game)
	game.demo_mode = true
	await frames(14)
	var m: RefCounted = game.mission
	var players: Array = m.living("player")
	var enemy: Dictionary = m.living("enemy")[0]
	var second_enemy: Dictionary = m.living("enemy")[1]
	for y in range(17, 24):
		for x in range(3, 14): m.set_tile(Vector2i(x, y), "_")
	for i in players.size(): players[i].x = 5 + i; players[i].y = 22
	enemy.x = 9; enemy.y = 18; enemy.awake = true; enemy.spotted = true
	second_enemy.x = 12; second_enemy.y = 19; second_enemy.awake = true; second_enemy.spotted = true
	m.set_tile(Vector2i(8, 19), "c")
	m.set_tile(Vector2i(9, 20), "#")
	m.terrain_revision += 1
	game.selected_id = int(players[2].id)
	game.pivot = Vector3(8, 0, 20); game.zoom = 15; game.yaw = 0.2; game.pitch = 0.83
	game.action = "move"; game.preview_tile = Vector2i(10, 21); game.hovered = game.preview_tile
	game._refresh(); game._update_camera()
	if game.has_meta("story_comms"):
		var comms = game.get_meta("story_comms")
		if is_instance_valid(comms.card): comms.card.hide()
	await frames(12)
	if capture_stage != "":
		DirAccess.make_dir_recursive_absolute(OUT)
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT + "%s-%dx%d.png" % [capture_stage, size.x, size.y]) == OK, "capture " + capture_stage)
	else:
		var report: Dictionary = TileDanger.report(m, players[2], game.preview_tile)
		check(report.threats.size() >= 2, "real scene has two visible enemy odds")
		var grid: Node = null
		for child in game.highlights.get_children():
			if child.has_method("move_preview_state28"): grid = child; break
		check(grid != null, "route renderer exists")
		if grid != null:
			check(grid.route_line42.visible and grid.route_line42.multimesh.instance_count > 0, "solid route rendered")
			check(grid.tile_danger42.visible and grid.tile_danger42.data.has("threats"), "destination glyph rendered")
			check(grid.tile_danger42.mouse_filter == Control.MOUSE_FILTER_IGNORE, "tile glyph leaves map taps active")
		var hud = game.hud_controls.phone
		check(hud != null and hud.odds_plate.visible, "phone move readout visible")
		if hud != null:
			check(hud.odds_plate.size.y <= 48, "move readout is one line")
			check(not hud.odds_title.visible and not hud.odds_badge.visible and not hud.odds_scroll.visible, "long move text hidden")
			check(hud.odds_hit.text.contains("ACTION") or hud.odds_hit.text.contains("DASH"), "action cost shown")
		check(game.preview_tile == Vector2i(10, 21) and Shot.pos(players[2]) == Vector2i(7, 22), "preview does not move actor")
	game.queue_free(); await frames(2)

func run() -> void:
	var capture_stage := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="): capture_stage = arg.trim_prefix("--stage=")
	if capture_stage == "":
		var m = Combat.new(17); m.setup_combat()
		for y in range(1, 14):
			for x in range(1, 14): m.set_tile(Vector2i(x, y), ".")
		var actor: Dictionary = m.living("player")[0]
		actor.x = 4; actor.y = 5; actor.ap = 2
		for foe in m.living("enemy"):
			foe.x = 12; foe.y = 12; foe.awake = false
		var one: Dictionary = m.living("enemy")[0]
		one.x = 8; one.y = 5; one.awake = true; one.spotted = true
		var two: Dictionary = m.living("enemy")[1]
		two.x = 8; two.y = 7; two.awake = true; two.spotted = true
		var tile := Vector2i(6, 5)
		var report: Dictionary = TileDanger.report(m, actor, tile)
		check(report.threats.size() == 2, "one marker for each enemy with legal sight")
		check(bool(report.flanked) and int(report.cover) == 0, "open tile reports flanked state")
		for threat in report.threats:
			var foe: Dictionary = m.unit_by_id(int(threat.id))
			var probe := actor.duplicate(); probe.x = tile.x; probe.y = tile.y
			check(int(threat.hit) == int(Shot.calculate(m, foe, probe).hit), "marker shows actual incoming hit chance")
		m.set_tile(Vector2i(7, 5), "c")
		check(int(TileDanger.report(m, actor, tile).cover) == 20, "destination shield reports half cover")
		m.set_tile(Vector2i(7, 5), "#")
		check(int(TileDanger.report(m, actor, tile).cover) == 40, "destination shield reports full cover")
		m.set_tile(Vector2i(7, 5), ".")
		var preview_script: Script = load("res://scripts/w27c_phone_preview.gd")
		check(preview_script.call("compact_line", {"ap": 1, "first_danger": {"kind": "overwatch"}}) == "1 ACTION · OVERWATCH", "card says action and one danger word")
		one.awake = false
		check(TileDanger.report(m, actor, tile).threats.size() == 1, "sleeping enemy omitted")
	for size in [Vector2i(844, 390), Vector2i(956, 440), Vector2i(1180, 830)]: await scenario(size, capture_stage)
	print("W42_PREVIEW: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
