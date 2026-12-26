extends SceneTree
## SKD run-flow batch (docs/ssrg-vs-skd-gameplay-differences.md flow-2, flow-3, flow-4, flow-5, flow-6, flow-9,
## flow-10, flow-11, flow-13 and flow-14). Imported SSRG songs follow SKD; SYNK's own charts on SSRG rules
## ("forced" runs) keep SYNK's pause card, countdown label, finish overlay, loading card and touch reset.
const Flow=preload("res://scripts/ssrg_skd_flow.gd")
const Intro=preload("res://scripts/stage_intro.gd")
var failures=0
var game

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func freeze(node:Node) -> void:
	node.set_process(false);node.set_physics_process(false)
	for child in node.get_children():freeze(child)

func use_run(forced:bool) -> void:
	game.ssrg_playable_run=true;game.ssrg_forced_run=forced;game.ssrg_lane_count=13;game.highway_style="ssrg"

func flow() -> void:game.skd_flow._process(0.0)

func chart() -> Array:
	var tap=SynkChart.note(6,4);var hold=SynkChart.note(7,6,"hold");hold.duration=3.0
	return [tap,hold]

# A run already going: no intro, notes built, clock at 2 s.
func start_run(forced:bool) -> void:
	game.stage_intro_enabled=false;use_run(forced)
	game.start_game(chart(),false);game.countdown=0;game.gameplay_start_lead=0;game.start_go_pending=false
	while game.field.world.prebuilding:game.field.world.step_prebuild()
	use_run(forced);game.song_time=2.0

func _initialize() -> void:run.call_deferred()

