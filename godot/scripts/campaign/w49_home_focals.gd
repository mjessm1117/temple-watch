extends RefCounted
## Room-specific, static cutaway props. TempleGeometry merges these by shared material.
const STONE := Color("47565b")
const BRASS := Color("a89165")
const DARK := Color("253840")
const COOL := Color("70c9d5")
const WARM := Color("e6ae66")
const GREEN := Color("638e75")

static func put(art: RefCounted, cell: Node3D, info: Dictionary) -> void:
	var id := str(info.id)
	var accent: Color = info.color
	var focus := Node3D.new(); focus.name = "Focal_" + id; cell.add_child(focus)
	match id:
		"council": _council(art, focus)
		"war": _war(art, focus)
		"archives": _archives(art, focus)
		"armory": _armory(art, focus)
		"comms": _comms(art, focus)
		"gardens": _garden(art, focus)
		"training": _training(art, focus)
		"barracks": _barracks(art, focus)
		"medical": _medical(art, focus)
		"forge": _forge(art, focus)
		"hangar": _hangar(art, focus)
		"works": _works(art, focus)
		"under": _under(art, focus)
		"u0", "u1", "u2": _vault(art, focus, id)
		_: _spire(art, focus, id, accent)
	# Emissive geometry gives each room a pool of light without per-room live lights.
	var warm := id in ["council", "training", "forge", "hangar", "barracks", "works", "u2"]
	var light_color: Color = WARM if warm else COOL
	var pool: MeshInstance3D = art.cylinder(cell, Vector3(0, 0.111, -0.2), 1.17 if warm else 0.92, 0.014, light_color.darkened(0.65), -1, 0.35)
	pool.name = "FloorLightPool"
	art.box(cell, Vector3(0, 1.86, -1.25), Vector3(1.25, 0.035, 0.035), light_color, 0.85)

static func _shelf(art: RefCounted, cell: Node3D, x: float, color: Color = COOL) -> void:
	art.box(cell, Vector3(x, 0.9, -1.04), Vector3(0.82, 1.6, 0.33), DARK)
	for y in [0.44, 0.94, 1.44]:
		art.box(cell, Vector3(x, y, -0.79), Vector3(0.8, 0.06, 0.43), BRASS)
		art.box(cell, Vector3(x - 0.22, y + 0.12, -0.79), Vector3(0.16, 0.19, 0.18), color, 0.35)

static func _council(art: RefCounted, cell: Node3D) -> void:
	art.cylinder(cell, Vector3(0, 0.25, -0.2), 0.75, 0.24, STONE)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var x := cos(a) * 1.25
		var z := sin(a) * 0.82 - 0.15
		art.box(cell, Vector3(x, 0.28, z), Vector3(0.39, 0.18, 0.36), BRASS)
		art.box(cell, Vector3(x, 0.54, z - 0.17), Vector3(0.4, 0.49, 0.12), STONE)
	var sky := TorusMesh.new(); sky.inner_radius = 0.68; sky.outer_radius = 0.8
	var ring: MeshInstance3D = art.shape(cell, sky, Vector3(0, 2.29, -0.25), COOL, 0.75)
	ring.rotation.x = PI / 2.0

static func _war(art: RefCounted, cell: Node3D) -> void:
	art.cylinder(cell, Vector3(0, 0.49, -0.15), 0.82, 0.48, STONE)
	art.cylinder(cell, Vector3(0, 0.76, -0.15), 0.9, 0.06, COOL, -1, 1.0)
	for i in 3:
		var marker: MeshInstance3D = art.box(cell, Vector3(-0.45 + i * 0.45, 1.02 + i * 0.11, -0.2), Vector3(0.09, 0.33, 0.09), WARM, 1.0)
		marker.rotation.z = -0.15 + i * 0.15

static func _archives(art: RefCounted, cell: Node3D) -> void:
	for x in [-1.38, 1.38]: _shelf(art, cell, x)
	art.box(cell, Vector3(0, 0.48, -0.08), Vector3(1.24, 0.12, 0.78), BRASS)
	art.box(cell, Vector3(0, 0.57, -0.08), Vector3(0.94, 0.035, 0.56), COOL, 1.3)
	for x in [-0.36, 0.36]: art.box(cell, Vector3(x, 0.3, -0.08), Vector3(0.1, 0.42, 0.12), STONE)

