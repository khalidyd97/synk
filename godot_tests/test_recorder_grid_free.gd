extends SceneTree
# Correct mode's snap button cycles Snap on -> Snap off -> Grid off. With the grid off nothing
# snaps: slide points keep their exact time and spot between lanes (also on the SKD surface),
# and moved notes are not pulled onto other notes' rows. The choice is remembered.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func run():
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	var saved_snap=game.correct_snap;var saved_free=game.grid_free
	game.correct_snap=false;game.grid_free=false
	game.recorder_skd_view=true;game.mode="record"
	check(game.uses_skd_recorder_surface(),"The recorder is on the SKD surface")
	var step=60.0/game.chart_bpm()/float(game.recorder.division)
	var raw=game.chart_offset()+step*3.37
	check(absf(game.snap_slide_time(raw)-(game.chart_offset()+step*3.0))<.0001,"Snap off: slide points still land on the SKD grid")
	check(game.snap_slide_lane(4.37)==4.0,"Snap off: slide points still land on whole lanes")
	game.toggle_correct_snap()
	check(game.grid_free and not game.correct_snap and game.correct_snap_button.text=="GRID: OFF","Snap off -> Grid off")
	check(absf(game.snap_slide_time(raw)-raw)<.0001,"Grid off: slide points keep their exact time")
	check(absf(game.snap_slide_lane(4.37)-4.37)<.0001,"Grid off: slide points can sit between lanes")
	game.document.notes=[SynkChart.note(5.0,3)]
	game.capture.notes=[]
	check(absf(game.snap_recorder_move(5.05,20.0)-5.05)<.0001,"Grid off: a moved note is not pulled onto a nearby note")
	check(bool(game.prefs.get_value("editor","grid_free",false)),"Grid off is remembered")
	game.toggle_correct_snap()
	check(game.correct_snap and not game.grid_free and game.correct_snap_button.text=="SNAP: ON","Grid off -> Snap on")
	check(absf(game.snap_recorder_move(5.05,20.0)-5.0)<.0001,"Snap on: a moved note near another lands on its row")
	game.toggle_correct_snap()
	check(not game.correct_snap and not game.grid_free and game.correct_snap_button.text=="SNAP: OFF","Snap on -> Snap off")
	game.cycle_slide_snap()
	check(game.grid_free,"The slide panel's grid button turns the SKD grid off")
	game.cycle_slide_snap()
	check(not game.grid_free,"... and back on")
	game.correct_snap=saved_snap;game.grid_free=saved_free;game.save_grid_choice()
	print("Recorder grid off: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
