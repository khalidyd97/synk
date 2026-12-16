extends SceneTree
## SKD's result screen for imported SSRG songs (scripts/ssrg_skd_result.gd): the star rule and sprites, the
## ResultScene sequence and its sounds, the button lock, skip, Back, what is removed and what is kept, and the
## song list's saved stars. SYNK's own charts on SSRG rules ("forced" runs) keep SYNK's results screen.
const SkdResult=preload("res://scripts/ssrg_skd_result.gd")
const SkdAudio=preload("res://scripts/ssrg_skd_audio.gd")
var failures=0
var game
var audio
var screen

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func freeze(node:Node) -> void:
	node.set_process(false);node.set_physics_process(false)
	for child in node.get_children():freeze(child)

func use_run(forced:bool) -> void:
	game.ssrg_playable_run=true;game.ssrg_forced_run=forced;game.ssrg_lane_count=13;game.highway_style="ssrg"

func chart() -> Array:
	var tap=SynkChart.note(6,4);var hold=SynkChart.note(7,6,"hold");hold.duration=3.0
	return [tap,hold]

func start_run(forced:bool) -> void:
	game.stage_intro_enabled=false;use_run(forced)
	game.start_game(chart(),false);game.countdown=0;game.gameplay_start_lead=0;game.start_go_pending=false
	while game.field.world.prebuilding:game.field.world.step_prebuild()
	use_run(forced);game.song_time=2.0

func counts(sp:int,p:int,g:int,m:int) -> Dictionary:return {"PERFECT":sp,"GREAT":p,"GOOD":g,"MISS":m}
func info(c:Dictionary,lanes:int=13) -> Dictionary:
	return {"ssrg":true,"ssrg_lane_count":lanes,"ssrg_style":"gold","title":"Fixture","rank":"S","score":1234567,"accuracy":98.5,"max_combo":33,
		"counts":c,"rave_bonus":4567,"new_best":true,"cover":game.cover_texture_for_id("eclipse")}
func clips() -> Array:return audio.played.duplicate()
func node(name:String) -> Node:return screen.find_child(name,true,false)
func run_to(time:float) -> void:
	var step=1.0/60.0
	while screen.t+step<time-.00001 and not screen.complete:screen.advance(step)
	if screen.t<time and not screen.complete:screen.advance(time-screen.t)
func shown_counts() -> Array:return screen.note_numbers.map(func(n):return n.value)

func _initialize() -> void:run.call_deferred()

