extends SceneTree
## SSRG song list on a phone with safe insets (iPhone notch and home bar): the screen is full screen. The top
## and bottom bars reach every screen edge, no dim strips show beside the safe area, and the buttons stay
## inside it. Pass a PNG path after "--" (without --headless) to save a screenshot.
var failures=0

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved_prefs=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size=Vector2i(1600,740)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.app_login.hide()
	for child in game.get_children():
		if child is CanvasLayer and child.layer>=90:child.hide()
	game.prefs.set_value("ssrg","preview",false);game.prefs.set_value("ssrg","difficulty",13)
	game.library.songs.append({"id":"bottom_inset_fixture","title":"Inset","artist":"A","album":"B","ssrg":[13],"ssrg_game":"INSETTEST","length":120.0,"file":"x.ogg","added":0.0,"ssrg_charts":[{"keys":13,"variant":"lv13","notes":100,"density":2.0}]})
	var browser=game.ssrg_playables
	game.set_mode("menu");game.open_ssrg_playables()
	browser.open_game("INSETTEST")
	for i in 60:await process_frame
	var full=game.size
	# iPhone landscape: side insets for the notch and a bottom inset for the home bar (in game coordinates).
	game.set_safe_area_pixels(Rect2(full.x*.0556,0,full.x*(1.0-.1112),full.y*.946),full)
	for i in 30:await process_frame
	var screen=browser.get_global_rect()
	var page=browser.song_page.get_global_rect()
	check(screen.end.y-page.end.y>30.0 and page.position.x-screen.position.x>30.0,"The test insets leave room around the page")
	var reach=Rect2(page.get_center(),Vector2.ZERO)
	for node in browser.detail.get_children():
		if (node is NinePatchRect or node is ColorRect or node is Button or node is TextureRect) and node.visible:reach=reach.merge(node.get_global_rect())
	check(reach.position.x<=screen.position.x+1.0 and reach.end.x>=screen.end.x-1.0,"The bars reach both side edges")
	check(reach.position.y<=screen.position.y+1.0 and reach.end.y>=screen.end.y-1.0,"The bars reach the top and bottom edges")
	var start_label:Label=null
	for node in browser.detail.find_children("*","Label",true,false):
		if node.text in ["Start","START"]:start_label=node
	check(start_label!=null and page.encloses(start_label.get_global_rect().grow(-1.0)),"Start's caption stays inside the safe area")
	check(browser.padding_bars.all(func(bar):return not bar.visible),"No dim strips beside the safe area")
	var shelf=browser.carousel.get_global_rect()
	check(shelf.position.x<=screen.position.x+1.0 and shelf.end.x>=screen.end.x-1.0,"The shelf runs to the screen edges")
	var shot=""
	for arg in OS.get_cmdline_user_args():shot=arg
	if not shot.is_empty() and DisplayServer.get_name()!="headless":
		full=game.size
		game.set_safe_area_pixels(Rect2(full.x*.0556,0,full.x*(1.0-.1112),full.y*.946),full)
		for i in 20:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shot)
	if saved_prefs.size()>0:
		var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved_prefs);f.close()
	print("failures: %d" % failures)
	quit(1 if failures>0 else 0)
