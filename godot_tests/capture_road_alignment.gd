extends SceneTree
# Road alignment frames for tools/verify_road_alignment.py. For each road look the game is paused at
# exact song times and one element is toggled at a time, so the analysis can difference frames and
# measure where each element is really drawn (after the shader's projection):
#   empty.png         nothing near the line (rails, road and bar only)
#   nobar.png         the judgment bar hidden (Classic/SSRG) or its painted art off (Horizon)
#   line_L.png        lane L's tap note on the judgment line, hit marks shown
#   line_L_nonote.png the same, note hidden          -> the note's pixels
#   line_L_noring.png the same, hit marks hidden     -> the hit mark's pixels
#   dNN_L.png / dNN_L_nonote.png   the note NN% of its travel time before the line
# Output: recordings/road_alignment/<look>/ plus meta.json. Preferences are restored.
# Run: Godot --path . --script godot_tests/capture_road_alignment.gd   (not headless: it renders)
const LOOKS = {
	"synk_classic": {"style": "synk", "design": "pill", "highway": "classic", "backdrop": "dust_only"},
	"synk_horizon": {"style": "synk", "design": "pill", "highway": "horizon", "backdrop": "aurora"},
	"ssrg": {"style": "ssrg", "design": "pill", "highway": "classic", "backdrop": "dust_only"},
}
const LANES = 13
const FIRST = 20.0
const GAP = 3.0
# Depths up the road, as a share of the travel time before the hit (the approach is steep, so
# these land around the lower and middle part of the screen).
const DEPTHS = [.12, .30]

func _initialize() -> void: run.call_deferred()

func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func grab(game, path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = game.field.viewport.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(path)

# Places the frozen game at song time t: notes, hit marks and stage recomputed once.
func at_time(game, t: float) -> void:
	var world = game.field.world
	game.visual_song_time = t
	for _i in 3:
		world._process(0.0)
		world.ssrg_theme._process(0.0)
	await process_frame

var hidden_notes: Array = []
func set_notes_visible(game, on: bool) -> void:
	if not on:
		hidden_notes.clear()
		for entry in game.field.world.notes.values():
			if entry.node.visible: hidden_notes.append(entry.node); entry.node.visible = false
	else:
		for node in hidden_notes: node.visible = true
		hidden_notes.clear()

func set_rings_visible(game, on: bool) -> void:
	for ring in game.field.world.ssrg_theme.original_stage.receptors:
		if not on: ring.visible = false

func set_bar(game, look: Dictionary, on: bool) -> void:
	var stage = game.field.world.ssrg_theme.original_stage
	if look.highway == "horizon":
		stage.horizon_floor.material_override.set_shader_parameter("use_bar_art", on)
	else:
		stage.press.visible = on; stage.press_glow.visible = on

func capture_look(name: String, look: Dictionary) -> Dictionary:
	var dir = "res://recordings/road_alignment/%s" % name
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.stage_intro_enabled = false
	game.synk_note_design = look.design
	game.synk_highway_design = look.highway
	game.synk_backdrop_style = look.backdrop
	game.ssrg_playable_run = true
	game.ssrg_forced_run = false
	game.ssrg_lane_count = LANES
	game.highway_style = look.style
	var notes = []
	for lane in LANES: notes.append(SynkChart.note(FIRST + lane * GAP, lane))
	game.start_game(notes, false)
	game.features.set_effect("Hit flashes", 0.0)
	var start = Time.get_ticks_msec()
	while game.song_time < 1.2 and Time.get_ticks_msec() - start < 30000: await process_frame
	if game.field and game.field.world: game.field.world.refresh_highway_look()
	for _i in 4: await process_frame
	game.paused_mode = "play"; game.set_mode("paused"); game.visual_clock_ready = true
	game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for _i in 2: await process_frame
	freeze(game)
	var travel: float = game.note_travel_seconds()
	# Nothing near the line: one gap before the first note's approach.
	await at_time(game, FIRST - travel - 1.0)
	await grab(game, dir + "/empty.png")
	set_bar(game, look, false); await grab(game, dir + "/nobar.png"); set_bar(game, look, true)
	for lane in LANES:
		var t = FIRST + lane * GAP
		await at_time(game, t)
		await grab(game, dir + "/line_%d.png" % lane)
		set_notes_visible(game, false); await grab(game, dir + "/line_%d_nonote.png" % lane); set_notes_visible(game, true)
		set_rings_visible(game, false); await grab(game, dir + "/line_%d_noring.png" % lane)
		for depth in DEPTHS:
			await at_time(game, t - travel * depth)
			var tag = "d%02d_%d" % [roundi(depth * 100), lane]
			await grab(game, dir + "/" + tag + ".png")
			set_notes_visible(game, false); await grab(game, dir + "/" + tag + "_nonote.png"); set_notes_visible(game, true)
	var meta = {"look": name, "lanes": LANES, "travel": travel, "depths": DEPTHS, "viewport": [game.field.viewport.size.x, game.field.viewport.size.y]}
	game.queue_free()
	for _i in 3: await process_frame
	return meta

func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size = Vector2i(1600, 900)
	AudioServer.set_bus_mute(0, true)
	var metas = {}
	for name in LOOKS:
		metas[name] = await capture_look(name, LOOKS[name])
		print("captured ", name)
	var f = FileAccess.open("res://recordings/road_alignment/meta.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(metas, "  ")); f.close()
	var p = FileAccess.open(prefs_path, FileAccess.WRITE); p.store_buffer(saved); p.close()
	print("road alignment frames done")
	quit(0)
