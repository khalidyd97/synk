extends SceneTree
# The recorder's Stage FX list: the top bar's ✦ button counts the take's and the chart's Stage
# FX notes, the list shows them in time order, and tapping one scrolls to it and selects it
# (switching from recording to Correct mode).
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func run():
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.set_process(false); game.recorder.set_process(false); game.stage_intro_enabled=false
	game.set_mode("editor")
	var chart_note=SynkChart.note(30.0,4); chart_note.wild="dust"
	game.document.load_notes([SynkChart.note(5.0,2),chart_note])
	game.record_here(); game.countdown=0
	var bar=game.correct_bar
	game.capture.notes=[SynkChart.note(8.5,2),SynkChart.note(12.0,7)]
	bar.fx_list.count_frames=0; game.update_recorder_focus(); bar._process(0)
	check(bar.fx_list.cached_count==1 and bar.buttons.fx.text=="✦ 1","The count includes the chart's Stage FX note")
	var take_note=game.capture.notes[1]; take_note.wild="glow"
	bar.fx_list.count_frames=0; bar._process(0)
	check(bar.buttons.fx.visible and bar.buttons.fx.text=="✦ 2","The ✦ button shows the two Stage FX notes")
	bar.buttons.fx.pressed.emit()
	var rows=bar.fx_list.list_box.get_children()
	check(bar.fx_list.card.visible and rows.size()==2,"The list opens with one row per Stage FX note")
	check(rows.size()==2 and "Glow" in rows[0].text and "Gold dust" in rows[1].text,"Rows run in time order with their effect names")
	if rows.size()==2 and not rows[0].disabled:
		rows[0].pressed.emit()
		check(not bar.fx_list.card.visible,"Choosing a note closes the list")
		check(game.arranging,"Jumping while recording switches to Correct mode")
		check(absf(game.song_time-(12.0+bar.fx_list.LEAD))<.01,"The take scrolls so the note sits just above the line")
		check(game.arrange_selection.get("note",{})==take_note and not game.arrange_selection.document,"The note is selected")
	else:
		check(false,"The take's Stage FX note can be reached")
	game.capture.notes[1].erase("wild"); game.document.notes[1].erase("wild")
	bar.fx_list.count_frames=0; bar._process(0)
	check(bar.buttons.fx.visible and bar.buttons.fx.text=="✦ FX","With no Stage FX the button stays, for adding timed ones")

	# The Timed tab: mark a start and an end on the highway, pick the effect, and it is listed.
	bar.fx_list.open(); bar.fx_list.show_tab("timed")
	check(bar.fx_list.list_box.get_child_count()==1 and "Add" in bar.fx_list.list_box.get_child(0).text,"The Timed tab starts with just its Add button")
	bar.fx_list.begin_marking(-1)
	check(not bar.fx_list.card.visible and bar.copy_stage=="start" and bar.mark_purpose=="timed_fx","Add closes the list and asks for the start point")
	check(bar.copy_help().begins_with("Timed Stage FX"),"The help line explains the marking")
	game.song_time=10.0; bar.mark_start()
	game.song_time=14.0; bar.mark_end()
	check(game.stage_fx_picker!=null and is_instance_valid(game.stage_fx_picker),"After the end point the effect picker opens")
	game.stage_fx_picker.choose("pillar"); await process_frame
	var periods: Array=SynkWildScenes.timed(game.document.settings)
	check(periods.size()==1 and periods[0].scene=="pillar" and is_equal_approx(float(periods[0].start),10.0) and is_equal_approx(float(periods[0].end),14.0),"The timed Stage FX is saved with the chart, from its start to its end")
	check(game.document.dirty,"Adding one marks the chart as changed")
	check(bar.fx_list.card.visible and bar.fx_list.tab=="timed" and bar.fx_list.list_box.get_child_count()==2,"The list comes back on the Timed tab with the new one")
	var timed_row=bar.fx_list.list_box.get_child(1)
	check("Pillar" in timed_row.get_child(0).text and "0:10.00" in timed_row.get_child(0).text and "0:14.00" in timed_row.get_child(0).text,"Its row shows the effect, the start and the end")
	bar.fx_list.count_frames=0; bar._process(0)
	check(bar.buttons.fx.text=="✦ 1","The ✦ button counts timed Stage FX too")
	# Marking it again moves its start and end; Effect changes it; Delete removes it.
	bar.fx_list.begin_marking(0)
	game.song_time=26.0; bar.mark_start(); game.song_time=20.0; bar.mark_end()
	periods=SynkWildScenes.timed(game.document.settings)
	check(periods.size()==1 and is_equal_approx(float(periods[0].start),20.0) and is_equal_approx(float(periods[0].end),26.0) and periods[0].scene=="pillar","Re-mark sets new start and end points and keeps the effect")
	bar.fx_list.change_effect(0)
	game.stage_fx_picker.choose("vortex"); await process_frame
	check(SynkWildScenes.timed(game.document.settings)[0].scene=="vortex","Effect changes its Stage FX")
	timed_row=bar.fx_list.list_box.get_child(1)
	timed_row.get_child(0).pressed.emit()
	check(not bar.fx_list.card.visible and absf(game.song_time-20.0)<.01,"Tapping it jumps to its start")
	bar.fx_list.open("timed"); bar.fx_list.delete_timed(0)
	check(SynkWildScenes.timed(game.document.settings).is_empty() and bar.fx_list.list_box.get_child_count()==1,"Delete removes it")
	check(SynkWildScenes.valid_timed([{"scene":"glow","start":5.0,"end":4.0}],100.0)==false and SynkWildScenes.valid_timed([{"scene":"nope","start":1.0,"end":2.0}],100.0)==false,"An end before its start, or an unknown effect, is refused")
	print("Recorder FX list: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
