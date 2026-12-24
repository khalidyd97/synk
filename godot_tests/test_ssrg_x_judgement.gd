extends SceneTree
# The optional X JUDGE rule for imported SSRG songs (SKD's unused CheckJudgementByPosition).
var failures=0
func check(ok: bool,label: String) -> void:
	if not ok: failures+=1; push_error(label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var game=load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	var saved=game.prefs.get_value("ssrg","x_judgement",false)
	var lane=6.0*float(SynkChart.MAX_LANE)/12.0  # channel 6, centre x 0
	var entry={"note":{"lane":lane,"kind":"tap","time":1.0},"pointer":1}
	game.ssrg_playable_run=true; game.ssrg_forced_run=false; game.auto_play=false
	game.pointers={1:{"ssrg_ui":Vector2(40.0,-200.0)}}
	game.prefs.set_value("ssrg","x_judgement",false)
	check(game.ssrg_x_judged_grade(entry,"PERFECT")=="PERFECT","Off by default: an off-centre S.PERFECT stays S.PERFECT")
	game.prefs.set_value("ssrg","x_judgement",true)
	check(game.ssrg_x_judged_grade(entry,"PERFECT")=="GREAT","On: S.PERFECT 40 units off the lane centre becomes PERFECT")
	game.pointers[1].ssrg_ui=Vector2(31.7,-200.0)
	check(game.ssrg_x_judged_grade(entry,"PERFECT")=="PERFECT","On: within 31.8 units stays S.PERFECT")
	game.pointers[1].ssrg_ui=Vector2(-31.85,-200.0)
	check(game.ssrg_x_judged_grade(entry,"PERFECT")=="GREAT","On: just past 31.8 units on the left is out")
	var side={"note":{"lane":0.0,"kind":"tap","time":1.0},"pointer":1}
	game.pointers[1].ssrg_ui=Vector2(-376.28+20.0,-200.0)
	check(game.ssrg_x_judged_grade(side,"PERFECT")=="PERFECT","Measured from each lane's own centre (lane 0 at -376.28)")
	game.pointers[1].ssrg_ui=Vector2(60.0,-200.0)
	check(game.ssrg_x_judged_grade(entry,"GREAT")=="GREAT" and game.ssrg_x_judged_grade(entry,"GOOD")=="GOOD","Only S.PERFECT is affected")
	game.ssrg_forced_run=true
	var synk_saved=game.prefs.get_value(game.SYNK_RULES,"x_judgement",false)
	game.prefs.set_value(game.SYNK_RULES,"x_judgement",false)
	check(game.ssrg_x_judged_grade(entry,"PERFECT")=="PERFECT","SYNK's own charts ignore SSRG's switch")
	game.prefs.set_value(game.SYNK_RULES,"x_judgement",true)
	check(game.ssrg_x_judged_grade(entry,"PERFECT")=="GREAT","SYNK's own charts follow the same rule with their own switch")
	game.prefs.set_value(game.SYNK_RULES,"x_judgement",synk_saved)
	game.ssrg_forced_run=false; game.auto_play=true
	check(game.ssrg_x_judged_grade(entry,"PERFECT")=="PERFECT","AUTO play is not affected")
	game.auto_play=false; game.pointers={}
	check(game.ssrg_x_judged_grade(entry,"PERFECT")=="PERFECT","No touch on record: the grade is kept")
	game.prefs.set_value("ssrg","x_judgement",saved)
	game.queue_free(); await process_frame
	if failures==0: print("SSRG x judgement: PASS")
	quit(failures)