static func _armory(art: RefCounted, cell: Node3D) -> void:
	art.box(cell, Vector3(0, 0.86, -1.07), Vector3(2.5, 1.45, 0.2), DARK)
	for x in [-0.82, 0.0, 0.82]:
		art.box(cell, Vector3(x, 0.8, -0.84), Vector3(0.1, 1.05, 0.12), BRASS)
		art.box(cell, Vector3(x, 1.28, -0.7), Vector3(0.045, 0.82, 0.045), COOL, 1.25)
	art.box(cell, Vector3(0, 0.32, 0.2), Vector3(1.7, 0.46, 0.7), STONE)

static func _comms(art: RefCounted, cell: Node3D) -> void:
	art.cylinder(cell, Vector3(0, 0.55, -0.3), 0.59, 0.52, STONE)
	var dish := CylinderMesh.new(); dish.top_radius = 0.56; dish.bottom_radius = 0.12; dish.height = 0.18; dish.radial_segments = 12
	var node: MeshInstance3D = art.shape(cell, dish, Vector3(0, 1.0, -0.3), COOL, 0.45)
	node.rotation.z = -0.37
	art.box(cell, Vector3(0.18, 1.42, -0.3), Vector3(0.045, 0.78, 0.045), WARM, 1.0)

static func _garden(art: RefCounted, cell: Node3D) -> void:
	for x in [-1.25, 1.25]:
		art.cylinder(cell, Vector3(x, 0.22, -0.35), 0.43, 0.33, BRASS)
		art.cylinder(cell, Vector3(x, 0.83, -0.35), 0.26, 0.94, GREEN, 0.08)
	art.cylinder(cell, Vector3(0, 0.2, -0.4), 0.56, 0.2, COOL, -1, 0.45)
	art.box(cell, Vector3(0, 0.38, 0.65), Vector3(1.5, 0.15, 0.36), BRASS)

static func _training(art: RefCounted, cell: Node3D) -> void:
	for x in [-0.9, 0.78]:
		art.cylinder(cell, Vector3(x, 0.15, -0.35), 0.31, 0.13, STONE)
		art.cylinder(cell, Vector3(x, 0.79, -0.35), 0.15, 1.1, BRASS, 0.1)
		art.box(cell, Vector3(x, 1.15, -0.35), Vector3(0.58, 0.08, 0.1), BRASS)
	art.box(cell, Vector3(1.63, 0.68, -1.1), Vector3(0.2, 1.18, 0.2), DARK)
	for y in [0.68, 1.02, 1.36]: art.box(cell, Vector3(1.63, y, -0.92), Vector3(0.045, 0.31, 0.045), COOL, 1.1)

static func _barracks(art: RefCounted, cell: Node3D) -> void:
	for x in [-1.15, 1.15]:
		for y in [0.36, 1.12]:
			art.box(cell, Vector3(x, y, -0.45), Vector3(0.88, 0.1, 1.45), STONE)
			art.box(cell, Vector3(x, y + 0.08, -0.45), Vector3(0.75, 0.06, 1.2), GREEN)
		art.box(cell, Vector3(x - 0.4, 0.74, -0.45), Vector3(0.07, 1.3, 0.08), BRASS)
	art.box(cell, Vector3(0, 0.38, 0.25), Vector3(0.67, 0.55, 0.67), DARK)

static func _medical(art: RefCounted, cell: Node3D) -> void:
	art.cylinder(cell, Vector3(0.52, 0.27, -0.55), 0.55, 0.24, STONE)
	art.cylinder(cell, Vector3(0.52, 1.15, -0.55), 0.43, 1.55, COOL.darkened(0.35), -1, 0.45)
	art.cylinder(cell, Vector3(0.52, 2.01, -0.55), 0.58, 0.15, BRASS)
	for x in [-0.9, 1.8]: art.box(cell, Vector3(x, 0.43, 0.14), Vector3(0.7, 0.28, 1.2), STONE)
	art.box(cell, Vector3(-1.45, 1.12, -1.08), Vector3(0.52, 0.65, 0.13), COOL, 0.85)

