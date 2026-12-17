extends SceneTree
## Loop skin (main.gd step_skin_loop): every song starts on SBTS and moves to the next skin (SBTS, PLEDIS, Old,
## Current, round again) every LOOP_SECONDS of song time behind a short dim; the stage, notes and HUD follow. The
## HUD's sprites change a few a frame with their originals kept from the song's start, so a change reads nothing
## back from the GPU; the worst frame of a change is measured. user://preferences.cfg is restored at the end.
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size=Vector2i(1280,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	var notes=[]
	for i in 200:notes.append(SynkChart.note(2.0+i*.4,[0,4,8,12][i%4]))
	game.ssrg_playable_run=true;game.ssrg_lane_count=13;game.highway_style="ssrg"
	game.change_ssrg_look("loop")
	check(game.ssrg_look_setting()=="loop" and game.SSRG_LOOK_NAMES["loop"]=="Loop","Loop is a skin setting")
	game.prefs.set_value("highway","ssrg_look","shuffle")
	check(game.ssrg_look_setting()=="loop","A saved Shuffle reads as Loop")
	game.change_ssrg_look("loop")
	game.start_game(notes,true)
	while game.field.world.prebuilding:game.field.world.step_prebuild()
	game.mode="play";game.countdown=0;game.start_go_pending=false
	check(game.loop_active() and game.ssrg_look()=="sbts" and game.ssrg_skin()=="sbts","Every song starts on SBTS")
	check(SsrgGameArt.prepared.has("sbts") and SsrgGameArt.prepared.has("pledis") and SsrgGameArt.prepared.has("smtown"),"SBTS, PLEDIS and SMTOWN HUD art is made ready as the song loads")
	var cached=SsrgGameArt.under_cache.size()
	check(cached>=SsrgGameArt.prepared.pledis.size(),"What their sprites cover is kept from the song's start")
	for i in 5:await process_frame
	# Round the loop: SBTS -> PLEDIS -> SMTOWN -> Current -> SBTS.
	var order=["sbts"]
	var worst=0;var spread=0
	game.loop_next=-1.0;game.song_time=1.0;game.step_skin_loop()
	check(is_equal_approx(game.loop_next,1.0+game.LOOP_SECONDS),"The first change is due LOOP_SECONDS in")
	for change in 4:
		game.song_time=game.loop_next-.1;game.step_skin_loop()
		check(game.ssrg_look()==order[-1],"Nothing changes before it is due")
		game.song_time=game.loop_next+.01;game.step_skin_loop()
		var frames=0
		for i in 45:
			var started=Time.get_ticks_usec()
			await process_frame
			worst=maxi(worst,Time.get_ticks_usec()-started)
			if SsrgGameArt.swapping():frames+=1
		spread=maxi(spread,frames)
		# The dim runs on real time (headless frames are quicker): wait for it to clear.
		if game.loop_tween and game.loop_tween.is_running():await game.loop_tween.finished
		order.append(game.ssrg_look())
		check(game.ssrg_skin()==game.ssrg_look(),"The stage and notes follow (%s)" % game.ssrg_look())
		check(not SsrgGameArt.swapping() and SsrgGameArt.skin==game.hud_skin(),"The HUD's sprites finish changing (%s)" % game.ssrg_look())
	check(order==["sbts","pledis","smtown","","sbts"],"Every skin in turn, round again: %s" % str(order))
	check(spread>=2,"A change of sprites is spread over a few frames (%d)" % spread)
	check(SsrgGameArt.under_cache.size()==cached,"No change reads sprites back from the GPU")
	check(game.loop_veil!=null and is_zero_approx(game.loop_veil.color.a),"The dim clears after each change")
	print("worst frame during a change: %.1f ms" % (worst/1000.0))
	check(worst<40000,"No frame of a change takes more than a couple of frames (%.1f ms)" % (worst/1000.0))
	# Paused and fixed skins: no changes.
	var at=game.ssrg_look()
	game.mode="paused";game.song_time=game.loop_next+5.0;game.step_skin_loop()
	check(game.ssrg_look()==at,"No change while paused")
	game.mode="play"
	game.change_ssrg_look("pledis");game.song_time=game.loop_next+30.0;game.step_skin_loop()
	check(game.ssrg_look()=="pledis" and not game.loop_active() and game.skin_swap_budget()==-1,"A fixed skin never loops and changes its sprites at once")
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("skin loop: ","PASS" if failures==0 else "FAIL %d" % failures)
	quit(1 if failures>0 else 0)
