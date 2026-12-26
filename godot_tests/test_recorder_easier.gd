extends SceneTree
# Recording is easy to take up again: a run-up after Correct and pauses, Redo 2 bars, Loop, the unfinished
# take kept through the app being closed, and the timing check in the take review.
var failures=0
var g
func check(ok: bool,label: String) -> void:
	if not ok: failures+=1; push_error(label)
func _initialize() -> void: run.call_deferred()
func frames(n: int) -> void:
	for i in n: await process_frame
func times(notes: Array) -> Array: return notes.map(func(n): return snappedf(float(n.time),.001))
func record(at: float,notes: Array=[]) -> void:
	g.cursor=at; g.record_here(); g.countdown=0; g.capture.notes=notes; g.commit_take_history(); g.song_time=at
func play_at(time: float,x: float=.5) -> void:
	g.song_time=time; g.pointer_event(1,Vector2(x,.84),true,false,false); g.pointer_event(1,Vector2(x,.84),false,true,false)
func labels(node: Node) -> String: return "\n".join(node.find_children("*","Label",true,false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text))
func run() -> void:
	AudioServer.set_bus_mute(0,true); root.size=Vector2i(1950,900)
	g=load("res://scenes/main.tscn").instantiate(); root.add_child(g); await frames(3)
	if g.app_login: g.app_login.hide()
	g.stage_intro_enabled=false; g.highway_style="synk"
	g.open_editor(); g.open_chart(0); await frames(2)
	g.document.load_notes([SynkChart.note(60.0,3)],{"bpm":120.0,"beat_offset":0.0})   # a bar is 2 s
	g.set_process(false)

	# The run-up. The music starts before the line and playing along with it records nothing.
	g.recorder.resume_lead=2
	record(10.0,[SynkChart.note(11.0,4)])
	g.song_time=20.0; g.toggle_arrange(); g.toggle_arrange()
	check(is_equal_approx(g.song_time,18.0) and is_equal_approx(g.ready_point,20.0) and g.audio.playing,"Record after Correct runs up to the line (%.2f)" % g.song_time)
	play_at(19.0); check(g.capture.notes.size()==1,"A tap in the run-up is not recorded")
	play_at(19.95); check(g.capture.notes.size()==2,"A tap just before the line is")
	g.song_time=19.0; g.toggle_arrange(); check(is_equal_approx(g.song_time,20.0),"Correct during the run-up stands at the line"); g.toggle_arrange()
	g.song_time=30.0; g.recorder.record_from=-1.0; g.toggle_pause(); g.toggle_pause()
	check(is_equal_approx(g.song_time,28.0) and is_equal_approx(g.recorder.record_from,30.0),"A pause goes on from where it was, not from the end of the chart (%.2f)" % g.song_time)
	g.resume_countdown=0; g.recorder.resume_lead=0; g.song_time=30.0; g.toggle_arrange(); g.toggle_arrange()
	check(is_equal_approx(g.song_time,30.0) and g.recorder.can_capture(30.0),"With no run-up it starts at the line")
	g.recorder.resume_lead=2
	# For real, with the music: the clock really goes back.
	g.set_process(true); g.toggle_arrange(); g.song_time=12.0; g.toggle_arrange(); await create_timer(.4).timeout
	check(g.song_time>10.0 and g.song_time<11.2 and g.judgement.begins_with("RECORDING IN"),"The music runs up and the count shows (%.2f %s)" % [g.song_time,g.judgement])

	# Redo 2 bars, by its button.
	g.set_process(false); g.recorder.record_from=-1.0
	g.capture.notes=[]
	for t in [13.0,14.5,16.5,18.5,40.0]: g.capture.notes.append(SynkChart.note(t,5))
	g.commit_take_history(); g.song_time=18.9; await frames(2)
	var bar=g.correct_bar
	check(bar.buttons.again.is_visible_in_tree() and bar.buttons.loop.is_visible_in_tree() and not bar.buttons.again.disabled,"Redo and Loop show while recording")
	for key in ["again","loop"]:
		var box=bar.buttons[key].get_global_rect()
		check(box.end.y<=.64*900 and box.position.x>g.size.x*.6,"%s ends above the tapping place, on the right (%s)" % [key,box])
	bar.buttons.again.pressed.emit()
	check(times(g.capture.notes)==[13.0,14.5,40.0],"Redo drops this bar and the one before, not notes further on (%s)" % [times(g.capture.notes)])
	check(is_equal_approx(g.recorder.record_from,16.0) and is_equal_approx(g.song_time,14.0),"... and runs up to where they began")
	g.recorder_loop.again(); check(is_equal_approx(g.recorder.record_from,14.0) and times(g.capture.notes)==[13.0,40.0],"Again during the run-up: one bar further")
	g.undo_record_note(); g.undo_record_note(); check(g.capture.notes.size()==5,"Undo brings them back")
	g.set_process(true); g.song_time=18.9; g.recorder.record_from=-1.0; g.recorder_loop.again(); await create_timer(.3).timeout
	check(g.song_time<15.0,"The clock stays back with the music (%.2f)" % g.song_time); g.set_process(false)

	# Loop: 2 bars from this bar; a played round replaces the last one, an empty one keeps it.
	g.capture.notes=[SynkChart.note(19.0,5)]; g.commit_take_history(); g.recorder.record_from=-1.0; g.song_time=20.5
	g.recorder_loop.cycle(); check(g.recorder_loop.bars==2 and g.recorder_loop.part.is_equal_approx(Vector2(20,24)),"Loop takes 2 bars from this one (%s)" % g.recorder_loop.part)
	play_at(21.0); play_at(22.0); g.song_time=24.01; await frames(2)
	check(is_equal_approx(g.song_time,18.0) and is_equal_approx(g.recorder.record_from,20.0),"At its end it goes round, with a run-up (%.2f)" % g.song_time)
	g.song_time=24.01; await frames(2); check(times(g.capture.notes)==[19.0,21.0,22.0],"An empty round keeps the last one")
	play_at(20.5); g.song_time=24.01; await frames(2); check(times(g.capture.notes)==[19.0,20.5],"A played round replaces it (%s)" % [times(g.capture.notes)])
	play_at(23.0); g.recorder_loop.again(); check(times(g.capture.notes)==[19.0,20.5] and is_equal_approx(g.recorder.record_from,20.0),"Redo starts the round over (%s)" % [times(g.capture.notes)])
	g.recorder_loop.cycle(); check(g.recorder_loop.bars==4 and is_equal_approx(g.recorder_loop.part.y,28.0),"Then 4 bars")
	await frames(2); check(bar.buttons.loop.text=="Loop 4 bars","The button says so")
	g.recorder_loop.cycle(); check(g.recorder_loop.bars==0,"Then off")

	# The app is closed mid-take: the notes are on the device, and come up in the take review next time.
	g.capture.notes=[SynkChart.note(12.0,5)]; var slide=SynkChart.note(13.0,2,"slide"); slide.duration=1.0; slide.end_lane=6; slide.path=[{"offset":0.0,"lane":2.0},{"offset":1.0,"lane":6.0}]
	g.capture.notes.append(slide); g.take_backup.write()
	check(FileAccess.file_exists(g.take_backup.path()),"The take is kept while recording")
	g.document.dirty=false; root.remove_child(g); g.queue_free(); await frames(2)
	g=load("res://scenes/main.tscn").instantiate(); root.add_child(g); await frames(3)
	if g.app_login: g.app_login.hide()
	g.open_editor(); g.open_chart(0); await frames(4)
	check(g.recorder.review!=null and g.recorder.takes.size()==1,"The next start brings it into the take review")
	check(times(g.recorder.review_notes)==[12.0,13.0] and g.recorder.review_notes[1].kind=="slide" and g.recorder.review_notes[1].path.size()>=2,"... with every note as played")
	check(not FileAccess.file_exists(g.take_backup.path()),"Only once")
	g.recorder.keep(); check(g.document.notes.any(func(n): return is_equal_approx(n.time,12.0)),"Keep take keeps it")
	g.set_mode("library"); g.open_chart(0); await frames(4); check(g.recorder.review==null,"It is not offered again")

	# A normal stop leaves nothing behind; an evenly late take can be moved onto the beat in one tap.
	g.set_process(false); g.document.load_notes([],{"bpm":120.0,"beat_offset":0.0}); g.recorder.quantize="free"
	record(4.0)
	for i in 12: g.capture.notes.append(SynkChart.note(5.0+i*.5+.035+[.006,-.006,.0][i%3],3+i%5))
	g.take_backup.write(); g.song_time=12.0; g.stop_take(); await frames(4)
	check(g.recorder.review!=null and not FileAccess.file_exists(g.take_backup.path()),"Stop & review clears the kept take")
	check("about 35 ms late" in labels(g.recorder.timing_box),"The review says how late the take is (%s)" % labels(g.recorder.timing_box))
	g.recorder.shift_take(.035,.035)
	check(absf(float(g.document.notes[2].time)-6.0)<.001 and "Moved 35 ms earlier" in labels(g.recorder.timing_box),"One tap moves it onto the beat (%.4f)" % g.document.notes[2].time)
	g.recorder.shift_take(-.035,0.0); check(absf(float(g.document.notes[2].time)-6.035)<.001,"And back")
	var on_beat=range(12).map(func(i): return SynkChart.note(5.0+i*.5+[.006,-.006,.0][i%3],3))
	var uneven=range(12).map(func(i): return SynkChart.note(5.0+i*.531,3))
	check(g.recorder.lateness(on_beat)==0.0 and g.recorder.lateness(uneven)==0.0 and g.recorder.lateness(on_beat.slice(0,4))==0.0,"A take on the beat, a free one and a short one are left alone")
	var early=range(12).map(func(i): return SynkChart.note(5.0+i*.25-.02,3)); check(absf(g.recorder.lateness(early)+.02)<.001,"Early takes too, on eighths (%.4f)" % g.recorder.lateness(early))
	g.recorder.undo_take(); g.recorder.close_review()

	# Settings: the panels stand in the middle of the screen, on a phone and on a tablet.
	for size in [Vector2i(1950,900),Vector2i(1600,1200)]:
		root.size=size; await frames(3)
		g.open_lobby_settings(); await frames(3)
		# Last, and read at once: the desktop window reports its own safe area whenever it is resized.
		g.set_safe_area_pixels(Rect2(108,0,size.x-216,size.y-48),Vector2(size))
		var s=g.settings_panel; var page=s.page_host.get_global_rect(); var rail=s.rail.get_global_rect(); var full=s.get_global_rect()
		check(absf(page.position.y-(full.end.y-page.end.y))<1.5,"Settings %s: as far from the top as from the bottom (%s in %s)" % [size,page,full])
		check(absf(rail.end.y-page.end.y)<1.5 and full.end.y-page.end.y>=48.0/size.y*full.size.y-1,"Settings %s: both panels end together, clear of the home bar (%s, %s in %s)" % [size,rail,page,full])
		await frames(2); g.set_safe_area_pixels(Rect2(108,0,size.x-216,size.y-48),Vector2(size))
		for key in s.pages:
			for section in s.pages[key].sections.values(): check(section.scroll.get_global_rect().end.y<=s.page_host.get_global_rect().end.y,"Settings %s: the %s list ends inside its panel" % [size,key])
		check(s.back_button.get_global_rect().position.y>=page.position.y-1,"Settings %s: the heading lines up" % size)
		g.close_lobby_settings(); await frames(1)
	print("Recorder easier: ","PASS" if failures==0 else str(failures)+" FAILED")
	quit(1 if failures else 0)
