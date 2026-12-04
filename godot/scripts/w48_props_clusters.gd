extends RefCounted
## Small, batched work-site details. Every solid part stays inside an existing cover tile.
const Shot = preload("res://scripts/shot.gd")
const Ambient = preload("res://scripts/w48_props_ambient.gd")
const Outdoor = preload("res://scripts/w49_props_outdoor.gd")

static func clusters(m: RefCounted) -> Array[Dictionary]:
	if str(m.spec.get("id", "")) in ["web_dantooine_crossroads", "web_frozen_watchpost"]:
		return Outdoor.clusters(m)
	if str(m.spec.get("id", "")) not in ["temple_sweep", "web_listening_post_interior"]: return []
	var targets: Array[Vector2i] = []
	for point in m.spec.get("objective", {}).get("points", []):
		targets.append(Vector2i(int(point[0]), int(point[1])))
	var squad: Array = m.spec.get("squad", [])
	if not squad.is_empty():
		var sum := Vector2.ZERO
		for row in squad: sum += Vector2(float(row[1]), float(row[2]))
		targets.append(Vector2i(roundi(sum.x / squad.size()), roundi(sum.y / squad.size())))
	var selected: Array[Dictionary] = []
	var used: Dictionary = {}
	for target_index in targets.size():
		var target: Vector2i = targets[target_index]
		var best := Vector2i(-1, -1)
		var score := INF
		for y in range(2, int(m.spec.height) - 2):
			for x in range(2, int(m.spec.width) - 2):
				var tile := Vector2i(x, y)
				if used.has(tile) or m.tile(tile) not in ["#", "c", "h"]: continue
				var d := tile.distance_to(target)
				if d < 1.5 or d > 6.0: continue
				var prefer_crates := str(m.spec.id) == "web_listening_post_interior" and target_index % 2 == 1
				var candidate := d
				if prefer_crates and m.tile(tile) == "#": candidate += 2.5
				elif not prefer_crates and m.tile(tile) != "#": candidate += 0.7
				if candidate < score:
					score = candidate; best = tile
		if best.x < 0: continue
		var members: Array[Vector2i] = [best]
		used[best] = true
		# A pair of neighboring cover cells reads as one work site, not scattered debris.
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var neighbor: Vector2i = best + d
			if members.size() >= 3: break
			if not used.has(neighbor) and m.tile(neighbor) in ["#", "c", "h"]:
				members.append(neighbor); used[neighbor] = true
		selected.append({"anchor": best, "tiles": members})
	return selected

func build(g, m: RefCounted) -> void:
	var theme := str(m.spec.get("theme", ""))
	if theme in ["plains", "snow"] and str(m.spec.get("id", "")) in ["web_dantooine_crossroads", "web_frozen_watchpost"]:
		Outdoor.new().build(g, m, clusters(m))
		return
	if theme not in ["temple", "dock"]: return
	var sites := clusters(m)
	var effects: Array[Dictionary] = []
	var rubble_placed := false
	for site_index in sites.size():
		var site: Dictionary = sites[site_index]
		for tile_index in site.tiles.size():
			var tile: Vector2i = site.tiles[tile_index]
			var kind: String = m.tile(tile)
			var at := Vector3(tile.x, Shot.elevation(m, tile) * 0.7, tile.y)
			g.b.begin_record({"tile":tile, "kind":"w48 " + theme + " work site", "floor":at.y,
				"role":"scenery", "non_blocking":true})
			if theme == "dock":
				if kind == "#": _dock_rack(g, at, site_index == 0 and tile_index == 0)
				else: _dock_crates(g, at)
			else:
				if kind == "#" and site_index == 0 and tile_index == 0: _temple_brazier(g, at)
				elif kind == "#": _temple_shelf(g, at)
				else:
					_temple_bench(g, at, not rubble_placed)
					rubble_placed = true
			g.b.end_record()
			if tile_index == 0:
				if theme == "dock":
					effects.append({"kind":"steam", "at":at + Vector3(0, 2.03 if kind == "#" else 0.93, 0)})
					effects.append({"kind":"holo", "at":at + Vector3(0, 1.18 if kind == "#" else 0.67, 0.47)})
				else:
					effects.append({"kind":"ember" if kind == "#" and site_index == 0 else "dust",
						"at":at + Vector3(0, 2.18 if kind == "#" else 1.15, 0)})
	if effects.is_empty(): return
	var low: bool = g.r.get_node("/root/Graphics").effective == "low"
	var ambient := Ambient.new()
	ambient.configure(theme, effects, low)
	g.r.add_child(ambient)

func _dock_rack(g, at: Vector3, beacon: bool) -> void:
	for x in [-0.33, 0.33]: g.put("box", "trim", at + Vector3(x, 0.94, 0.485), Vector3(0.045, 1.55, 0.02))
	for y in [0.28, 0.88, 1.49]: g.put("box", "metal", at + Vector3(0, y, 0.48), Vector3(0.7, 0.045, 0.025))
	for x in [-0.18, 0.13]: g.put("box", "dark", at + Vector3(x, 0.9, 0.49), Vector3(0.06, 0.42, 0.015))
	g.put("box", "trim", at + Vector3(0, 1.95, 0), Vector3(0.72, 0.035, 0.08))
	if beacon: g.put("box", "glow", at + Vector3(0, 1.95, 0.18), Vector3(0.30, 0.04, 0.25))

func _dock_crates(g, at: Vector3) -> void:
	for x in [-0.24, 0.24]:
		g.put("box", "ledge", at + Vector3(x, 0.31, 0.0), Vector3(0.43, 0.59, 0.53))
		g.put("box", "trim", at + Vector3(x, 0.49, 0.27), Vector3(0.35, 0.035, 0.015))
		g.put("box", "trim", at + Vector3(x, 0.31, 0.274), Vector3(0.035, 0.45, 0.012))
	g.put("box", "dark", at + Vector3(0, 0.63, 0), Vector3(0.92, 0.055, 0.58))
	for x in [-0.24, 0.24]: g.put("box", "trim", at + Vector3(x, 0.84, 0), Vector3(0.37, 0.025, 0.05))
	g.put("box", "metal", at + Vector3(0, 0.89, -0.18), Vector3(0.30, 0.14, 0.20))

func _temple_brazier(g, at: Vector3) -> void:
	g.put("cylinder", "dark", at + Vector3(0, 1.99, 0), Vector3(0.48, 0.12, 0.48))
	g.put("cylinder", "ledge", at + Vector3(0, 2.08, 0), Vector3(0.60, 0.08, 0.60))
	g.put("cone", "fire", at + Vector3(0, 2.22, 0), Vector3(0.16, 0.22, 0.16))

func _temple_shelf(g, at: Vector3) -> void:
	for y in [0.55, 1.11, 1.65]: g.put("box", "ledge", at + Vector3(0, y, 0.40), Vector3(0.73, 0.06, 0.19))
	for x in [-0.28, 0.27]: g.put("cone", "crystal", at + Vector3(x, 2.05, 0.18), Vector3(0.13, 0.26, 0.13))

func _temple_bench(g, at: Vector3, rubble: bool) -> void:
	g.put("box", "ledge", at + Vector3(0, 0.61, 0), Vector3(0.88, 0.13, 0.61))
	for x in [-0.34, 0.34]: g.put("box", "dark", at + Vector3(x, 0.29, 0), Vector3(0.12, 0.55, 0.49))
	if rubble:
		for x in [-0.23, 0.17]: g.put("rock", "wall", at + Vector3(x, 0.84, -0.13), Vector3(0.22, 0.12, 0.20))
