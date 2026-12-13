extends SceneTree
# docs/ssrg-song-select-vs-skd.md sound-8, preview-3, preview-4: SKD stops all BGM on its song select
# (BgmPlayer.StopAll), so the menu theme is off while an SSRG song list is open and back on its Games
# page; the preview plays at full BGM volume (SYNK's music volume) and loops.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
func freeze(n:Node):
	n.set_process(false);n.set_physics_process(false)
	for c in n.get_children():freeze(c)
func _initialize():run.call_deferred()
func run():
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame;freeze(game)
	game.mode="menu";game.ui.show();game.ssrg_playables.show()
	if game.lobby.browser:game.lobby.browser.hide()
	var music=game.menu_music;music.volume=.6;music.level=1.0
	var browser=game.ssrg_playables
	browser.song_page.hide();browser.games_page.show();music._process(.2)
	check(music.wanted() and is_equal_approx(db_to_linear(music.volume_db),.6),"The Games page keeps the menu theme at the selected volume")
	browser.games_page.hide();browser.song_page.show();music._process(.2)
	check(not music.wanted(),"An open SSRG song list turns the menu theme off")
	music._process(2.0)
	check(music.level==0.0 and music.stream_paused,"The theme fades out fully on the song list")
	var stream=AudioStreamWAV.new();stream.format=AudioStreamWAV.FORMAT_16_BITS;stream.mix_rate=8000
	var samples=PackedByteArray();samples.resize(32000);stream.data=samples
	browser.preview_player.stream=stream
	browser.play_preview();music._process(.2)
	check(not music.wanted(),"A playing preview does not bring the theme back")
	check(is_equal_approx(browser.preview_player.volume_db,linear_to_db(.6)),"The preview plays at full BGM volume (the music volume), not -10 dB")
	browser.stop_preview()
	browser.song_page.hide();browser.games_page.show();music._process(.6)
	check(music.level>0.0,"Back on the Games page the theme fades back in")
	music.volume=0.0;music._process(2)
	check(music.stream_paused,"User mute remains silent")
	music.volume=.6;game.mode="play";music._process(2)
	check(music.stream_paused,"Menu BGM remains off during gameplay")
	game.queue_free();await process_frame
	print("SSRG preview BGM failures: ",failures);quit(failures)
