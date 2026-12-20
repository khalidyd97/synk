extends SceneTree
# The pause menu during the editor's Test from here (BACK TO EDITOR, EDITOR AT THIS POINT), and the editor
# EDITOR AT THIS POINT opens at the pause point. Writes recordings/editor_test_pause.png and editor_test_back.png.
# Run with a window and a scratch APPDATA (it edits a chart).
func _initialize(): run.call_deferred()
func run():
	root.size = Vector2i(2000, 921)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await create_timer(3.5).timeout
	for node in game.get_children(): if node.get_script() and str(node.get_script().resource_path).ends_with("app_login.gd"): node.visible=false
	game.stage_intro_enabled=false
	game.open_editor();game.open_chart(0)
	for i in 5: await process_frame
	var notes=[]
	for k in 40: notes.append(SynkChart.note(10.0+k*.5,[2,4,6,8][k%4]))
	game.document.notes=notes; game.cursor=9.5
	game.test_editor_here()
	for i in 30: await process_frame
	for i in 10:
		game.countdown=0; game.song_time=21.0; game.visual_song_time=21.0
		await process_frame
	game.song_time=21.0
	game.toggle_pause()
	await create_timer(.8).timeout; await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	img.save_png("res://recordings/editor_test_pause.png")
	print("captured pause at ", game.song_time)
	game.editor_at_pause_point()
	await create_timer(.8).timeout; await RenderingServer.frame_post_draw
	img=root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	img.save_png("res://recordings/editor_test_back.png")
	print("back in ", game.mode, " cursor ", game.cursor)
	quit(0)
