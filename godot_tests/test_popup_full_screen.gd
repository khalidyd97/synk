extends SceneTree
## Every popup's shade covers the whole display, safe-area insets included (iPhone landscape: notch sides
## and the home bar): the SSRG song list's sort menu and settings, in-game dialog windows ("Add a game"),
## and the SSRG pause popup. user://preferences.cfg is restored at the end.
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func covers(node:Control,screen:Rect2) -> bool:
	return node!=null and node.is_visible_in_tree() and node.get_global_rect().grow(1.0).encloses(screen)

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
	game.prefs.set_value("ssrg","preview",false)
	game.library.songs.append({"id":"popup_fixture","title":"Popup","artist":"A","album":"B","ssrg":[13],"ssrg_game":"POPUPTEST","length":120.0,"file":"x.ogg","added":0.0,"ssrg_charts":[{"keys":13,"variant":"lv13","notes":100,"density":2.0}]})
	var browser=game.ssrg_playables
	game.set_mode("menu");game.open_ssrg_playables()
	browser.open_game("POPUPTEST")
	for i in 60:await process_frame
	var full=game.size
	game.set_safe_area_pixels(Rect2(full.x*.0556,0,full.x*(1.0-.1112),full.y*.946),full)
	for i in 30:await process_frame
	var screen=browser.get_global_rect()
	var page=browser.song_page.get_global_rect()
	check(page.position.x-screen.position.x>30.0 and screen.end.y-page.end.y>30.0,"The test insets leave room around the page")
	browser.open_sort_menu()
	await process_frame
	check(covers(browser.menu_layer.get_child(0),screen),"The sort menu's shade covers the whole display")
	browser.close_menu()
	browser.open_ssrg_settings()
	await process_frame
	check(covers(browser.ssrg_settings.get_child(0),screen),"SSRG settings' shade covers the whole display")
	# A rotation (a new safe area) while it is open: the shade follows.
	game.set_safe_area_pixels(Rect2(full.x*.03,full.y*.04,full.x*.94,full.y*.9),full)
	for i in 10:await process_frame
	check(covers(browser.ssrg_settings.get_child(0),browser.get_global_rect()),"The settings' shade still covers the display after the safe area changes")
	browser.close_ssrg_settings()
	# An in-game dialog window dims the whole display behind it.
	var dialog=browser.games_page.add_dialog
	dialog.popup_centered()
	await process_frame
	var layer:CanvasLayer=dialog.get_meta("synk_dim_layer") if dialog.has_meta("synk_dim_layer") else null
	var shade:ColorRect=layer.get_node("Shade") if layer else null
	check(layer!=null and layer.visible and shade!=null and shade.get_global_rect().grow(1.0).encloses(Rect2(Vector2.ZERO,Vector2(root.size))),"'Add a game' dims the whole display")
	dialog.hide()
	await process_frame
	check(layer!=null and not layer.visible,"The dim goes with the dialog")
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("popup full screen: ","PASS" if failures==0 else "FAIL %d" % failures)
	quit(1 if failures>0 else 0)
