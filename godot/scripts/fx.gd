extends Node3D
const Audio = preload("res://scripts/audio.gd")
const Signature27 = preload("res://scripts/w27d_ability_signature.gd")
var view_camera: Camera3D
var overlay: Control
var _scorches: Array[Node3D] = []
var float_anchors: Array[Dictionary] = []
var _float_pool: Array[Label] = []
var _hit_stop_serial := 0
var _time_scale_before := 1.0
var _kill_slow_before := 1.0
var _kill_slow_active := false
var _billboards: MultiMeshInstance3D
var _ability_preview: Dictionary = {}
const BLAST_CORE_SECONDS := 0.19
const BLAST_SHELL_SECONDS := 0.48
const CAMERA_IMPULSE_MAX := 0.16
const HIT_STOP_LIMIT := 0.3
func impact_budget27() -> Dictionary:
	return Signature27.budget()

func contact_scale27(at: Vector3) -> float:
	if view_camera == null: return 1.0
	return clampf(view_camera.global_position.distance_to(at) / 11.0, 1.0, 3.2)

func hit_stop(seconds := 0.055) -> void:
	if _hit_stop_serial == 0: _time_scale_before = Engine.time_scale
	_hit_stop_serial += 1
	var serial := _hit_stop_serial
	Engine.time_scale = 0.12
	get_tree().create_timer(minf(seconds, HIT_STOP_LIMIT), true, false, true).timeout.connect(func() -> void:
		if serial == _hit_stop_serial:
			Engine.time_scale = _time_scale_before
			_hit_stop_serial = 0)
func _exit_tree() -> void:
	if _kill_slow_active: Engine.time_scale = _kill_slow_before
	elif _hit_stop_serial != 0: Engine.time_scale = _time_scale_before
func _cue(kind: String) -> void:
	var game := get_parent()
	if game != null and game.get("sound") != null and game.sound.has_method("cue"):
		game.sound.cue(kind)
		return
	var synth := Audio.new()
	var stream := synth._synthesize(kind)
	synth.free()
	var voice := AudioStreamPlayer.new()
	voice.stream = stream
	voice.volume_db = -20.0
	add_child(voice)
	voice.play()
	voice.finished.connect(voice.queue_free)

func _impact_audio24(kind: String) -> void:
	var game := get_parent()
	var sound: Node = game.get("sound") if game != null else null
	if sound != null:
		if sound.has_method("impact_layers24"): sound.impact_layers24(kind)
		return
	_cue("whiz" if kind == "miss" else "saber_clash" if kind == "saber" else "push" if kind == "force" else "hit")

func impact24_cue(kind: String, pos: Vector3, power: float = 1.0) -> void:
	var strength := clampf(power, 0.25, 2.0)
	var read_scale := contact_scale27(pos)
	match kind:
		"hit", "crit", "kill", "saber", "force":
			var color := Color("89efff") if kind == "force" else Color("d8f9ff") if kind == "saber" else Color("ffe2a5")
			_layer(pos, 0.47 * strength * read_scale, Color(color, 0.92), 0.16)
			_layer(pos + Vector3.UP * 0.08, 0.23 * strength * read_scale, Color.WHITE, 0.10)
			burst(pos, color, 6)
			_impact_audio24("force" if kind == "force" else "saber" if kind == "saber" else "blaster")
			if kind == "hit": hit_stop(0.04)
			elif kind == "crit" or kind == "kill": hit_stop(0.055)
		"miss_near": _miss_contact24(pos, pos, strength)
		"blast": blast(pos)
		"leap_land":
			ring(pos - Vector3.UP * 0.95, Color("d4c3a1"), 1.15 * strength)
			for i in 3: _layer(pos + Vector3(float(i - 1) * 0.28, -0.65, 0), 0.42, Color("a8a092", 0.55), 0.48, Vector3(float(i - 1) * 0.38, 0.48, 0))
			_cue("step")
		"cover_break":
			cover_chunks(pos)
			_impact_audio24("blaster")

