extends SceneTree
# SYNK's touch beam on the Horizon road: two lanes held and one just touched, and the notes over them.
# Writes recordings/beam/<name>.png (name after --, then "adaptive" or "theme"). Windowed, scratch APPDATA.
func _initialize() -> void: run.call_deferred()
func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)
func run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.stage_intro_enabled = false; game.synk_note_design = "prism_circle"; game.synk_highway_design = "horizon"
	game.highway_colors = args[1] if args.size() > 1 else "theme"
	game.ssrg_playable_run = true; game.ssrg_forced_run = true; game.ssrg_lane_count = 13; game.highway_style = "synk"
	var t := 20.0
	game.start_game([SynkChart.note(t+.25, 2), SynkChart.note(t+.5, 6), SynkChart.note(t+.12, 10)], false)
	var start = Time.get_ticks_msec()
	while game.song_time < .5 and Time.get_ticks_msec() - start < 15000: await process_frame
	game.field.world.refresh_highway_look()
	for _i in 3: await process_frame
	freeze(game)
	game.mode = "play"; game.countdown = 0; game.resume_countdown = 0.0; game.visual_clock_ready = true
	game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var world = game.field.world
	var shots: Array = []
	for _shot in 1:
		game.pointers = {1:{"position":Vector2(.3,.85),"world":Vector3(world.note_x(2),.035,0),"ssrg_channel":2}, 2:{"position":Vector2(.5,.85),"world":Vector3(world.note_x(6),.035,0),"ssrg_channel":6}}
		game.visual_song_time = t; game.song_time = t
		world._process(0.0)
		for _i in 40: world.update_finger_beams(1.0/60.0)
		game.pointers[3] = {"position":Vector2(.7,.85),"world":Vector3(world.note_x(10),.035,0),"ssrg_channel":10}
		for _i in 5: world.update_finger_beams(1.0/60.0)
		await process_frame; await RenderingServer.frame_post_draw
		var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8); shots.append(img)
		game.pointers = {}
		for _i in 40: world.update_finger_beams(1.0/60.0)
	var w: int = shots[0].get_width(); var h: int = shots[0].get_height()
	var out := Image.create(w, h*shots.size(), false, Image.FORMAT_RGB8)
	for i in shots.size(): out.blit_rect(shots[i], Rect2i(0,0,w,h), Vector2i(0,i*h))
	if shots.size() > 1: out.resize(w*2/3, h*shots.size()*2/3, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/beam"))
	out.save_png("res://recordings/beam/%s.png" % (args[0] if args.size() > 0 else "beam"))
	print("beam done"); quit(0)
