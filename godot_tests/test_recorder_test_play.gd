extends SceneTree
# The recorder's Test: plays the take and the chart from the line with the game's judging, straight away, and
# comes back to the recorder at the same line with the take, its undo steps and the selection untouched.
var failures=0
var g
func check(ok: bool,label: String) -> void:
	if not ok: failures+=1; push_error(label)
func _initialize() -> void: run.call_deferred()
func frames(n: int) -> void:
	for i in n: await process_frame
func times() -> Array: return g.last_play_notes.map(func(n): return snappedf(float(n.time),.001))
func touch(p: Vector2,down: bool) -> void:
	var e=InputEventScreenTouch.new(); e.index=1; e.position=p; e.pressed=down; root.push_input(e,true)
func tap(b: Control) -> void:
	# A finger: iOS and Android turn it into a mouse press for buttons.
	for down in [true,false]:
		var e=InputEventMouseButton.new(); e.button_index=MOUSE_BUTTON_LEFT; e.position=b.get_global_rect().get_center(); e.global_position=e.position; e.pressed=down
		root.push_input(e,true)
func run() -> void:
	AudioServer.set_bus_mute(0,true); root.size=Vector2i(1950,900)
	g=load("res://scenes/main.tscn").instantiate(); root.add_child(g); await frames(3)
	if g.app_login: g.app_login.hide()
	for n in g.find_children("*","Control",true,false):
		if n.get_script() and n.get_script().resource_path.ends_with("app_intro.gd"): n.queue_free()
	g.highway_style="synk"; g.recorder.set_process(false)
	g.open_editor(); g.open_chart(0)
	g.document.load_notes([SynkChart.note(6.0,3),SynkChart.note(8.0,9),SynkChart.note(30.0,5)],{"bpm":120.0,"beat_offset":0.0}); g.cursor=5.0
	g.set_safe_area_pixels(Rect2(108,0,1734,852),Vector2(1950,900))
	g.record_here(); g.countdown=0; g.recorder.region=Vector2(0,g.length()); await frames(30)
	var test=g.recorder_test; var bar=g.correct_bar
	var hold=SynkChart.note(9.0,6,"hold"); hold.duration=.5
	g.capture.notes.append(SynkChart.note(7.0,10)); g.commit_take_history(); g.capture.notes.append(hold); g.commit_take_history()
	var take=JSON.stringify(g.capture.notes); var chart=JSON.stringify(g.document.notes); var undo=g.take_undo.size()

	# The button: on the top bar, clear of its neighbours, a finger wide.
	for correcting in [false,true]:
		if g.arranging!=correcting: g.toggle_arrange()
		await frames(25)
		var box=bar.buttons.test.get_global_rect()
		check(bar.buttons.test.visible and box.size.x>=100 and box.size.y>=86,"Test shows and is big enough to tap %s" % box.size)
		for other in [bar.buttons.aids,bar.buttons.fx,g.correct_snap_button]+bar.find_children("*","Button",true,false):
			if other!=bar.buttons.test and other.is_visible_in_tree(): check(not other.get_global_rect().intersects(box),"Test does not overlap %s" % other.text)
		var info=g.record_info; info.text=("Correcting  123.4 s\n123 notes" if correcting else "●  Recording  123.4 s\n123 notes · Auto")
		var font=info.get_theme_font("font"); var wide=font.get_multiline_string_size(info.text,HORIZONTAL_ALIGNMENT_LEFT,-1,info.get_theme_font_size("font_size")).x
		check(info.get_global_rect().end.x-wide>=bar.top_plate.get_global_rect().end.x,"The status fits beside the bar (%d wide)" % wide)
	g.toggle_arrange()

	# While recording: the last seconds of what has been played, with no loading card and no 3-2-1.
	g.audio.stop(); g.song_time=9.8; await frames(1); g.song_time=9.8
	tap(bar.buttons.test)
	check(g.mode=="play" and g.editor_test and test.active,"Test starts a run from the recorder")
	check(times()==[6.0,7.0,8.0,9.0],"It plays the take merged into the chart, up to the line (%s)" % [times()])
	check(g.countdown==0 and not g.stage_intro.running() and g.stage_intro_enabled,"No countdown and no loading card")
	check(is_equal_approx(g.start_position,5.0) and g.start_position-g.song_time<3.5,"It starts two beats before the first note")
	check(g.ssrg_forced_run,"It plays by the real game's rules")
	await frames(3)
	check(test.end_button.is_visible_in_tree() and not test.end_button.get_global_rect().intersects(g.pause_button.get_global_rect()),"End test shows, clear of pause")
	var end_box=test.end_button.get_global_rect()
	check(end_box.position.y>=.2*900 and end_box.end.y<=.5*900 and end_box.size.y>=95,"End test is a finger tall, under the score and over the tapping place (%s)" % end_box)
	tap(test.end_button); await frames(2)
	check(g.mode=="record" and g.arranging and not test.active and not g.editor_test,"End test returns to the recorder, in Correct")
	check(is_equal_approx(g.song_time,9.8),"... at the line it left (%.2f)" % g.song_time)
	check(JSON.stringify(g.capture.notes)==take and JSON.stringify(g.document.notes)==chart and g.take_undo.size()==undo,"The take, the chart and the undo steps are untouched")
	check(not test.end_button.visible and not g.ssrg_playable_run and g.recorder.active,"The take is still open")
	g.undo_record_note(); check(g.capture.notes.size()==1,"Undo still works on the take"); g.redo_record_note()

	# Correcting: from the line on, to the chart's last note; the selection comes back.
	g.song_time=8.2; g.arrange_selection={"note":g.capture.notes[1],"document":false,"index":1}; g.refresh_arrange_controls()
	test.start()
	check(times()==[8.0,9.0,30.0] and is_equal_approx(g.start_position,7.2),"From two beats before the line (%s from %.2f)" % [times(),g.start_position])
	check(g.play_finish_time<31.5 and g.play_finish_time>30.5,"It ends soon after the last note")
	g.toggle_pause(); await frames(3)
	check(g.pause_home.text=="BACK TO RECORDER" and g.pause_editor_here.visible and g.pause_editor_here.text=="CORRECT AT THIS POINT","The pause card leads back to the recorder")
	g.restart_from_pause()
	check(g.mode=="play" and test.active and times()==[8.0,9.0,30.0] and g.countdown==0,"Restart plays the same part again")
	g.toggle_pause(); g.return_home()
	check(g.mode=="record" and is_equal_approx(g.song_time,8.2) and is_same(g.arrange_selection.get("note"),g.capture.notes[1]),"Back to recorder keeps the line and the selected note")
	test.start(); g.song_time=9.4; g.toggle_pause(); g.editor_at_pause_point()
	check(g.mode=="record" and g.arranging and is_equal_approx(g.song_time,9.4),"Correct at this point stops where the test was paused (%.2f)" % g.song_time)

	# Played for real, to its end: hit one note, miss the rest, and it returns by itself.
	g.document.load_notes([SynkChart.note(6.0,3)],{"bpm":120.0,"beat_offset":0.0}); g.capture.notes=[SynkChart.note(6.4,10)]; g.song_time=6.1
	test.start(); g.auto_play=true
	var until=Time.get_ticks_msec()+15000
	while g.mode=="play" and Time.get_ticks_msec()<until: await process_frame
	check(g.mode=="record" and g.arranging and is_equal_approx(g.song_time,6.1),"The test ends by itself, back at the line")
	check(g.status.text=="Test: 2 perfect, 0 great, 0 good, 0 missed.","It says how it went (%s)" % g.status.text)
	check(not g.results_screen.visible,"No results screen")
	g.toggle_arrange(); await frames(4)
	check(g.mode=="record" and not g.arranging and g.audio.playing and not g.audio.stream_paused,"Record goes on from there, with music")

	# Marking a part comes first, and an empty take has nothing to test.
	g.toggle_arrange(); bar.begin_copy(); await frames(2)
	check(not bar.buttons.test.visible,"No Test while a part is being marked"); bar.cancel_copy()
	g.document.notes=[]; g.capture.notes.clear(); test.start()
	check(g.mode=="record" and not test.active,"Nothing to test: the recorder stays")
	# The editor's own test is as before.
	g.set_mode("editor"); g.document.notes=[SynkChart.note(6.0,3)]; g.cursor=5.0; g.test_editor_here(); g.toggle_pause(); await frames(2)
	check(g.pause_home.text=="BACK TO EDITOR" and g.pause_editor_here.text=="EDITOR AT THIS POINT","The editor's test still returns to the editor")
	print("Recorder test play: ","PASS" if failures==0 else str(failures)+" FAILED")
	quit(1 if failures else 0)
