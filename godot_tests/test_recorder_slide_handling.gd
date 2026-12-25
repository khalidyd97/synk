extends SceneTree
# Handling a slide in Correct mode with a finger: picking one point, moving it with the buttons,
# drawing a new slide on the road, joining two halves, and undo keeping the slide selected.
var failures = 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: run.call_deferred()
var game: Control
func touch(points: Array) -> void:
	game.arrange_pointer_event(1, points[0], true, false, false)
	for i in range(1, points.size()): game.arrange_pointer_event(1, points[i], false, false, false)
	game.arrange_pointer_event(1, points[-1], false, true, false)
# The touch position (a share of the screen) of a time and lane on the road.
func spot(at: float, lane: float) -> Vector2:
	var arranger = game.note_arranger
	return arranger.get_global_transform_with_canvas() * arranger.screen_point(at, lane) / game.size
func slide(at: float, length: float, points: Array) -> Dictionary:
	var n = SynkChart.note(at, int(points[0][1]), "slide"); n.duration = length; n.ssrg_path = true
	n.path = points.map(func(p): return {"offset": float(p[0]), "lane": float(p[1])}); n.end_lane = int(points[-1][1])
	SynkChart.sync_connectors(n); return n
func take(notes: Array, picked: int = -1) -> void:
	game.capture.notes = notes; game.arrange_touches.clear(); game.note_arranger.drags.clear()
	game.arrange_selection = {} if picked < 0 else {"note": notes[picked], "document": false, "index": picked}
	game.reset_take_history(); game.note_arranger.clear_picked(); game.note_arranger.edit_mode = "shape"; game.note_arranger._process(0)