func _miss_contact24(at: Vector3, target: Vector3, strength: float = 1.0) -> void:
	_layer(at, 0.28 * strength * contact_scale27(at), Color("e8ca9a", 0.9), 0.14)
	burst(at, Color("e8c896"), 4)
	_scorch(at)
	_flinch_near24(target)
	_impact_audio24("miss")

func _flinch_near24(pos: Vector3) -> void:
	var game := get_parent()
	if game == null: return
	var candidates: Variant = game.get("views")
	if not candidates is Dictionary: return
	var nearest: Node3D
	var distance := 2.25 * 2.25
	for view in candidates.values():
		if not view is Node3D or not is_instance_valid(view): continue
		var delta: Vector3 = view.global_position + Vector3.UP - pos
		if delta.length_squared() < distance:
			distance = delta.length_squared()
			nearest = view
	if nearest != null and nearest.has_method("flinch24"): nearest.flinch24()

func setup(cam: Camera3D, ui: Control) -> void:
	view_camera = cam
	overlay = ui

func _ensure_billboards() -> void:
	if is_instance_valid(_billboards):
		if _billboards.capacity != (12 if _tier() == "low" else 32): _billboards.configure(_tier() == "low")
		return
	_billboards = preload("res://scripts/w23_lightfx_billboards.gd").new()
	add_child(_billboards)
	_billboards.configure(_tier() == "low")

func _layer(at: Vector3, size: float, color: Color, life: float, drift := Vector3.ZERO) -> void:
	_ensure_billboards()
	_billboards.spawn(at, size, color, life, drift)

func _tier() -> String:
	var graphics := get_node_or_null("/root/Graphics")
	return str(graphics.effective) if graphics else "high"

func _material(color: Color, glow := true) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if glow:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 2.4
	return material

