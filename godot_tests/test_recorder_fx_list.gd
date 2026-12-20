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
	check(not bar.buttons.fx.visible,"With no Stage FX notes the button steps away")
	print("Recorder FX list: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
