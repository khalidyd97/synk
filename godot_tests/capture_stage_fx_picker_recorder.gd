extends SceneTree
# The Stage FX picker opened from the recorder's Correct mode (its Stage FX button, a hold selected).
# Writes recordings/stage_fx_picker_recorder.png. Run with a window and a scratch APPDATA.
func _initialize(): run.call_deferred()
func hide_login(node: Node) -> void:
	var script = node.get_script()
	if script and str(script.resource_path).ends_with("app_login.gd") and (node is CanvasItem or node is CanvasLayer): node.visible = false
	for child in node.get_children(): hide_login(child)
func run():
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await create_timer(3.5).timeout
	game.recorder.set_process(false); game.stage_intro_enabled=false
	game.highway_style="synk"; game.synk_note_design="pill"; game.synk_highway_design="horizon"
	game.open_editor(); game.open_chart(0)
	game.document.load_notes([SynkChart.note(9.4,3)],{"bpm":120.0,"beat_offset":0.0})
	game.refresh_editor(); game.seek_to(8)
	game.record_here(); game.countdown=0; game.countdown_label.visible=false; game.countdown_ring.visible=false
	var hold=SynkChart.note(9.7,6,"hold"); hold.duration=.6; hold.wild="spotlights"
	game.capture.notes=[hold]
	game.song_time=10.15; game.visual_song_time=10.15; game.visual_clock_ready=true
	game.toggle_arrange()
	game.arrange_selection={"note":hold,"document":false,"index":0}; game.refresh_arrange_controls()
	for _i in 30: await process_frame
	var bar=null
	for node in game.find_children("*","",true,false):
		if node.get_script() and str(node.get_script().resource_path).ends_with("recorder_correct_bar.gd"): bar=node
	bar.buttons.wild.pressed.emit()
	for _i in 40: await process_frame
	hide_login(root)
	await process_frame; await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	img.save_png("res://recordings/stage_fx_picker_recorder.png")
	print("captured recorder picker open=", game.stage_fx_picker != null and is_instance_valid(game.stage_fx_picker))
	quit(0)
