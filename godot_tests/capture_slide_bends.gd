extends SceneTree
# Slides with bends of every kind on the Horizon road, still, for each design given after -- (default
# prism_circle): recordings/slide_bends/<design>.png; "held" as the second argument plays them at the line, "missed" misses them there.
# Run with a window, APPDATA on a scratch folder.
func _initialize() -> void: run.call_deferred()
func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)
func slide(at: float, points: Array) -> Dictionary:
	var n := SynkChart.note(at, int(points[0][1]), "slide"); n.path = []; n.checkpoints = []
	for p in points: n.path.append({"offset":float(p[0]),"lane":float(p[1])})
	n.duration = float(points[-1][0]); n.end_lane = int(points[-1][1])
	for p in points.slice(1, points.size()-1): n.checkpoints.append(float(p[0]))
	return n
func run() -> void:
	var args := OS.get_cmdline_user_args()
	var design: String = args[0] if args.size() > 0 else "prism_circle"
	var played: String = args[1] if args.size() > 1 else ""
	var held := played != ""
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/slide_bends"))
	game.highway_colors = "theme"
	game.stage_intro_enabled = false; game.synk_note_design = design; game.synk_highway_design = "horizon"
	game.ssrg_playable_run = true; game.ssrg_forced_run = true; game.ssrg_lane_count = 13; game.highway_style = "synk"
	var t := 20.0
	var hold = SynkChart.note(t+.05, 12, "hold"); hold.duration = .6
	game.start_game([slide(t+.03, [[0,0],[.15,4],[.3,1],[.6,3]]), slide(t+.06, [[0,9],[.12,5],[.24,9],[.5,9],[.7,6]]), hold], false)
	var start = Time.get_ticks_msec()
	while game.song_time < .5 and Time.get_ticks_msec() - start < 15000: await process_frame
	game.field.world.refresh_highway_look()
	for _i in 3: await process_frame
	game.paused_mode = "play"; game.set_mode("paused"); game.visual_clock_ready = true
	game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var world = game.field.world
	var shots: Array = []
	for at in ([t] if not held else [t+.12, t+.185, t+.25]):
		if held:
			for entry in game.live: entry.started = true; entry.note_hit = true; entry.pointer = 1; entry.ssrg_contact = true
			if played == "missed":
				for entry in game.live: entry.done = true; entry.missed_at = t
			game.pointers = {1: {"world": Vector3.ZERO, "position": Vector2(.5,.8)}}
		game.visual_song_time = at; game.song_time = at
		for _i in 3: world._process(0.0); await process_frame
		game.visual_song_time = at; world._process(0.0)
		await RenderingServer.frame_post_draw
		var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8); shots.append(img)
	var w: int = shots[0].get_width(); var h: int = shots[0].get_height()
	var out := Image.create(w, h*shots.size(), false, Image.FORMAT_RGB8)
	for i in shots.size(): out.blit_rect(shots[i], Rect2i(0,0,w,h), Vector2i(0,i*h))
	out.save_png("res://recordings/slide_bends/%s%s.png" % [design, "_"+played if held else ""])
	print("slide bends done"); quit(0)
