extends SceneTree
const BattleAudio = preload("res://scripts/audio.gd")
const SABER_CUES := ["saber_ignite", "saber_hum", "saber_swing", "saber_hit", "saber_deflect"]
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var audio := BattleAudio.new()
	root.add_child(audio)
	for cue in SABER_CUES:
		check(audio.sounds.has(cue) and audio.sounds[cue] is AudioStreamWAV, cue + " is procedural")
	check(audio.sounds.saber_hum.loop_mode == AudioStreamWAV.LOOP_FORWARD, "hum loops")
	check(not audio._saber_hum.playing, "hum starts silent")
	var cursor := audio._voice_cursor
	audio.set_saber_active(true)
	check(audio._voice_cursor == (cursor + 1) % audio._voices.size(), "selection ignites once")
	check(audio._saber_hum.playing, "selected Jedi hums")
	cursor = audio._voice_cursor
	audio.set_saber_active(true)
	check(audio._voice_cursor == cursor, "refresh does not reignite")
	audio.volume = 0.25
	check(is_equal_approx(audio._saber_hum.volume_linear, 0.25 * 0.08), "hum follows volume")
	audio.muted = true
	check(not audio._saber_hum.playing, "mute stops hum")
	audio.muted = false
	check(audio._saber_hum.playing, "unmute resumes hum")
	audio.set_saber_active(false)
	check(not audio._saber_hum.playing, "deselection stops hum")
	for cue in ["saber_swing", "saber_hit", "saber_deflect"]:
		cursor = audio._voice_cursor
		audio.play(cue)
		check(audio._voice_cursor == (cursor + 1) % audio._voices.size(), cue + " plays")
	audio._web_audio_pending = true
	cursor = audio._voice_cursor
	audio.set_saber_active(true)
	check(audio._voice_cursor == cursor, "web selection waits for input")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	audio._input(tap)
	check(audio._voice_cursor == (cursor + 1) % audio._voices.size() and audio._saber_hum.playing, "first web tap ignites and starts hum")
	audio.queue_free()
	await process_frame
	print("W48 SABER SOUND: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
