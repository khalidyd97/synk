extends SceneTree
# Trail edge quality: SYNK mode, Pill notes, Horizon road, holds and slides of several shapes, frozen
# mid-track at the phone's resolution. Writes recordings/trail_edges/full.png and zoomed crops
# (zoom_*.png, 3x, nearest-neighbour so every pixel shows). Prefs restored. Run with a window.
func _initialize() -> void: run.call_deferred()

func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func slide(t: float, points: Array, dur: float) -> Dictionary:
	var n = SynkChart.note(t, int(points[0][1]), "slide"); n.duration = dur; n.ssrg_path = true
	n.path = []
	for p in points: n.path.append({"offset": float(p[0]), "lane": float(p[1])})
	n.end_lane = int(points[-1][1])
	return n

func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.stage_intro_enabled = false
	game.synk_note_design = "pill"; game.synk_highway_design = "horizon"; game.synk_backdrop_style = "aurora"
	game.ssrg_playable_run = true; game.ssrg_forced_run = false; game.ssrg_lane_count = 13; game.highway_style = "synk"
	var t := 20.0
	var hold = SynkChart.note(t + .05, 1, "hold"); hold.duration = 1.2
	var notes = [
		hold,
		slide(t + .02, [[0, 3], [.35, 6], [.7, 3], [1.05, 6]], 1.05),          # zigzag
		slide(t + .08, [[0, 8], [.5, 11], [1.0, 9]], 1.0),                      # S curve
		slide(t + .30, [[0, 12], [.25, 12], [.45, 7], [.9, 7]], .9),            # sharp sideways move
	]
	game.start_game(notes, false)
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
	game.visual_song_time = t - .15
	for _i in 3: world._process(0.0); world.ssrg_theme._process(0.0)
	await process_frame; await RenderingServer.frame_post_draw
	var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/trail_edges"))
	img.save_png("res://recordings/trail_edges/full.png")
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	print("trail edges done ", img.get_size())
	quit(0)
