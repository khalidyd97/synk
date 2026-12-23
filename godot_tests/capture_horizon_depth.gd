extends SceneTree
# The Horizon road's judgment bar and rails, close up: a still of the bar with a hold and taps on it.
# Writes recordings/horizon_depth/<name>.png (name from the command line after --, default "shot").
# Run with a window (not headless), with APPDATA pointed at a scratch folder.
func _initialize() -> void: run.call_deferred()

func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func held(at: float, lane: int, length: float) -> Dictionary:
	var n := SynkChart.note(at, lane, "hold"); n.duration = length; return n

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var shot_name: String = args[0] if args.size() > 0 else "shot"
	var design: String = args[1] if args.size() > 1 else "disc"
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.stage_intro_enabled = false
	game.synk_note_design = design; game.synk_highway_design = "horizon"
	game.ssrg_playable_run = true; game.ssrg_forced_run = false; game.ssrg_lane_count = 7; game.highway_style = "synk"
	var travel: float = game.note_travel_seconds()
	var t := 20.0
	game.start_game([SynkChart.note(t + travel * .02, 2), held(t - .3, 10, 1.2), SynkChart.note(t + travel * .25, 4), SynkChart.note(t + travel * .45, 8)], false)
	game.features.set_effect("Hit flashes", 0.0)
	var start = Time.get_ticks_msec()
	while game.song_time < 1.2 and Time.get_ticks_msec() - start < 30000: await process_frame
	game.field.world.refresh_highway_look()
	for _i in 4: await process_frame
	game.paused_mode = "play"; game.set_mode("paused"); game.visual_clock_ready = true
	game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for _i in 2: await process_frame
	freeze(game)
	var world = game.field.world
	game.visual_song_time = t
	for _i in 3: world._process(0.0); world.ssrg_theme._process(0.0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/horizon_depth"))
	# A third argument "entrance": stills of the road building itself (the floor's build) side by side.
	var builds: Array = [1.0] if args.size() < 3 or args[2] != "entrance" else [0.2, 0.4, 0.55, 0.65, 0.8, 1.0]
	var floor_mat: ShaderMaterial = world.ssrg_theme.original_stage.horizon_floor.material_override
	var shots: Array = []
	for b in builds:
		floor_mat.set_shader_parameter("build", b)
		await process_frame; await RenderingServer.frame_post_draw
		var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		shots.append(img)
	var w: int = shots[0].get_width(); var h: int = shots[0].get_height()
	var cols: int = mini(shots.size(), 2); var rows: int = ceili(shots.size() / float(cols))
	var out := Image.create(w * cols, h * rows, false, Image.FORMAT_RGB8)
	for i in shots.size(): out.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	if shots.size() > 1: out.resize(out.get_width() / 2, out.get_height() / 2)
	out.save_png("res://recordings/horizon_depth/%s.png" % shot_name)
	print("horizon depth done: ", shot_name)
	quit(0)
