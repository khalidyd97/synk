extends SceneTree
# Record and Correct mode share one set of side buttons: switching modes, and selecting or
# clearing a note, never moves the mode button, Undo, Redo, Aids or the four note types.
# The columns stack up from the bottom, so the most used buttons sit lowest: the mode button
# at the bottom of the left column, Delete at the bottom of the right one.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func spots(bar) -> Dictionary:
	var result={}
	for key in ["mode","undo","redo","aids","tap","hold","slide","flick"]:
		var b=bar.buttons[key]; result[key]=[b.visible,snappedf(b.anchor_left,.0001),snappedf(b.anchor_top,.0001),snappedf(b.anchor_right,.0001),snappedf(b.anchor_bottom,.0001)]
	return result
func run():
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.set_process(false); game.recorder.set_process(false); game.stage_intro_enabled=false
	game.set_mode("editor"); game.document.load_notes([]); game.record_here(); game.countdown=0
	var bar=game.correct_bar
	var hold=SynkChart.note(9.5,5,"hold"); hold.duration=.8
	game.capture.notes=[SynkChart.note(8.5,2),hold]
	game.update_recorder_focus(); bar._process(0)
	var record=spots(bar)
	check(bar.visible and bar.buttons.mode.text=="Correct" and bar.buttons.all.visible,"Record mode shows the shared columns with Correct and All")
	check(not game.arrange_button.visible and not game.kind_buttons[1].visible and not game.take_undo_button.visible,"The old record-mode buttons stay hidden")
	check(game.record_types_caption.text=="Listen for","Record mode's caption: Listen for")
	game.toggle_arrange(); game.update_recorder_focus(); bar._process(0)
	check(spots(bar)==record,"Correct mode keeps every shared button in place")
	check(bar.buttons.mode.text=="Record" and not bar.buttons.all.visible,"Correct mode: the mode button reads Record and All steps away")
	check(bar.buttons.mode.anchor_top>bar.buttons.undo.anchor_bottom and bar.buttons.undo.anchor_top>bar.buttons.flick.anchor_bottom,"The mode button sits at the bottom, Undo and Redo just above it")
	check(bar.column_bottom<=bar.LOWEST and is_equal_approx(bar.buttons.mode.anchor_bottom,minf(bar.column_bottom,bar.LEFT_LOWEST)),"The rows stand where the track's edge allows")
	# No button reaches the road, and each is a finger tall where the rows fit.
	for key in bar.buttons:
		var b=bar.buttons[key]
		if not b.visible or key in bar.TOP_ORDER: continue
		var side=-1 if b.anchor_left<.5 else 1
		var width=(b.anchor_right-bar.EDGE if side<0 else 1-bar.EDGE-b.anchor_left)*bar.size.x
		check(width<=bar.room(side,b.anchor_bottom*bar.size.y)+1,key+" stays off the track")
	check(bar.buttons.tap.disabled and not bar.buttons.delete.visible,"With nothing selected the type buttons wait, disabled, in their places")
	check(game.record_types_caption.text=="Change to","Correct mode's caption: Change to")
	game.arrange_selection={"note":hold,"document":false,"index":1}; game.refresh_arrange_controls(); bar._process(0)
	check(spots(bar)==record,"Selecting a hold keeps every shared button in place")
	check(not bar.buttons.tap.disabled and bar.buttons.hold.selected and not bar.buttons.tap.selected,"A selected note lights its type")
	check(bar.buttons.move.visible and bar.buttons.move.anchor_top>bar.buttons.aids.anchor_bottom,"Hold tools sit below Aids")
	check(bar.buttons.delete.visible and bar.buttons.delete.anchor_left>.8 and bar.buttons.delete.anchor_top>bar.buttons.earlier.anchor_bottom,"Delete sits at the bottom of the right column")
	check(bar.buttons.earlier.anchor_top>bar.buttons.move.anchor_bottom and bar.buttons.earlier.anchor_bottom<=bar.buttons.delete.anchor_top,"The nudges sit low, just above Delete, under the shape tools")
	game.arrange_selection={}; game.toggle_arrange(); game.update_recorder_focus(); bar._process(0)
	check(spots(bar)==record,"Back in record mode everything is where it was")
	print("Recorder consistent buttons: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