func run() -> void:
	root.size=Vector2i(1600,720)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	freeze(game)
	# SKD's ResultScene is the game-art look (the settings' "SYNK look" off).
	game.prefs.set_value("ssrg","list_look","game")
	audio=SkdAudio.find(game);screen=game.ssrg_screens.skd_result
	check(screen!=null and audio!=null,"The SKD result screen and audio node exist")

	# --- Star rule: WriteResultData 0x1436E28-0x1436EA8 (float ratio Miss/NoteCount*100; 3 >= 0, 2 <= 5, 1 <= 100).
	check(SkdResult.star_count(counts(100,0,0,0))==3,"No miss: 3 stars")
	check(SkdResult.star_count(counts(50,30,20,0))==3,"No miss with PERFECT/GOOD: still 3 stars (only MISS counts)")
	check(SkdResult.star_count(counts(19,0,0,1))==2,"Exactly 5% misses (1/20): 2 stars")
	check(SkdResult.star_count(counts(95,0,0,5))==2 and SkdResult.star_count(counts(57,0,0,3))==2,"Exactly 5% (5/100, 3/60): 2 stars")
	check(SkdResult.star_count(counts(18,0,0,1))==1,"Just above 5% (1/19 = 5.26%): 1 star")
	check(SkdResult.star_count(counts(1899,0,0,101))==1,"101/2000 = 5.05%: 1 star")
	check(SkdResult.star_count(counts(0,0,0,10))==1,"Every note missed (100%): 1 star")
	var exact_fives=0
	for notes in range(20,4001,20):
		if SkdResult.star_count(counts(notes-notes/20,0,0,notes/20))==2:exact_fives+=1
	check(exact_fives==200,"Every exact 5% ratio up to 4000 notes stays at 2 stars in float arithmetic")
	check(is_equal_approx(SkdResult.miss_percent(counts(18,0,0,2)),10.0),"The miss percentage is misses over every judged note")
	check(SkdResult.all_super_perfect(counts(40,0,0,0)) and not SkdResult.all_super_perfect(counts(39,1,0,0)) and not SkdResult.all_super_perfect(counts(39,0,1,0)) and not SkdResult.all_super_perfect(counts(39,0,0,1)),"All SUPER PERFECT only when every judgement is SUPER PERFECT")
	check(SkdResult.star_sprite(4,false)=="star_0" and SkdResult.star_sprite(7,false)=="star_1" and SkdResult.star_sprite(13,false)=="star_2" and SkdResult.star_sprite(7,true)=="star_3","Star sprite: Easy bronze, Normal silver, Hard gold; rainbow on all SUPER PERFECT")
	check(SkdResult.format(1234567)=="1,234,567" and SkdResult.format(999)=="999" and SkdResult.format(1000)=="1,000","Numbers get SKD's commas")

	# --- Gating: a forced SYNK run keeps SYNK's results screen; an imported run opens SKD's at once.
	start_run(true)
	game.begin_finish({"final_rave_delay":0.0,"title":"Forced","score":1000,"counts":counts(2,0,0,0)})
	game.advance_finish(10.0)
	check(game.mode=="results" and game.results_screen.visible and not game.ssrg_screens.result_root.visible and not screen.visible,"Forced SYNK run: SYNK's results screen, no SKD result")
	game.finish_overlay.stop();game.finishing=false;game.set_mode("menu");game.ssrg_screens._process(0)
	start_run(false)
	audio.played.clear()
	game.begin_finish({"final_rave_delay":0.0,"title":"Fixture","score":1234567,"accuracy":98.5,"max_combo":33,"rank":"S","counts":counts(30,2,1,0)})
	game.advance_finish(.6)
	game.skd_flow._process(0.0);game.ssrg_screens._process(0.0)
	check(game.mode=="results" and screen.visible and not game.results_screen.visible,"Imported run: SKD's result screen")
	check(not game.skd_flow.black.visible or is_zero_approx(game.skd_flow.black.color.a),"Imported run: no black lift, the result opens at once")
	check(is_equal_approx(game.ssrg_screens.result_root.modulate.a,1.0),"Imported run: no 0.18 s root fade")
	check(clips().slice(0,2)==["bgm_result","resultcheer"],"Open: bgm_result, then resultcheer as the stars start")
	game.set_mode("menu");game.ssrg_screens._process(0);screen._process(0)
	check(not screen.visible,"Leaving results closes the SKD screen")

	# --- A clear with no misses, Hard (13 keys): the sequence.
	game.set_mode("results");audio.played.clear()
	game.ssrg_screens.show_results(info(counts(30,2,1,0)))
	check(screen.stars==3 and screen.star_name=="star_2" and not screen.prism,"No misses on Hard: 3 gold stars")
	check(clips()==["bgm_result","resultcheer"],"Open plays bgm_result and resultcheer only")
	check(screen.buttons.size()==3 and screen.buttons.values().all(func(b):return b.disabled),"Buttons are locked at open")
	check(screen.skip_button.visible and screen.skip_button.mouse_filter==Control.MOUSE_FILTER_STOP,"The full-screen skip button covers the screen")
	check(shown_counts()==[0,0,0,0] and not screen.total_label.visible and not screen.stage.visible,"ShowFirstState: counts 0, total and CLEARED hidden")
	check(screen.star_nodes.all(func(s):return not s.visible),"No star before its clip key")
	check(is_equal_approx(screen.t_note,2.05) and is_equal_approx(screen.t_score,6.05) and is_equal_approx(screen.t_stage,9.05) and is_equal_approx(screen.t_done,9.05+0.9166667),"3 stars: notes at 2.05 s, total at 6.05 s, CLEARED at 9.05 s, unlock at 9.97 s")
	run_to(.34);check(clips().count("cardreceive")==0,"No star sound before the first event")
	run_to(.36);check(clips().count("cardreceive")==1 and screen.star_nodes[0].visible and screen.star_nodes[0].modulate.a>screen.star_nodes[1].modulate.a and not screen.star_nodes[2].visible,"First star (rightmost) and cardreceive at 0.35 s")
	check(screen.star_nodes[0].position.x>screen.star_nodes[1].position.x and screen.star_nodes[1].position.x>screen.star_nodes[2].position.x,"Stars fill right to left")
	run_to(.62);check(clips().count("cardreceive")==2,"Second star sound at 0.617 s")
	run_to(.89);check(clips().count("cardreceive")==3,"Third star sound at 0.883 s")
	run_to(2.0);check(shown_counts()==[0,0,0,0] and not clips().has("resultscore2s"),"Counts wait for the star clip")
	run_to(2.05);check(screen.star_nodes.all(func(s):return s.visible and is_equal_approx(s.scale.x,1.0) and is_equal_approx(s.modulate.a,1.0)),"Stars settle at 1x, opaque, as the clip ends")
	run_to(2.06);check(clips().count("resultscore2s")==1,"resultscore2s as the counts start")
	run_to(2.05+1.5);check(shown_counts()==[15,2,1,0],"Counts climb at one rate (max/3 per second): the smaller rows finish first")
	check(screen.buttons.values().all(func(b):return b.disabled),"Still locked while counting")
	screen.press(game.ssrg_screens.leave_to_lobby);check(game.mode=="results","A press while locked does nothing")
	check(game.ssrg_screens.handles_back(),"Back belongs to the result screen");game.ssrg_screens.back()
	check(game.mode=="results" and screen.visible,"Back is ignored while locked")
	run_to(5.06);check(shown_counts()==[30,2,1,0],"The largest count finishes at 3.0 s")
	run_to(6.0);check(not screen.total_label.visible and clips().count("resultcheer")==1,"The 1 s wait")
	run_to(6.05);check(screen.total_label.visible and screen.total_label.text=="0" and clips().count("resultcheer")==2 and clips().count("resultscore2s")==2,"Total shows with resultcheer and resultscore2s")
	run_to(6.05+1.5);check(screen.total_label.text==SkdResult.format(int(1234567*.5)),"Total counts up linearly over 3 s")
	check(node("KeepRank").visible and node("KeepRank").text=="S" and node("KeepAccuracy").text=="98.5%" and node("KeepCombo").text=="33","Kept: rank, accuracy and max combo appear with the total")
	run_to(9.04);check(not screen.stage.visible and not clips().has("excellent"),"CLEARED waits for the total")
	run_to(9.06);check(screen.stage.visible and clips().count("excellent")==1 and screen.stage.scale.x>3.0 and screen.stage.modulate.a==0.0,"CLEARED starts at 4x, transparent, with excellent")
	run_to(9.05+.3667);check(absf(screen.stage.scale.x-.95)<.01 and absf(screen.stage.modulate.a-1.0)<.01,"CLEARED lands at 0.95, opaque, at 0.367 s")
	check(screen.buttons.values().all(func(b):return b.disabled) and screen.skip_button.visible,"Locked until the stamp ends")
	run_to(9.97)
	check(screen.complete and screen.buttons.values().all(func(b):return not b.disabled) and not screen.skip_button.visible,"Unlocked after CLEARED")
	check(is_equal_approx(screen.stage.scale.x,1.0) and screen.total_label.text=="1,234,567","End state: CLEARED at 1x, the full total")
	check(clips()==["bgm_result","resultcheer","cardreceive","cardreceive","cardreceive","resultscore2s","resultcheer","resultscore2s","excellent"],"Every sound in order")
	# Removed for imported runs: SYNK's badges and the rave bonus tag.
	check(not game.ssrg_screens.result_content.visible and not game.ssrg_screens.result_backdrop.visible,"SYNK's panels (FULL COMBO, NEW BEST, BONUS) are hidden")
	var texts:Array=[]
	for label in screen.find_children("*","Label",true,false):if label.is_visible_in_tree():texts.append(label.text.to_upper())
	check(not texts.any(func(x):return x.contains("BONUS") or x.contains("FULL COMBO") or x.contains("PERFECT") or x.contains("NEW BEST")),"No badge or bonus text")
	check(texts.has("NO MISSION") and texts.has("TOTAL SCORE") and texts.has("RETRY") and texts.has("LOBBY") and texts.has("MUSIC SELECT"),"No Mission, Total Score and the three buttons")
	check(not node("Context").visible,"No 'score not saved' note on a normal run")
	# Back once unlocked: Music Select.
	game.ssrg_screens.back()
	check(game.mode=="menu" and game.ssrg_playables.visible,"Back goes to Music Select once unlocked")
	game.ssrg_playables.close();game.ssrg_screens._process(0);screen._process(0)

	# Escape and the Android Back notification follow the same rule.
	game.set_mode("results");game.ssrg_screens.show_results(info(counts(30,2,1,0)))
	var escape=InputEventKey.new();escape.keycode=KEY_ESCAPE;escape.pressed=true
	game._unhandled_input(escape);check(game.mode=="results","Escape is ignored while locked")
	screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST);check(game.mode=="results","Android Back is ignored while locked")
	check(not game.get_tree().is_quit_on_go_back(),"Android Back does not quit the app on the result screen")
	run_to(20.0);screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(game.mode=="menu","Android Back goes to Music Select once unlocked")
	game.ssrg_playables.close();game.ssrg_screens._process(0);screen._process(0)
	check(game.get_tree().is_quit_on_go_back(),"Leaving the result screen gives Back back to the app")

	# --- Skip: a tap jumps to the end state and stops the effects.
	game.set_mode("results");game.ssrg_screens.show_results(info(counts(30,2,1,0)))
	run_to(.5);audio.played.clear();var stops=audio.stops
	screen.skip_button.pressed.emit()
	check(screen.complete and is_equal_approx(screen.t,screen.t_done),"Skip jumps to the end")
	check(audio.stops==stops+1,"Skip stops the sound effects (SoundFx.StopAll)")
	check(shown_counts()==[30,2,1,0] and screen.total_label.text=="1,234,567" and screen.stage.visible and is_equal_approx(screen.stage.scale.x,1.0),"Skip shows the final counts, total and CLEARED")
	check(screen.star_nodes.all(func(s):return s.visible and is_equal_approx(s.scale.x,1.0)),"Skip shows the stars")
	check(screen.buttons.values().all(func(b):return not b.disabled) and not screen.skip_button.visible,"Skip unlocks the buttons")
	screen.advance(5.0);check(clips().is_empty(),"No sound after a skip")
	audio.played.clear();screen.buttons.Lobby.pressed.emit()
	check(game.mode=="menu" and clips()==["select"],"Lobby plays SELECT and leaves")
	game.ssrg_screens._process(0);screen._process(0)

	# --- All SUPER PERFECT: three rainbow stars, the sparkle and rainbow_star once.
	game.set_mode("results");game.ssrg_screens.show_results(info(counts(40,0,0,0),4));audio.played.clear()
	check(screen.stars==3 and screen.prism and screen.star_name=="star_3","All SUPER PERFECT: three rainbow stars")
	check(screen.star_nodes.all(func(s):return s.texture==screen.tex("star_3")),"Every star uses star_3")
	run_to(2.0)
	check(clips().count("rainbow_star")==1 and clips().count("cardreceive")==0,"rainbow_star plays once, no cardreceive")
	check(screen.prism_fx.visible,"The +AllPerfectLight sparkle shows")
	game.set_mode("menu");game.ssrg_screens._process(0);screen._process(0)

	# --- Misses: 5% gives 2 stars (Normal silver), above 5% gives 1.
	game.set_mode("results");game.ssrg_screens.show_results(info(counts(80,10,5,5),7))
	check(screen.stars==2 and screen.star_name=="star_1" and not screen.prism and not screen.prism_fx.visible,"5% misses on Normal: 2 silver stars, no sparkle")
	check(is_equal_approx(screen.t_note,2.1666667),"2 stars: result_star_1 lasts 2.167 s")
	run_to(20.0);check(screen.star_nodes[0].visible and screen.star_nodes[1].visible and not screen.star_nodes[2].visible,"Two stars from the right; the third stays empty")
	game.set_mode("menu");game.ssrg_screens._process(0);screen._process(0)
	game.set_mode("results");game.ssrg_screens.show_results(info(counts(80,10,4,6),4));audio.played.clear()
	check(screen.stars==1 and screen.star_name=="star_0" and is_equal_approx(screen.t_note,1.6666666),"6% misses on Easy: 1 bronze star, result_star_0")
	run_to(1.0);check(clips().count("cardreceive")==1,"One star sound at 0.483 s")
	game.set_mode("menu");game.ssrg_screens._process(0);screen._process(0)
	# Auto play keeps a small 'score not saved' note.
	var auto=info(counts(30,0,0,0));auto.auto_play=true
	game.set_mode("results");game.ssrg_screens.show_results(auto)
	check(node("Context").visible and node("Context").text.contains("NOT SAVED"),"Auto play keeps a small 'score not saved' note")
	game.set_mode("menu");game.ssrg_screens._process(0);screen._process(0)

	# --- A failed run never reaches the result screen (SKD's game-over popup instead) and saves nothing.
	var list=game.ssrg_playables
	if game.prefs.has_section_key("ssrg_best_v2","skd_result_fixture|lv13"):game.prefs.erase_section_key("ssrg_best_v2","skd_result_fixture|lv13")
	start_run(false);list.running={"id":"skd_result_fixture","variant":"lv13","auto":false}
	game.ssrg_game_over()
	check(game.mode=="paused" and game.ssrg_failed and not screen.visible and not game.ssrg_screens.result_root.visible,"Failed run: no result screen")
	list._process(0.0)
	check(list.best("skd_result_fixture","lv13").is_empty(),"Failed run: no record or stars saved")
	game.ssrg_failed=false;game.set_mode("menu");list.running={}

	# --- The song list keeps the best SKD stars and the rainbow flag per song and difficulty.
	var record=func(sp:int,p:int,g:int,m:int,score:int) -> Dictionary:
		list.running={"id":"skd_result_fixture","variant":"lv13","auto":false}
		game.judgment_counts=counts(sp,p,g,m);game.score=score;game.max_combo=sp
		list.record_result()
		return list.best("skd_result_fixture","lv13")
	var best=record.call(90,5,0,5,500000)
	check(int(best.stars)==2 and not bool(best.prism) and int(best.score)==500000,"A 5% clear saves 2 stars")
	best=record.call(90,4,0,6,400000)
	check(int(best.stars)==2 and int(best.score)==500000,"A worse run keeps the best stars and score")
	best=record.call(100,0,0,0,900000)
	check(int(best.stars)==3 and bool(best.prism) and int(best.score)==900000,"An all-SUPER-PERFECT clear saves 3 rainbow stars")
	best=record.call(99,1,0,0,950000)
	check(int(best.stars)==3 and bool(best.prism) and int(best.score)==950000,"A higher score without the rainbow keeps the rainbow flag")
	game.prefs.set_value("ssrg_best_v2","skd_result_fixture|lv13",{"score":1,"rank":"SS","combo":1,"accuracy":99.0})
	best=record.call(80,10,4,6,2)
	check(int(best.stars)==1,"An old record without stars takes the new run's real stars")
	game.prefs.erase_section_key("ssrg_best_v2","skd_result_fixture|lv13")
	list.running={}

	game.queue_free();await process_frame
	print("SSRG SKD result failures: ",failures);quit(failures)
