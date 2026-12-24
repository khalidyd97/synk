extends SceneTree
# SYNK's own songs follow SSRG's rules outside a normal run too: practice, its own settings, Back.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
func _initialize() -> void: run.call_deferred()
func press(g,id:int,lane:float,at:float) -> void:
	var w=g.field.world;var p=w.camera.unproject_position(Vector3(w.lane_world_x(lane)*w.width_at(1.0),.035,0))/Vector2(g.field.viewport.size)
	g.song_time=at;g.skd_clock_usec=Time.get_ticks_usec();g.pointer_event(id,p,true,false,false);g.update_game()
func lift(g,id:int,lane:float,at:float) -> void:
	var w=g.field.world;var p=w.camera.unproject_position(Vector3(w.lane_world_x(lane)*w.width_at(1.0),.035,0))/Vector2(g.field.viewport.size)
	g.song_time=at;g.skd_clock_usec=Time.get_ticks_usec();g.pointer_event(id,p,false,true,false);g.update_game()
func run() -> void:
	var g=load("res://scenes/main.tscn").instantiate();root.add_child(g);await process_frame
	g.set_process(false);g.stage_intro_enabled=false
	var saved=FileAccess.get_file_as_bytes("user://preferences.cfg")
	# Practice is judged like the real run.
	g.set_mode("editor")
	var hold=SynkChart.note(4,4,"hold");hold.duration=2.0
	var notes=[SynkChart.note(2,4),SynkChart.note(3,8),hold]
	g.document.load_notes(notes)
	check(g.practice.launch(notes,1.5,7,.75,true),"Practice starts")
	check(g.practice.active and g.ssrg_playable_run and g.ssrg_forced_run,"Practice plays on SSRG rules")
	check(is_equal_approx(g.hit_good_window(),g.SsrgRules.good_window()),"... with SSRG's 0.2 s window")
	check(is_equal_approx(g.audio.pitch_scale,.75),"... and stays slowed down")
	g.countdown=0;g.gameplay_start_lead=0;g.post_countdown_flash=0
	press(g,1,4,2.09)
	check(g.judgment_counts.GREAT==1,"90 ms late is a PERFECT, not an S-PERFECT, as in the real run (%s)"%[g.judgment_counts])
	lift(g,1,4,2.2)
	press(g,2,3,3.0);lift(g,2,3,3.05)
	check(g.judged==1,"A press five lanes away hits nothing")
	press(g,3,4,4.0);lift(g,3,4,4.8)
	var let_go=g.judgment_counts.duplicate()
	for i in 30:
		g.ssrg_presentation.judged("MISS",{})
	check(g.mode=="play" and not g.ssrg_failed,"Practice cannot be failed")
	g._audio_finished();check(g.practice.round_number==2 and g.ssrg_playable_run,"The next round keeps the rules")
	g.toggle_pause();g.return_home()
	check(not g.ssrg_playable_run and not g.practice.active,"Leaving practice ends them")
	g.start_game(notes.map(func(n):return n.duplicate(true)),false);g.countdown=0;g.gameplay_start_lead=0;g.post_countdown_flash=0
	press(g,1,4,2.09);lift(g,1,4,2.2);press(g,2,3,3.0);lift(g,2,3,3.05);press(g,3,4,4.0);lift(g,3,4,4.8)
	check(g.judgment_counts==let_go,"The same touches get the same judgments in a real run: %s, practice %s"%[g.judgment_counts,let_go])
	g.toggle_pause();g.return_home()
	# SYNK has its own copy of every setting: changing one side leaves the other alone.
	g.ssrg_playables.change_speed(4.0-g.ssrg_speed_setting());g.change_synk_speed(6.0)
	check(is_equal_approx(g.ssrg_speed_setting(),4.0) and is_equal_approx(g.synk_speed_setting(),6.0),"Two separate note speeds")
	g.start_game(notes,false);check(is_equal_approx(g.note_travel_seconds(),1.75),"A SYNK song uses SYNK's: speed 6 halves its 3.5 s travel (%.2f)"%g.note_travel_seconds())
	g.change_pause_speed(3.0);check(is_equal_approx(g.synk_speed_setting(),3.0) and is_equal_approx(g.ssrg_speed_setting(),4.0) and is_equal_approx(g.note_travel_seconds(),3.5),"The pause menu changes SYNK's in a SYNK song")
	g.change_ssrg_touch_sync(40);g.change_synk_touch_sync(-20)
	g.change_ssrg_health_disabled(true);g.change_synk_health_disabled(false)
	g.prefs.set_value("ssrg","x_judgement",false);g.change_synk_x_judgement(true)
	check(is_equal_approx(g.ssrg_touch_time(1.0),1.02) and not g.run_health_disabled() and g.ssrg_x_judgement_on(),"A SYNK song uses SYNK's touch sync, health and X judge")
	g.ssrg_forced_run=false
	check(is_equal_approx(g.ssrg_touch_time(1.0),.96) and g.run_health_disabled() and not g.ssrg_x_judgement_on() and is_equal_approx(g.note_travel_seconds(),3.5/(4.0/3.0)),"An SSRG song uses SSRG's")
	g.ssrg_forced_run=true
	# The first start copies what SYNK songs were playing with.
	g.prefs.erase_section(g.SYNK_RULES);g.copy_rule_settings()
	check(is_equal_approx(g.synk_speed_setting(),4.0) and is_equal_approx(g.synk_touch_sync_ms,40.0) and g.synk_health_disabled,"SYNK's copy starts from SSRG's values")
	g.change_synk_speed(5.0);g.copy_rule_settings();check(is_equal_approx(g.synk_speed_setting(),5.0),"... once only")
	# Android Back pauses and resumes; in the menus it leaves the app again.
	check(not is_quit_on_go_back(),"Back does not close the app during a song")
	g.countdown=0;g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST);check(g.mode=="paused","Back pauses")
	g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST);check(g.mode=="play","Back again resumes")
	g.toggle_pause();g.return_home();check(is_quit_on_go_back(),"In the menus Back works as before")
	g.audio.stop();g.queue_free();await process_frame
	var file=FileAccess.open("user://preferences.cfg",FileAccess.WRITE);file.store_buffer(saved);file.close()
	print("SYNK SSRG logic failures: ",failures);quit(failures)
