extends SceneTree
# The song loading card (stage_intro.gd) for a few library songs: started as after pressing Play, and
# captured part-way through loading (AT seconds in) at the phone's 2.17:1 shape. Pass song titles after
# "--", separated by "|"; writes recordings/loading_card/card_<n>.png and sheet.png. Prefs restored.
# Run with a window (not headless).
const AT = 2.6
const DEFAULT_TITLES = "FANTASTIC BABY|SOLO|마지막 인사 (LAST FAREWELL)|맨정신 (SOBER)|LAST DANCE|또또또 (CALL ANYTIME) (Feat. MINO) [Verse 2]"
func _initialize() -> void: run.call_deferred()

func load_song(game, title: String) -> bool:
	for entry in game.library.songs:
		if str(entry.get("title", "")) != title: continue
		var path = "user://songs/" + str(entry.get("file", ""))
		var stream: AudioStream = null
		if path.ends_with(".ogg"): stream = AudioStreamOggVorbis.load_from_file(path)
		elif path.ends_with(".mp3"): stream = AudioStreamMP3.load_from_file(path)
		if stream == null: return false
		game.apply_song(entry, stream); game.song = entry; game.audio.stream = stream
		return true
	return false

func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	var args = OS.get_cmdline_user_args()
	var titles = (" ".join(args) if not args.is_empty() else DEFAULT_TITLES).split("|")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/loading_card"))
	var shots: Array = []
	for i in titles.size():
		var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
		for _i in 90: await process_frame
		if not load_song(game, titles[i]): print("missing song: ", titles[i])
		var notes = [SynkChart.note(4.0, 6)]
		game.highway_style = "synk"; game.stage_intro_enabled = true
		game.synk_note_design = "pill"; game.synk_highway_design = "horizon"; game.synk_backdrop_style = "aurora"
		game.start_game(notes, true)
		var start = Time.get_ticks_msec()
		while game.stage_intro.elapsed < AT and Time.get_ticks_msec() - start < 30000: await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		img.save_png("res://recordings/loading_card/card_%d.png" % i)
		shots.append(img)
		print("captured ", i, " ", titles[i])
		game.queue_free(); for _i in 3: await process_frame
	# A sheet of all of them, two across.
	var w = shots[0].get_width() / 2; var h = shots[0].get_height() / 2
	var sheet = Image.create(w * 2, h * ((shots.size() + 1) / 2), false, Image.FORMAT_RGB8)
	for i in shots.size():
		var small: Image = shots[i].duplicate(); small.resize(w, h, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small, Rect2i(0, 0, w, h), Vector2i((i % 2) * w, (i / 2) * h))
	sheet.save_png("res://recordings/loading_card/sheet.png")
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	quit(0)
