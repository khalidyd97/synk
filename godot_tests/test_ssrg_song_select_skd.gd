extends SceneTree
## SSRG song list vs SKD's song select (docs/ssrg-song-select-vs-skd.md): the high and medium items.
## Fixture songs live only in memory; user://preferences.cfg is restored at the end.
const SkdAudio=preload("res://scripts/ssrg_skd_audio.gd")
var failures=0
var game
var browser
var audio

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func clips() -> Array: return audio.played.duplicate()

func song(i:int,charts:Array) -> Dictionary:
	var list=[]
	for keys in charts:list.append({"keys":keys,"variant":"lv%d" % keys,"notes":100+i,"density":2.0})
	return {"id":"skd_select_fixture_%d" % i,"title":["Flash [Verse 1]","Jealous (Full)","Save U","Horizon","Color","Twelve"][i],"artist":["KANG DANIEL","KANG DANIEL","KANG DANIEL","OTHER","OTHER","OTHER"][i],"album":["color on me","color on me","CYAN","MAGENTA","MAGENTA","YELLOW"][i],"ssrg":charts,"ssrg_game":"SKDSELECTTEST","length":120.0,"file":"skd_select_fixture.ogg","added":float(i),"ssrg_charts":list}

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved_prefs=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size=Vector2i(1600,720)
	AudioServer.set_bus_mute(0,true)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.app_login.hide()
	for child in game.get_children():
		if child is CanvasLayer and child.layer>=90:child.hide()
	game.prefs.set_value("ssrg","preview",false);game.prefs.set_value("ssrg","difficulty",13);game.prefs.set_value("ssrg","sort","GAME")
	# SKD's layout is the game-art look (the settings' "SYNK look" off).
	game.prefs.set_value("ssrg","list_look","game")
	for i in 6:game.library.songs.append(song(i,[4,7,13] if i!=3 else [4,7]))
	browser=game.ssrg_playables
	audio=SkdAudio.find(game)
	game.set_mode("menu");game.open_ssrg_playables()
	browser.open_game("SKDSELECTTEST")
	var u=browser.unit()
	# motion-1: the Left and Right containers slide in over 0.4167 s under SKD's TouchLock.
	check(browser.left_side.position.x<-100.0 and browser.right_side.position.x>100.0 and browser.touch_locked(),"Entry slides the side controls in with the touch lock held")
	# The cards on screen are built over the first frames (build_near_cards); the slide starts once they are all there.
	for i in 120:
		if not browser.slide_pending: break
		await process_frame
	check(not browser.slide_pending,"The card slide starts once the cards on screen are built")
	await create_timer(.15).timeout
	# motion-2: the visible cards slide in one by one from 1500 canvas px.
	var offsets=[]
	for slot in browser.song_list.get_children():
		if slot.get_child_count()>0 and slot.get_child(0) is Button:offsets.append(slot.get_child(0).position.x)
	check(offsets.size()>=3 and offsets.any(func(x):return x>0.0),"Cards slide in from the right on entry")
	check(offsets.size()>=3 and offsets[0]<offsets[2],"Each card starts 0.04 s after the one before it")
	audio.played.clear();browser.back()
	check(browser.song_page.visible and clips().is_empty(),"Back is ignored while the touch lock is active")
	await create_timer(1.0).timeout
	check(is_equal_approx(browser.left_side.position.x,0.0) and is_equal_approx(browser.right_side.position.x,0.0) and not browser.touch_locked(),"The entry animation settles")
	for slot in browser.song_list.get_children():
		if slot.get_child_count()>0 and slot.get_child(0) is Button:check(is_zero_approx(slot.get_child(0).position.x),"Every card ends at its place")

	# sound-8: the menu theme is off on this screen.
	check(not game.menu_music.wanted(),"Lobby music is off while the song list is open")

	# input-1 / input-2: one global difficulty, remembered; selection does not change it.
	var first=browser.selected_id
	check(first==browser.shelf_ids()[0] and first=="skd_select_fixture_4","Without a remembered song the first song (Game Order: by title) is selected")
	check(browser.selected_variant=="lv13","The stored difficulty (Hard) is used")
	audio.played.clear();browser.set_difficulty(4)
	check(int(game.prefs.get_value("ssrg","difficulty",0))==4 and browser.selected_variant=="lv4","A difficulty tap is stored at once (cfg_dif)")
	check(clips()==["select"],"A difficulty tap plays SELECT")
	audio.played.clear()
	(browser.rows["skd_select_fixture_2"].row as Button).pressed.emit()
	check(browser.selected_id=="skd_select_fixture_2" and browser.selected_variant=="lv4","Selecting another song keeps the chosen difficulty")
	check(clips()==["select"],"Tapping a card plays SELECT")
	audio.played.clear();(browser.rows["skd_select_fixture_2"].row as Button).pressed.emit()
	check(clips()==["select"] and browser.selected_id=="skd_select_fixture_2","Tapping the selected card plays SELECT again and does not start it")
	browser.set_difficulty(13)
	browser.select_song("skd_select_fixture_3")
	check(browser.selected_variant=="lv7" and browser.difficulty()==13,"A song without the chosen chart plays the nearest one without changing the choice")

	# layout-5: stars follow the chosen difficulty.
	game.prefs.set_value("ssrg_best_v2","skd_select_fixture_2|lv4",{"score":900000,"rank":"SS","combo":100,"accuracy":100.0})
	game.prefs.set_value("ssrg_best_v2","skd_select_fixture_2|lv13",{"score":500000,"rank":"A","combo":50,"accuracy":80.0})
	check(browser.star_count("skd_select_fixture_2",4)==3 and browser.star_count("skd_select_fixture_2",13)==1 and browser.star_count("skd_select_fixture_2",7)==0,"Stars are read per difficulty")

	# layout-1: a fixed stage backdrop, the same for every song.
	var stage=browser.backdrop.texture
	browser.select_song("skd_select_fixture_1");browser.select_song("skd_select_fixture_4")
	check(stage!=null and browser.backdrop.texture==stage and stage.resource_path.ends_with("select_stage.png"),"The purple stage backdrop never changes with the selection")
	# The card tag: plain SuperStar titles are the first-verse cut; only extra cuts name themselves.
	check(browser.version_text("Save U",120.0)=="Verse 1" and browser.version_text("Jealous (Full)",120.0)=="full" and browser.version_text("Breakthrough (Full Version)")=="full" and browser.version_text("LOVE SCENARIO [Verse2]")=="Verse 2" and browser.version_text("What Type of X [Verse 2] ")=="Verse 2" and browser.version_text("WHISTLE (Acoustic Ver.)")=="Verse 1" and browser.version_text("Long",200.0)=="full","Card tags: plain titles say Verse 1, [Full] and long plain songs say full")

	# layout-2 / layout-3 / layout-6 / layout-10: album-coloured cards with inset art, cyan frame, full-width shelf.
	await process_frame
	var entry=browser.rows["skd_select_fixture_4"]
	var card:Button=entry.row
	var fills=card.get_children().filter(func(c):return c is ColorRect)
	var colors=browser.card_colors("skd_select_fixture_4")
	check(fills.size()>=2 and fills[1].color==colors[0] and is_equal_approx(fills[1].size.y,262.0*u),"The card body (262 of 312) is tinted with a colour derived from the cover")
	check(colors[1]==Color.WHITE or colors[1].get_luminance()<.2,"The title ink is white or black by luminance")
	var windows=card.get_children().filter(func(c):return c.clip_contents and c.get_child_count()==2)
	check(not windows.is_empty() and absf(windows[0].size.x-186.88*u)<1.5 and absf(windows[0].position.y-10.56*u)<1.5,"The art is a 187 px square inset 52 px above the card centre")
	check(entry.frame.visible and entry.frame.texture.resource_path.ends_with("card_frame_selected.png") and entry.detail.visible,"The selected card shows SKD's cyan frame and the magnifier")
	check(absf(browser.carousel.size.x-browser.song_page.size.x)<1.0 and is_zero_approx(browser.carousel.position.x),"The shelf spans the whole width (cards run under the edge shadows)")
	check(browser.left_side.get_children().any(func(c):return c is TextureRect and c.texture.resource_path.ends_with("shelf_shadow.png")),"Soft shadows cover the shelf's edges")
	check(absf(card.size.y-312.0*u)<1.0 and absf(card.size.x-214.0*u)<1.0,"Cards are 214x312 canvas px (312/640 of the height at 16:9)")

	# layout-11: one « arrow, jumping to the first song with SELECT.
	browser.select_song("skd_select_fixture_2")
	audio.played.clear();browser.jump_first()
	check(browser.selected_id==browser.shelf_ids()[0] and clips()==["select"],"« goes back to the first song and plays SELECT")
	var arrows=browser.left_side.get_children().filter(func(c):return c is Button and c.tooltip_text=="First song")
	check(arrows.size()==1 and arrows[0].position.x<u*20.0,"There is one jump-to-first arrow, at the left")

	# layout-13: the sort button sits at the top left and opens a list.
	check(browser.sort_button!=null and browser.sort_button.position.x<20.0*u and browser.sort_button.position.y<browser.center_y()-200.0*u,"The sort button is at the top left")
	audio.played.clear();browser.open_sort_menu()
	check(browser.menu_layer!=null and browser.sort_mode=="GAME" and clips().is_empty(),"The sort button opens a list instead of cycling, without a sound")
	browser.close_menu();browser.apply_sort("TITLE")
	check(browser.sort_mode=="TITLE" and browser.slide_pending or browser.touch_locked(),"Choosing a sort re-slides the list")
	await create_timer(1.2).timeout

	# layout-14 / layout-16 / layout-24: the X at the top right and the pink difficulty circles beside the shelf.
	var right=browser.right_side.get_children().filter(func(c):return c is Button)
	var close=right.filter(func(c):return c.tooltip_text=="Close")
	check(close.size()==1 and close[0].position.x>browser.song_page.size.x-120.0*u,"An X close button sits at the top right")
	var circles=right.filter(func(c):return c.tooltip_text in ["Easy","Normal","Hard"])
	check(circles.size()==3 and circles.all(func(c):return c.position.x>browser.song_page.size.x-100.0*u),"Easy, Normal and Hard are circles beside the shelf")
	var titles=[]
	for c in circles:
		for l in c.get_children():
			if l is Label:titles.append(l.text)
	check(titles==["Easy","Normal","Hard"],"Difficulty labels are title case without a rank")

	# layout-17 / layout-18 / layout-21: record block, Start flush with the bottom right.
	var start=browser.detail.get_node_or_null("Start") as Button
	var page=browser.song_page.size
	check(start!=null and absf(start.position.x+start.size.x-page.x)<1.0 and absf(start.position.y+start.size.y-page.y)<1.0 and absf(start.size.x-330.0*u)<1.0 and absf(start.size.y-120.0*u)<1.0,"Start is 330x120 (no score strip), flush with the bottom right")
	var start_label=start.get_children().filter(func(c):return c is Label)[0] if start else null
	check(start_label!=null and start_label.text=="Start" and start_label.get_theme_font("font").resource_path.ends_with("ChakraPetch-Bold.ttf") and start_label.get_theme_color("font_color").is_equal_approx(Color(.443,.075,.413)),"Start is plum ChakraPetch-Bold, title case")
	check(browser.start_sweep!=null and absf(browser.start_sweep.rotation-PI*.25)<.01,"Start carries the sweep shine")
	var texts=browser.detail.get_children().filter(func(c):return c is Label).map(func(c):return c.text)
	check("NO RECORD" in texts,"My record shows NO RECORD without a best score")
	browser.select_song("skd_select_fixture_2");browser.set_difficulty(4)
	texts=browser.detail.get_children().filter(func(c):return c is Label).map(func(c):return c.text)
	check("900,000" in texts and not "-" in texts,"My record shows the best score; there is no world record row")
	check(browser.detail.get_children().any(func(c):return c is ColorRect and absf(c.size.x-330.0*u)<1.0 and absf(c.position.y-(page.y-120.0*u))<1.0),"The record block is 330x120 at the bottom left")

	# layout-25: the crumb shows only the last level, clipped.
	browser.toggle_groups();await create_timer(1.0).timeout
	check(browser.right_side.get_children().filter(func(c):return c is Button and c.tooltip_text in ["Easy","Normal","Hard"]).size()==3,"Difficulty buttons stay in the Groups view")
	var groups=browser.group_entries(browser.shown_songs())
	browser.open_group(str(groups[0].name));await create_timer(.2).timeout
	var albums=browser.group_entries(browser.shown_songs())
	browser.open_group(str(albums[0].name));await create_timer(.2).timeout
	var crumb_label=browser.crumb_button.get_children().filter(func(c):return c is Label)[0]
	check(crumb_label.clip_text and not crumb_label.text.contains("·") and crumb_label.text.contains(str(albums[0].name)),"The crumb shows only the album, clipped")
	audio.played.clear();browser.group_back()
	check(clips()==["cancel"],"Closing a group plays CANCEL")
	browser.toggle_groups();await create_timer(1.0).timeout

	# sound-5: favourite on/off.
	audio.played.clear();browser.toggle_favorite("skd_select_fixture_1");browser.toggle_favorite("skd_select_fixture_1")
	check(clips()==["heart_on","cancel"],"The heart plays HEART_ON when turned on and CANCEL when turned off")
	game.prefs.set_value("ssrg","favorites",[]);browser.favorites=[]

	# preview-3 / preview-4: full BGM volume, looping.
	var stream=AudioStreamWAV.new();stream.format=AudioStreamWAV.FORMAT_16_BITS;stream.mix_rate=8000
	var samples=PackedByteArray();samples.resize(16000);stream.data=samples
	browser.preview_player.stream=stream;browser.preview_id=browser.selected_id;game.prefs.set_value("ssrg","preview",true)
	browser.play_preview()
	check(is_equal_approx(browser.preview_player.volume_db,browser.preview_db()),"The preview plays at the music volume")
	browser.preview_player.stop();browser.preview_player.finished.emit()
	check(browser.preview_player.playing,"The preview starts again when it ends (loop)")
	game.prefs.set_value("ssrg","preview",false);browser.stop_preview()

	# sound-4 / enter-leave-1: Start plays SELECT, then a 0.5 s black fade before the run.
	audio.played.clear()
	browser.preview_player.play()
	browser.play(browser.selected_id,browser.selected_variant,false)
	check(clips()==["select"] and browser.black_fade.visible and not browser.pending.is_empty(),"Start plays SELECT and fades to black first")
	check(browser.visible and game.mode=="menu","The run does not open before the fade ends")
	browser.pending={};browser.launch_at=-1.0;browser.black_fade.visible=false;browser.lock_until=0

	# input-3 / sound-3: back plays CANCEL and returns to the Games page.
	audio.played.clear();browser.back()
	check(clips()==["cancel"] and not browser.song_page.visible and browser.games_page.visible,"Back (X) plays CANCEL and returns to the Games page")
	check(game.menu_music.wanted() or game.menu_music.volume<=0.0,"The theme comes back on the Games page")

	# Any screen ratio: the blocks fit at 4:3 and at 20:9.
	for size in [Vector2i(1024,768),Vector2i(2400,1080),Vector2i(1280,720)]:
		root.size=size;browser.open_game("SKDSELECTTEST");await create_timer(.9).timeout
		var p=browser.song_page.size;var k=browser.unit()
		check(is_equal_approx(k,minf(p.x/1136.0,p.y/640.0)),"The canvas scales like SKD's CanvasScaler (Expand) at %s" % str(size))
		var s=browser.detail.get_node_or_null("Start") as Button
		check(s!=null and absf(s.position.x+s.size.x-p.x)<1.0 and absf(s.position.y+s.size.y-p.y)<1.0,"Start stays flush with the bottom right at %s" % str(size))
		browser.lock_until=0;browser.show_games()

	game.queue_free();await process_frame
	if not saved_prefs.is_empty():
		var file=FileAccess.open(prefs_path,FileAccess.WRITE);file.store_buffer(saved_prefs);file.close()
	print("SSRG song select vs SKD failures: %d" % failures)
	quit(1 if failures else 0)
