extends SceneTree
# The recorder's side columns on a phone with side safe-area insets (as on the Samsung:
# 125 px each side at 2000x921), in both recorder views, recording and correcting with a hold
# selected. The columns must end above the track's edge. Writes recordings/recorder_safe_<n>.png
# and recorder_safe.png. Run with a window and a scratch APPDATA (it edits a chart).
func _initialize(): run.call_deferred()
func hide_login(node: Node) -> void:
	var script = node.get_script()
	if script and str(script.resource_path).ends_with("app_login.gd") and (node is CanvasItem or node is CanvasLayer): node.visible = false
	for child in node.get_children(): hide_login(child)
func shot(game, i: int) -> Image:
	game.field.viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	for _i in 60:
		game.set_safe_area_pixels(Rect2(125,0,1750,921),Vector2(2000,921)); await process_frame
	hide_login(root)
	await process_frame; await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	img.save_png("res://recordings/recorder_safe_%d.png" % i)
	return img
func run():
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await create_timer(3.5).timeout
	game.recorder.set_process(false); game.stage_intro_enabled=false
	game.highway_style="synk"; game.synk_note_design="pill"; game.synk_highway_design="horizon"
	var shots=[]
	for view in [true, false]:
		game.recorder_skd_view=view
		game.open_editor(); game.open_chart(0)
		game.document.load_notes([SynkChart.note(9.4,3),SynkChart.note(10.0,9)],{"bpm":120.0,"beat_offset":0.0})
		game.refresh_editor(); game.seek_to(8)
		game.record_here(); game.countdown=0; game.countdown_label.visible=false; game.countdown_ring.visible=false
		var hold=SynkChart.note(9.7,6,"hold"); hold.duration=.6
		game.capture.notes=[SynkChart.note(9.55,10),hold]
		game.song_time=10.15; game.visual_song_time=10.15; game.visual_clock_ready=true
		shots.append(await shot(game,shots.size()))
		game.toggle_arrange(); game.song_time=10.15; game.visual_song_time=10.15
		game.arrange_selection={"note":hold,"document":false,"index":1}; game.refresh_arrange_controls()
		shots.append(await shot(game,shots.size()))
		print("view skd=",view," column bottom ",game.correct_bar.column_bottom)
		game.arrange_selection={}; game.toggle_arrange()
		game.set_mode("editor")
		for _i in 10: await process_frame
	var w=shots[0].get_width()/2; var h=shots[0].get_height()/2
	var sheet=Image.create(w*2,h*2,false,Image.FORMAT_RGB8)
	for i in 4:
		var small: Image=shots[i].duplicate(); small.resize(w,h,Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small,Rect2i(0,0,w,h),Vector2i((i%2)*w,(i/2)*h))
	sheet.save_png("res://recordings/recorder_safe.png")
	print("captured safe area")
	quit(0)
