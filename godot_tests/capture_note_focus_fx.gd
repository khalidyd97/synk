extends SceneTree
# One frame of every Note focus and Highway Stage FX scene (or those named after --) at 1280x590, the note in lane 3, saved as
# recordings/note_focus/<scene>.png. Run with a window. Prefs restored.
const MOMENTS = {"shockwave": .35, "lightning": .3, "firework": .8, "rocket": .5, "shatter": .55, "pillar": .9, "laserfan": 1.0, "hearts": 1.4, "fizz": 1.1, "confetti": .6, "throb": 1.2, "sway": .6, "twang": .14, "swell": .1, "lanesurge": .3, "dancefloor": .5}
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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/note_focus"))
	var args: Array = OS.get_cmdline_user_args()
	# "--video" first: 1.6 s of each named scene at 30 fps, frames in recordings/note_focus/video/.
	var video: bool = not args.is_empty() and args[0] == "--video"
	if video: args = args.slice(1)
	var scenes: Array = args if not args.is_empty() else SynkWildScenes.NOTE_FOCUS + SynkWildScenes.HIGHWAY
	if video:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/note_focus/video"))
		var frame := 0
		for scene in scenes:
			world.clear_hit_effects(); world.go_wild(scene, 3.0); world.wild_fade_from = -1.0
			for k in 48:
				var t := k / 30.0
				world.wild_age = t; game.visual_song_time = base + t
				while not world.wild_bursts.is_empty() and t >= float(world.wild_bursts[0].at):
					world.spawn_hit(float(world.wild_bursts.pop_front().lane), "tap")
				for _i in 2: world._process(1.0 / 60.0); world.ssrg_theme._process(1.0 / 60.0); world.update_ssrg_warp()
				await process_frame; await RenderingServer.frame_post_draw
				var shot: Image = game.field.viewport.get_texture().get_image(); shot.convert(Image.FORMAT_RGB8)
				shot.save_png("res://recordings/note_focus/video/%04d.png" % frame); frame += 1
			print("video ", scene)
		world.wild_age = -1.0
		var keep = FileAccess.open(prefs_path, FileAccess.WRITE); keep.store_buffer(saved); keep.close()
		quit(0); return
	for scene in scenes:
		world.clear_hit_effects()
		world.go_wild(scene, 3.0)
		world.wild_fade_from = -1.0
		var age: float = MOMENTS.get(scene, .75)
		world.wild_age = age
		game.visual_song_time = base + age
		while not world.wild_bursts.is_empty() and age >= float(world.wild_bursts[0].at):
			world.spawn_hit(float(world.wild_bursts.pop_front().lane), "tap")
		for _i in 2: world._process(0.0); world.ssrg_theme._process(0.0); world.update_ssrg_warp()
		await process_frame; await RenderingServer.frame_post_draw
		var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		img.save_png("res://recordings/note_focus/" + scene + ".png")
		print("shot ", scene)
	world.wild_age = -1.0
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	quit(0)