func run() -> void:
	root.size=Vector2i(1440,640)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	freeze(game)
	game.ssrg_health_disabled=false
	var flow_layer=game.skd_flow
	check(flow_layer!=null and flow_layer.layer>game.pause_layer.layer,"The SKD flow layer sits above the shared pause overlay")

	# flow-5: pause_continue.anim, sampled.
	var p=Flow.digit_pose(3,0.0);check(is_equal_approx(p[0],3.0) and is_zero_approx(p[1]),"Digit 3 enters at 3x, transparent")
	p=Flow.digit_pose(3,1.0/6.0);check(is_equal_approx(p[0],1.0) and is_equal_approx(p[1],1.0),"Digit 3 lands at 1x, opaque, by 0.167 s")
	p=Flow.digit_pose(3,5.0/12.0);check(is_equal_approx(p[1],1.0) and is_equal_approx(p[0],.975),"Digit 3 settles linearly toward 0.95")
	p=Flow.digit_pose(3,2.0/3.0);check(is_zero_approx(p[1]) and is_equal_approx(p[0],.95),"Digit 3 is gone at 0.667 s, at 0.95")
	p=Flow.digit_pose(2,1.0);check(is_equal_approx(p[0],3.0) and is_zero_approx(p[1]),"Digit 2 starts at 1 s")
	p=Flow.digit_pose(1,2.0+1.0/6.0);check(is_equal_approx(p[1],1.0),"Digit 1 is up at 2.167 s")
	p=Flow.digit_pose(1,1.5);check(is_zero_approx(p[1]),"Digit 1 is hidden before 2 s")
	var spin=Flow.ring_pose(1.0/12.0);check(is_equal_approx(spin[1],.5),"The ring fades in over 0.167 s")
	spin=Flow.ring_pose(2.5+1.0/12.0);check(is_equal_approx(spin[1],.5),"The ring fades out over 2.5-2.667 s")
	spin=Flow.ring_pose(1.0);check(is_equal_approx(spin[0],810.0),"The ring turns 810 degrees per second")
	spin=Flow.ring_pose(2.6666667);check(is_equal_approx(spin[0],2160.0),"The ring reaches 2160 degrees at 2.667 s")
	spin=Flow.ring_pose(2.9833333);check(is_equal_approx(spin[0],2160.0),"The ring holds still to its last key")
	check(is_equal_approx(Flow.RESUME_SECONDS,3.0),"OnClickResume waits 3.0 s")

	# flow-3/-4: pause backdrop and menu.
	start_run(false);check(game.ssrg_imported_run(),"Imported run")
	game.toggle_pause(false);flow()
	check(game.mode=="paused" and not game.modal.visible and not game.pause_layer.visible and not game.pause_backdrop.visible,"Imported: SYNK's opaque pause card and #101010 layer stay hidden")
	check(flow_layer.dim.visible and is_equal_approx(flow_layer.dim.color.a,.5176471) and is_zero_approx(flow_layer.dim.color.r),"Imported: paused_black dims the frozen stage (black, a .5176)")
	check(flow_layer.dim.mouse_filter==Control.MOUSE_FILTER_IGNORE,"Imported: the dim lets held fingers through")
	check(flow_layer.pause_card.visible and not flow_layer.lobby_card.visible and not flow_layer.gameover.visible,"Imported: the SSRG pause card shows")
	var retry:Button=flow_layer.buttons.pause_retry;var lobby:Button=flow_layer.buttons.pause_lobby;var resume:Button=flow_layer.buttons.pause_resume
	# The SSRG pause card (ssrg_pause_card.gd, test_ssrg_pause_card.gd): Resume, Restart, Song list, speed and skin.
	check(resume.position.x<retry.position.x and retry.position.x<lobby.position.x and resume.size.x>retry.size.x,"Imported: Resume is the wide one, then Restart and Song list")
	check(flow_layer.buttons.has("pause_speed_down") and flow_layer.buttons.has("pause_speed_up") and flow_layer.pause_speed.text=="%.1f" % game.ssrg_speed_setting(),"Imported: the speed row shows the song's speed")
	game.toggle_pause(false)
	start_run(true);check(not game.ssrg_imported_run(),"Forced run")
	game.toggle_pause(false);flow()
	check(game.modal.visible and game.pause_layer.visible and game.pause_backdrop.visible and game.modal_title.text=="Paused","Forced: SYNK's shared pause card")
	check(not flow_layer.dim.visible and not flow_layer.pause_card.visible,"Forced: no SKD popup")
	game.toggle_pause(false)

	# flow-14: touches and holds across pause.
	for forced in [false,true]:
		start_run(forced)
		var hold_entry:Dictionary={}
		for entry in game.live:
			if entry.note.kind=="hold":hold_entry=entry
		hold_entry.started=true;hold_entry.pointer=5
		game.pointers[5]={"start":Vector2(.5,.8),"position":Vector2(.5,.8),"world":Vector3.ZERO}
		game.ssrg_contact_ids[0]=5
		game.toggle_pause(false)
		if not forced:
			check(game.pointers.has(5) and hold_entry.pointer==5 and game.ssrg_contact_ids.has(0),"Imported: pause keeps the held finger and its hold")
			var press=InputEventScreenTouch.new();press.index=3;press.pressed=true;press.position=Vector2(700,500)
			game._unhandled_input(press)
			check(not game.ssrg_contact_ids.has(3) and game.pointers.size()==1,"Imported: a new touch during the pause is not a gameplay press")
			var lift=InputEventScreenTouch.new();lift.index=0;lift.pressed=false;lift.position=Vector2(700,500)
			game._unhandled_input(lift)
			check(game.pointers.has(5) and game.pointers[5].get("ssrg_ended",false),"Imported: a release during the pause is queued for the run")
			game.pointers[5].erase("ssrg_ended");game.ssrg_contact_ids[0]=5
		else:
			check(game.pointers.has(5) and hold_entry.pointer==5 and game.ssrg_contact_ids.has(0),"Forced: pause keeps the held finger and its hold, as in SSRG")
		game.toggle_pause(false)
		while game.field.world.prebuilding:game.field.world.step_prebuild()
		game.resume_countdown=.01;game.ssrg_resume_position=-1.0;game._process(.02)
		if forced:check(is_zero_approx(game.resume_grace),"Forced: no resume grace, as in SSRG (holds are kept)")
		else:check(is_zero_approx(game.resume_grace) and game.pointers.has(5),"Imported: no resume grace is needed; the hold is still owned")

	# flow-5: resume countdown visuals.
	start_run(false);game.toggle_pause(false);game.toggle_pause(false)
	check(game.mode=="play" and is_equal_approx(game.resume_countdown,3.0),"Imported: resume waits 3 s")
	game.resume_countdown=1.75;game._process(0.0);flow()
	check(flow_layer.countdown.visible and not game.countdown_label.visible,"Imported: SKD's 3-2-1 replaces the label")
	check(flow_layer.digits[1].visible and is_equal_approx(flow_layer.digits[1].modulate.a,1.0) and not flow_layer.digits[2].visible,"Imported: mid-digit 2 is up and 3 has gone")
	check(is_equal_approx(flow_layer.ring.modulate.a,1.0) and not is_zero_approx(flow_layer.ring.rotation),"Imported: the pause circle turns")
	game.resume_countdown=0.0;flow();check(not flow_layer.countdown.visible,"Imported: the countdown leaves with the resume")
	start_run(true);game.toggle_pause(false);game.toggle_pause(false)
	game.resume_countdown=1.75;game._process(0.0);flow()
	check(game.countdown_label.visible and not flow_layer.countdown.visible,"Forced: SYNK's countdown label stays")
	game.resume_countdown=0.0

	# flow-11: SONG LIST asks first, then goes back to the list of the game the song is from.
	start_run(false);game.ssrg_playables.return_game="skd"
	game.toggle_pause(false);flow()
	game.ssrg_screens._process(0.0)
	check(game.ssrg_screens.pause_icon.visible and game.ssrg_screens.pause_icon.disabled,"Imported: the pause button stays on screen, inert, under the pause dim")
	flow_layer.buttons.pause_lobby.pressed.emit();flow()
	check(game.mode=="paused" and flow_layer.lobby_card.visible and not flow_layer.pause_card.visible,"Imported: LOBBY opens the confirmation popup")
	flow_layer.buttons.lobby_cancel.pressed.emit();flow()
	check(flow_layer.pause_card.visible and not flow_layer.lobby_card.visible,"Imported: CANCEL returns to the pause popup")
	flow_layer.buttons.pause_lobby.pressed.emit();flow_layer.buttons.lobby_ok.pressed.emit();flow()
	check(game.mode=="menu" and not game.lobby.visible and game.ssrg_playables.visible and game.ssrg_playables.song_page.visible and not game.ssrg_playables.games_page.visible,"Imported: LEAVE goes to the song list, not the lobby")
	check(game.ssrg_playables.selected_game=="SKD","Imported: ... of the game it was picked in (%s)" % game.ssrg_playables.selected_game)
	start_run(false);game.ssrg_playables.return_game="";game.toggle_pause(false);flow()
	flow_layer.buttons.pause_lobby.pressed.emit();flow_layer.buttons.lobby_ok.pressed.emit();flow()
	check(game.ssrg_playables.song_page.visible and game.ssrg_playables.selected_game==preload("res://scripts/ssrg_game_catalog.gd").category(game.song),"Imported: ... or of the game the song is from, never the list of games (%s)" % game.ssrg_playables.selected_game)
	start_run(true);game.toggle_pause(false)
	game.ssrg_screens._process(0.0);check(not game.ssrg_screens.pause_icon.visible,"Forced: the pause button still hides while paused")
	game.pause_home.pressed.emit()
	check(game.mode=="menu" and not game.ssrg_playables.visible,"Forced: HOME still leaves straight to the menu")

	# flow-6: game over.
	start_run(false);game.ssrg_health_disabled=false;game.ssrg_game_over();flow()
	check(game.mode=="paused" and game.ssrg_failed and not game.modal.visible,"Imported: game over pauses without SYNK's card")
	check(flow_layer.gameover.visible and not flow_layer.pause_card.visible and not flow_layer.dim.visible,"Imported: the 'try again' popup shows")
	var bg:TextureRect=flow_layer.gameover.get_child(0)
	check(bg.size.is_equal_approx(Vector2(1514.6666,852)) and bg.texture.resource_path.ends_with("try_again_bg.png"),"Imported: try again_bg covers the screen")
	var g_retry:Button=flow_layer.buttons.gameover_retry;var g_lobby:Button=flow_layer.buttons.gameover_lobby;var g_music:Button=flow_layer.buttons.gameover_music_select
	check(g_retry.position.x<g_lobby.position.x and g_lobby.position.x<g_music.position.x,"Imported: RETRY, LOBBY, MUSIC SELECT")
	check(not game.ssrg_screens.pause_icon.visible,"Imported: no pause button after game over")
	g_music.pressed.emit()
	check(game.mode=="menu" and game.ssrg_playables.visible,"Imported: MUSIC SELECT returns to the SSRG song list")
	game.ssrg_playables.visible=false;game.ssrg_playables.close()
	start_run(false);game.ssrg_game_over();flow_layer.buttons.gameover_lobby.pressed.emit()
	check(game.mode=="menu" and not game.ssrg_playables.visible,"Imported: game-over LOBBY goes to the lobby")
	start_run(true);game.ssrg_game_over();flow()
	check(game.modal.visible and game.modal_title.text=="Failed" and not flow_layer.gameover.visible,"Forced: SYNK's Failed card stays")
	game.set_mode("menu")

	# flow-9/-10/-13: loading view, fades and DelayTime.
	game.stage_intro_enabled=true;use_run(false);game.skd_start_delay_override=1.5
	game.start_game(chart(),false)
	var intro=game.stage_intro
	check(intro.skd and is_equal_approx(intro.load_time,Intro.LOAD_TIME),"Imported: the run starts with the loading view")
	check(is_equal_approx(intro.enter_time(),.7+1.0+1.5),"Imported: 0.7 s fade out + 1.0 s fade in + the DelayTime")
	intro.elapsed=1.0;flow()
	check(flow_layer.loading.visible and not intro.card.visible and not intro.title.visible,"Imported: SKD's loading view replaces SYNK's card")
	var view=flow_layer.loading
	check(view.music_name.text==str(game.song.title) and view.difficulty.text=="Hard","Imported: music name and difficulty on the top bar")
	check(view.get("record")==null and view.find_children("*","Label",true,false).all(func(l):return not l.text.contains("RECORD")),"Imported: no My Record row (SKD's Middle is inactive)")
	check(view.top.color==Color.WHITE and view.gauge_bar.color.is_equal_approx(Color(0.043137256,0.94509804,0.8509804)),"Imported: white top bar, cyan LoadingGauge")
	check(is_zero_approx(intro.entrance()) and not intro.stage_visible(),"Imported: the HUD waits under the loading view")
	intro.elapsed=intro.load_time+.35
	check(is_equal_approx(intro.skd_black_alpha(),.5) and intro.skd_loading_visible(),"Imported: the loading view fades to black over 0.7 s")
	intro.elapsed=intro.load_time+.7+.5;flow()
	check(not flow_layer.loading.visible and is_equal_approx(intro.skd_black_alpha(),.5) and intro.stage_visible() and is_equal_approx(intro.entrance(),1.0),"Imported: GameReady fades the ready stage in over 1.0 s")
	check(is_equal_approx(flow_layer.black.color.a,.5),"Imported: the black fade is drawn")
	# A pause in the middle of the start fade (here at full black) must not hide the SKD pause popup.
	intro.elapsed=intro.load_time+.7;flow();check(flow_layer.black.color.a>.99,"Imported: the loading fade reaches full black")
	game.toggle_pause(false);flow()
	check(game.mode=="paused" and flow_layer.pause_card.visible and not flow_layer.black.visible,"Imported: pausing during the start fade drops the black over the pause popup")
	game.toggle_pause(false);flow()
	check(game.mode=="play" and flow_layer.black.visible and flow_layer.black.color.a>.99,"Imported: resuming brings the start fade back")
	intro.elapsed=intro.load_time+.7+.5
	intro.elapsed=intro.load_time+1.7+1.4
	check(intro.running() and is_zero_approx(intro.skd_black_alpha()),"Imported: DelayTime holds the start")
	intro.elapsed=intro.load_time+1.7+1.5
	check(not intro.running(),"Imported: the run starts after DelayTime")
	check(is_equal_approx(intro.reveal_part(0,.28),1.0),"Imported: no four-pass stage assembly")
	game.skd_start_delay_override=-1.0
	var delays_ok=true
	for i in 20:
		intro.begin(null,Color.WHITE,"x","",false)
		delays_ok=delays_ok and intro.skd_delay>=.001 and intro.skd_delay<=2.999
	check(delays_ok,"Imported: DelayTime is Random.Range(1, 3000) ms")
	# flow-13: retry from pause loads again.
	game.set_mode("play");intro.skip();game.toggle_pause(false);game.restart_from_pause()
	check(game.mode=="play" and intro.running() and is_equal_approx(intro.load_time,Intro.LOAD_TIME) and intro.skd,"Imported: retry goes through the loading view")
	game.set_mode("menu")
	use_run(true);game.start_game(chart(),false)
	check(not intro.skd and is_equal_approx(intro.enter_time(),Intro.ENTER_TIME),"Forced: SYNK's loading card and entrance")
	flow();check(not flow_layer.loading.visible and (not flow_layer.black.visible or is_zero_approx(flow_layer.black.color.a)),"Forced: no SKD loading view or fades")
	game.set_mode("play");use_run(true);intro.skip();game.toggle_pause(false);game.restart_from_pause()
	check(is_zero_approx(intro.load_time),"Forced: retry still replays only the entrance")
	game.set_mode("menu");game.stage_intro_enabled=false

	# flow-2: song completion.
	start_run(false)
	var hud=game.ssrg_presentation.skd_hud;hud.rave_shown=true;hud.level=3
	var info={"final_rave_delay":3.0,"title":"Fixture","score":1234,"accuracy":99.0,"max_combo":2,"counts":{"PERFECT":2,"GREAT":0,"GOOD":0,"MISS":0}}
	game.begin_finish(info)
	check(game.finishing and not game.finish_overlay.running and not game.finish_overlay.visible,"Imported: no combo count-up or banner overlay")
	check(hud.rave_ended and not hud.rave_shown and is_zero_approx(hud.rave_disappear_age),"Imported: HideTopRaveBonus plays the readout's disappear")
	hud.advance_rave(.1,0,0);check(not hud.rave_shown,"Imported: the rave readout stays down")
	game.advance_finish(2.9);flow()
	check(game.mode=="play" and (not flow_layer.black.visible or is_zero_approx(flow_layer.black.color.a)),"Imported: the stage stays during the 3 s rave wait")
	check(is_equal_approx(game.field.modulate.a,1.0),"Imported: no field fade")
	game.advance_finish(.35);flow()
	check(game.mode=="play" and absf(flow_layer.black.color.a-.5)<.01,"Imported: OnClose fades to black over 0.5 s")
	game.advance_finish(.3)
	check(game.mode=="results" and game.ssrg_screens.result_info.get("ssrg",false),"Imported: the result follows the fade")
	# ResultScene.OnOpen calls Fade.Close() with no duration: the result is there at once, no black lift.
	flow();check(not flow_layer.black.visible or is_zero_approx(flow_layer.black.color.a),"Imported: the result opens at once")
	game.set_mode("menu")
	start_run(true)
	game.begin_finish({"final_rave_delay":0.0,"counts":{}})
	check(game.finish_overlay.running,"Forced: SYNK's finish overlay still runs")
	game.advance_finish(.2);check(game.field.modulate.a<1.0,"Forced: the field still fades")
	game.finish_overlay.stop();game.finishing=false;game.set_mode("menu")

	game.queue_free();await process_frame
	print("SSRG SKD flow batch failures: ",failures);quit(failures)