static func _forge(art: RefCounted, cell: Node3D) -> void:
	art.box(cell, Vector3(0.42, 0.56, -0.25), Vector3(1.5, 0.7, 0.9), STONE)
	art.box(cell, Vector3(0.42, 0.96, -0.25), Vector3(1.1, 0.07, 0.7), WARM, 2.0)
	art.box(cell, Vector3(-1.23, 0.78, -0.94), Vector3(0.4, 1.42, 0.36), DARK)
	art.box(cell, Vector3(-1.23, 1.19, -0.7), Vector3(0.2, 0.44, 0.08), COOL, 0.8)

static func _hangar(art: RefCounted, cell: Node3D) -> void:
	art.box(cell, Vector3(0, 0.32, 0.04), Vector3(3.1, 0.08, 1.58), STONE)
	var hull: MeshInstance3D = art.box(cell, Vector3(0, 0.7, -0.23), Vector3(1.18, 0.45, 1.65), BRASS)
	hull.rotation.y = 0.12
	for x in [-1.0, 1.0]:
		var wing: MeshInstance3D = art.box(cell, Vector3(x, 0.53, 0.03), Vector3(1.08, 0.08, 0.75), STONE)
		wing.rotation.y = -0.16 if x < 0 else 0.16
	art.box(cell, Vector3(0, 0.99, -0.55), Vector3(0.53, 0.1, 0.5), COOL, 0.6)

static func _works(art: RefCounted, cell: Node3D) -> void:
	art.box(cell, Vector3(-0.9, 1.1, -0.95), Vector3(0.14, 2.0, 0.14), BRASS)
	art.box(cell, Vector3(0, 1.98, -0.95), Vector3(1.9, 0.12, 0.14), BRASS)
	art.box(cell, Vector3(0.78, 1.52, -0.95), Vector3(0.06, 0.88, 0.06), DARK)
	art.box(cell, Vector3(0.75, 0.53, -0.25), Vector3(1.02, 0.88, 0.86), STONE)
	art.box(cell, Vector3(-1.1, 0.24, 0.5), Vector3(0.8, 0.38, 0.74), DARK)

static func _under(art: RefCounted, cell: Node3D) -> void:
	for x in [-1.12, 0.0, 1.12]:
		art.box(cell, Vector3(x, 0.42, -0.42), Vector3(0.72, 0.68, 0.7), DARK)
		art.box(cell, Vector3(x, 0.79, -0.42), Vector3(0.62, 0.05, 0.6), BRASS)
	art.box(cell, Vector3(0, 1.76, -1.28), Vector3(2.15, 0.12, 0.08), WARM, 0.7)

static func _vault(art: RefCounted, cell: Node3D, id: String) -> void:
	art.cylinder(cell, Vector3(0, 0.24, -0.3), 0.7, 0.2, STONE)
	if id == "u0":
		art.cylinder(cell, Vector3(0, 0.78, -0.3), 0.14, 0.92, COOL, 0.04, 1.1)
	elif id == "u1":
		var relic := CylinderMesh.new(); relic.radial_segments = 4; relic.bottom_radius = 0.38; relic.top_radius = 0.0; relic.height = 0.7
		art.shape(cell, relic, Vector3(0, 0.74, -0.3), COOL, 1.0)
	else:
		art.box(cell, Vector3(0, 0.86, -0.7), Vector3(1.08, 1.24, 0.22), BRASS)
		art.box(cell, Vector3(0, 1.16, -0.53), Vector3(0.55, 0.48, 0.04), WARM, 0.7)

static func _spire(art: RefCounted, cell: Node3D, id: String, accent: Color) -> void:
	art.cylinder(cell, Vector3(0, 0.32, -0.3), 0.52, 0.28, STONE)
	var relic := CylinderMesh.new(); relic.radial_segments = 4; relic.bottom_radius = 0.32; relic.top_radius = 0.05; relic.height = 0.86
	var node: MeshInstance3D = art.shape(cell, relic, Vector3(0, 0.88, -0.3), accent, 0.9)
	node.rotation.y = float(id.unicode_at(id.length() - 1)) * 0.14
