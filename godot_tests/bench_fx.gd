extends SceneTree
# Frame cost of each Stage FX scene: plays a chart (autoplay) on the SYNK stage with vsync off and
# holds every scene on in turn, timing the frames (wall clock, so the GPU counts) and the scripts.
#   godot --path . -s godot_tests/bench_fx.gd -- <chart.json> [--design horizon|classic]
#       [--size 2532x1170] [--frames 90] [--only scene,scene]
var game
var world

func _initialize(): run.call_deferred()

func run():
	var args = OS.get_cmdline_user_args()
	var path = args[0]
	var design = "horizon"; var frames = 90; var size = Vector2i(2532, 1170); var only: Array = []
	for i in args.size():
		if args[i] == "--design": design = args[i + 1]
		if args[i] == "--frames": frames = int(args[i + 1])
		if args[i] == "--size": var s = args[i + 1].split("x"); size = Vector2i(int(s[0]), int(s[1]))
		if args[i] == "--only": only = Array(args[i + 1].split(","))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = size
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	for k in 10: await process_frame
	AudioServer.set_bus_volume_db(0, -80)
	game.highway_style = "synk"; game.synk_highway_design = design
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	game.stage_intro_enabled = false
	game.start_game(data.notes, true)
	Engine.max_fps = 0
	world = game.field.world
	# Past the countdown and warm-up.
	var waited = 0
	while (game.countdown > 0 or game.gameplay_start_lead > 0 or world.warming) and waited < 2000:
		await process_frame; waited += 1
	for k in 60: await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0
	print("BENCH design=%s size=%s stage=%s" % [design, root.size, game.synk_stage()])
	var scenes: Array = ["(none)"] + SynkWildScenes.ORDER
	if not only.is_empty(): scenes = only
	# The stage's Stage FX copies (highway_3d.gd stage_fx_shader), for every scene, unless --base
	# (the shaders with every scene). Each is built on its first frame, which is not timed.
	if not "--base" in args:
		for shader in [world.STAGE_FX_STAGE, world.STAGE_FX_ROAD]:
			for scene in range(-1, SynkWildScenes.ORDER.size()):
				SynkWildScenes.shader_with(shader, scene)
				world.stage_fx_ready["%s|%d" % [shader.resource_path, scene]] = true
	print("shaders: %s" % ("with every scene" if "--base" in args else "one scene each"))
	var base = 0.0
	# The game's and the road's scripts, timed here (frame time also counts the GPU).
	game.set_process(false); world.set_process(false)
	for scene in scenes:
		var walls: Array = []; var cpus: Array = []
		for k in frames + 15:
			if scene == "(none)": world.wild_age = -1.0
			elif world.wild_age < 0.0 or world.wild_scene != scene or world.wild_age > 2.5:
				world.go_wild(scene, 6.0, {})
			# Held full.
			if scene != "(none)": world.wild_fade_from = -1.0; world.wild_time = 99.0
			var t0 = Time.get_ticks_usec()
			await process_frame
			var t1 = Time.get_ticks_usec()
			var dt = (t1 - t0) / 1e6
			game._process(dt); world._process(dt)
			var t2 = Time.get_ticks_usec()
			if k >= 15: cpus.append((t2 - t1) / 1000.0)
			if k >= 15:
				walls.append((t1 - t0) / 1000.0)
			if game.mode not in ["play", "paused"]: break
		if walls.is_empty(): print("song ended"); break
		walls.sort(); cpus.sort()
		var med = walls[walls.size() / 2]
		if scene == "(none)": base = med
		print("%-12s frame %6.2f ms (p90 %6.2f)  scripts %5.2f ms  %+6.2f vs none" % [scene, med, walls[int(walls.size() * .9)], cpus[cpus.size() / 2], med - base])
	game.queue_free(); await process_frame; quit(0)
