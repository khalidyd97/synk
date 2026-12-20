extends SceneTree
# The editor's Test from here always leads back to the editor: the pause menu shows BACK TO EDITOR
# (no HOME) and takes you there, the song's end returns there with no results screen, running out of
# life does not end the run, and RESTART starts again from the same point.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()

func start_test(game) -> void:
	game.set_mode("editor"); game.cursor=9.5
	game.test_editor_here()

func run():
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	game.open_editor();game.open_chart(0)
	for i in 5: await process_frame
	var original=game.document.notes.duplicate(true)
	var notes=[]
	for k in 8: notes.append(SynkChart.note(10.0+k*.5,[2,4,6,8][k%4]))
	game.document.notes=notes

	# The pause menu.
	start_test(game)
	check(game.mode=="play" and game.editor_test,"Test from here starts a test run")
	game.toggle_pause(); await process_frame
	check(game.mode=="paused" and game.pause_home.text=="BACK TO EDITOR","Paused, the menu offers BACK TO EDITOR, not HOME")
	game.return_home()
	check(game.mode=="editor" and not game.editor_test,"BACK TO EDITOR returns to the editor")
	check(is_equal_approx(game.cursor,9.5),"BACK TO EDITOR keeps the point the test started from")

	# Paused part-way: BACK TO EDITOR goes to the test's start, EDITOR AT THIS POINT to the pause point.
	start_test(game)
	game.song_time=12.25
	game.toggle_pause(); await process_frame
	check(game.pause_editor_here.visible and game.pause_editor_here.text=="EDITOR AT THIS POINT","Paused, the menu also offers EDITOR AT THIS POINT")
	game.return_home()
	check(game.mode=="editor" and is_equal_approx(game.cursor,9.5),"BACK TO EDITOR still opens at the test's start (%.2f)"%game.cursor)
	start_test(game)
	game.song_time=12.25
	game.toggle_pause(); await process_frame
	game.editor_at_pause_point()
	check(game.mode=="editor" and not game.editor_test and is_equal_approx(game.cursor,12.25),"EDITOR AT THIS POINT opens the editor where the test was paused (%.2f)"%game.cursor)
	start_test(game)
	game.toggle_pause(); await process_frame
	game.editor_at_pause_point()
	check(game.mode=="editor" and is_equal_approx(game.cursor,9.5),"Paused in the lead-in, EDITOR AT THIS POINT keeps the test's start")

	# RESTART: again from the same point.
	start_test(game)
	var from=game.start_position
	game.toggle_pause(); await process_frame
	game.restart_from_pause()
	check(game.mode=="play" and game.editor_test and is_equal_approx(game.start_position,from),"RESTART runs the test again from the same point")

	# The end of the song.
	game._audio_finished()
	check(game.mode=="editor" and not game.finishing and game.pending_results.is_empty() or game.mode=="editor","The song's end returns to the editor")
	check(game.mode!="results","No results screen after a test")

	# Running out of life does not end the test on the game-over screen.
	start_test(game)
	if game.ssrg_presentation:
		game.ssrg_presentation.life=0.0
		var entry=game.live[0] if not game.live.is_empty() else {}
		if not entry.is_empty(): game.judge(entry,-1)
		check(not game.ssrg_failed,"Running out of life does not fail a test")

	# A song played from the song list still goes home.
	game.set_mode("editor")
	game.start_game(notes,false,"full")
	check(not game.editor_test,"A normal run is not a test run")
	game.toggle_pause(); await process_frame
	check(game.pause_home.text!="BACK TO EDITOR" and not game.pause_editor_here.visible,"A normal run's pause menu is unchanged")

	game.document.notes=original
	print("Editor test exits: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
