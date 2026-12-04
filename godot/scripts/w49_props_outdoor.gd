extends RefCounted
## Outdoor work sites are drawn only inside real, impassable cover cells.
const Shot = preload("res://scripts/shot.gd")
const Ambient = preload("res://scripts/w48_props_ambient.gd")

static func clusters(m: RefCounted) -> Array[Dictionary]:
	var targets: Array[Vector2i] = []
	for point in m.spec.get("objective", {}).get("points", []):
		targets.append(Vector2i(int(point[0]), int(point[1])))
	var squad: Array = m.spec.get("squad", [])
	if not squad.is_empty():
		var center := Vector2.ZERO
		for row in squad: center += Vector2(float(row[1]), float(row[2]))
		targets.append(Vector2i(roundi(center.x / squad.size()), roundi(center.y / squad.size())))
	var lanes: Array = m.spec.get("plot", {}).get("lanes", [])
	if lanes.size() >= 2:
		targets.append(Vector2i(int(lanes[0]), int(m.spec.height) / 2))
		targets.append(Vector2i(int(lanes[lanes.size() - 1]), int(m.spec.height) / 2))
	var result: Array[Dictionary] = []
	var used: Dictionary = {}
	for target_index in targets.size():
		var target: Vector2i = targets[target_index]
		var best := Vector2i(-1, -1)
		var score := INF
		var prefer_full := target_index % 2 == 0
		for y in range(2, int(m.spec.height) - 2):
			for x in range(2, int(m.spec.width) - 2):
				var tile := Vector2i(x, y)
				if used.has(tile) or m.tile(tile) not in ["#", "c", "h"] or m.passable(tile): continue
				var distance := tile.distance_to(target)
				if distance < 1.5 or distance > 8.0: continue
				var candidate := distance + (0.0 if (m.tile(tile) == "#") == prefer_full else 3.0)
				if candidate < score:
					score = candidate; best = tile
		if best.x < 0: continue
		var members: Array[Vector2i] = [best]
		used[best] = true
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var neighbor: Vector2i = best + direction
			if members.size() >= 3: break
			if not used.has(neighbor) and m.tile(neighbor) in ["#", "c", "h"] and not m.passable(neighbor):
				members.append(neighbor); used[neighbor] = true
		result.append({"anchor": best, "tiles": members})
	return result

func build(g, m: RefCounted, sites: Array[Dictionary]) -> void:
	var theme := str(m.spec.theme)
	var cues: Array[Dictionary] = []
	var full_count := 0
	var half_count := 0
	for site_index in sites.size():
		var site: Dictionary = sites[site_index]
		for tile in site.tiles:
			var at := Vector3(tile.x, Shot.elevation(m, tile) * 0.7, tile.y)
			var full: bool = m.tile(tile) == "#"
			var kind := ""
			if theme == "plains":
				kind = ("vaporator" if full_count == 0 else "supply crates") if full else ("cart" if half_count == 0 else "fence posts")
			else:
				kind = ["sensor dish", "heat lamp", "supply crates", "fuel drums"][site_index % 4]
			g.b.begin_record({"tile":tile, "kind":"w49 " + theme + " " + kind, "floor":at.y,
				"role":"scenery", "non_blocking":true})
			if theme == "plains":
				match kind:
					"vaporator": _vaporator(g, at)
					"cart": _cart(g, at)
					"fence posts": _fence(g, at)
					_: _crates(g, at, false)
				_grass(g, at, full)
			else:
				match kind:
					"sensor dish": _dish(g, at, full)
					"heat lamp": _lamp(g, at, full)
					"fuel drums": _drums(g, at)
					_: _crates(g, at, true)
				_ice(g, at, full)
			g.b.end_record()
			if full: full_count += 1
			else: half_count += 1
			if theme == "plains":
				for i in 3: cues.append({"kind":"pollen", "at":at + Vector3((i - 1) * 0.20, 1.15 + i * 0.13, 0.1)})
			else:
				for i in 2: cues.append({"kind":"snowfall", "at":at + Vector3((i - 0.5) * 0.26, 2.00 + i * 0.25, 0.1)})
				cues.append({"kind":"spindrift", "at":at + Vector3(0, 0.85, 0)})
	if cues.is_empty(): return
	var ambient := Ambient.new()
	ambient.configure(theme, cues, g.r.get_node("/root/Graphics").effective == "low")
	g.r.add_child(ambient)

