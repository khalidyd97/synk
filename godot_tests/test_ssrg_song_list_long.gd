extends SceneTree
## A long SSRG song list (326 songs, long titles, like a full SuperStar YG import): scrolling from one end
## to the other keeps the built cards and running title marquees bounded (cards far off screen are let
## go), and the « button lands on the first song with its card built. Prints timings for comparison.
## Fixture songs live only in memory; user://preferences.cfg is restored at the end.
const COUNT=326
var failures=0

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func built(browser) -> int:
	var n=0
	for slot in browser.song_list.get_children():
		if slot.get_child_count()>0:n+=1
	return n

func tickers(node:Node) -> int:
	var n=0
	for tween in node.get_tree().get_processed_tweens():
		if tween.is_valid() and tween.is_running():n+=1
	return n

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved_prefs=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size=Vector2i(1600,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.app_login.hide()
	for child in game.get_children():
		if child is CanvasLayer and child.layer>=90:child.hide()
	game.prefs.set_value("ssrg","preview",false);game.prefs.set_value("ssrg","difficulty",13);game.prefs.set_value("ssrg","sort","GAME")
	for i in COUNT:
		game.library.songs.append({"id":"long_list_%03d" % i,"title":"아주 긴 노래 제목 %d (A VERY LONG SONG TITLE NUMBER %d)" % [i,i],"artist":"ARTIST %d" % (i%12),"album":"ALBUM %d" % (i%40),"ssrg":[13],"ssrg_game":"LONGLIST","length":120.0,"file":"x.ogg","added":float(i),"ssrg_charts":[{"keys":13,"variant":"lv13","notes":100,"density":2.0}]})
	var browser=game.ssrg_playables
	game.set_mode("menu");game.open_ssrg_playables()
	browser.open_game("LONGLIST")
	for i in 240:
		await process_frame
		if browser.row_queue.is_empty() and not browser.slide_pending:break
	await create_timer(1.0).timeout
	check(browser.song_list.get_children().filter(func(s):return s.has_meta("song_id")).size()==COUNT,"Every song has a slot")
	var bar=browser.carousel.get_h_scroll_bar()
	var end=bar.max_value-bar.page
	var step=browser.carousel.size.x*.35
	var started=Time.get_ticks_usec();var frames=0;var worst=0
	var most_built=0
	var x=0.0
	while x<end:
		x=minf(end,x+step);browser.carousel.scroll_horizontal=int(x)
		var t=Time.get_ticks_usec();await process_frame;worst=maxi(worst,Time.get_ticks_usec()-t);frames+=1
		most_built=maxi(most_built,built(browser))
	for i in 30:await process_frame
	var total_ms=(Time.get_ticks_usec()-started)/1000.0
	print("LONG LIST: %d frames across the list, %.1f ms, worst frame %.1f ms, most cards built %d, cards built at the end %d, running tweens %d" % [frames,total_ms,worst/1000.0,most_built,built(browser),tickers(browser)])
	check(built(browser)<=40,"Cards far off screen are let go (%d built)" % built(browser))
	check(tickers(browser)<=40,"Only cards near the screen keep a title marquee (%d running)" % tickers(browser))
	# « (BtnGoFirst): the first song, with the shelf at the start and its card built.
	browser.jump_first()
	for i in 60:await process_frame
	var first=browser.shelf_ids()[0]
	check(browser.selected_id==first,"« selects the first song")
	check(browser.carousel.scroll_horizontal<=browser.first_spot()+2,"« scrolls the shelf to the start (%d)" % browser.carousel.scroll_horizontal)
	var first_slot=browser.song_list.get_children().filter(func(s):return str(s.get_meta("song_id",""))==first)
	check(not first_slot.is_empty() and first_slot[0].get_child_count()>0,"The first song's card is built after «")

	# The list is kept between visits: back to Games and into the same game again keeps every slot.
	var before=browser.song_list.get_children().map(func(s):return s.get_instance_id())
	browser.back();for i in 60:await process_frame
	var t_open=Time.get_ticks_usec()
	browser.open_game("LONGLIST")
	var open_ms=(Time.get_ticks_usec()-t_open)/1000.0
	for i in 30:await process_frame
	var after=browser.song_list.get_children().map(func(s):return s.get_instance_id())
	print("LONG LIST: reopening the game took %.1f ms" % open_ms)
	check(before==after,"Opening the same game again keeps the built list")
	# ...but a different order (another sort) rebuilds it.
	browser.sort_mode="TITLE";browser.refresh_songs();for i in 10:await process_frame
	var sorted=browser.song_list.get_children().map(func(s):return s.get_instance_id())
	check(sorted!=after,"Another sort order rebuilds the list")
	browser.sort_mode="GAME"

	# Groups and back: the song shelf is set aside, not rebuilt, and the toggle is quick.
	browser.refresh_songs();for i in 30:await process_frame
	var shelf=browser.song_list.get_children().filter(func(s):return s.has_meta("song_id")).map(func(s):return s.get_instance_id())
	await create_timer(.5).timeout
	var g0=Time.get_ticks_usec();browser.toggle_groups();var on_ms=(Time.get_ticks_usec()-g0)/1000.0
	for i in 60:await process_frame
	check(browser.browsing_groups() and browser.song_list.get_children().all(func(s):return not s.has_meta("song_id")),"Groups shows group cards")
	await create_timer(.5).timeout
	g0=Time.get_ticks_usec();browser.toggle_groups();var off_ms=(Time.get_ticks_usec()-g0)/1000.0
	for i in 30:await process_frame
	var back=browser.song_list.get_children().filter(func(s):return s.has_meta("song_id")).map(func(s):return s.get_instance_id())
	print("LONG LIST: Groups on %.1f ms, off %.1f ms" % [on_ms,off_ms])
	check(back==shelf,"Back from Groups, the same song shelf returns (not rebuilt)")

	# Processed covers are saved once and read back afterwards.
	var cover_path=ProjectSettings.globalize_path("user://long_list_cover.png")
	var cover=Image.create(900,900,false,Image.FORMAT_RGBA8);cover.fill(Color(.2,.5,.9,1));cover.save_png(cover_path)
	var base=ProjectSettings.globalize_path(browser.CARD_ART_DIR.path_join("long_list_test"))
	var t1=Time.get_ticks_usec();var made=browser.prepare_card_art(cover_path,base);var first_ms=(Time.get_ticks_usec()-t1)/1000.0
	var stamp="%s_%d" % [base,FileAccess.get_modified_time(cover_path)]
	check(FileAccess.file_exists(stamp+"_art.png") and FileAccess.file_exists(stamp+"_blur.png") and FileAccess.file_exists(stamp+".json"),"A processed cover is saved")
	var t2=Time.get_ticks_usec();var again=browser.prepare_card_art(cover_path,base);var second_ms=(Time.get_ticks_usec()-t2)/1000.0
	print("LONG LIST: a 900 px cover takes %.1f ms the first time, %.1f ms from the saved copy" % [first_ms,second_ms])
	check(made is Dictionary and again is Dictionary and again.fill.is_equal_approx(made.fill) and again.art.get_width()<=browser.CARD_ART_SIDE,"The saved copy is read back (card size, same colour)")
	for suffix in ["_art.png","_blur.png",".json"]:DirAccess.remove_absolute(stamp+suffix)
	DirAccess.remove_absolute(cover_path)
	if saved_prefs.size()>0:
		var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved_prefs);f.close()
	print("SSRG long song list failures: %d" % failures)
	quit(1 if failures>0 else 0)
