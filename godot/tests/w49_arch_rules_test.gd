extends SceneTree
## Outdoor art must leave tactical state, collision, and cover records intact.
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
	for entry in [{"path":"res://data/maps/web_dantooine_crossroads.json","theme":"plains"},{"path":"res://data/maps/web_frozen_watchpost.json","theme":"snow"}]:
		var m := Mission.new(17,str(entry.path))
		var before := rules(m)
		art.build(m)
		check(before == rules(m),entry.path+": tactical rules unchanged")
		check(art.find_children("*","CollisionObject3D",true,false).is_empty(),entry.path+": no art collision")
		var landform := 0
		var built := 0
		var full := 0
		var half := 0
		for record in art.batch.records:
			var kind := str(record.get("kind",""))
			if kind.begins_with("w49 landform"): landform += 1
			if kind.begins_with("w49 built"): built += 1
			if record.get("role","") != "cover": continue
			if kind == "#" and record.bounds.size.y >= 1.8: full += 1
			if kind in ["c","h"] and record.bounds.size.y <= 1.1: half += 1
		check(landform >= 3,entry.path+": layered landform records")
		check(built >= 2,entry.path+": themed built landmarks")
		check(full > 0,entry.path+": full-cover silhouette")
		check(half > 0,entry.path+": half-cover silhouette")
		await process_frame
	art.queue_free(); await process_frame
	print("W49 ARCH RULES: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
