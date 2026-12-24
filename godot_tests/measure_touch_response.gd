extends SceneTree
# How quickly a tap shows: plays a chart for real (not Auto Play) and taps each note exactly on time
# through the game's own touch path, then follows the frames after the tap: when the note is judged,
# when its hit effect appears, and how bright the stage is round the note on each frame (the light
# the hit adds over the same spot just before it). A hit that only reaches full strength several
# frames after the tap reads as a late, laggy response even when the judgment is instant.
#   godot --path . -s godot_tests/measure_touch_response.gd -- [--imported] [--frames 14]
var game

func _initialize(): run.call_deferred()

func hide_login(node: Node) -> void:
	var script = node.get_script()
	if script and str(script.resource_path).ends_with("app_login.gd") and (node is CanvasItem or node is CanvasLayer): node.visible = false
	for child in node.get_children(): hide_login(child)

func spot_light(img: Image, centre: Vector2, half: Vector2) -> float:
	var total = 0.0; var count = 0
	for y in range(int(centre.y - half.y), int(centre.y + half.y), 3):
		for x in range(int(centre.x - half.x), int(centre.x + half.x), 3):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height(): continue
			total += img.get_pixel(x, y).get_luminance(); count += 1
	return total / maxf(count, 1)

func run():
	var args = Array(OS.get_cmdline_user_args())
	var follow = 14
	var at = args.find("--frames")
	if at >= 0: follow = int(args[at + 1])
	root.size = Vector2i(1600, 740)
	AudioServer.set_bus_mute(0, true)
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	for i in 10: await process_frame
	hide_login(root)
	game.stage_intro_enabled = false
	game.highway_style = "synk"
	game.ssrg_playable_run = true; game.ssrg_lane_count = 13
	game.ssrg_forced_run = not "--imported" in args
	game.ssrg_touch_sync_ms = 0.0; game.synk_touch_sync_ms = 0.0
	game.features.set_effect("Hit flashes", 1.0); game.features.set_effect("Particles", 1.0)
	var lanes = [6, 3, 9, 6, 2, 10]
	var notes: Array = []
	for i in lanes.size(): notes.append(SynkChart.note(3.0 + i * 1.2, lanes[i]))
	game.start_game(notes, false)
	var w = game.field.world
	var view: SubViewport = game.field.viewport
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var curves: Array = []
	for n in notes:
		# Up to the frame just before the note, then tap it on the frame it is due.
		while game.song_time < float(n.time) - .5 / 60.0:
			if game.mode == "paused": game.set_mode("play", false)
			await process_frame
		var spot = w.camera.unproject_position(w.warp_point(Vector3(w.note_x(float(n.lane)), 0, 0)))
		var pointer = w.camera.unproject_position(w.warp_point(Vector3(w.note_x(float(n.lane)), .035, 0))) / Vector2(view.size)
		await RenderingServer.frame_post_draw
		var before_img = view.get_texture().get_image()
		var base = spot_light(before_img, spot, Vector2(60, 40))
		var judged_before = game.judged; var hits_before = w.ssrg_theme.hits.size()
		var tap_time = game.song_time
		game.pointer_event(0, pointer, true, false, false)
		var row = {"error_ms": (tap_time - float(n.time)) * 1000.0, "judged": -1, "shown": -1, "light": []}
		for f in follow:
			await process_frame
			if f == 2: game.pointer_event(0, pointer, false, true, false)
			await RenderingServer.frame_post_draw
			if row.judged < 0 and game.judged > judged_before: row.judged = f
			if row.shown < 0 and w.ssrg_theme.hits.size() > hits_before: row.shown = f
			row.light.append(spot_light(view.get_texture().get_image(), spot, Vector2(60, 40)) - base)
		curves.append(row)
		var peak = row.light.max()
		print("TOUCH tap %+.0f ms from the note | judged on frame %d, hit drawn from frame %d | light by frame (%% of its peak): %s" % [
			row.error_ms, row.judged, row.shown, " ".join(row.light.map(func(v): return "%3d" % roundi(100.0 * v / maxf(peak, .0001))))])
	# The average shape, and when it first reaches half and 90% of its peak.
	var mean: Array = []
	for f in follow: mean.append(curves.map(func(r): return r.light[f]).reduce(func(a, b): return a + b, 0.0) / curves.size())
	var top = mean.max()
	var reach = func(share: float) -> int:
		for f in follow:
			if mean[f] >= top * share: return f
		return -1
	print("TOUCH average: half its peak on frame %d, 90%% on frame %d, peak on frame %d (frame 0 = the frame the tap lands; 60 fps)" % [reach.call(.5), reach.call(.9), mean.find(top)])
	game.queue_free(); await process_frame; quit(0)
