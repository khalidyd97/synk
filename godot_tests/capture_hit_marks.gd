extends SceneTree
# Hit-mark style sheet (SYNK mode, Pill notes): each mark_style on the Classic and Horizon roads,
# frozen at one moment: lane 6's gem on the line, lanes 3 and 9 still arriving. Writes
# recordings/hit_marks/sheet.png (bar region crops). Prefs restored. Run with a window (not headless).
const STYLES = [0, 1, 2, 3]
const NAMES = ["0 old frosted", "1 Slot", "2 Pool", "3 Ends"]
const HIGHWAYS = ["classic", "horizon"]
const DESIGN = "pill"
func _initialize() -> void: run.call_deferred()

func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func shoot(highway: String) -> Array:
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.stage_intro_enabled = false
	game.synk_note_design = DESIGN; game.synk_highway_design = highway
	game.synk_backdrop_style = "aurora" if highway == "horizon" else "dust_only"
	game.ssrg_playable_run = true; game.ssrg_forced_run = false; game.ssrg_lane_count = 13; game.highway_style = "synk"
	var travel: float = game.note_travel_seconds()
	var t := 20.0
	var notes = [SynkChart.note(t, 6), SynkChart.note(t + travel * .05, 3), SynkChart.note(t + travel * .10, 9)]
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
	game.visual_song_time = t
	for _i in 3: world._process(0.0); world.ssrg_theme._process(0.0)
	var shots = []
	for style in STYLES:
		for ring in world.ssrg_theme.original_stage.receptors:
			ring.material_override.set_shader_parameter("mark_style", style)
		await process_frame; await RenderingServer.frame_post_draw
		var img: Image = game.field.viewport.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		shots.append(img)
	game.queue_free()
	for _i in 3: await process_frame
	return shots

func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size = Vector2i(1600, 900)
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/hit_marks"))
	var crop = Rect2i(120, 560, 1360, 340)
	var sheet = Image.create(crop.size.x * 2, crop.size.y * STYLES.size(), false, Image.FORMAT_RGB8)
	for h in HIGHWAYS.size():
		var shots = await shoot(HIGHWAYS[h])
		for s in STYLES.size():
			sheet.blit_rect(shots[s], crop, Vector2i(h * crop.size.x, s * crop.size.y))
			if s == 1: shots[s].save_png("res://recordings/hit_marks/full_%s.png" % HIGHWAYS[h])
	sheet.save_png("res://recordings/hit_marks/sheet.png")
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	print("hit mark sheet done")
	quit(0)
