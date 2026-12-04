extends SceneTree
## Art may read the mission, but cannot alter any tactical rule source.
const Mission = preload("res://scripts/mission.gd")
const Art = preload("res://scripts/map_presentation.gd")
const Shot = preload("res://scripts/shot.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)

func rules(m: RefCounted) -> PackedByteArray:
	var tiles := []
	for y in int(m.spec.height):
		for x in int(m.spec.width):
			var at := Vector2i(x,y)
			tiles.append([m.tile(at),m.passable(at),Shot.elevation(m,at)])
	var sight := []
	for from in [Vector2i(3,3),Vector2i(7,9),Vector2i(12,12),Vector2i(18,18)]:
		for to in [Vector2i(5,5),Vector2i(11,8),Vector2i(17,15),Vector2i(22,22)]:
			if m.in_bounds(from) and m.in_bounds(to):
				sight.append([from,to,Shot.los(m,from,to),Shot.cover(m,from,to)])
	return var_to_bytes([m.spec,m.board,m.cover_hp,m.terrain_revision,m.units,m.prisoner,m.objective_state,m.pressure_state,m.rng.state,tiles,sight])

func run() -> void:
	var art := Art.new(); root.add_child(art)
	for path in ["res://data/maps/temple_sweep.json","res://data/maps/web_listening_post_interior.json"]:
		var m := Mission.new(17,path)
		if "--dump" in OS.get_cmdline_user_args():
			print("W48 MAP ",path," squad=",m.spec.squad)
			for y in int(m.spec.height): print("%02d " % y,m.board[y])
		var before := rules(m)
		art.build(m)
		check(before == rules(m),path+": rules unchanged after architecture build")
		check(art.find_children("*","CollisionObject3D",true,false).is_empty(),path+": no art collision")
		var architecture := 0
		var tall_rooms := 0
		var half := 0
		for record in art.batch.records:
			if str(record.get("kind","")).begins_with("w48 "): architecture += 1
			if record.get("role","") != "cover": continue
			if record.kind == "#" and record.bounds.size.y > 2.5: tall_rooms += 1
			if record.kind in ["c","h"] and record.bounds.size.y < 0.9: half += 1
		check(architecture >= 4,path+": layered off-board architecture batched")
		check(tall_rooms > 0,path+": room-height fragments use existing full cover")
		check(half > 0,path+": waist-height cover keeps a lower silhouette")
		await process_frame
	art.queue_free(); await process_frame
	print("W48 ARCH RULES: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
