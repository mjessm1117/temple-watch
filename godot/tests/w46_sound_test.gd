extends SceneTree

const BattleAudio = preload("res://scripts/audio.gd")
const CUES := ["shot", "hit", "crit", "kill", "whiz", "alert", "reaction", "turn"]
const FILES := ["laserLarge_000", "laserLarge_001", "laserSmall_000", "impactMetal_000", "impactSoft_heavy_000", "impactPunch_heavy_000", "explosionCrunch_000", "computerNoise_000"]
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
	for kind in CUES:
		check(audio.sounds.has(kind) and audio.sounds[kind] is AudioStream, "%s has synth fallback" % kind)
		check(audio._samples.has(kind) and audio._stream_for(kind) is AudioStreamOggVorbis, "%s selects OGG stream" % kind)
	var shots: Array[AudioStream] = audio._samples["shot"]
	check(shots.size() == 2 and shots[0] != shots[1], "two distinct shot variants")
	var selected: Array[AudioStream] = []
	for i in 6: selected.append(audio._stream_for("shot"))
	check(selected.all(func(stream: AudioStream): return stream == shots[0] or stream == shots[1]), "shot selection stays within two files")
	check(selected[0] != selected[1] and selected[0] == selected[2], "shot variants alternate")
	var saved: Array[AudioStream] = audio._samples["whiz"]
	audio._samples.erase("whiz")
	check(audio._stream_for("whiz") == audio.sounds["whiz"], "missing sample falls back to synthesized stream")
	audio._samples["whiz"] = saved
	audio.play("shot")
	check(audio._voices[0].playing, "sample cue plays without a speaker")
	audio.volume = 0.25
	check(is_equal_approx(audio._voices[0].volume_linear, 0.25 * audio._voice_levels[0]), "volume changes active voice immediately")
	audio.muted = true
	check(is_zero_approx(audio._voices[0].volume_linear), "mute silences active voice immediately")
	var cursor := audio._voice_cursor
	audio.play("hit")
	check(audio._voice_cursor == cursor, "muted cue does not start a voice")
	audio.muted = false
	check(is_equal_approx(audio._voices[0].volume_linear, 0.25 * audio._voice_levels[0]), "unmute restores chosen volume")
	audio._ambience.stop()
	audio._music[audio._music_slot].stop()
	audio._web_audio_pending = true
	audio._background_gain = 0.0
	audio._process(0.5)
	check(is_zero_approx(audio._background_gain) and not audio._ambience.playing, "web background stays silent until first tap")
	cursor = audio._voice_cursor
	audio.play("shot")
	check(audio._voice_cursor == cursor, "pre-tap cue cannot queue a burst")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	audio._input(tap)
	check(not audio._web_audio_pending and audio._ambience.playing and audio._music[audio._music_slot].playing, "first tap unlocks background streams")
	check(is_zero_approx(audio._ambience.volume_linear) and is_zero_approx(audio._music[audio._music_slot].volume_linear), "first tap has no background burst")
	audio.play("shot")
	check(audio._voice_cursor == (cursor + 1) % audio._voices.size(), "first tapped action can play its cue")
	audio._process(0.4)
	check(is_equal_approx(audio._background_gain, 1.0), "background fades in after tap")
	audio._web_audio_pending = true
	audio._background_gain = 0.0
	audio._music[audio._music_slot].stop()
	audio._ambience.stop()
	audio.muted = true
	audio._input(tap)
	check(not audio._music[audio._music_slot].playing, "muted first tap stays silent")
	audio.muted = false
	check(audio._music[audio._music_slot].playing, "unmute after first tap starts music")
	cursor = audio._voice_cursor
	audio.impact_layers24("miss")
	check(audio._voice_cursor == (cursor + 1) % audio._voices.size() and audio._voices[cursor].stream == audio._samples["whiz"][0], "near miss plays whiz without hit")
	cursor = audio._voice_cursor
	audio.impact_layers24("blaster")
	check(audio._voice_cursor == (cursor + 1) % audio._voices.size() and audio._voices[cursor].stream in audio._samples["hit"], "ordinary blaster impact reserves hard accent for crit")
	audio.play("turn")
	var turn_voice := audio._voices[(audio._voice_cursor - 1 + audio._voices.size()) % audio._voices.size()]
	check(turn_voice.playing and turn_voice.stream == audio._samples["turn"][0], "turn selects sample accent")
	OS.delay_msec(340)
	audio._process(0.0)
	check(not turn_voice.playing, "turn accent cuts off within 340 ms")
	var sources := FileAccess.get_file_as_string("res://assets/audio/sfx/SOURCES.md")
	check("Creative Commons CC0 1.0" in sources, "source document states license")
	for filename in FILES:
		check(FileAccess.file_exists("res://assets/audio/sfx/%s.ogg" % filename), "%s exists" % filename)
		check("`%s.ogg`" % filename in sources, "%s is documented" % filename)
	audio.queue_free()
	await process_frame
	print("W46 SOUND TEST RESULTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
