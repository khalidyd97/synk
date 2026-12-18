extends SceneTree
# SYNK mode's adaptive colours, picked from real song covers: the Horizon road with Pill notes (a tap,
# a hold, a slide and a flick on screen), its judgment bar and the gold gem hit effect, once as painted
# (no cover palette) and once for each of a few saved covers whose picked colours differ most, both
# many-coloured and single-coloured. Covers are only read. Writes recordings/cover_colors/sheet.png
# (cover | picked tap, hold, flick | stage) and case_<n>.png. Prefs restored. Run with a window.
func _initialize() -> void: run.call_deferred()

const PICK = 6

func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	# Candidates: per part of the colour wheel, the most colourful single-colour cover and the most
	# colourful many-coloured one.
	var best = {}
	var dir = DirAccess.open("user://covers")
	if dir:
		for file in dir.get_files():
			if not file.ends_with(".png"): continue
			var image = Image.load_from_file(ProjectSettings.globalize_path("user://covers/" + file))
			if image == null or image.is_empty(): continue
			var palette = SynkCoverPalette.from_image(image)
			if not palette.from_cover: continue
			var tap: Color = palette.notes[0]
			var key = "%d/%s" % [int(floor(fposmod(tap.h + 1.0 / (PICK * 2.0), 1.0) * PICK)), "one" if palette.hues == 1 else "many"]
			var score = tap.s * tap.v
			if not best.has(key) or best[key].score < score: best[key] = {"file": file, "image": image, "palette": palette, "score": score}
	var keys = best.keys(); keys.sort()
	var cases: Array = [{"file": "as painted", "image": null, "palette": SynkCoverPalette.fallback()}]
	for k in keys: cases.append(best[k])
	cases = cases.slice(0, 9)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/cover_colors"))
	var rows: Array = []
	for i in cases.size():
		var c = cases[i]
		var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
		await process_frame; await process_frame
		game.stage_intro_enabled = false
		game.synk_note_design = "pill"; game.synk_highway_design = "horizon"; game.synk_backdrop_style = "aurora"
		game.ssrg_playable_run = true; game.ssrg_forced_run = false; game.ssrg_lane_count = 13; game.highway_style = "synk"
		game.hit_color = ""; game.highway_colors = "adaptive"
		var hold = SynkChart.note(20.15, 2, "hold"); hold.duration = 1.0
		var slide = SynkChart.note(20.25, 8, "slide"); slide.duration = .8; slide.ssrg_path = true
		slide.path = [{"offset": 0.0, "lane": 8.0}, {"offset": .8, "lane": 11.0}]; slide.end_lane = 11
		var flick = SynkChart.note(20.45, 11, "flick"); flick.direction = 1
		var notes = [hold, slide, SynkChart.note(20.35, 5), flick]
		# The palette as main.gd apply_stage_cover would pick it for this song.
		game.cover_palettes[str(game.song.id)] = c.palette
		game.start_game(notes, false)
		game.features.set_effect("Hit flashes", 1.0)
		var start = Time.get_ticks_msec()
		while game.song_time < 1.2 and Time.get_ticks_msec() - start < 30000: await process_frame
		game.field.world.refresh_highway_look()
		for _i in 4: await process_frame
		var world = game.field.world
		world.clear_hit_effects(); await process_frame
		for lane in [3.0, 9.0]: world.spawn_hit(lane, "tap")
		for _i in 5: await process_frame
		game.paused_mode = "play"; game.set_mode("paused"); game.visual_clock_ready = true
		game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for _i in 2: await process_frame
		freeze(game)
		game.visual_song_time = 20.0
		for _i in 3: world._process(0.0); world.ssrg_theme._process(0.0)
		await process_frame; await RenderingServer.frame_post_draw
		var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		img.save_png("res://recordings/cover_colors/case_%d.png" % i)
		rows.append({"stage": img, "case": c})
		print("case ", i, " ", c.file, " hues=", c.palette.get("hues"), " notes=", c.palette.notes)
		game.queue_free(); await process_frame; await process_frame
	var sw = rows[0].stage.get_width(); var sh = rows[0].stage.get_height()
	var crop = Rect2i(sw / 2 - 700, 130, 1400, 640)
	var side = crop.size.y
	var sheet = Image.create(side + 150 + crop.size.x, side * rows.size(), false, Image.FORMAT_RGB8)
	sheet.fill(Color(.08, .08, .08))
	for r in rows.size():
		var y = r * side
		var c = rows[r].case
		if c.image:
			var cov: Image = c.image.duplicate(); cov.convert(Image.FORMAT_RGB8); cov.resize(side, side)
			sheet.blit_rect(cov, Rect2i(0, 0, side, side), Vector2i(0, y))
		for k in 3: sheet.fill_rect(Rect2i(side + 25, y + 40 + k * 200, 100, 170), c.palette.notes[k])
		sheet.blit_rect(rows[r].stage, crop, Vector2i(side + 150, y))
	sheet.save_png("res://recordings/cover_colors/sheet.png")
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	print("cover colors done")
	quit(0)
