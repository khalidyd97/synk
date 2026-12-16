extends SceneTree
## Capture: SSRG settings over the song list with phone insets (recordings/ssrg_compare/popup_insets.png).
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
	browser.open_ssrg_settings()
	for i in 20:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/ssrg_compare/popup_insets.png")
	browser.close_ssrg_settings()
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("captured popup")
	quit(0)
