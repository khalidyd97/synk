extends SceneTree
# Stills of the SSRG song list (the game list, then a game's song list) with in-memory fixture songs:
# recordings/ssrg_compare/songlist_games.png, songlist_songs.png, songlist_menu.png and songlist_groups.png (1600x720). Preferences are restored.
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
	SsrgGameArt.unified=false
	game.prefs.set_value("ssrg","preview",false)
	var titles=["Flash","Jealous","Save U","Horizon","Color","Twelve"]
	for i in 6:
		game.library.songs.append({"id":"capture_song_%d" % i,"title":titles[i],"artist":"ARTIST","album":"ALBUM","ssrg":[4,7,13],"ssrg_game":"SSPLEDIS","length":120.0,"file":"capture.ogg","added":float(i),"ssrg_charts":[{"keys":4,"variant":"lv4","notes":300,"density":2.0},{"keys":7,"variant":"lv7","notes":500,"density":3.0},{"keys":13,"variant":"lv13","notes":800,"density":5.0}]})
	var browser=game.ssrg_playables
	game.set_mode("menu");game.open_ssrg_playables()
	for i in 90: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/ssrg_compare/songlist_games.png")
	browser.games_page.open_flat_dialog()
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/ssrg_compare/songlist_add_game.png")
	browser.games_page.close_flat_dialog()
	browser.open_game("SSPLEDIS")
	for i in 90: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/ssrg_compare/songlist_songs.png")
	# The magnifier's menu on the chosen card: Add to SYNK song list, then the song's options.
	browser.lock_until=0
	browser.open_song_menu(browser.selected_id,browser.rows[browser.selected_id].detail)
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/ssrg_compare/songlist_menu.png")
	browser.close_menu()
	browser.toggle_groups()
	for i in 90: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/ssrg_compare/songlist_groups.png")
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("captured song list")
	quit(0)
