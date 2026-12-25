extends SceneTree
# The recorder's melody guide: finds the pitch and the note starts of a made-up song whose melody is
# known exactly, keeps the result, and draws it on the recorder's road.
const Guide = preload("res://scripts/melody_guide.gd")
const RATE = 44100
var failures = 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
	else: print("  ok: ", message)
func _initialize() -> void: run.call_deferred()

# A centred voice (many overtones) over a centred bass, with a chord only in the sides and a noisy click.
const MELODY = [60, 64, 67, 72, 71, 67, 62, 59, 60, 65, 69, 72]
const BEGIN = .75
const BEAT = .5
func song() -> AudioStreamWAV:
	var count = int(RATE * (BEGIN + BEAT * MELODY.size() + .75))
	var data = PackedByteArray(); data.resize(count * 4)
	var noise = RandomNumberGenerator.new(); noise.seed = 4
	for i in count:
		var t = float(i) / RATE; var voice = 0.0
		var slot = floori((t - BEGIN) / BEAT); var into = t - BEGIN - slot * BEAT
		if slot >= 0 and slot < MELODY.size():
			var hz = 440.0 * pow(2.0, (MELODY[slot] - 69) / 12.0)
			var shape = minf(1.0, into / .008) * clampf((.42 - into) / .03, 0, 1)
			for h in range(1, 9): voice += sin(TAU * hz * h * into) / h * shape
		var bass = sin(TAU * 65.4 * t) * .16
		var chord = (sin(TAU * 311.0 * t) + sin(TAU * 466.0 * t)) * .06
		var click = noise.randf_range(-1, 1) * exp(-fposmod(t, .25) * 90.0) * .05
		data.encode_s16(i * 4, roundi(clampf(voice * .2 + bass + chord + click, -1, 1) * 30000))
		data.encode_s16(i * 4 + 2, roundi(clampf(voice * .2 + bass - chord + click, -1, 1) * 30000))
	var stream = AudioStreamWAV.new(); stream.format = AudioStreamWAV.FORMAT_16_BITS; stream.stereo = true
	stream.mix_rate = RATE; stream.data = data
	return stream

func run() -> void:
	AudioServer.set_bus_mute(0, true)
	var stream = song()
	var guide = Guide.new()
	var found = guide.analyse(stream, float(AudioServer.get_mix_rate()))
	check(not found.has("error"), "The song is worked out")
	var right = 0; var seen = 0; var total = 0
	var lane_of = {}
	for k in MELODY.size():
		for part in [.12, .2, .28]:
			var frame = roundi((BEGIN + k * BEAT + part - found.first) / found.frame)
			total += 1
			if absf(found.pitch[frame] - MELODY[k]) < .7: right += 1
			if found.shown[frame] == 1: seen += 1; lane_of[MELODY[k]] = found.lanes[frame]
	check(right >= total - 1, "The pitch is right (%d of %d moments)" % [right, total])
	check(seen >= total * .8, "The line is shown while the voice sings (%d of %d)" % [seen, total])
	var order = lane_of.keys(); order.sort()
	var rising = true
	for k in range(1, order.size()): if lane_of[order[k]] < lane_of[order[k - 1]]: rising = false
	check(rising and lane_of[order[-1]] - lane_of[order[0]] >= 8, "Higher notes sit further right")
	var hit = 0; var errors = []
	for k in MELODY.size():
		var closest = INF
		for at in found.starts: if absf(at - BEGIN - k * BEAT) < absf(closest): closest = at - BEGIN - k * BEAT
		errors.append(roundi(closest * 1000) if closest < INF else -9999)
		if absf(closest) <= .025: hit += 1
	print("  start errors, ms: ", errors)
	check(hit >= MELODY.size() - 1, "Note starts land within 25 ms (%d of %d)" % [hit, MELODY.size()])
	check(found.starts.size() <= MELODY.size() + 1, "No made-up starts (%d)" % found.starts.size())
	guide.free()
	var silent = AudioStreamWAV.new(); silent.format = AudioStreamWAV.FORMAT_16_BITS; silent.mix_rate = RATE
	var nothing = PackedByteArray(); nothing.resize(RATE * 6); silent.data = nothing
	guide = Guide.new(); var empty = guide.analyse(silent, float(AudioServer.get_mix_rate())); guide.free()
	check(empty.has("lanes") and not empty.shown.has(1) and empty.starts.is_empty(), "Silence shows no line and no starts")
	await in_recorder(stream, found)
	print("Melody guide: ", "PASS" if failures == 0 else str(failures) + " FAILED")
	quit(failures)

func in_recorder(stream: AudioStream, found: Dictionary) -> void:
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.set_process(false); game.recorder.set_process(false); game.stage_intro_enabled = false
	check(not game.melody.enabled and game.melody.button.text == "Melody: off", "Off until asked for")
	game.set_mode("editor"); game.apply_song({"id": "tune", "title": "Tune", "bpm": 120.0}, stream)
	game.document.load_notes([], {"bpm": 120.0, "beat_offset": 0.0}); game.record_here(); game.countdown = 0
	var aids = game.field.world.get_children().filter(func(c): return c.get_script() == preload("res://scripts/record_aids.gd"))[0]
	aids._process(0.0)
	check(not aids.visible, "Nothing is drawn while it is off")
	game.melody.toggle()
	check(bool(game.prefs.get_value("editor", "melody_guide", false)), "The choice is saved")
	var waited = Time.get_ticks_msec()
	while game.melody.result.is_empty() and game.melody.failed.is_empty() and Time.get_ticks_msec() - waited < 30000: await process_frame
	check(game.melody.result.get("starts", []) == found.starts, "The recorder works the song out in the background")
	aids._process(0.0)
	check(aids.visible and aids.melody.visible and not aids.grid.visible and not aids.lane.visible, "The melody shows without the grid and wave")
	check(aids.melody_material.get_shader_parameter("flow_up") == false, "While recording it comes down to the line")
	check(is_equal_approx(aids.melody_material.get_shader_parameter("frame_count"), float(found.lanes.size())), "Every frame is drawn")
	check(aids.melody_material.render_priority > aids.grid_material.render_priority and aids.melody_material.render_priority < 3, "It lies over the grid and under the notes")
	game.toggle_arrange(); aids._process(0.0)
	check(aids.melody_material.get_shader_parameter("flow_up") == true, "Correcting, it lies beside the recorded notes")
	game.toggle_arrange()
	var kept = Guide.recall("tune", stream.get_length())
	check(kept.get("starts", []) == found.starts, "The result is kept for next time")
	check(Guide.recall("tune", stream.get_length() + 2.0).is_empty(), "Other audio under the same song is worked out again")
	# Changing song mid-work drops the old one and never shows its melody on the new song.
	DirAccess.remove_absolute(Guide.file_for("tune"))
	game.melody.set_source(null, ""); game.melody.set_source(stream, "tune"); await process_frame
	check(game.melody.worker.is_started(), "Working again")
	game.melody.set_source(game.demo_stream, "eclipse")
	check(game.melody.result.is_empty(), "A new song starts without the last one's melody")
	waited = Time.get_ticks_msec()
	while game.melody.working_id == "tune" and Time.get_ticks_msec() - waited < 10000: await process_frame
	check(not FileAccess.file_exists(Guide.file_for("tune")), "The dropped song is not kept half done")
	game.melody.toggle(); aids._process(0.0)
	check(not aids.visible, "Off hides it again")
	game.queue_free(); await process_frame
