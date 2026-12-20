extends SceneTree
# Gameplay feel regressions found by the perfect-player bot (bot_play.gd, bot_clock.gd):
#   * a touch above the line on a bent road (Stage FX Twang/Sway, the song's own bends) is measured from
#     the road where the finger is, not from the straight road;
#   * resuming from pause starts the music early by the output delay, so the notes never stop to wait
#     for it after the 3-2-1.
var failures = 0
func check(ok: bool, message: String):
	if not ok: failures += 1; push_error(message)
func freeze(node: Node):
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)
func _initialize(): run.call_deferred()
func run():
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(540, 1170)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.stage_intro_enabled = false
	var notes: Array = []
	for i in 40: notes.append(SynkChart.note(2.0 + i * .5, [2, 10, 6][i % 3]))
	game.start_game(notes, false)
	freeze(game)
	game.countdown = 0; game.gameplay_start_lead = 0; game.song_time = 5.0; game.visual_song_time = 5.0
	var world = game.field.world
	game.field.sync_projection_style(); world.apply_camera()
	check(world.uses_projected_highway(), "The bent-road check runs on the projected highway")
	# Twang a quarter of a cycle in: the road is swung well to one side above the line.
	world.go_wild("twang", 6.0, {"note": {"kind": "hold", "time": 5.0, "duration": 4.0}})
	world.wild_age = .25 / world.TWANG_HZ
	world.update_ssrg_warp()
	check(absf(world.bend.x) > world.SSRG_STEP, "Twang bends the road by more than a lane")
	check(is_equal_approx(world.bend_at(1.0), 0.0), "The judgment line itself never moves")
	var misses = 0
	for lane in [5.0, 6.0, 7.0]:
		# The finger lands on the note where it is drawn 0.1 s before the line.
		var at: Vector2 = game.field.project(lane, .1 / game.note_travel_seconds()) / Vector2(game.field.viewport.size)
		var touch: Vector3 = game.field.touch_world_position(at)
		if not game.ssrg_touch_lane(touch, lane): misses += 1
	check(misses == 0, "A touch on a note above the line on the bent road finds the note's lane (%d of 3 missed)" % misses)
	world.wild_age = -1.0; world.update_ssrg_warp()
	# Resume: with a 0.15 s output delay the music starts 0.15 s before the count ends.
	game.set_process(true); world.prebuilding = false
	game.countdown = 0; game.gameplay_start_lead = 0
	game.audio.play(4.0); game.song_time = 4.0 + game.effective_timing_ms() / 1000.0
	game.toggle_pause(false)
	check(game.mode == "paused" and game.ssrg_resume_position >= 0.0, "Pausing a SYNK chart keeps its resume point")
	var resume_at: float = game.ssrg_resume_position
	game.toggle_pause()
	game.cached_output_latency = .15
	var started_early = false; var started_from = -1.0; var left = -1.0
	var steps = 0
	while game.resume_countdown > 0 and steps < 400:
		game._process(1.0 / 60.0); steps += 1
		if not started_early and game.resume_countdown > 0 and game.audio.playing and not game.audio.stream_paused:
			started_early = true; started_from = game.audio.get_playback_position(); left = game.resume_countdown
	check(started_early, "The music starts during the last moment of the resume count")
	check(game.ssrg_resume_position < 0.0, "The resume point is used once")
	# Started with `left` of the count to go, it is heard (0.15 s later) right at the pause point.
	check(left > 0.0 and left <= .15 and absf(started_from - (resume_at + .15 - left)) < .02, "The music is heard from the pause point as the count ends (started at %.3f with %.3f s left, paused at %.3f)" % [started_from, left, resume_at])
	print("Play feel: %d failures" % failures)
	game.queue_free(); await process_frame
	quit(1 if failures else 0)
