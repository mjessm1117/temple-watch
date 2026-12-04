extends MultiMeshInstance3D
## One draw, at most eight slow quads above existing cover; no particle server dependency.
var cues: Array[Dictionary] = []
var phase := 0.0
var tick := 0.0

func configure(theme: String, anchors: Array[Dictionary], low: bool) -> void:
	name = "W48PropsAmbient"
	for anchor in anchors:
		if cues.size() >= (6 if low else 8): break
		cues.append(anchor)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	material.emission_enabled = true
	material.emission = Color("e9c181") if theme == "temple" else Color("7ac8d4")
	material.emission_energy_multiplier = 0.25
	quad.material = material
	var pool := MultiMesh.new()
	pool.transform_format = MultiMesh.TRANSFORM_3D
	pool.use_colors = true
	pool.instance_count = cues.size()
	pool.mesh = quad
	multimesh = pool
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = 40.0
	_update_instances()

func _process(delta: float) -> void:
	tick += delta
	if tick < 1.0 / 30.0: return
	phase = fposmod(phase + tick, 1000.0)
	tick = 0.0
	_update_instances()

func _update_instances() -> void:
	if multimesh == null: return
	for i in cues.size():
		var cue: Dictionary = cues[i]
		var kind: String = cue.kind
		var at: Vector3 = cue.at
		var drift := phase * (0.18 if kind == "steam" else 0.10)
		var width := 0.36 if kind == "holo" else 0.08 if kind == "steam" else 0.055
		var height := 0.27 if kind == "holo" else 0.13 if kind == "steam" else 0.055
		var offset := Vector3(0, 0, 0)
		if kind != "holo":
			offset = Vector3(sin(phase * 0.7 + i * 2.1) * 0.16, fposmod(drift + i * 0.19, 0.47), cos(phase * 0.5 + i * 1.9) * 0.15)
		var scale := Basis.from_scale(Vector3(width, height, 1))
		multimesh.set_instance_transform(i, Transform3D(scale, at + offset))
		var alpha := 0.53 if kind == "holo" else 0.25 if kind == "steam" else 0.43 if kind == "ember" else 0.20
		alpha *= 0.7 + 0.3 * sin(phase * (5.4 if kind == "holo" else 1.5) + i * 1.9)
		var color := Color("78cbd6") if kind == "holo" else Color("b6d4d6") if kind == "steam" else Color("ffa456") if kind == "ember" else Color("d8c09c")
		color.a = alpha
		multimesh.set_instance_color(i, color)