func _sphere(at: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius; mesh.height = radius * 2
	var node := MeshInstance3D.new()
	node.mesh = mesh; node.material_override = _material(color)
	node.position = at; add_child(node)
	return node

func _flash(at: Vector3, color: Color, energy: float, duration: float) -> void:
	if _tier() == "low": return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 2.5
	light.shadow_enabled = false
	light.position = at
	add_child(light)
	var tween := _paced_tween()
	tween.tween_property(light, "light_energy", 0.0, duration)
	tween.tween_callback(light.queue_free)

func contact(at: Vector3, clash := false) -> void:
	# The two emissive meshes remain legible without dynamic lighting or glow.
	var color := Color("a5f2ff") if clash else Color("ffe2ab")
	var read_scale := contact_scale27(at)
	_layer(at, (0.72 if clash else 0.5) * read_scale, Color(color, 0.75), 0.10)
	_layer(at + Vector3.UP * 0.1, 0.34 * read_scale, Color.WHITE, 0.16)
	_layer(at, 0.40 * read_scale, Color("8e8c88", 0.28), 0.36, Vector3(0.1, 0.5, 0))
	var core := _sphere(at, 0.22 if clash else 0.16, color)
	core.name = "HitCore"
	core.scale = Vector3.ONE * read_scale
	var rim := MeshInstance3D.new()
	rim.name = "HitRim"
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.33; mesh.outer_radius = 0.43
	rim.mesh = mesh
	rim.material_override = _material(color)
	rim.position = at
	rim.scale = Vector3.ONE * read_scale
	rim.rotation.x = PI * 0.5
	add_child(rim)
	var tween := _paced_tween().set_parallel(true)
	tween.tween_property(core, "scale", Vector3.ZERO, 0.22)
	tween.tween_property(rim, "scale", Vector3.ONE * 2.0 * read_scale, 0.22)
	tween.tween_property(rim, "transparency", 1.0, 0.22)
	tween.chain().tween_callback(func() -> void: core.queue_free(); rim.queue_free())

func camera_impulse(power: float = 0.12, duration: float = 0.18) -> void:
	if view_camera == null or bool(preload("res://scripts/campaign/strat_preferences.gd").get_value("motion")): return
	var amplitude := clampf(power, 0.0, CAMERA_IMPULSE_MAX)
	var seconds := clampf(duration, 0.0, 0.24)
	var original := view_camera.position
	var tween := create_tween()
	tween.tween_property(view_camera, "position", original + Vector3(amplitude, amplitude * 0.45, 0), seconds * 0.25)
	tween.tween_property(view_camera, "position", original - Vector3(amplitude * 0.5, amplitude * 0.2, 0), seconds * 0.25)
	tween.tween_property(view_camera, "position", original, seconds * 0.5)

func blast(at: Vector3, ion := false) -> void:
	var color := Color("b7a0ff") if ion else Color("ffb050")
	_layer(at, 1.2, Color("fff4d6", 0.95) if not ion else Color("e9dfff", 0.95), 0.32)
	_layer(at, 0.76, Color(color, 0.9), 0.40)
	for i in (2 if _tier() == "low" else 4):
		var offset := Vector3(float(i) * 0.28 - 0.2, 0.1, float(i % 2) * 0.3)
		_layer(at + offset, 0.28, Color(color, 0.65), 0.45, offset + Vector3.UP * 0.8)
	# Column and ground contact share the existing billboard draw on Low.
	for i in 3:
		_layer(at + Vector3(float(i - 1) * 0.18, -0.18 + float(i) * 0.5, 0), 1.15 + float(i) * 0.25, Color("879195", 0.82 - float(i) * 0.07), 1.45, Vector3(float(i - 1) * 0.08, 0.85, 0))
	var visual_scale := blast_screen_scale(get_viewport().get_visible_rect().size)
	var core := _sphere(at, 0.18 if _tier() == "low" else 0.30, Color("fff2cc") if not ion else Color("e1d6ff"))
	core.name = "BlastCore"
	core.transparency = 0.48
	var shell := _sphere(at, 0.38, color)
	shell.name = "BlastShell"
	shell.transparency = 0.65
	if _tier() == "low": shell.visible = false # The pooled flash/smoke draws the Low shell.
	var first := _paced_tween().set_parallel(true)
	first.tween_property(core, "scale", Vector3.ONE * 2.0 * visual_scale, BLAST_CORE_SECONDS)
	first.tween_property(core, "transparency", 1.0, BLAST_CORE_SECONDS)
	first.chain().tween_callback(core.queue_free)
	var second := _paced_tween().set_parallel(true)
	second.tween_property(shell, "scale", Vector3(4.5, 2.5, 4.5) * visual_scale, BLAST_SHELL_SECONDS)
	second.tween_property(shell, "transparency", 1.0, BLAST_SHELL_SECONDS)
	second.chain().tween_callback(shell.queue_free)
	ring(at - Vector3.UP * 0.96, color, 2.4 * visual_scale)
	burst(at, color, 12)
	camera_impulse()
	var game := get_parent()
	if game != null and game.get("sound") != null and game.sound.has_method("cue"): game.sound.cue("blast")
	else: _cue("blast")

static func blast_screen_scale(size: Vector2) -> float:
	return 0.55 if size.x < size.y else 1.0

func burst(at: Vector3, color: Color, count := 8) -> void:
	count = mini(count,4 if _tier() == "low" else 8 if _tier() == "medium" else count)
	var read_scale := contact_scale27(at)
	var rng := RandomNumberGenerator.new(); rng.randomize()
	for i in range(count):
		var vector := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.15, 1.1), rng.randf_range(-1, 1))
		if _tier() == "low":
			_layer(at, (0.12 if i % 3 else 0.18) * read_scale, Color(color, 0.85), 0.26, vector * 2.7 * read_scale)
			continue
		var spark := _sphere(at, 0.025 if i % 3 else 0.04, color)
		var tween := _paced_tween().set_parallel(true)
		tween.tween_property(spark, "position", at + vector * 0.65, 0.24)
		tween.tween_property(spark, "scale", Vector3.ZERO, 0.24)
		tween.chain().tween_callback(spark.queue_free)

