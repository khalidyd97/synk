extends SceneTree
## SKD audio batch (docs/ssrg-vs-skd-gameplay-differences.md audio-2..-7, -10, -11, -12 and flow-12). Imported SSRG
## songs play SKD's own clips (scripts/ssrg_skd_audio.gd) at SKD's 0.7 SFX volume; SYNK's own charts on SSRG rules
## ("forced" runs) keep SYNK's sounds: no SKD clip, the per-digit 'count' and 'go', the menu theme on results.
const SkdAudio=preload("res://scripts/ssrg_skd_audio.gd")
const UiSound=preload("res://scripts/ui_sound.gd")
const Main=preload("res://scripts/main.gd")
var failures=0
var game
var audio
var ui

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

# Imported notes as ssrg_import.gd writes them: 120 BPM, 256 ticks per beat, music-start event at start_tick.
func imported_chart(start_tick:int) -> Array:
	var per_tick=60.0/120.0/256.0;var notes=[]
	for tick in [start_tick+768,start_tick+1024,start_tick+2048]:
		var n=SynkChart.note((tick-start_tick)*per_tick,4);n.ssrg_tick=tick;n.ssrg_raw_time=(tick-start_tick)*per_tick
		notes.append(n)
	return notes

func start_run(forced:bool) -> void:
	game.stage_intro_enabled=false;use_run(forced)
	game.start_game(chart(),false);game.countdown=0;game.gameplay_start_lead=0;game.start_go_pending=false
	while game.field.world.prebuilding:game.field.world.step_prebuild()
	use_run(forced);game.song_time=2.0
	audio.played.clear();ui.last_played.clear()

func clips() -> Array:return audio.played.duplicate()

func _initialize() -> void:run.call_deferred()

