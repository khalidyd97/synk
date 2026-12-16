extends SceneTree
## Shuffle skin (main.gd step_skin_shuffle): each song starts on a random skin, and every SHUFFLE_SECONDS of song
## time it changes to a different one behind a short dim; the stage, notes and HUD follow. Also how long one
## switch takes on the CPU. user://preferences.cfg is restored at the end.
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	var notes=[]
	for i in 200:notes.append(SynkChart.note(2.0+i*.4,[0,4,8,12][i%4]))
	game.ssrg_playable_run=true;game.ssrg_lane_count=13;game.highway_style="ssrg"
	game.change_ssrg_look("shuffle")
	check(game.ssrg_look_setting()=="shuffle" and game.SSRG_LOOK_NAMES["shuffle"]=="Shuffle","Shuffle is a skin setting")
	check(game.ssrg_look() in game.SHUFFLE_LOOKS,"Shuffle wears one of the four skins")
	# A new song starts on a random skin: over many starts, more than one skin comes up.
	var starts={}
	for i in 24:game.begin_skin_shuffle();starts[game.ssrg_look()]=true
	check(starts.size()>=2,"Songs start on different skins (%d seen)" % starts.size())
	game.start_game(notes,true)
	while game.field.world.prebuilding:game.field.world.step_prebuild()
	game.mode="play";game.countdown=0;game.start_go_pending=false
	var first=game.ssrg_look()
	check(game.shuffle_active() and game.ssrg_skin()==first,"The run wears the picked skin")
	game.song_time=1.0;game.step_skin_shuffle()
	check(is_equal_approx(game.shuffle_next,1.0+game.SHUFFLE_SECONDS),"The first change is due SHUFFLE_SECONDS in")
	game.song_time=game.shuffle_next-.1;game.step_skin_shuffle()
	check(game.ssrg_look()==first and game.shuffle_veil==null,"Nothing changes before it is due")
	game.song_time=game.shuffle_next+.01;game.step_skin_shuffle()
	check(game.shuffle_veil!=null and game.shuffle_tween!=null and game.shuffle_tween.is_running(),"At the change a short dim starts")
	var seen_dim=0.0
	for i in 40:
		await process_frame
		seen_dim=maxf(seen_dim,game.shuffle_veil.color.a)
	var second=game.ssrg_look()
	check(second!=first and second in game.SHUFFLE_LOOKS,"It changes to a different skin (%s -> %s)" % [first,second])
	check(game.ssrg_skin()==second,"The stage and notes follow the new skin")
	check(seen_dim>.2 and seen_dim<=game.SHUFFLE_DIM+.001 and is_zero_approx(game.shuffle_veil.color.a),"The dim is light (%.2f at most) and clears" % seen_dim)
	check(game.shuffle_next>game.song_time,"The next change is scheduled")
	# Paused, results and other skins: no changes.
	var due=game.shuffle_next
	game.mode="paused";game.song_time=due+5.0;game.step_skin_shuffle()
	check(game.ssrg_look()==second,"No change while paused")
	game.mode="play"
	game.change_ssrg_look("pledis");game.song_time=due+30.0;game.step_skin_shuffle()
	check(game.ssrg_look()=="pledis" and not game.shuffle_active(),"A fixed skin never shuffles")
	# The cost of one switch (the refresh behind the dim).
	game.change_ssrg_look("shuffle")
	var worst=0
	for look in ["sbts","pledis","old","","sbts"]:
		var started=Time.get_ticks_usec()
		game.apply_shuffle_look(look)
		await process_frame
		worst=maxi(worst,Time.get_ticks_usec()-started)
	print("skin switch worst: %.1f ms" % (worst/1000.0))
	# SBTS and PLEDIS art is made ready when the song starts, so a switch only hands ready images over.
	check(SsrgGameArt.prepared.has("sbts") and SsrgGameArt.prepared.has("pledis"),"Both art skins are prepared at the song's start")
	check(worst<40000,"A switch costs no more than a couple of frames (%.1f ms)" % (worst/1000.0))
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("skin shuffle: ","PASS" if failures==0 else "FAIL %d" % failures)
	quit(1 if failures>0 else 0)