func _scorch(at: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.19 * contact_scale27(at); mesh.bottom_radius = mesh.top_radius; mesh.height = 0.007
	var decal := MeshInstance3D.new()
	decal.mesh = mesh
	decal.material_override = _material(Color("25201e"), false)
	decal.position = Vector3(at.x, maxf(0.018, at.y - 1.08), at.z)
	decal.set_meta("born_turn",_battle_turn())
	decal.set_meta("born_ms",Time.get_ticks_msec())
	add_child(decal)
	_scorches.append(decal)
	if _scorches.size() > (12 if _tier() == "low" else 24):
		_scorches.pop_front().queue_free()

func _battle_turn() -> int:
	var game := get_parent()
	return int(game.mission.turn) if game != null and game.has_method("_build_terrain") and game.mission != null else 0

func bolt(from: Vector3, to: Vector3, enemy: bool, miss: bool) -> void:
	var color := Color("ff5364") if enemy else Color("70dfff")
	var direction := (to - from).normalized()
	var end := preload("res://scripts/w38hit_feedback.gd").miss_endpoint(from, to) if miss else to
	_flash(from, color, 2.0, 0.09)
	_layer(from, 0.42, Color(color, 0.85), 0.10)
	burst(from, color, 4)
	var core: MeshInstance3D
	var duration := clampf(from.distance_to(end) / 38.0, 0.11, 0.31)
	if _tier() == "low":
		_layer(from, 0.25, Color(color, 0.95), duration, (end - from) / duration)
	else:
		core = _sphere(from, 0.075, Color.WHITE)
		core.scale = Vector3(0.8, 0.8, 4.5)
		core.look_at(end, Vector3.UP)
	var glow: MeshInstance3D
	if _tier() != "low":
		glow = _sphere(from, 0.15, color)
		glow.scale = Vector3(0.6, 0.6, 3.0)
		glow.look_at(end, Vector3.UP)
		var beam_mesh := CylinderMesh.new(); beam_mesh.top_radius = 0.018; beam_mesh.bottom_radius = 0.018; beam_mesh.height = from.distance_to(end)
		var beam := MeshInstance3D.new(); beam.mesh = beam_mesh; beam.material_override = _material(color)
		beam.position = (from + end) * 0.5
		beam.quaternion = Quaternion(Vector3.UP, direction)
		add_child(beam)
		var beam_fade := _paced_tween()
		beam_fade.tween_interval(0.08)
		beam_fade.tween_property(beam, "scale", Vector3.ZERO, 0.13)
		beam_fade.tween_callback(beam.queue_free)
	if overlay != null and view_camera != null and _tier() != "low":
		var streak := Line2D.new()
		streak.points = PackedVector2Array([view_camera.unproject_position(from), view_camera.unproject_position(end)])
		streak.width = 3.0; streak.default_color = color
		overlay.add_child(streak)
		var fade := _paced_tween()
		fade.tween_property(streak, "modulate:a", 0.0, 0.18).set_delay(0.04)
		fade.tween_callback(streak.queue_free)
	var tween := _paced_tween().set_parallel(true)
	if core != null: tween.tween_property(core, "position", end, duration)
	else: tween.tween_interval(duration)
	if glow != null: tween.tween_property(glow, "position", end, duration)
	tween.chain().tween_callback(func() -> void:
		_flash(end, Color("ffd7a4"), 0.9, 0.1)
		if miss: _miss_contact24(end, to)
		else: impact24_cue("hit", end)
		_layer(end, 0.25, Color("a5a6a8", 0.38), 0.42, Vector3.UP * 0.35)
		if not miss:
			burst(end, color, 10)
			_scorch(end)
		if core != null: core.queue_free()
		if glow != null: glow.queue_free())

func shockwave(from: Vector3, to: Vector3) -> void:
	_layer(from, 0.8, Color("b9f3ff", 0.55), 0.16)
	var wave := _sphere(from, 0.22, Color("8beafa"))
	wave.scale = Vector3(1.0, 0.25, 1.0)
	_flash(from, Color("8beafa"), 1.1, 0.16)
	var tween := _paced_tween().set_parallel(true)
	tween.tween_property(wave, "position", to, 0.28)
	tween.tween_property(wave, "scale", Vector3(6, 0.12, 6), 0.36)
	tween.chain().tween_callback(func() -> void:
		_layer(to, 0.85, Color("8ceaff", 0.62), 0.20)
		_layer(to, 0.55, Color("777f91", 0.25), 0.48, Vector3.UP * 0.3)
		burst(to, Color("9cefff"), 12)
		ring(to - Vector3.UP * 0.8, Color("a1eeff"), 1.6)
		if _tier() == "high": ring(to - Vector3.UP * 0.78, Color("c7f6ff"), 2.4)
		cover_chunks(to)
		impact24_cue("force", to)
		wave.queue_free())

func saber(from: Vector3, to: Vector3) -> void:
	_cue("ignite")
	var mid := (from + to) * 0.5 + Vector3.UP * 0.45
	_layer(mid, 0.7, Color("86eaff", 0.62), 0.17)
	_layer(to, 0.42, Color.WHITE, 0.13)
	var ribbon := _saber_ribbon(from,to)
	var trail := _sphere(mid, 0.13, Color("80eaff"))
	trail.scale = Vector3(0.8, 0.8, 4.5)
	trail.look_at(to, Vector3.UP)
	_flash(mid, Color("80eaff"), 1.0, 0.18)
	var tween := _paced_tween()
	tween.tween_property(trail, "position", to, 0.15)
	tween.tween_property(trail, "scale", Vector3.ZERO, 0.1)
	tween.tween_callback(trail.queue_free)
	var ribbon_fade := _paced_tween()
	ribbon_fade.tween_property(ribbon,"transparency",1.0,0.24)
	ribbon_fade.tween_callback(ribbon.queue_free)
	burst(to, Color("f1fbff"), 12)
	impact24_cue("saber", to)

func _saber_ribbon(from: Vector3, to: Vector3) -> MeshInstance3D:
	var steps := 4 if _tier() == "low" else 10
	var across := (to-from).cross(Vector3.UP).normalized()
	if across.length_squared() < 0.01: across = Vector3.RIGHT
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in steps:
		var a := float(i)/steps
		var b := float(i+1)/steps
		var pa := from.lerp(to,a)+Vector3.UP*(sin(a*PI)*0.7)
		var pb := from.lerp(to,b)+Vector3.UP*(sin(b*PI)*0.7)
		var wa := 0.26*(1.0-a)+0.03
		var wb := 0.26*(1.0-b)+0.03
		for point in [pa-across*wa,pa+across*wa,pb+across*wb,pa-across*wa,pb+across*wb,pb-across*wb]: surface.add_vertex(point)
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = surface.commit()
	var mat := _material(Color("6deaff"))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ribbon.material_override = mat
	add_child(ribbon)
	return ribbon

func cover_chunks(at: Vector3) -> void:
	var rng := RandomNumberGenerator.new(); rng.randomize()
	for i in (3 if _tier() == "low" else 5 if _tier() == "medium" else 8):
		var mesh := BoxMesh.new(); mesh.size = Vector3(0.14, 0.1, 0.14)
		var chunk := MeshInstance3D.new(); chunk.mesh = mesh
		chunk.material_override = _material(Color("9a9d98"), false)
		chunk.position = at; add_child(chunk)
		var offset := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 1), rng.randf_range(-1, 1))
		var tween := _paced_tween().set_parallel(true)
		tween.tween_property(chunk, "position", at + offset, 0.36)
		tween.tween_property(chunk, "scale", Vector3.ZERO, 0.36).set_delay(0.1)
		tween.chain().tween_callback(chunk.queue_free)
