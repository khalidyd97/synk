extends SceneTree
# The chart editor with "go wild" notes: the selected one's GO WILD toggle (on) and the timeline's gold
# stars. Writes recordings/wild_editor.png. Run with a window and a scratch APPDATA (it edits a chart).
func _initialize(): run.call_deferred()
func run():
	root.size = Vector2i(2000, 921)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await create_timer(3.5).timeout
	for node in game.get_children(): if node.get_script() and str(node.get_script().resource_path).ends_with("app_login.gd"): node.visible=false
	game.open_editor();game.open_chart(0)
	for i in 5: await process_frame
	var notes=[]
	for k in 10: notes.append(SynkChart.note(2.0+k*.5,[2,5,8,11,6][k%5]))
	var h=SynkChart.note(4.2,9,"hold"); h.duration=1.0; notes.append(h)
	notes[1].wild="glow"; notes[3].wild="pulse"; notes[6].wild="dust"; h.wild="spotlights"
	game.document.notes=notes; game.document.selected=notes.size()-1
	game.timeline.view_start=1.5; game.zoom_seconds=5.0
	game.refresh_editor()
	await create_timer(.6).timeout; await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	img.save_png("res://recordings/wild_editor.png")
	print("captured editor")
	quit(0)
