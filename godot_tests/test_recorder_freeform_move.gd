extends SceneTree
# Grid off makes moving a note freeform: it follows the finger between lanes and off the beat,
# and a take note placed that way keeps its exact spot when the take is reviewed, even with
# Strict recording quantize. With the grid on, moves still land on whole lanes.
var failures=0
func check(ok: bool,message: String) -> void:
	if not ok: failures+=1; push_error(message)
	else: print("  ok: ",message)
func _initialize() -> void: run.call_deferred()
func point(g: Control,lane: float,at: float) -> Vector2:
	var w=g.field.world
	return w.camera.unproject_position(w.warp_point(Vector3(w.note_x(lane),w.trail_height(),(at-g.song_time)*w.travel_speed())))/Vector2(g.field.viewport.size)
func drag(g: Control,note: Dictionary,lanes: float,seconds: float) -> void:
	g.arrange_selection.clear()
	var at=float(note.time); var p=point(g,float(note.lane),at)
	g.arrange_pointer_event(1,p,true,false,false)
	var to=point(g,float(note.lane)+lanes,at+seconds)
	for i in range(1,9): g.arrange_pointer_event(1,p.lerp(to,i/8.0),false,false,false)
	g.arrange_pointer_event(1,to,false,true,false)
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	var g=load("res://scenes/main.tscn").instantiate(); root.add_child(g); await process_frame
	g.set_process(false); g.recorder.set_process(false); g.stage_intro_enabled=false
	var saved=[g.correct_snap,g.grid_free]
	g.set_mode("editor"); g.document.load_notes([]); g.record_here(); g.countdown=0; g.toggle_arrange(); g.song_time=10
	g.note_arranger.edit_mode="move"
	g.correct_snap=false; g.grid_free=true
	var tap=SynkChart.note(9.6,4); g.capture.notes=[tap]
	drag(g,tap,.42,.037)
	check(absf(float(tap.lane)-4.42)<.08 and absf(float(tap.lane)-roundf(float(tap.lane)))>.2,"Grid off: the note follows the finger between lanes (lane %.3f)"%float(tap.lane))
	var step=60.0/g.chart_bpm()/float(g.recorder.division)
	var off_grid=absf(fposmod(float(tap.time)-g.chart_offset()+step*.5,step)-step*.5)
	check(absf(float(tap.time)-9.637)<.03 and off_grid>.005,"Grid off: its time stays off the grid (%.3f s)"%float(tap.time))
	check(tap.has("free_placed"),"A take note moved with the grid off is marked as placed by hand")
	g.recorder.quantize="strict"; g.recorder.config={"quantize":"strict"}; g.recorder.region=Vector2(0,1000)
	var kept=g.recorder.prepare([tap])
	check(kept.size()==1 and is_equal_approx(float(kept[0].time),float(tap.time)) and is_equal_approx(float(kept[0].lane),float(tap.lane)) and not kept[0].has("free_placed"),"Review keeps it exactly where it was put, even with Strict quantize")
	var recorded=SynkChart.note(9.637,3)
	var snapped=g.recorder.prepare([recorded])
	check(not is_equal_approx(float(snapped[0].time),9.637),"A note that was not moved by hand is still quantized")
	g.grid_free=false
	var other=SynkChart.note(9.6,4); g.capture.notes=[other]
	drag(g,other,.42,0.0)
	check(float(other.lane)==4.0 or float(other.lane)==5.0,"Grid on: moves land on whole lanes (lane %s)"%str(other.lane))
	check(not other.has("free_placed"),"Grid on: nothing is marked as placed by hand")
	# Snap to notes (Aids): with it off, a move near another note's row is not pulled onto it.
	var saved_magnet=g.snap_to_notes
	g.document.notes=[SynkChart.note(5.0,3)]; g.capture.notes=[]
	g.snap_to_notes=true
	check(absf(g.snap_recorder_move(5.05,20.0)-5.0)<.0001,"Snap to notes on: a move near another note lands on its row")
	g.toggle_snap_to_notes()
	check(not g.snap_to_notes and absf(g.snap_recorder_move(5.05,20.0)-5.05)<.0001,"Snap to notes off: it stays where it was dropped")
	check(g.snap_to_notes_button.text=="Snap to notes: off" and not bool(g.prefs.get_value("editor","snap_to_notes",true)),"The Aids button shows it and it is remembered")
	if g.snap_to_notes!=saved_magnet: g.toggle_snap_to_notes()
	g.correct_snap=saved[0]; g.grid_free=saved[1]; g.save_grid_choice()
	print("Recorder freeform move: ","PASS" if failures==0 else str(failures)+" FAILED")
	g.queue_free(); await process_frame; quit(failures)