func float_text(at: Vector3, value: String, color: Color, large := false, pooled := false) -> Label:
	if overlay == null or view_camera == null: return null
	var label: Label = preload("res://scripts/w42_float_pool.gd").acquire(self, overlay) if pooled else Label.new()
	if not pooled: overlay.add_child(label)
	label.show()
	label.modulate.a = 1.0
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = value
	label.add_theme_font_size_override("font_size", 31 if large else 23)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.position = view_camera.unproject_position(at) - Vector2(35, 18)
	var tween := _paced_tween().set_parallel(true)
	float_anchors.append({"label":label, "at":at, "age":0.0})
	tween.tween_property(label, "modulate:a", 0.0, 0.8).set_delay(0.2)
	if pooled:
		label.set_meta("w42_float_tween", tween)
		tween.chain().tween_callback(func() -> void:
			label.hide()
			label.remove_from_group("w42_phone_results"))
	else: tween.chain().tween_callback(label.queue_free)
	return label

func heal(at: Vector3, amount: int) -> void:
	var color := Color("60ed97")
	_flash(at, color, 1.8, 0.42)
	burst(at, color, 14)
	float_text(at + Vector3.UP * 0.7, "+%d HP" % amount if amount > 0 else "PROTECTED", color, true)

func ring(at: Vector3, color: Color, radius: float = 1.0, duration: float = 0.5) -> void:
	var node := MeshInstance3D.new()
	var mesh := TorusMesh.new(); mesh.inner_radius = 0.88; mesh.outer_radius = 1.0
	node.mesh = mesh; node.material_override = _material(color); node.position = at
	node.scale = Vector3.ONE * 0.12; add_child(node)
	var tween := _paced_tween().set_parallel(true)
	tween.tween_property(node, "scale", Vector3(radius, 0.15, radius), duration)
	tween.tween_property(node, "transparency", 1.0, duration)
	tween.chain().tween_callback(node.queue_free)

