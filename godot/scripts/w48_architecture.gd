extends RefCounted
## Visual-only room massing. Every off-board part stays beyond the rule grid;
## in-board details are attached only to the existing cover record.
var g
var b
var m
var theme: String

func _init(geometry) -> void:
	g = geometry; b = g.b; m = g.r.mission; theme = g.theme

func put(shape: String, mat: String, at: Vector3, size: Vector3, angle := 0.0) -> void:
	g.put(shape,mat,at,size,angle)

func build(width: int, height: int) -> void:
	if theme in ["plains","snow"]:
		preload("res://scripts/w49_landform.gd").new(g).build(width,height)
		return
	if theme not in ["temple","dock"]: return
	# The two shallow terraces are separated by visible breaks. They soften the
	# straight map edge without raising anything in front of reachable cells.
	b.begin_record({"role":"scenery","kind":"w48 backdrop skirt"})
	for x in range(-3,width+4,4):
		var inset := float(posmod(x*13,3))*0.15
		put("bevel" if theme == "dock" else "crag","ground",Vector3(x,-0.35,-1.35-inset),Vector3(3.9,0.42,0.8))
		put("box","ledge" if theme == "temple" else "metal",Vector3(x,-0.07,-1.25-inset),Vector3(3.5,0.10,0.66))
		put("bevel" if theme == "dock" else "crag","ground",Vector3(x,-0.75,-2.65-inset),Vector3(3.8,0.35,0.8))
	for z in range(1,height,4):
		for side in [-1,1]:
			var x := -1.3 if side < 0 else float(width)+0.3
			put("bevel" if theme == "dock" else "crag","ground",Vector3(x,-0.28,z),Vector3(0.8,0.4,3.6))
			put("box","ledge" if theme == "temple" else "metal",Vector3(x,-0.02,z),Vector3(0.65,0.08,3.3))
	# Near edge is a stepped lip at ground height, never a foreground wall.
	for x in range(-2,width+3,5):
		var step := float(posmod(x*11,3))*0.08
		put("bevel" if theme == "dock" else "crag","ground",Vector3(x,-0.30-step,float(height)-0.09),Vector3(4.7,0.43,0.66))
		put("bevel" if theme == "dock" else "crag","ground",Vector3(x+0.12,-0.79-step,float(height)+0.61),Vector3(4.4,0.52,0.66))
	b.end_record()
	# Broken rear wall and roof profile; wide door bays keep the room visible.
	# z=-1.15 and depth=.8 leave a gap to the first board cell.
	for x in range(1,width-1,6):
		var span := minf(3.8,float(width-1-x))
		if span < 1.0: continue
		b.begin_record({"role":"scenery","kind":"w48 rear wall"})
		var h := 2.9 + float(posmod(x*7,4))*0.36
		var centre := float(x)+span*0.5
		put("bevel" if theme == "dock" else "crag","dark",Vector3(centre,0.14,-1.16),Vector3(span,0.28,0.76))
		put("bevel","metal" if theme == "dock" else "wall",Vector3(centre,h*0.5,-1.16),Vector3(span-0.10,h,0.68))
		put("box","ledge" if theme == "temple" else "trim",Vector3(centre,h+0.08,-1.16),Vector3(span+0.13,0.16,0.81))
		if theme == "temple":
			put("box","dark",Vector3(centre,1.32,-0.76),Vector3(span-0.24,0.06,0.025))
			put("box","dark",Vector3(centre,2.27,-0.76),Vector3(span-0.24,0.06,0.025))
		else:
			for dx in [-0.34,0.34]:
				put("box","dark",Vector3(centre+dx,h*0.5,-0.79),Vector3(0.07,h-0.32,0.035))
			put("box","trim",Vector3(centre,h-0.38,-0.78),Vector3(span-0.3,0.055,0.035))
		b.end_record()
	# Door jambs and lintels stand in the missing sections. No invisible
	# blocker is implied: these doorways are wholly outside the battlefield.
	for x in range(5,width-1,6):
		b.begin_record({"role":"scenery","kind":"w48 doorway"})
		for side in [-1,1]:
			put("bevel","metal" if theme == "dock" else "wall",Vector3(x+side*0.72,1.42,-1.15),Vector3(0.22,2.84,0.74))
		put("box","ledge" if theme == "temple" else "trim",Vector3(x,2.89,-1.15),Vector3(1.75,0.20,0.82))
		b.end_record()
	# Side walls recede toward the rear. Cutaway ends well before the squad.
	for z in range(2,int(float(height)*0.49),5):
		for side in [-1,1]:
			var x := -1.18 if side < 0 else float(width)+0.18
			b.begin_record({"role":"scenery","kind":"w48 side wall"})
			put("bevel","metal" if theme == "dock" else "wall",Vector3(x,1.35,z),Vector3(0.72,2.7,3.3))
			put("box","ledge" if theme == "temple" else "trim",Vector3(x,2.78,z),Vector3(0.84,0.16,3.45))
			if theme == "dock": put("box","dark",Vector3(x+0.36 if side < 0 else x-0.36,1.55,z),Vector3(0.03,1.4,2.5))
			else: put("box","dark",Vector3(x+0.37 if side < 0 else x-0.37,1.62,z),Vector3(0.03,0.06,2.8))
			b.end_record()
	# A second roof line behind the rear wall gives the profile depth.
	b.begin_record({"role":"scenery","kind":"w48 upper ledges"})
	for x in range(-4,width+7,9):
		var h := 4.3+float(posmod(x*3,3))*0.45
		put("bevel","metal" if theme == "dock" else "wall",Vector3(x,h*0.5,-6.1),Vector3(5.8,h,1.4))
		put("box","dark",Vector3(x,h+0.13,-6.1),Vector3(6.1,0.20,1.7))
		put("box","ledge" if theme == "temple" else "trim",Vector3(x,h+0.29,-5.88),Vector3(5.6,0.08,0.17))
	b.end_record()

