extends SceneTree
# SKD's hold and slide trails (IngameRenderer.RenderLongLine 0x1056164, IngameView.UpdateViewNotes): being hit or
# held changes nothing on the trail; it slides through the judgment line with its notes, and the whole chain
# goes once its end is .025 of the travel time past the line. A miss greys it, and it leaves the same way.
const SsrgNotes = preload("res://scripts/ssrg_note_animation.gd")
var failures := 0
var game
var world
func check(ok: bool, what: String) -> void:
	if not ok: failures += 1; push_error("FAIL: " + what); print("FAIL: ", what)
func _initialize() -> void: run.call_deferred()
func at(time: float) -> void:
	game.visual_song_time = time; game.song_time = time; world._process(0.0)
# Pixels need a window: run it with one for the drawing checks (the test runner has none).
var drawn := DisplayServer.get_name() != "headless"
func picture() -> Image:
	if not drawn: await process_frame; return null
	for _i in 2: await process_frame
	world._process(0.0); await RenderingServer.frame_post_draw
	return game.field.viewport.get_texture().get_image()
# How much the note changes the picture `below` world units under the line, on this lane.
func shown(image: Image, empty: Image, lane: float, below: float) -> float:
	if not drawn: return 1.0
	var x: float = world.note_x(lane)*world.width_at(1.0+below/world.SSRG_STAGE_DISTANCE)
	var pixel := Vector2i(world.camera.unproject_position(Vector3(x, .035, below)))
	var a := image.get_pixelv(pixel); var b := empty.get_pixelv(pixel)
	return Vector3(a.r-b.r, a.g-b.g, a.b-b.b).length()
func run() -> void:
	root.size = Vector2i(1600, 720); AudioServer.set_bus_mute(0, true)
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.stage_intro_enabled = false; game.synk_highway_design = "horizon"
	game.ssrg_playable_run = true; game.ssrg_forced_run = true; game.ssrg_lane_count = 13; game.highway_style = "synk"
	world = game.field.world
	for design in ["prism_circle", "pill"]:
		game.synk_note_design = design
		var hold = SynkChart.note(5, 3, "hold"); hold.duration = 1.0
		var slide = SynkChart.note(5, 8, "slide"); slide.duration = 1.0; slide.end_lane = 10
		slide.path = [{"offset":0.0,"lane":8.0},{"offset":.5,"lane":10.0},{"offset":1.0,"lane":10.0}]; slide.checkpoints = [.5]
		var long_hold = SynkChart.note(5, 6, "hold"); long_hold.duration = 120.0
		game.start_game([hold, slide, long_hold], false); game.countdown = 0; game.audio.stop()
		while world.prebuilding: world.step_prebuild()
		game.set_process(false); world.set_process(false); game.field.set_process(false)
		game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var travel: float = game.note_travel_seconds()
		at(1.0); var empty := await picture()
		for entry in game.live: entry.started = true; entry.note_hit = true
		at(5.0+.005*travel)
		for key in ["play0", "play1", "play2"]:
			var parts: Array = world.notes[key].node.get_children().filter(func(part): return part is GeometryInstance3D)
			check(world.notes[key].node.visible and parts.all(func(part): return part.visible), design+": every part of a held note stays, its head included")
		at(5.6); var image := await picture()
		for below in [.4, 1.2]:
			check(shown(image, empty, 3, below) > .1, design+": a held hold's trail runs on %.1f under the line" % below)
			check(shown(image, empty, 6, below) > .1, design+": so does a long one's")
		check(shown(image, empty, 10, 1.2) > .1, design+": and a slide's, on the lane its finger is on")
		# Two minutes of travel past the line: the start is astronomically far down, the trail must not break up.
		game.live[0].done = true; game.live[1].done = true
		at(120.0); image = await picture()
		for below in [-2.0, .4, 1.2]: check(shown(image, empty, 6, below) > .1, design+": the trail is whole after two minutes held (%.1f)" % below)
		# The chain goes when its end is .025 of the travel past the line, hit or missed.
		game.live_cursor = 0; world.play_render_cursor = 0
		for missed in [false, true]:
			if missed: game.live[1].missed_at = 5.9
			at(6.0+.02*travel)
			check(world.notes.play1.node.visible, design+": the chain is still drawn just past the line")
			var trails: Array = world.notes.play1.node.get_children().filter(func(part): return part is GeometryInstance3D and part.has_meta("ssrg_long_start") == false)
			if missed: check(trails.all(func(part): return Color(world.own_material(part).get_shader_parameter("source_tint")).is_equal_approx(SsrgNotes.MISSED_TINT)), design+": a missed chain is grey")
			at(6.0+.03*travel)
			check(not world.notes.play1.node.visible, design+": the chain has gone (missed: %s)" % missed)
			world.play_render_cursor = 0
		game.set_process(true); world.set_process(true); game.field.set_process(true)
		game.set_mode("menu")
	print("SKD hold trail failures: ", failures); quit(failures)
