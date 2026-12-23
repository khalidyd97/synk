extends SceneTree
# A SYNK note design on the road: taps across the lanes at the line and further up, a hold, a slide with a
# bend and a flick. Writes recordings/flat_notes/<design>.png and <design>_long.png (design after --).
# Run with a window, APPDATA on a scratch folder.
func _initialize() -> void: run.call_deferred()
func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)
func note(at: float, lane: int, kind: String = "tap", length: float = 0.0) -> Dictionary:
	var n := SynkChart.note(at, lane, kind); n.duration = length; return n
func run() -> void:
	var args := OS.get_cmdline_user_args()
	var design: String = args[0] if args.size() > 0 else "prism_circle"
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/flat_notes"))
	var t := 20.0
	if args.size() > 1: game.highway_colors = args[1]   # "theme": the art's own colours
	if args.size() > 2: game.synk_flat_lean = float(args[2])
	for shot in ["", "_long"]:
		game.stage_intro_enabled = false
		game.synk_note_design = design; game.synk_highway_design = "horizon"
		game.ssrg_playable_run = true; game.ssrg_forced_run = true; game.ssrg_lane_count = 13; game.highway_style = "synk"
		var chart: Array = []
		if shot == "":
			for lane in [0, 3, 6, 9, 12]: chart.append(note(t, lane))
			chart.append(note(t+.22, 0)); chart.append(note(t+.22, 8, "flick")); chart.append(note(t+.45, 12)); chart.append(note(t+.45, 4)); chart.append(note(t+.8, 2, "flick"))
		else:
			var slide = note(t+.1, 11, "slide", .6); slide.end_lane = 9
			slide.path = [{"offset":0.0,"lane":11.0},{"offset":.25,"lane":6.0},{"offset":.6,"lane":9.0}]; slide.checkpoints = [.25]
			chart = [note(t+.05, 1, "hold", .35), slide, note(t+.02, 5, "flick")]
		game.start_game(chart, false)
		var start = Time.get_ticks_msec()
		while game.song_time < .5 and Time.get_ticks_msec() - start < 15000: await process_frame
		game.field.world.refresh_highway_look()
		for _i in 3: await process_frame
		game.paused_mode = "play"; game.set_mode("paused"); game.visual_clock_ready = true
		game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var world = game.field.world
		game.visual_song_time = t
		for _i in 4: world._process(0.0); world.ssrg_theme._process(0.0); await process_frame
		game.visual_song_time = t; world._process(0.0)
		await RenderingServer.frame_post_draw
		var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		img.save_png("res://recordings/flat_notes/%s%s%s.png" % [design, shot, "_" + "_".join(args.slice(1)) if args.size() > 1 else ""])
	print("flat notes done"); quit(0)
