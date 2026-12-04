extends RefCounted
## Outdoor extension of the W48 visual architecture kit. All scenery is
## beyond the board; cover detail is added only inside existing cover records.
var g
var b
var theme: String

func _init(geometry) -> void:
	g = geometry; b = g.b; theme = g.theme

func put(shape: String, mat: String, at: Vector3, size: Vector3, angle := 0.0) -> void:
	g.put(shape,mat,at,size,angle)

func build(width: int, height: int) -> void:
	var snow := theme == "snow"
	# Shallow rolling slopes hide the straight floor edge. The nearest points
	# stop beyond the boundary row, and foreground slopes stay below tile level.
	for side in 4:
		var count := width if side < 2 else height
		for i in range(-2,count+3,5):
			var shift := float(posmod(i*13+side*7,5))*0.15
			var depth := 2.42+shift
			var at := Vector3(i,-0.24,-depth if side == 0 else float(height-1)+depth)
			var angle := 0.0
			if side >= 2:
				at = Vector3(-depth if side == 2 else float(width-1)+depth,-0.24,i)
				angle = PI*0.5
			b.begin_record({"role":"scenery","kind":"w49 landform skirt"})
			put("crag" if snow else "rock","snow" if snow else "ground",at,Vector3(5.7,0.58,3.0),angle)
			put("crag","ground",at+Vector3(0,-0.38,0),Vector3(5.9,0.52,3.6),angle)
			if side == 1:
				# Broken low crests begin just outside the last tile (height - 0.5).
				# Their gaps avoid replacing the straight border with another ring.
				var crest := Vector3(i,0.03+shift*0.15,float(height)+0.10)
				put("rock" if snow else "crag","snow" if snow else "ground",crest,Vector3(4.0,0.72+shift*0.35,0.94))
				if snow:
					put("crag","wall",crest+Vector3(0.9,-0.16,0.43),Vector3(1.6,0.35,0.70))
			b.end_record()
	# Two receding bands make the terrain read beyond the board rather than
	# terminating in the existing flat material plane.
	for band in 2:
		b.begin_record({"role":"scenery","kind":"w49 landform ridge"})
		for i in range(-11,width+14,7):
			var h := (1.5 if band == 0 else 3.3)+float(posmod(i*19+band*11,5))*0.32
			var z := -11.0-float(band)*8.0-float(posmod(i*7,3))
			put("crag","snow" if snow else "ground",Vector3(i,h*0.25-0.42,z),Vector3(9.0,h,6.2))
			if snow:
				put("rock","snow",Vector3(i+1.1,h*0.57,z+0.7),Vector3(5.5,h*0.36,4.1))
		b.end_record()
	if snow: snow_buildings(width)
	else: plains_buildings(width)

func plains_buildings(width: int) -> void:
	# Farmstead ruins and enclave boundary are separated by open gaps.
	var left := maxf(3.0,float(width)*0.24)
	b.begin_record({"role":"scenery","kind":"w49 built farmstead"})
	put("crag","wall",Vector3(left,0.86,-2.6),Vector3(4.5,1.9,0.55))
	put("crag","wall",Vector3(left-2.0,0.85,-2.7),Vector3(0.55,1.8,2.7))
	put("box","dark",Vector3(left+0.6,0.87,-2.28),Vector3(1.15,0.8,0.045))
	put("crag","ledge",Vector3(left-0.8,1.88,-2.6),Vector3(2.9,0.17,0.72))
	b.end_record()
	b.begin_record({"role":"scenery","kind":"w49 built enclave wall"})
	var right := float(width)*0.72
	for j in 3:
		put("crag","wall",Vector3(right+float(j)*2.1,0.52,-2.35),Vector3(1.8,1.08+float(j%2)*0.26,0.68))
		put("rock","dark",Vector3(right+float(j)*2.1,-0.03,-2.12),Vector3(1.8,0.13,0.6))
	b.end_record()
	# Posts and rails are explicitly outside the board and too thin to read
	# as a new tactical wall. Their breaks preserve sight to the ridges.
	for side in [-1,1]:
		b.begin_record({"role":"scenery","kind":"w49 built fence line"})
		var x := left+float(side)*5.8
		for j in 3:
			var z := -1.8-float(j)*1.55
			put("bevel","bark",Vector3(x,0.55,z),Vector3(0.13,1.1,0.13))
			if j < 2: put("box","bark",Vector3(x,0.55,z-0.78),Vector3(0.065,0.07,1.55))
		b.end_record()

func snow_buildings(width: int) -> void:
	var centre := float(width-1)*0.5
	b.begin_record({"role":"scenery","kind":"w49 built watch bunker"})
	put("bevel","metal",Vector3(centre,0.95,-0.98),Vector3(5.1,1.9,0.7))
	put("bevel","snow",Vector3(centre,2.03,-0.98),Vector3(5.45,0.29,0.76))
	put("box","dark",Vector3(centre,0.91,-0.59),Vector3(4.55,1.66,0.055))
	put("box","metal",Vector3(centre,1.34,-0.54),Vector3(2.9,0.27,0.055))
	for side in [-1,1]:
		put("bevel","metal",Vector3(centre+side*2.6,1.13,-0.98),Vector3(0.32,2.26,0.76))
	b.end_record()
	b.begin_record({"role":"scenery","kind":"w49 built broken comms mast"})
	var mast := Vector3(centre+8.2,0,-2.9)
	put("bevel","dark",mast+Vector3.UP*0.18,Vector3(1.25,0.36,1.25))
	put("cylinder","metal",mast+Vector3.UP*1.68,Vector3(0.17,3.35,0.17),-0.14)
	put("cylinder","metal",mast+Vector3(-0.22,3.54,0),Vector3(0.13,1.2,0.13),0.38)
	put("box","trim",mast+Vector3(-0.07,3.0,0),Vector3(1.65,0.08,0.09),-0.14)
	b.end_record()

func cover_detail(_tile: Vector2i, kind: String, at: Vector3, angle: float) -> void:
	if kind not in ["#","c","h"]: return
	var snow := theme == "snow"
	if kind == "#":
		# Full cover rises above the unit's waist and has an angular crown.
		put("crag" if snow else "boulder","snow" if snow else "wall",at+Vector3.UP*1.84,Vector3(0.92,0.54,0.86),angle)
		put("rock" if snow else "bevel","dark",at+Vector3(0.07,1.45,0.37).rotated(Vector3.UP,angle),Vector3(0.68,0.11,0.08),angle)
	else:
		# Half cover is a broad, flat shoulder with a visible top plane.
		put("crag" if snow else "bevel","snow" if snow else "ledge",at+Vector3.UP*0.79,Vector3(0.96,0.13,0.72),angle)
		put("box","dark",at+Vector3(0,0.64,0.37).rotated(Vector3.UP,angle),Vector3(0.82,0.045,0.035),angle)
