extends SceneTree
# The editor's Test from here plays exactly like the real game: the same SSRG run (judging
# windows, scoring, gauge and stage) as a song started from the song list.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func run():
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	game.open_editor();game.open_chart(0)
	for i in 5: await process_frame
	check(game.mode=="editor" and not game.ssrg_playable_run,"The editor itself is not a play run")
	var original=game.document.notes.duplicate(true)
	var notes=[]
	for k in 8: notes.append(SynkChart.note(10.0+k*.5,[2,4,6,8][k%4]))
	game.document.notes=notes;game.cursor=9.5
	game.test_editor_here()
	check(game.mode=="play","Test from here starts play")
	check(game.ssrg_playable_run and game.ssrg_forced_run,"It is the same SSRG run as real gameplay")
	check(is_equal_approx(game.hit_good_window(),preload("res://scripts/ssrg_input_rules.gd").good_window()),"It judges with the SSRG timing windows")
	check(game.ssrg_lane_count==13,"It uses the 13-lane SSRG highway")
	game.document.notes=original
	print("Editor test matches play: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