func ability(id: String, from: Vector3, to: Vector3) -> void:
	var def: Dictionary = {}
	var preview: Dictionary = {}
	if get_parent() != null and get_parent().has_method("_use_ability"):
		var game = get_parent()
		def = game.mission.abilities.get(id, {})
		if int(_ability_preview.get("actor_id", -1)) == int(game.selected_id):
			preview["actor"] = _ability_preview.get("actor", {})
		if int(_ability_preview.get("target_id", -1)) == int(game.target_id):
			preview["target"] = _ability_preview.get("target", {})
	var signature: Dictionary = Signature27.profile(id, def, preview.get("target", {}), preview.get("actor", {}))
	if not signature.is_empty():
		if signature.has("color"):
			_ability_class_tell(to, signature)
			if str(signature.get("category", "")) == "chain":
				get_tree().create_timer(0.18).timeout.connect(func() -> void:
					if is_inside_tree(): Signature27.chain_result_pulse(self, to))
		else:
			_ability_signature27(id, from, to, signature)
		return
	# The web's blue telekinesis / gold mind / green life / violet stasis vocabulary.
	if id == "pull": shockwave(to, from)
	elif id in ["push", "forceWave"]: shockwave(from, to); ring(from - Vector3.UP * 0.8, Color("9fe7ff"), 2.8)
	elif id in ["stun", "mindTrick", "beastCalm"]:
		ring(to + Vector3.UP * 0.5, Color("e0bd78"), 0.65); burst(to, Color("ffe7a0"), 18)
	elif id in ["forceHeal", "massHeal", "medBeacon", "forceRevive", "heal", "medpac", "revive", "reviveStim"]:
		for i in range(3): ring(to + Vector3.UP * (i * 0.35 - 0.7), Color("7fd99a"), 0.7 + i * 0.2)
		_flash(to, Color("7fd99a"), 2.0, 0.5)
	elif id in ["stasisField", "choke", "shadowStep", "root"]:
		for i in range(4): ring(to + Vector3.UP * (i * 0.4 - 0.7), Color("b294f5"), 0.6)
		burst(to, Color("b294f5"), 22)
	elif id in ["barrier", "shieldDrone", "shieldWall", "guard"]:
		var dome := _sphere(to, 0.85, Color("7fd99a")); dome.transparency = 0.65
		var tween := _paced_tween(); tween.tween_property(dome, "transparency", 1.0, 0.85); tween.tween_callback(dome.queue_free)
	elif id in ["grenade", "ionNade", "barrage", "moStrike", "tremor", "collapse"]:
		blast(to, id == "ionNade")
		if id != "ionNade": cover_chunks(to); _scorch(to)
	elif id in ["breach", "saberThrow", "flurry", "mightyBlow", "precisionStrike", "sweep"]: saber(from, to)
	elif id in ["battleMed", "meditate", "bondAid", "bondStrike", "handoff", "moRally", "moSurge"]:
		ring(from - Vector3.UP * 0.8, Color("79d3e2"), 2.2); ring(to - Vector3.UP * 0.8, Color("79d3e2"), 1.0)
	elif id in ["rapidFire", "deadeye", "chainShot", "snipe", "fanFire", "coverFire", "suppress", "backup"]: bolt(from, to, false, false)
	else: ring(to, Color("79d3e2"), 0.7)