func run() -> void:
	root.size=Vector2i(1440,640)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	freeze(game)
	game.ssrg_health_disabled=false
	audio=SkdAudio.find(game);ui=game.get_tree().get_first_node_in_group("ui_sound")
	check(audio!=null and ui!=null,"The SKD audio node and UiSound are in the tree")

	# Item 2 / audio-12: PlaySfx and SoundFx.Play use volume 0.7; BgmPlayer.PlaySingle(BGM_RESULT) too.
	check(is_equal_approx(SkdAudio.SFX_VOLUME,.7) and is_equal_approx(SkdAudio.BGM_VOLUME,.7),"SKD SFX and result BGM volume are 0.7")
	check(audio.players.size()>0 and audio.players.all(func(p):return is_equal_approx(p.volume_db,linear_to_db(.7))),"Every SFX voice plays at 0.7 linear (-3.1 dB)")
	check(is_equal_approx(audio.bgm.volume_db,linear_to_db(.7)) and (audio.bgm.stream as AudioStreamOggVorbis).loop,"bgm_result loops at 0.7")
	for clip in SkdAudio.CLIPS:check(SkdAudio.CLIPS[clip] is AudioStreamOggVorbis,"SKD clip loads as Ogg Vorbis: "+clip)
	check(absf(SkdAudio.CLIPS.resumebeep.get_length()-3.5)<.05,"resumebeep is SKD's single 3.5 s clip")
	check(absf(SkdAudio.RESULT_BGM.get_length()-30.0)<.1,"bgm_result is SKD's 30 s loop")

	# audio-2: rave sounds.
	for forced in [false,true]:
		start_run(forced)
		var model=game.ssrg_presentation
		model.select_state(1);model.gauge=model.threshold()-.5;model.judged("PERFECT")
		var rise=clips()
		model.select_state(4);model.gauge=model.threshold()-.5;model.judged("PERFECT")
		var final_rise=clips()
		audio.played.clear();model.select_state(3);model.judged("MISS")
		var fail=clips()
		audio.played.clear();model.select_state(1);model.judged("MISS")
		var low_miss=clips()
		audio.played.clear();model.select_state(3);model.remaining=1;model.judged("GOOD")
		var drop=clips()
		if forced:
			check(rise.is_empty() and final_rise.is_empty() and fail.is_empty(),"Forced: rave changes stay silent")
		else:
			check(rise==["rave1"],"Imported: rising to Fever (2) plays rave1")
			check(final_rise==["rave1","rave4"],"Imported: rising to FeverFinal (5) plays rave4")
			check(fail==["ravefail"],"Imported: a MISS at fever >= 2 plays ravefail")
			check(low_miss.is_empty(),"Imported: a MISS below fever 2 is silent")
			check(drop.is_empty(),"Imported: dropping a tier is silent")
	start_run(false);game.ssrg_presentation.reset(10,{},1);check(clips().is_empty(),"Imported: the opening state plays nothing")

	# flow-12/audio-6/audio-3: pause and resume.
	for forced in [false,true]:
		start_run(forced)
		game.toggle_pause()
		var paused=clips()
		audio.played.clear();game.toggle_pause()
		var resumed=clips()
		ui.last_played.clear()
		game.resume_countdown=2.5;game._process(0.0)
		var counted=ui.last_played.has("count")
		game.resume_countdown=.01;game.ssrg_resume_position=-1.0;game._process(.02)
		var went=ui.last_played.has("go")
		if forced:
			check(paused.is_empty() and resumed.is_empty(),"Forced: pause and resume play no SKD clip")
			check(counted and went,"Forced: SYNK's per-digit 'count' and 'go' stay")
		else:
			check(paused==["pause"],"Imported: the pause press plays SKD PAUSE (cardselect)")
			check(resumed==["resumebeep"],"Imported: RESUME plays resumebeep once")
			check(not counted and not went,"Imported: no SYNK 'count' or 'go' during the resume")
	start_run(false);game.toggle_pause(false);check(clips().is_empty(),"Imported: a focus-loss pause is not a button press")
	game.toggle_pause(false)

	# flow-12/audio-7: pause and game-over actions play CANCEL.
	var flow_layer=game.skd_flow
	start_run(false);game.toggle_pause(false);audio.played.clear()
	flow_layer.buttons.pause_lobby.pressed.emit();check(clips()==["cancel"],"Imported: LOBBY (OnClickLobbyCheck) plays cancel")
	audio.played.clear();flow_layer.buttons.lobby_cancel.pressed.emit();check(clips().is_empty(),"Imported: the lobby popup's CANCEL is silent")
	audio.played.clear();flow_layer.buttons.pause_retry.pressed.emit();check(clips().has("cancel"),"Imported: pause RETRY (OnClickGameRestart) plays cancel")
	game.set_mode("menu")

	# audio-4: game over.
	start_run(false);game.ssrg_game_over();check(clips()==["gameover"],"Imported: game over plays SKD GAMEOVER")
	audio.played.clear();flow_layer.buttons.gameover_music_select.pressed.emit();check(clips().has("cancel"),"Imported: MUSIC SELECT on the game-over popup plays cancel")
	start_run(true);game.ssrg_game_over();check(clips().is_empty(),"Forced: game over stays silent")
	game.set_mode("menu")

	# flow-9: the loading view plays loadingcheer as it comes up; SYNK's card does not.
	for forced in [false,true]:
		game.stage_intro_enabled=true;use_run(forced);audio.played.clear()
		game.start_game(chart(),false);game.stage_intro.elapsed=.5;flow_layer._process(0.0);flow_layer._process(0.0)
		if forced:check(not clips().has("loadingcheer"),"Forced: SYNK's loading card has no cheer")
		else:check(clips().count("loadingcheer")==1,"Imported: the loading view plays loadingcheer once")
		game.set_mode("menu");flow_layer._process(0.0)
	game.stage_intro_enabled=false

	# audio-10: silence before the music.
	check(is_zero_approx(Main.ssrg_audio_start_seconds(imported_chart(0))),"A chart whose music-start event is at tick 0 has no silent lead")
	check(absf(Main.ssrg_audio_start_seconds(imported_chart(512))-1.0)<.002,"A music-start event at 1.0 s gives a 1.0 s lead")
	check(Main.ssrg_audio_start_seconds(chart())<0.0,"Notes without SEQ ticks keep SYNK's approach")
	use_run(false);game.start_game(imported_chart(0),false)
	check(is_zero_approx(game.gameplay_start_lead),"Imported: the music starts with the run (SKD lead = start event, 0 s)")
	game.set_mode("menu");use_run(false);game.start_game(imported_chart(512),false)
	check(absf(game.gameplay_start_lead-1.0)<.002,"Imported: a 1.0 s start event gives 1.0 s of silence")
	game.set_mode("menu");use_run(true);game.start_game(imported_chart(0),false)
	check(game.gameplay_start_lead>=2.0,"Forced: SYNK's own silent approach stays")
	game.set_mode("menu")

	# audio-11: result screen.
	audio.played.clear()
	var info={"ssrg":true,"title":"T","artist":"A","rank":"S","score":1000,"counts":{"PERFECT":1,"GREAT":0,"GOOD":0,"MISS":0}}
	use_run(false);game.set_mode("results");game.ssrg_screens.show_results(info)
	check(clips()==["bgm_result","resultcheer"],"Imported results: bgm_result starts and resultcheer plays")
	check(not game.menu_music.wanted(),"Imported results: the SYNK menu theme steps aside")
	audio.played.clear();game.ssrg_screens.result_sound("select")
	check(clips()==["select"],"Imported results: buttons play SKD SELECT (easy)")
	game.ssrg_screens.result_info.clear()
	check(game.menu_music.wanted() or game.menu_music.volume<=0.0,"Other results keep the menu theme")
	audio.played.clear();game.ssrg_screens.result_sound("select");check(clips().is_empty(),"Non-imported results play no SKD clip")
	game.set_mode("menu")

	# Item 3: the preview is still the song itself (no preview clips in the dumps); since the song-select
	# batch it plays at SKD's full BGM volume, i.e. SYNK's music volume (docs/ssrg-song-select-vs-skd.md preview-3).
	check(game.ssrg_playables.preview_player!=null and is_equal_approx(game.ssrg_playables.preview_player.volume_db,game.ssrg_playables.preview_db()),"The song-list preview plays at the music volume")

	print("SSRG SKD audio batch failures: %d" % failures)
	quit(1 if failures else 0)