func run() -> void:
	root.size = Vector2i(1600, 736)
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game); await process_frame
	game.stage_intro_enabled = false; game.recorder.set_process(false)
	game.open_editor(); game.open_chart(0)
	game.document.load_notes([], {"bpm": 120.0, "beat_offset": 0.0}); game.refresh_editor(); game.seek_to(8)
	game.record_here(); game.countdown = 0; game.toggle_arrange()
	for _i in 4: await process_frame
	game.set_process(false); game.song_time = 10.2; game.visual_song_time = 10.2
	game.grid_free = false; game.recorder_skd_view = true
	var arranger = game.note_arranger; var bar = game.correct_bar
	check(game.arranging and game.uses_skd_recorder_surface(), "Correct mode is open on the recorder's own road")
	var step: float = game.recorder_grid_step()

	# A touch near a point picks it, and does not move it.
	var n = slide(9.0, 1.0, [[0.0, 2], [.5, 8], [1.0, 4]])
	take([n], 0); var before = n.duplicate(true)
	var near = spot(9.5, 8) + Vector2(0, 38.0 / game.size.y)
	touch([near, near + Vector2(.004, 0)])
	check(arranger.picked() == {"kind": "point", "index": 1}, "A touch a finger's width away picks the point")
	check(n == before and game.take_undo.is_empty(), "Picking a point does not move it")
	bar.refresh(); game.refresh_arrange_controls()
	check(bar.buttons.delete.text == "Delete point" and game.record_help.text.begins_with("Point 1 of 1: lane 9"), "The buttons and the help line say what they act on")

	# The buttons move just that point.
	game.nudge_arrange_note(0, 1)
	check(int(n.path[1].lane) == 9 and int(n.lane) == 2 and int(n.end_lane) == 4, "Lane moves the picked point alone")
	var at = float(n.time) + float(n.path[1].offset); game.nudge_arrange_note(1, 0)
	var moved = float(n.time) + float(n.path[1].offset)
	check(moved > at and moved - at <= step + .002 and is_equal_approx(float(n.time), 9.0) and is_equal_approx(float(n.duration), 1.0), "Later moves the picked point one grid step")
	check(n.checkpoints.size() == 1 and absf(float(n.checkpoints[0]) - float(n.path[1].offset)) < .002, "Its connector goes with it")
	for _i in 40: game.nudge_arrange_note(1, 0)
	check(float(n.path[1].offset) < float(n.duration) and float(n.time) + float(n.path[1].offset) - moved <= 1.0, "A point stops before the next one")
	check(game.take_undo.size() >= 2, "Each press can be undone")
	game.undo_record_note()
	check(not game.arrange_selection.is_empty() and is_same(game.arrange_selection.note, game.capture.notes[0]), "Undo keeps the slide selected")

	# The ends too, and with nothing picked the whole slide.
	n = slide(9.0, 1.0, [[0.0, 2], [.5, 8], [1.0, 4]]); take([n], 0)
	touch([spot(10.0, 4)])
	check(arranger.picked().get("kind", "") == "end", "A touch on the end picks the end")
	game.nudge_arrange_note(0, -1)
	check(int(n.end_lane) == 3 and int(n.path[-1].lane) == 3 and int(n.lane) == 2, "Lane moves the end alone")
	touch([spot(9.75, SynkChart.lane_at(n, 9.75))])
	check(arranger.picked().is_empty() and not game.arrange_selection.is_empty(), "A touch on the trail lets go of the point and keeps the slide")
	game.nudge_arrange_note(0, 1)
	check(int(n.lane) == 3 and int(n.path[1].lane) == 9 and int(n.end_lane) == 4, "With no point picked the whole slide moves")

	# Delete takes the picked point, then the slide.
	arranger.selected_note_ref = n; arranger.selected_point_index = 1; game.delete_arrange_note()
	check(n.path.size() == 2 and not n.has("checkpoints") and game.capture.notes.size() == 1, "Delete removes the picked point")
	game.delete_arrange_note(); check(game.capture.notes.is_empty(), "Delete with no point picked removes the slide")

	# A dragged point still follows the finger, and its place is written out.
	n = slide(9.0, 1.0, [[0.0, 2], [.5, 8], [1.0, 4]]); take([n], 0)
	touch([spot(9.5, 8), spot(9.5, 7), spot(9.5, 5)])
	check(int(n.path[1].lane) == 5, "A dragged point follows the finger")
	check(arranger.place_text(9.5, 5.0) == "Lane 6 · 9.50 s" and arranger.place_text(1.25, 2.5) == "Lane 3.5 · 1.25 s", "The label names the lane and time")

	# Pulling the trail adds a point there, picked for the buttons.
	n = slide(9.0, 1.0, [[0.0, 2], [1.0, 4]]); take([n], 0)
	var on_trail = SynkChart.lane_at(n, 9.4)
	touch([spot(9.4, on_trail), spot(9.4, on_trail + 1.5), spot(9.4, 7)])
	check(n.path.size() == 3 and int(n.path[1].lane) == 7 and absf(float(n.path[1].offset) - .4) <= step * .55, "Pulling the trail adds a point where the finger is")
	check(arranger.picked() == {"kind": "point", "index": 1}, "The new point is picked")

	# A neighbour right under the finger still wins over a point further away.
	n = slide(9.0, 1.0, [[0.0, 2], [.5, 8], [1.0, 4]]); var tap = SynkChart.note(9.98, 6); take([n, tap], 0)
	touch([spot(9.98, 6)])
	check(is_same(game.arrange_selection.note, tap), "Another note under the finger is picked, not the slide's point")

	# Drawing a new slide.
	take([]); check(bar.wanted().has("draw"), "Draw slide is offered with nothing selected")
	bar.choose_mode("draw"); arranger._process(0); bar.refresh()
	check(arranger.visible and bar.buttons.draw.text == "Draw slide", "Drawing is ready")
	var trace: Array = []
	for i in 41: trace.append(spot(10.0 - i * .02, 2.2 + 6.0 * minf(1.0, i / 20.0)))
	touch(trace)
	check(game.capture.notes.size() == 1 and game.capture.notes[0].kind == "slide", "A trace becomes a slide")
	if game.capture.notes.size() == 1:
		var drawn: Dictionary = game.capture.notes[0]
		check(absf(float(drawn.time) - 9.2) <= step * .6 and absf(float(drawn.duration) - .8) <= step * 1.1, "It starts and ends where the finger did (%.2f, %.2f)" % [drawn.time, drawn.duration])
		check(int(drawn.lane) == 8 and int(drawn.end_lane) == 2 and drawn.path.all(func(p): return is_equal_approx(float(p.lane), roundf(float(p.lane)))), "It lies on whole lanes")
		check(is_same(game.arrange_selection.get("note", {}), drawn) and arranger.edit_mode == "shape", "It is selected and ready to adjust")
		game.undo_record_note(); check(game.capture.notes.is_empty(), "One undo takes it away")
	bar.choose_mode("draw"); touch([spot(9.5, 5)])
	check(game.capture.notes.is_empty() and arranger.edit_mode == "shape", "A tap while drawing adds nothing")
	bar.choose_mode("draw")
	trace = []
	for i in 21: trace.append(spot(9.2 + i * .04, 5.1))
	touch(trace)
	check(game.capture.notes.size() == 1 and game.capture.notes[0].kind == "hold", "A straight trace becomes a hold")
	bar.choose_mode("draw"); bar.choose_mode("draw")
	check(arranger.edit_mode == "shape", "Draw again turns drawing off")

	# Joining a slide that broke in two.
	var a = slide(8.6, .5, [[0.0, 2], [.5, 7]]); var b = slide(9.15, .5, [[0.0, 7], [.5, 3]])
	take([a, b], 0); arranger.join_next()
	check(game.capture.notes.size() == 1, "Join leaves one note")
	check(a.path.size() == 3 and int(a.path[1].lane) == 7 and int(a.end_lane) == 3 and absf(float(a.time) + float(a.duration) - 9.65) < .002, "A short break becomes one point")
	check(a.checkpoints.size() == 1 and is_same(game.arrange_selection.note, a), "The joined slide has its connector and stays selected")
	game.undo_record_note(); check(game.capture.notes.size() == 2, "Undo parts them again")
	a = slide(8.6, .5, [[0.0, 2], [.5, 7]]); b = slide(9.6, .4, [[0.0, 7], [.4, 3]]); take([a, b], 0); arranger.join_next()
	check(a.path.size() == 4 and int(a.path[1].lane) == 7 and int(a.path[2].lane) == 7, "A longer gap is held on the lane")
	var h1 = SynkChart.note(8.6, 4, "hold"); h1.duration = .4; h1.end_lane = 4
	var h2 = SynkChart.note(9.05, 4, "hold"); h2.duration = .5; h2.end_lane = 4
	take([h1, h2], 0); arranger.join_next()
	check(h1.kind == "hold" and absf(float(h1.duration) - .95) < .002 and game.capture.notes.size() == 1, "Two holds on a lane join into one hold")
	arranger._process(0); check(arranger.join_button.disabled, "Join is off with nothing to join")
	game.queue_free(); await process_frame
	print("Recorder slide handling failures: ", failures); quit(failures)
