extends SceneTree
# Each number 0-9 as the Number tool inserts it, seen on the play highway (Horizon road) at the
# moment the whole digit is on screen. Writes recordings/number_slides/play_sheet.png.
# Run with a window and a scratch APPDATA. Prefs restored.
func _initialize() -> void: run.call_deferred()
func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)
func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size = Vector2i(1280, 590)
	AudioServer.set_bus_mute(0, true)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.stage_intro_enabled = false
	game.synk_note_design = "pill"; game.synk_highway_design = "horizon"
	game.ssrg_playable_run = true; game.ssrg_forced_run = false; game.ssrg_lane_count = 13; game.highway_style = "synk"
	var Glyphs = preload("res://scripts/slide_glyphs.gd")
	var beat = 60.0 / 120.0
	var w = 640; var h = 295
	var out = Image.create(w * 5, h * 2, false, Image.FORMAT_RGB8)
	var notes: Array = []
	var starts: Array = []
	var at = 6.0
	for digit in game.NUMBER_DIGITS:
		var shape = Glyphs.shape_notes(digit, 0.0, game.number_height(), 6.0)
		for n in shape: n.time = float(n.time) + at
		notes.append_array(shape); starts.append(at)
		at += 6.0
	game.start_game(notes, true)
	var start = Time.get_ticks_msec()
	while game.song_time < 1.0 and Time.get_ticks_msec() - start < 30000: await process_frame
	game.paused_mode = "play"; game.set_mode("paused"); game.visual_clock_ready = true
	game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for _i in 2: await process_frame
	freeze(game)
	var world = game.field.world
	for i in starts.size():
		# The digit's first moment just reaching the line: the whole shape is on the road above it.
		var t = float(starts[i]) - .02
		game.song_time = t; game.visual_song_time = t
		for _k in 3: world._process(0.0); world.ssrg_theme._process(0.0)
		await process_frame; await RenderingServer.frame_post_draw
		var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)
		out.blit_rect(img, Rect2i(0, 0, w, h), Vector2i((i % 5) * w, (i / 5) * h))
	out.save_png("res://recordings/number_slides/play_sheet.png")
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	quit(0)
