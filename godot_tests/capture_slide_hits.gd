extends SceneTree
# A slide on the Horizon road with the hit light on it: stills through its run, stacked.
# Writes recordings/slide_hits/<name>.png (name after --). Run with a window, APPDATA on a scratch folder.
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
	game.stage_intro_enabled = false
	game.synk_note_design = "circle"; game.synk_highway_design = "horizon"
	game.ssrg_playable_run = true; game.ssrg_forced_run = args.size() < 2 or args[1] != "imported"; game.ssrg_lane_count = 13; game.highway_style = "synk"
	var t := 20.0
	var slide = SynkChart.note(t, 1, "slide"); slide.duration = 1.0; slide.end_lane = 11
	slide.path = [{"offset":0.0,"lane":1.0},{"offset":.5,"lane":11.0},{"offset":1.0,"lane":3.0}]; slide.end_lane = 3
	slide.checkpoints = [.5]
	game.start_game([slide], false)
	var start = Time.get_ticks_msec()
	while game.song_time < 1.2 and Time.get_ticks_msec() - start < 30000: await process_frame
	game.field.world.refresh_highway_look()
	for _i in 4: await process_frame
	game.paused_mode = "play"; game.set_mode("paused"); game.visual_clock_ready = true
	game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for _i in 2: await process_frame
	freeze(game)
	var world = game.field.world; var fx = world.ssrg_theme
	game.visual_song_time = t; game.song_time = t
	var entry: Dictionary = game.live[0]
	entry.started = true
	world._process(0.0)
	fx.spawn(1, "slide", entry, -999)
	var shots: Array = []
	for i in range(1, 58):
		game.visual_song_time = t + i/60.0; game.song_time = game.visual_song_time
		# A finger on the slide; connectors and the end are scored as they reach the line.
		var lane = SynkChart.lane_at(slide, game.visual_song_time)
		game.pointers = {7: {"world": Vector3(world.note_x(lane), .035, 0), "ssrg_identity": 41, "ssrg_channel": roundi(lane)}}
		entry.ssrg_long_touch = 7; entry.ssrg_long_identity = 41
		if i == 31: fx.node_hit(entry, 11.0)
		world._process(1.0/60.0); fx.advance_hits(1.0/60.0, true)
		if i in [2, 9, 17, 25, 33, 50]:
			await process_frame; await RenderingServer.frame_post_draw
			var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8); shots.append(img)
	var w: int = shots[0].get_width(); var h: int = shots[0].get_height(); var top := int(h*.5)
	var out := Image.create(w*2, (h-top)*3, false, Image.FORMAT_RGB8)
	for i in shots.size(): out.blit_rect(shots[i], Rect2i(0, top, w, h-top), Vector2i((i%2)*w, (i/2)*(h-top)))
	out.resize(out.get_width()/2, out.get_height()/2)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/slide_hits"))
	out.save_png("res://recordings/slide_hits/%s.png" % (args[0] if args.size() > 0 else "shot"))
	print("slide hits done"); quit(0)
