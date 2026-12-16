extends SceneTree
## Adding an imported SSRG song to SYNK's own song list from the song list's magnifier (ssrg_playables
## open_song_menu): the menu's first item adds or removes it, the lobby lists it once added, the flag is saved with
## the library, and the rest of the menu is the song's options. Runs on the test's own user:// copy.
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func lobby_ids(game) -> Array: return game.lobby.all_entries().map(func(e):return str(e.id))

func _initialize() -> void: run.call_deferred()
func run() -> void:
	root.size=Vector2i(1600,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.app_login.hide()
	for child in game.get_children():
		if child is CanvasLayer and child.layer>=90:child.hide()
	game.prefs.set_value("ssrg","preview",false)
	# Adding saves the library: its file is put back as it was at the end, so no later test sees the fixture.
	var library_path=game.library.root_path.path_join("songs/library.json")
	var had_library=FileAccess.file_exists(library_path)
	var saved_library=FileAccess.get_file_as_bytes(library_path) if had_library else PackedByteArray()
	var id="synk_list_fixture_".rpad(64,"0")
	game.library.songs.append({"id":id,"title":"Listed","artist":"A","album":"B","ssrg":[13],"ssrg_game":"SYNKLISTTEST","length":120.0,"file":"x.ogg","added":0.0,"ssrg_charts":[{"keys":13,"variant":"lv13","notes":100,"density":2.0}]})
	var browser=game.ssrg_playables
	check(not lobby_ids(game).has(id),"An imported SSRG song is not in SYNK's song list at first")
	game.set_mode("menu");game.open_ssrg_playables()
	browser.open_game("SYNKLISTTEST")
	for i in 40:await process_frame
	var info:Button=browser.rows[id].detail
	check(info.visible,"The chosen card shows the magnifier")
	browser.lock_until=0  # the entry's touch lock (SKD's TouchLock) is over
	info.pressed.emit()
	await process_frame
	var labels=browser.menu_layer.find_children("*","Button",true,false).map(func(b):return b.text.strip_edges())
	check(labels.has("Add to SYNK song list") and labels.has("Song details") and labels.has("Delete song"),"The magnifier opens a menu: Add to SYNK song list, then the song's options")
	var add:Button=browser.menu_layer.find_children("*","Button",true,false).filter(func(b):return b.text.strip_edges()=="Add to SYNK song list")[0]
	add.pressed.emit()
	await process_frame
	check(browser.in_synk_list(id) and lobby_ids(game).has(id),"Added: the lobby lists it")
	check(browser.status_label.text.begins_with("Added Listed"),"A message says it was added")
	var saved=JSON.parse_string(FileAccess.get_file_as_string(game.library.root_path.path_join("songs/library.json")))
	check(saved is Array and saved.any(func(s):return str(s.id)==id and bool(s.get("synk_list",false))),"The flag is saved with the library")
	check(browser.menu_layer==null or not is_instance_valid(browser.menu_layer) or not browser.menu_layer.is_inside_tree(),"The menu closes")
	browser.lock_until=0
	info.pressed.emit()
	await process_frame
	labels=browser.menu_layer.find_children("*","Button",true,false).map(func(b):return b.text.strip_edges())
	check(labels.has("Remove from SYNK song list"),"Once added, the first item removes it")
	browser.set_in_synk_list(id,false)
	check(not browser.in_synk_list(id) and not lobby_ids(game).has(id),"Removed: the lobby no longer lists it")
	if had_library:
		var f=FileAccess.open(library_path,FileAccess.WRITE);f.store_buffer(saved_library);f.close()
	elif FileAccess.file_exists(library_path):DirAccess.remove_absolute(library_path)
	for suffix in [".bak",".tmp"]:
		if not had_library and FileAccess.file_exists(library_path+suffix):DirAccess.remove_absolute(library_path+suffix)
	print("synk list: ","PASS" if failures==0 else "FAIL %d" % failures)
	quit(1 if failures>0 else 0)