func cover_detail(tile: Vector2i, kind: String, at: Vector3, angle: float) -> void:
	if theme in ["plains","snow"]:
		preload("res://scripts/w49_landform.gd").new(g).cover_detail(tile,kind,at,angle)
		return
	if theme not in ["temple","dock"] or kind not in ["#","c","h"]: return
	# The existing tile supplies the cover value. The added cap only states that
	# value in silhouette: tall upright for full, broad waist-high slab for half.
	if kind == "#":
		var rear := tile.y < int(m.spec.height)*0.5
		var room_band := tile.y >= int(m.spec.height)*0.55 and tile.y < int(m.spec.height)*0.73
		var joined: bool = m.tile(tile+Vector2i.LEFT) == "#" or m.tile(tile+Vector2i.RIGHT) == "#"
		if room_band and joined:
			# These fragments sit on existing LOS-blocking cover behind or to
			# the side of the squad. The staggered tops read as broken rooms.
			var height := 3.0 if posmod(tile.x*3+tile.y,4) else 2.35
			put("box","wall" if theme == "temple" else "metal",at+Vector3.UP*(height*0.5),Vector3(0.98,height,0.71),angle)
			put("box","ledge" if theme == "temple" else "trim",at+Vector3.UP*(height+0.08),Vector3(0.98,0.16,0.82),angle)
			put("box","dark" if theme == "temple" else "trim",at+Vector3(0,height*0.54,0.365).rotated(Vector3.UP,angle),Vector3(0.89,0.055,0.03),angle)
		if rear and (m.tile(tile+Vector2i.LEFT) == "#" or m.tile(tile+Vector2i.RIGHT) == "#"):
			put("box","ledge" if theme == "temple" else "trim",at+Vector3.UP*2.13,Vector3(0.97,0.12,0.82),angle)
			for side in [-1,1]:
				put("box","dark",at+Vector3(side*0.39,1.55,0.0).rotated(Vector3.UP,angle),Vector3(0.075,1.03,0.72),angle)
		else:
			put("bevel","wall" if theme == "temple" else "metal",at+Vector3.UP*1.91,Vector3(0.78,0.25,0.78),angle)
	else:
		put("bevel","ledge" if theme == "temple" else "trim",at+Vector3.UP*0.77,Vector3(0.98,0.09,0.73),angle)
		if theme == "dock":
			for side in [-1,1]:
				put("box","metal",at+Vector3(side*0.36,0.39,0.0).rotated(Vector3.UP,angle),Vector3(0.085,0.72,0.58),angle)
