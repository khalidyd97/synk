extends SceneTree
## SYNK's flat SSRG song list (tools/ui_source/song_list): the default look's pictures, the selected card's
## frame and the settings switch back to the game-art look. Fixture songs live only in memory; user://preferences.cfg
## is restored at the end.
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func pictures(node:Node) -> Array:
	return node.find_children("*","TextureRect",true,false).map(func(t):return str(t.texture.resource_path).get_file() if t.texture else "")

func _initialize() -> void: run.call_deferred()
func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size=Vector2i(1600,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.app_login.hide()
	for child in game.get_children():
		if child is CanvasLayer and child.layer>=90:child.hide()
	game.prefs.set_value("ssrg","preview",false);game.prefs.set_value("ssrg","difficulty",13)
	if game.prefs.has_section_key("ssrg","list_look"):game.prefs.erase_section_key("ssrg","list_look")
	for i in 4:
		var charts=[]
		for k in [4,7,13]:charts.append({"keys":k,"variant":"lv%d" % k,"notes":100,"density":2.0})
		game.library.songs.append({"id":"flat_fixture_%d" % i,"title":"Flat %d" % i,"artist":"A","album":"B","ssrg":[4,7,13],"ssrg_game":"FLATTEST","length":168.0,"file":"x.ogg","added":float(i),"ssrg_charts":charts})
	var browser=game.ssrg_playables
	game.set_mode("menu");game.open_ssrg_playables()
	# The Games screen's entrance fades its pieces in; the empty message toast is not one of them (no dark bar).
	var toast_seen=false
	for i in 30:
		await process_frame
		if browser.status_label.is_visible_in_tree() and browser.status_label.modulate.a>0.0:toast_seen=true
	check(not toast_seen,"No empty message toast shows while the Games screen comes in")
	browser.open_game("FLATTEST")
	for i in 60:await process_frame
	check(browser.flat(),"The flat look is the default")
	check(str(browser.backdrop.texture.resource_path).ends_with("song_list/background.png") and not browser.stage_clip.visible,"The flat background shows, with no stage clip")
	var shown=pictures(browser.detail)+pictures(browser.left_side)+pictures(browser.right_side)+pictures(browser.options_tiles)
	for name in ["top_bar.png","bottom_bar.png","avatar_ring.png","mr_badge.png","icon_close.png","icon_settings.png","icon_reset.png","icon_heart.png"]:
		check(name in shown,"The screen shows "+name)
	var entry:Dictionary=browser.rows.get(browser.selected_id,{})
	check(not entry.is_empty() and str(entry.row.get_child(0).texture.resource_path).ends_with("song_card.png"),"Cards are drawn with song_card")
	check(not entry.is_empty() and entry.frame.visible and str(entry.frame.texture.resource_path).ends_with("song_card_frame.png"),"The selected card shows its coral frame")
	check(not entry.is_empty() and entry.detail.visible,"The selected card shows the preview button")
	check(is_equal_approx(entry.row.scale.x,browser.CARD_SELECTED_SCALE),"The selected card grows 1.12x")
	var labels=browser.detail.find_children("*","Label",true,false).map(func(l):return l.text)
	check("START" in labels and "PERSONAL BEST" in labels and "AUTO" in labels,"START, PERSONAL BEST and AUTO are labelled")
	check("HARD" in browser.right_side.find_children("*","Label",true,false).map(func(l):return l.text),"The difficulty circles read in capitals")
	var start:Button=browser.detail.find_child("Start",true,false)
	check(start!=null and not start.flat and start.get_theme_stylebox("normal") is StyleBoxFlat,"START is a coral plate")
	# The settings switch brings back each game's own art (SKD's layout).
	browser.set_flat(false)
	for i in 20:await process_frame
	check(not browser.flat() and str(browser.backdrop.texture.resource_path).get_file()!="background.png","The switch turns the game-art look back on")
	check(not ("top_bar.png" in pictures(browser.detail)),"The game-art look has no flat bars")
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("flat song list: ","PASS" if failures==0 else "FAIL %d" % failures)
	quit(1 if failures>0 else 0)