func _ability_class_tell(to: Vector3, signature: Dictionary) -> void:
	var color: Color = signature.color
	var radius: float = float(signature.radius)
	if str(signature.shape) == "narrow_arc":
		var mesh := ImmediateMesh.new()
		var span := PI * float(signature.get("arc_width", 0.45))
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in 13:
			var angle := -span * 0.5 + float(i) * span / 12.0
			for r in [radius - 0.025, radius + 0.025]:
				mesh.surface_add_vertex(Vector3(cos(angle) * r, 0.0, sin(angle) * r))
		mesh.surface_end()
		var arc := MeshInstance3D.new(); arc.mesh = mesh
		var arc_material := _material(color)
		arc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		arc_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		arc.material_override = arc_material
		arc.position = to - Vector3.UP * 0.75; add_child(arc)
		var fade := _paced_tween(); fade.tween_property(arc, "transparency", 1.0, 0.45); fade.tween_callback(arc.queue_free)
		return
	var at := to - Vector3.UP * 0.75
	if signature.has("pulse"):
		ring(at, color, radius, 0.3)
		get_tree().create_timer(0.15).timeout.connect(func() -> void:
			if is_inside_tree(): ring(at, color, radius * 1.15, 0.3))
	else: ring(at, color, radius)

func _ability_signature27(id: String, from: Vector3, to: Vector3, signature: Dictionary) -> void:
	_cue(str(signature.sound))
	var shape := str(signature.shape)
	var spacing := float(signature.spacing)
	var read_scale := contact_scale27(to)
	var color := Color("79dfff") if id in ["rapidFire", "suppress"] else Color("82edb4") if id in ["forceHeal", "barrier"] else Color("a9e9ff") if id in ["push", "pull"] else Color("f2dd9e")
	var side := (to - from).cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01: side = Vector3.RIGHT
	match shape:
		"triple", "fan":
			for i in 3:
				var offset := side * float(i - 1) * (0.23 if shape == "triple" else 0.62)
				var delay := float(i) * float(signature.spacing)
				get_tree().create_timer(delay).timeout.connect(func() -> void:
					if is_inside_tree():
						_layer(from + offset, 0.35 * read_scale, color, 0.13, (to - from) / 0.13)
						_delayed_layer27(0.13, to + offset, 0.5 * read_scale, color, 0.17))
		"cone":
			var cone_mesh := CylinderMesh.new()
			cone_mesh.top_radius = 0.85 * read_scale
			cone_mesh.bottom_radius = 0.08
			cone_mesh.height = from.distance_to(to)
			var cone := MeshInstance3D.new()
			cone.mesh = cone_mesh
			var cone_mat := _material(Color(color, 0.45))
			cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			cone.material_override = cone_mat
			cone.position = from.lerp(to, 0.5)
			cone.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
			add_child(cone)
			var fade_cone := _paced_tween()
			fade_cone.tween_property(cone, "transparency", 1.0, 0.30)
			fade_cone.tween_callback(cone.queue_free)
			_layer(from, 0.55 * read_scale, color, 0.12)
			_delayed_layer27(spacing, from.lerp(to, 0.55), 1.15 * read_scale, color, 0.18)
			_delayed_layer27(spacing * 2.0, to, 1.45 * read_scale, color, 0.23)
		"inward":
			for i in 3: _delayed_layer27(float(i) * spacing, to + side * float(i - 1) * 0.85 * read_scale, 0.65 * read_scale, color, 0.18, (from - to).normalized() * 1.6)
		"cross":
			var index := 0
			for offset in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
				_delayed_layer27(float(index) * spacing, to + offset * 0.55 * read_scale, 0.68 * read_scale, color, 0.34, Vector3.UP * 0.8)
				index += 1
		"hex":
			var hex_mesh := CylinderMesh.new()
			hex_mesh.radial_segments = 6
			hex_mesh.top_radius = 0.9 * read_scale
			hex_mesh.bottom_radius = 0.9 * read_scale
			hex_mesh.height = 1.9 * read_scale
			var shield := MeshInstance3D.new()
			shield.mesh = hex_mesh
			var shield_mat := _material(Color(color, 0.35))
			shield_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			shield.material_override = shield_mat
			shield.position = to
			add_child(shield)
			var tween := _paced_tween(); tween.tween_property(shield, "transparency", 1.0, 0.55); tween.tween_callback(shield.queue_free)
		"arc":
			_layer(from.lerp(to, 0.5) + Vector3.UP * 0.9, 0.72 * read_scale, color, 0.2)
			get_tree().create_timer(spacing).timeout.connect(func() -> void:
				if is_inside_tree(): saber(from, to))
		"burst":
			_layer(to + Vector3.UP * 0.3, 1.2 * contact_scale27(to), color, 0.19)
			get_tree().create_timer(spacing).timeout.connect(func() -> void:
				if is_inside_tree(): blast(to))

