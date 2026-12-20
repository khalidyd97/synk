extends SceneTree
# Number slides: with nothing selected in Correct mode, Number opens a picker of 0-9; the chosen
# digit is inserted into the take as at most two slides (or holds), every one running forward in
# time, ending just before the current position, and Undo takes it out again.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func run():
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.set_process(false); game.recorder.set_process(false); game.stage_intro_enabled=false
	var Glyphs=preload("res://scripts/slide_glyphs.gd")
	# Every digit: at most two strokes, each one slide running forward in time.
	var bad: Array=[]
	for digit in game.NUMBER_DIGITS:
		var notes: Array=Glyphs.shape_notes(digit,0.0,1.5,6.0)
		var fine=Glyphs.SHAPES[digit].size()<=2 and notes.size()>=1 and notes.size()<=2
		for n in notes:
			fine=fine and n.kind in ["slide","hold"] and float(n.duration)>0.0
			var last=-1.0
			for p in n.path:
				fine=fine and float(p.offset)>last and float(p.lane)>=0.0 and float(p.lane)<=SynkChart.MAX_LANE
				last=float(p.offset)
			fine=fine and SynkChart.valid([n])
		if not fine: bad.append(digit)
	check(bad.is_empty(),"Every number 0-9 is drawn by at most two slides, each running forward in time: "+", ".join(bad))

	game.set_mode("editor")
	game.document.load_notes([SynkChart.note(30.0,4)])
	game.record_here(); game.countdown=0
	game.capture.notes=[SynkChart.note(8.0,2)]
	game.commit_take_history()
	game.song_time=20.0; game.visual_song_time=20.0
	game.toggle_arrange(); game.song_time=20.0
	game.arrange_selection={}; game.refresh_arrange_controls()
	var bar=game.correct_bar
	check("number" in bar.wanted(),"With nothing selected, Correct mode offers Number")
	bar.buttons.number.pressed.emit()
	check(game.number_picker!=null and game.number_picker.visible,"Number opens the picker")
	var keys: Array=game.number_keys.map(func(k): return str(k.text))
	check(keys==Array(game.NUMBER_DIGITS.split("")),"The picker has a key for each of 0-9")
	var before=game.capture.notes.size()
	var added=game.insert_number_slides("8")
	check(not game.number_picker.visible,"Picking a number closes the picker")
	check(added>=1 and added<=2 and game.capture.notes.size()==before+added,"The number is inserted into the take as at most two slides")
	var ends=0.0; var starts=INF
	for n in game.capture.notes:
		if n.kind=="slide": ends=maxf(ends,float(n.time)+float(n.duration)); starts=minf(starts,float(n.time))
	check(ends<=20.0 and ends>19.0 and starts<ends,"It ends just before the current position, on screen")
	game.undo_record_note()
	check(game.capture.notes.size()==before,"Undo takes the number out again")
	# With slides locked there is no number to insert.
	game.recorder.config["locked"]=["slide"]
	check(game.insert_number_slides("3")==0,"Locked slides insert no number")
	game.recorder.config.erase("locked")
	game.arranging=false; game.set_mode("editor")
	print("Number slides: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
