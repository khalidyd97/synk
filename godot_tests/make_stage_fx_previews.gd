extends SceneTree
# Renders the Stage FX picker's previews (wild_scenes.gd PREVIEW_*): for every scene, PREVIEW_FRAMES
# moments through its run on the Horizon road (Pill notes, the default stage, no notes), each scaled to
# PREVIEW_SIZE and laid side by side in assets/synk_mode/stage_fx/<scene>.png. Also writes
# recordings/stage_fx_previews.png, every scene's strip one under another, for review.
# Run with a window (not headless), then import (Godot --headless --import) so the PNGs load.
# Prefs restored. Pass scene ids after "--" to render only those.
func _initialize() -> void: run.call_deferred()

func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size = Vector2i(1280, 590)
	AudioServer.set_bus_mute(0, true)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.stage_intro_enabled = false
	game.synk_note_design = "pill"; game.synk_highway_design = "horizon"; game.synk_backdrop_style = "aurora"
	game.ssrg_playable_run = true; game.ssrg_forced_run = false; game.ssrg_lane_count = 13; game.highway_style = "synk"
	game.features.set_effect("Hit flashes", 1.0)
	game.start_game([SynkChart.note(400.0, 6)], false)
	var start = Time.get_ticks_msec()
	while game.song_time < 1.5 and Time.get_ticks_msec() - start < 30000: await process_frame
	game.field.world.refresh_highway_look()
	for _i in 4: await process_frame
	game.paused_mode = "play"; game.set_mode("paused"); game.visual_clock_ready = true
	game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for _i in 2: await process_frame
	freeze(game)
	var world = game.field.world
	var base = game.visual_song_time
	var scenes: Array = OS.get_cmdline_user_args() if not OS.get_cmdline_user_args().is_empty() else SynkWildScenes.ORDER
	var frames: int = SynkWildScenes.PREVIEW_FRAMES
	var size: Vector2i = SynkWildScenes.PREVIEW_SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SynkWildScenes.PREVIEW_DIR))
	var review = Image.create(size.x * frames, size.y * scenes.size(), false, Image.FORMAT_RGB8)
	for row in scenes.size():
		var scene: String = scenes[row]
		world.clear_hit_effects()
		# The Note focus scenes start from the hit note: one off to the left, so that shows.
		world.go_wild(scene, 3.0 if scene in SynkWildScenes.NOTE_FOCUS or scene in SynkWildScenes.HIGHWAY else 6.0)
		world.wild_fade_from = -1.0   # full strength all through the preview (as a held note)
		var run_time: float = float(SynkWildScenes.TIMES[scene]) - .9
		var strip = Image.create(size.x * frames, size.y, false, Image.FORMAT_RGB8)
		for k in frames:
			var age = .05 + run_time * float(k) / float(frames - 1)
			world.wild_age = age
			game.visual_song_time = base + age
			# The scene's hit bursts, as they would have fired by now.
			while not world.wild_bursts.is_empty() and age >= float(world.wild_bursts[0].at):
				world.spawn_hit(float(world.wild_bursts.pop_front().lane), "tap")
			for _i in 2: world._process(0.0); world.ssrg_theme._process(0.0); world.update_ssrg_warp()
			await process_frame; await RenderingServer.frame_post_draw
			var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
			img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
			strip.blit_rect(img, Rect2i(Vector2i.ZERO, size), Vector2i(k * size.x, 0))
		strip.save_png(SynkWildScenes.PREVIEW_DIR + scene + ".png")
		review.blit_rect(strip, Rect2i(0, 0, size.x * frames, size.y), Vector2i(0, row * size.y))
		print("preview ", scene)
	world.wild_age = -1.0
	review.save_png("res://recordings/stage_fx_previews.png")
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	quit(0)
