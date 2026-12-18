extends SceneTree
# One SYNK-mode hit on the Horizon road (Pill notes), filmed every two frames through the flash:
# recordings/hit_gold/strip.png (crops round the hit) and full.png (the peak, whole screen).
# Prefs restored. Run with a window (not headless).
func _initialize() -> void: run.call_deferred()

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
	game.start_game([SynkChart.note(60.0, 6)], false)
	game.features.set_effect("Hit flashes", 1.0)
	var start = Time.get_ticks_msec()
	while game.song_time < 1.5 and Time.get_ticks_msec() - start < 30000: await process_frame
	game.field.world.refresh_highway_look()
	for _i in 4: await process_frame
	game.field.world.clear_hit_effects()
	await process_frame
	game.field.world.spawn_hit(6.0, "tap")
	var shots = []
	for i in 12:
		await process_frame; await process_frame
		await RenderingServer.frame_post_draw
		var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		shots.append(img)
	var w = shots[0].get_width(); var h = shots[0].get_height()
	var crop = Rect2i(w / 2 - 300, h - 420, 600, 360)
	var strip = Image.create(crop.size.x * 6, crop.size.y * 2, false, Image.FORMAT_RGB8)
	for i in 12: strip.blit_rect(shots[i], crop, Vector2i((i % 6) * crop.size.x, (i / 6) * crop.size.y))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/hit_gold"))
	strip.save_png("res://recordings/hit_gold/strip.png")
	shots[2].save_png("res://recordings/hit_gold/full.png")
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	print("hit gold done")
	quit(0)
