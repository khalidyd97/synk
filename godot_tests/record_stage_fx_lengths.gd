extends SceneTree
# A video of Stage FX lengths on the Horizon road with a real song (autoplay): a tap marked Pulse (a quick
# hit), then a 3-second hold marked Lane chase (on for as long as it is held), with a caption while one
# plays. Record with Movie Maker:
#   Godot --path . --write-movie out.ogv --fixed-fps 60 -s godot_tests/record_stage_fx_lengths.gd
# Pick the song with SONG_TITLE (a library title); falls back to the built-in demo track.
const SONG_TITLE = "FANTASTIC BABY"
const SECONDS = 14.0
func _initialize() -> void: run.call_deferred()
func run() -> void:
	# Window size: pass --resolution 1280x590 (the phone's ~2.17:1); Movie Maker takes it at launch.
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	# Startup finishes over several frames (and picks the built-in song at its end): let it settle first.
	for _i in 90: await process_frame
	# Imported songs are not opened through select_song; load the song's own audio file directly.
	for entry in game.library.songs:
		if str(entry.get("title", "")) != SONG_TITLE: continue
		var path = "user://songs/" + str(entry.get("file", ""))
		var stream: AudioStream = null
		if path.ends_with(".ogg"): stream = AudioStreamOggVorbis.load_from_file(path)
		elif path.ends_with(".mp3"): stream = AudioStreamMP3.load_from_file(path)
		if stream:
			game.apply_song(entry, stream)
			# The chart library lists only SYNK's own songs and falls back to the built-in one; keep ours.
			game.song = entry; game.audio.stream = stream
		break
	print("song: ", game.song.get("title", "?"), "  bpm ", game.song.get("bpm", "?"))
	var bpm: float = float(game.song.get("bpm", 0.0))
	if bpm <= 0.0: bpm = float(game.chart_bpm())
	if bpm <= 0.0: bpm = 128.0
	var beat := 60.0 / bpm
	var notes = []
	var t := 2.0
	var lanes = [2, 6, 10, 4, 8, 12, 0, 6]
	var n := 0
	while t < SECONDS:
		var bar := n % 8
		if bar == 6:
			var s = SynkChart.note(t, [2, 10, 4][n % 3], "slide"); s.duration = beat * 2.0; s.ssrg_path = true
			s.path = [{"offset": 0.0, "lane": float([2, 10, 4][n % 3])}, {"offset": beat, "lane": float([8, 4, 10][n % 3])}, {"offset": beat * 2.0, "lane": float([5, 7, 6][n % 3])}]
			s.end_lane = [5, 7, 6][n % 3]; notes.append(s); t += beat * 2.0
		elif bar == 3:
			var h = SynkChart.note(t, [6, 3, 9][n % 3], "hold"); h.duration = beat * 1.5; notes.append(h); t += beat * 2.0
		else:
			notes.append(SynkChart.note(t, lanes[n % lanes.size()])); t += beat
		n += 1
	# A tap marked Pulse from 3 s; a clear 3-second hold marked Lane chase at 7 s (nothing else then).
	for note in notes:
		if note.kind == "tap" and float(note.time) >= 3.0: note.wild = "pulse"; break
	notes = notes.filter(func(n): return float(n.time) + float(n.duration) < 6.8 or float(n.time) > 10.4)
	var long_hold = SynkChart.note(7.0, 6, "hold"); long_hold.duration = 3.0; long_hold.wild = "lanechase"
	notes.append(long_hold); notes.sort_custom(func(x, y): return float(x.time) < float(y.time))
	var layer = CanvasLayer.new(); layer.layer = 200; root.add_child(layer)
	var caption = Label.new(); layer.add_child(caption); caption.position = Vector2(40, 120)
	caption.add_theme_font_size_override("font_size", 34); caption.add_theme_color_override("font_outline_color", Color.BLACK)
	caption.add_theme_constant_override("outline_size", 8)
	game.highway_style = "synk"; game.stage_intro_enabled = false
	game.synk_note_design = "pill"; game.synk_highway_design = "horizon"; game.synk_backdrop_style = "aurora"
	game.start_game(notes, true)
	game.features.set_effect("Hit flashes", 1.0)   # this PC's saved settings have them off
	game.field.world.refresh_highway_look()
	var begin = Time.get_ticks_msec()
	while game.song_time < SECONDS and Time.get_ticks_msec() - begin < 300000:
		var world = game.field.world
		caption.text = (SynkWildScenes.label(world.wild_scene).to_upper() + ("   HOLDING" if not world.wild_entry.is_empty() and world.wild_fade_from < 0.0 else "")) if world.wild_age >= 0.0 else ""
		await process_frame
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	quit(0)
