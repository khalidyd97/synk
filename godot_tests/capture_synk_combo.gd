extends SceneTree
# SYNK mode's combo under BEST, in four moments: mid-song (766, Perfect+), a Perfect hit,
# reaching the 1000 milestone (gold ring), and a combo break (red outline dropping away).
# Writes recordings/synk_combo/<n>.png and sheet.png. Prefs restored. Run with a window.
func _initialize() -> void: run.call_deferred()

func hit(game, grade: String, combo: int) -> void:
	game.judgement = grade; game.combo = combo; game.judged += 1

func shot(game, name: String, wait: float) -> Image:
	var until = Time.get_ticks_msec() + int(wait * 1000)
	while Time.get_ticks_msec() < until: await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	img.save_png("res://recordings/synk_combo/%s.png" % name)
	return img

func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/synk_combo"))
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.stage_intro_enabled = false
	game.synk_note_design = "pill"; game.synk_highway_design = "horizon"
	game.ssrg_playable_run = true; game.ssrg_forced_run = false; game.ssrg_lane_count = 13; game.highway_style = "synk"
	game.start_game([SynkChart.note(90.0, 6)], false)
	var start = Time.get_ticks_msec()
	while game.song_time < 2.0 and Time.get_ticks_msec() - start < 30000: await process_frame
	var shots = []
	hit(game, "PERFECT", 765); await process_frame
	hit(game, "PERFECT", 766)
	shots.append(await shot(game, "1_mid_song", .12))
	hit(game, "GREAT", 767)
	shots.append(await shot(game, "2_perfect", .05))
	hit(game, "PERFECT", 999); await process_frame
	hit(game, "PERFECT", 1000)
	shots.append(await shot(game, "3_milestone", .18))
	hit(game, "MISS", 0)
	shots.append(await shot(game, "4_break", .3))
	var w = 1000; var h = 461
	var sheet = Image.create(w * 2, h * 2, false, Image.FORMAT_RGB8)
	for i in 4:
		var small: Image = shots[i].duplicate(); small.resize(w, h, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small, Rect2i(0, 0, w, h), Vector2i((i % 2) * w, (i / 2) * h))
	sheet.save_png("res://recordings/synk_combo/sheet.png")
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	print("synk combo captured")
	quit(0)