func _delayed_layer27(delay: float, at: Vector3, size: float, color: Color, life: float, drift := Vector3.ZERO) -> void:
	if delay <= 0.0:
		_layer(at, size, color, life, drift)
	else:
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			if is_inside_tree(): _layer(at, size, color, life, drift))

func _process(delta: float) -> void:
	if get_parent() != null and get_parent().has_method("_use_ability"):
		var game = get_parent()
		if game.mission != null and not game.player_attack_pending:
			var target: Dictionary = game.mission.unit_by_id(game.target_id)
			var actor: Dictionary = game.mission.unit_by_id(game.selected_id)
			_ability_preview = {"actor_id":game.selected_id, "target_id":game.target_id, "target":{"combo_tags":target.get("combo_tags", {}).duplicate()}, "actor":{"combo_tags":actor.get("combo_tags", {}).duplicate()}}
	var current_turn := _battle_turn()
	var current_ms := Time.get_ticks_msec()
	for i in range(_scorches.size()-1,-1,-1):
		var mark := _scorches[i]
		if not is_instance_valid(mark): _scorches.remove_at(i); continue
		var age := current_turn-int(mark.get_meta("born_turn",current_turn))
		var seconds := float(current_ms-int(mark.get_meta("born_ms",current_ms))) / 1000.0
		if age >= 2 or seconds >= 5.0:
			mark.queue_free(); _scorches.remove_at(i)
		else:
			mark.transparency = clampf(maxf(float(age)/2.0, seconds/5.0),0.0,0.9)
	for i in range(float_anchors.size()-1,-1,-1):
		var entry: Dictionary = float_anchors[i]
		if not is_instance_valid(entry.label): float_anchors.remove_at(i); continue
		if view_camera == null: continue
		entry.age = float(entry.age) + delta
		entry.label.visible = not view_camera.is_position_behind(entry.at)
		entry.label.position = view_camera.unproject_position(entry.at) - Vector2(35,18 + float(entry.age)*70)
		if entry.label.is_in_group("w38_impact_results") or entry.label.is_in_group("w42_phone_results"):
			preload("res://scripts/w38hit_feedback.gd").position_label(entry.label, entry.label.global_position, get_parent())

func _paced_tween() -> Tween:
	return create_tween().set_speed_scale(float(preload("res://scripts/campaign/strat_preferences.gd").get_value("speed")))
