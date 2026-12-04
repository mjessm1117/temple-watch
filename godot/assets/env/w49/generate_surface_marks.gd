extends SceneTree
## Offline procedural extension of W48's shared 256px atlas. No third-party assets.

func _initialize() -> void:
	var image := Image.load_from_file("res://assets/env/w48/surface_marks.png")
	if image == null or image.get_size() != Vector2i(256, 256):
		push_error("W48 surface atlas unavailable")
		quit(1)
		return
	for y in 128:
		for x in 128:
			var uv := Vector2(float(x), float(y))
			var broad := _noise(uv * 0.055, 7)
			var mid := _noise(uv * 0.19, 23)
			var fine := _noise(uv * 0.61, 41)
			var blades := absf(sin(float(x) * 1.75 + mid * 8.0 + float(y) * 0.13))
			var grass := clampf(0.76 + broad * 0.23 + mid * 0.11 - blades * fine * 0.08, 0.62, 1.12)
			image.set_pixel(x + 128, y, Color(grass * 0.92, grass, grass * 0.79, 0.70 + fine * 0.28))
			var hollow := _noise(uv * 0.075, 83)
			var crystal := _noise(uv * 0.48, 109)
			var wind := absf(sin(float(x) * 0.63 + float(y) * 0.27 + mid * 6.0))
			var snow := clampf(0.77 + hollow * 0.20 + crystal * 0.08 + wind * 0.035, 0.72, 1.07)
			image.set_pixel(x, y + 128, Color(snow * 0.89, snow * 0.96, snow, 0.68 + crystal * 0.30))
	var err := image.save_png("res://assets/env/w49/surface_marks.png")
	print("W49 surface marks: ", error_string(err))
	quit(0 if err == OK else 1)

func _hash(x: int, y: int, seed: int) -> float:
	var n := posmod(x * 928371 + y * 689287 + seed * 283923, 2147483647)
	n = posmod((n ^ (n >> 13)) * 1274126177, 2147483647)
	return float(n) / 2147483647.0

func _noise(p: Vector2, seed: int) -> float:
	var i := Vector2i(floori(p.x), floori(p.y))
	var f := Vector2(p.x - float(i.x), p.y - float(i.y))
	f = f * f * (Vector2.ONE * 3.0 - f * 2.0)
	var a := lerpf(_hash(i.x, i.y, seed), _hash(i.x + 1, i.y, seed), f.x)
	var b := lerpf(_hash(i.x, i.y + 1, seed), _hash(i.x + 1, i.y + 1, seed), f.x)
	return lerpf(a, b, f.y)
