extends SceneTree
# The recorder's layout in three states: recording, correcting with nothing selected, and correcting with
# a hold selected (the right panel shows only the selection's tools). Writes
# recordings/recorder_layout_<n>.png and recorder_layout.png (all three). Run with a window and a
# scratch APPDATA (it edits a chart).
func _initialize(): run.call_deferred()
func hide_login(node: Node) -> void:
	var script = node.get_script()
	if script and str(script.resource_path).ends_with("app_login.gd") and (node is CanvasItem or node is CanvasLayer): node.visible = false
	for child in node.get_children(): hide_login(child)
func shot(game, i: int) -> Image:
	game.field.viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	for _i in 60: await process_frame
	hide_login(root)
	await process_frame; await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	img.save_png("res://recordings/recorder_layout_%d.png" % i)
	return img
func run():
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await create_timer(3.5).timeout
	game.recorder.set_process(false); game.stage_intro_enabled=false
	game.highway_style="synk"; game.synk_note_design="pill"; game.synk_highway_design="horizon"
	game.open_editor(); game.open_chart(0)
	game.document.load_notes([SynkChart.note(9.4,3),SynkChart.note(10.0,9)],{"bpm":120.0,"beat_offset":0.0})
	game.refresh_editor(); game.seek_to(8)
	game.record_here(); game.countdown=0; game.countdown_label.visible=false; game.countdown_ring.visible=false
	var hold=SynkChart.note(9.7,6,"hold"); hold.duration=.6
	game.capture.notes=[SynkChart.note(9.55,10),hold]
	game.song_time=10.15; game.visual_song_time=10.15; game.visual_clock_ready=true
	var shots=[]
	shots.append(await shot(game,0))
	game.toggle_arrange(); game.song_time=10.15; game.visual_song_time=10.15
	shots.append(await shot(game,1))
	game.arrange_selection={"note":hold,"document":false,"index":1}; game.refresh_arrange_controls()
	shots.append(await shot(game,2))
	# Extra states (not in the sheet): nothing selected with step entry on and a copied part, then the aids.
	game.arrange_selection={}; game.correct_bar.clipboard=[SynkChart.note(0.0,3)]
	if not game.step_entry: game.toggle_step_entry()
	game.refresh_arrange_controls()
	await shot(game,3)
	if game.step_entry: game.toggle_step_entry()
	game.toggle_record_aids()
	await shot(game,4)
	game.toggle_record_aids()
	# The Stage FX list (✦ in the top bar), then a jump to the first entry.
	hold.wild="glow"; game.capture.notes[0].wild="dust"; game.correct_bar.fx_list.count_frames=0
	for _i in 3: await process_frame
	game.correct_bar.buttons.fx.pressed.emit()
	await shot(game,5)
	game.correct_bar.fx_list.list_box.get_child(0).pressed.emit()
	await shot(game,6)
	var w=shots[0].get_width()/2; var h=shots[0].get_height()/2
	var sheet=Image.create(w,h*3,false,Image.FORMAT_RGB8)
	for i in 3:
		var small: Image=shots[i].duplicate(); small.resize(w,h,Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small,Rect2i(0,0,w,h),Vector2i(0,i*h))
	sheet.save_png("res://recordings/recorder_layout.png")
	print("captured layout")
	quit(0)
