extends SceneTree
# The Horizon road's judgment bar: idle, then pulsing while a hold or slide is held (bar_hold 1)
# at points through one beat. Writes recordings/bar_hold/bar_hold.png. Prefs restored.
# Run with a window (not headless).
const MOMENTS = [{"hold": 0.0, "phase": 0.05}, {"hold": 1.0, "phase": 0.05}, {"hold": 1.0, "phase": 0.35}, {"hold": 1.0, "phase": 0.75}]
func _initialize() -> void: run.call_deferred()

func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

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
	var travel: float = game.note_travel_seconds()
	var t := 20.0
	game.start_game([SynkChart.note(t, 6), SynkChart.note(t + travel * .05, 2), SynkChart.note(t + travel * .10, 10)], false)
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
	var floor_mat: ShaderMaterial = world.ssrg_theme.original_stage.horizon_floor.material_override
	game.visual_song_time = t
	var shots = []
	for m in MOMENTS:
		for _i in 3: world._process(0.0); world.ssrg_theme._process(0.0)
		floor_mat.set_shader_parameter("sweep", 1.0)
		floor_mat.set_shader_parameter("bar_hold", m.hold)
		floor_mat.set_shader_parameter("beat_now", 40.0 + m.phase)
		await process_frame; await RenderingServer.frame_post_draw
		var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		shots.append(img)
	var w = shots[0].get_width(); var h = shots[0].get_height()
	var crop = Rect2i(0, h - 560, w, 560)
	var out = Image.create(w, crop.size.y * shots.size(), false, Image.FORMAT_RGB8)
	for i in shots.size(): out.blit_rect(shots[i], crop, Vector2i(0, i * crop.size.y))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/bar_hold"))
	out.save_png("res://recordings/bar_hold/bar_hold.png")
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	print("bar hold done")
	quit(0)
