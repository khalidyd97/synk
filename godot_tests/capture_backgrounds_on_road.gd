extends SceneTree
# Every SYNK background in play behind the Horizon road (Pill notes, no notes on screen, no cover), to
# check none draws over the road. SYNK_DESIGN=classic for the classic road, SYNK_KEYS=a,b for some only. Writes recordings/backgrounds_on_road.png (a grid, one per background).
# Prefs restored. Run with a window.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1280, 590)
	var g = load("res://scenes/main.tscn").instantiate(); root.add_child(g)
	await process_frame; await process_frame
	var shots: Array = []
	var keys: Array = g.SYNK_BACKDROPS.keys()
	var only = OS.get_environment("SYNK_KEYS")
	if only != "": keys = Array(only.split(","))
	var design = OS.get_environment("SYNK_DESIGN") if OS.get_environment("SYNK_DESIGN") != "" else "horizon"
	for key in keys:
		g.highway_style = "synk"; g.stage_intro_enabled = false; g.synk_highway_design = design; g.synk_note_design = "pill"
		g.ssrg_playable_run = true; g.ssrg_forced_run = false; g.ssrg_lane_count = 13
		g.synk_backdrop_style = key
		g.start_game([SynkChart.note(60.0, 6, "tap")], true)
		g.field.world.set_cover(null, Color.WHITE, false)
		g.field.world.refresh_highway_look()
		var start = Time.get_ticks_msec()
		while g.song_time < 2.5 and Time.get_ticks_msec() - start < 20000: g.combo = 60; await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = g.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		var full_dir = OS.get_environment("SYNK_FULL_DIR")
		if full_dir != "": img.save_png(full_dir.path_join("%s.png" % key))
		img.resize(320, 148, Image.INTERPOLATE_LANCZOS)
		shots.append(img)
		print("road ", key)
	var cols = 5
	var sheet = Image.create(320 * cols, 148 * ((shots.size() + cols - 1) / cols), false, Image.FORMAT_RGB8)
	for i in shots.size(): sheet.blit_rect(shots[i], Rect2i(0, 0, 320, 148), Vector2i((i % cols) * 320, (i / cols) * 148))
	sheet.save_png("res://recordings/backgrounds_on_road%s.png" % ("" if design == "horizon" else "_" + design))
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	quit(0)