func _crates(g, at: Vector3, snow: bool) -> void:
	for x in [-0.22, 0.22]:
		g.put("box", "metal" if snow else "bark", at + Vector3(x, 0.90, 0), Vector3(0.39, 0.24, 0.55))
		g.put("box", "trim", at + Vector3(x, 1.03, 0), Vector3(0.39, 0.035, 0.55))
		g.put("box", "dark", at + Vector3(x, 0.90, 0.29), Vector3(0.025, 0.18, 0.02))

func _vaporator(g, at: Vector3) -> void:
	g.put("cylinder", "dark", at + Vector3(0, 1.87, 0), Vector3(0.40, 0.22, 0.40))
	g.put("cylinder", "metal", at + Vector3(0, 2.15, 0), Vector3(0.23, 0.44, 0.23))
	for x in [-0.28, 0.28]:
		g.put("cylinder", "trim", at + Vector3(x, 1.77, 0), Vector3(0.07, 0.43, 0.07))
		g.put("box", "metal", at + Vector3(x, 2.02, 0), Vector3(0.25, 0.06, 0.29))
	g.put("cone", "glow", at + Vector3(0, 2.48, 0), Vector3(0.10, 0.12, 0.10))

func _cart(g, at: Vector3) -> void:
	g.put("box", "bark", at + Vector3(0, 0.90, 0), Vector3(0.76, 0.11, 0.60))
	for x in [-0.33, 0.33]:
		g.put("cylinder", "dark", at + Vector3(x, 0.75, 0.22), Vector3(0.18, 0.18, 0.18))
		g.put("box", "trim", at + Vector3(x, 1.02, 0), Vector3(0.045, 0.14, 0.60))
	g.put("box", "trim", at + Vector3(0, 1.09, 0), Vector3(0.70, 0.04, 0.05))

func _fence(g, at: Vector3) -> void:
	for x in [-0.36, 0.36]: g.put("cylinder", "dark", at + Vector3(x, 0.90, 0), Vector3(0.10, 0.50, 0.10))
	for y in [0.86, 1.07]: g.put("box", "trim", at + Vector3(0, y, 0), Vector3(0.72, 0.06, 0.07))

func _grass(g, at: Vector3, full: bool) -> void:
	for x in [-0.38, 0.36]:
		g.put("cone", "leaves", at + Vector3(x, 0.87 if not full else 1.86, 0.34), Vector3(0.11, 0.23, 0.09))

func _dish(g, at: Vector3, full: bool) -> void:
	var lift := 0.0 if full else -0.95
	g.put("cylinder", "metal", at + Vector3(0, 1.90 + lift, 0), Vector3(0.08, 0.75, 0.08))
	g.put("rock", "trim", at + Vector3(0, 2.24 + lift, 0.06), Vector3(0.74, 0.14, 0.58))
	g.put("cylinder", "dark", at + Vector3(0, 2.37 + lift, 0.06), Vector3(0.07, 0.17, 0.07))
	g.put("rock", "glow", at + Vector3(0, 2.47 + lift, 0.06), Vector3(0.12, 0.07, 0.12))

func _lamp(g, at: Vector3, full: bool) -> void:
	var lift := 0.0 if full else -0.95
	g.put("cylinder", "dark", at + Vector3(0, 1.84 + lift, 0), Vector3(0.09, 0.58, 0.09))
	g.put("cone", "metal", at + Vector3(0, 2.22 + lift, 0), Vector3(0.48, 0.22, 0.48))
	g.put("cylinder", "fire", at + Vector3(0, 2.09 + lift, 0), Vector3(0.25, 0.06, 0.25))

func _drums(g, at: Vector3) -> void:
	for x in [-0.21, 0.21]:
		g.put("cylinder", "metal", at + Vector3(x, 0.91, 0), Vector3(0.35, 0.32, 0.35))
		for y in [0.76, 1.06]: g.put("cylinder", "trim", at + Vector3(x, y, 0), Vector3(0.37, 0.04, 0.37))

func _ice(g, at: Vector3, full: bool) -> void:
	for x in [-0.36, 0.34]:
		g.put("boulder", "snow", at + Vector3(x, 1.82 if full else 0.83, 0.31), Vector3(0.18, 0.14, 0.22))
