extends SceneTree
# The Stage FX picker open over the chart editor, on a note marked Ripple. Writes
# recordings/stage_fx_picker.png (and _b, a moment later, so the previews' motion shows).
# Run with a window and a scratch APPDATA (it edits a chart).
func _initialize(): run.call_deferred()
func run():
	root.size = Vector2i(2000, 921)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await create_timer(3.5).timeout
	for node in game.get_children(): if node.get_script() and str(node.get_script().resource_path).ends_with("app_login.gd"): node.visible=false
	game.open_editor();game.open_chart(0)
	for i in 5: await process_frame
	var n=SynkChart.note(3.0,6); n.wild="lasers"
	game.document.notes=[n]; game.document.selected=0; game.refresh_editor()
	game.studio.wild_button.pressed.emit()
	for name in ["stage_fx_picker", "stage_fx_picker_b"]:
		await create_timer(.6).timeout; await RenderingServer.frame_post_draw
		var img=root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		img.save_png("res://recordings/%s.png" % name)
	# Further down the list (the Moderate and Intense sections).
	game.stage_fx_picker.scroll.scroll_vertical = 1400
	await create_timer(.4).timeout; await RenderingServer.frame_post_draw
	var low=root.get_texture().get_image(); low.convert(Image.FORMAT_RGB8)
	low.save_png("res://recordings/stage_fx_picker_scrolled.png")
	print("captured picker ", game.stage_fx_picker != null)
	quit(0)
