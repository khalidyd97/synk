extends SceneTree
# Every SYNK popup on a phone-shaped window (2400x1080) with notch-side safe-area insets: the
# recorder's Stage FX list, Sections list, letter/number shapes and Stage FX picker, Recording setup,
# Chart tools, a colour picker and the pause menu. Writes recordings/popups/<name>.png and sheet.png.
# Run with a window and a scratch APPDATA (it edits a chart).
const OUT="res://recordings/popups"
var game
var names: Array=[]
func safe() -> void:
	var full=game.size
	game.set_safe_area_pixels(Rect2(full.x*.05,0,full.x*.9,full.y*.95),full)
func hide_login(node: Node) -> void:
	var script=node.get_script()
	if script and str(script.resource_path).ends_with("app_login.gd") and (node is CanvasItem or node is CanvasLayer): node.visible=false
	for child in node.get_children(): hide_login(child)
func shot(name: String) -> void:
	for i in 45:
		safe(); await process_frame
	hide_login(root)
	await process_frame; await RenderingServer.frame_post_draw
	var img: Image=root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [OUT,name]); names.append(name); print("captured ",name)
func _initialize(): run.call_deferred()
func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.size=Vector2i(2400,1080)
	AudioServer.set_bus_mute(0,true)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await create_timer(3.5).timeout
	game.recorder.set_process(false); game.stage_intro_enabled=false
	game.open_editor(); game.open_chart(0)
	game.document.load_notes([SynkChart.note(9.4,3),SynkChart.note(10.0,9)],{"bpm":120.0,"beat_offset":0.0})
	game.refresh_editor(); game.seek_to(8)
	# Chart tools (Chart Studio).
	game.features.open_tools(); await shot("chart_tools")
	game.features.overlay.queue_free(); game.features.overlay=null
	# Recorder popups, in Correct mode with a hold selected.
	game.record_here(); game.countdown=0; game.countdown_label.visible=false; game.countdown_ring.visible=false
	var hold=SynkChart.note(9.7,6,"hold"); hold.duration=.6; hold.wild="glow"
	game.capture.notes=[SynkChart.note(9.55,10),hold]
	game.song_time=10.15; game.visual_song_time=10.15; game.visual_clock_ready=true
	game.toggle_arrange(); game.song_time=10.15; game.visual_song_time=10.15
	game.arrange_selection={"note":hold,"document":false,"index":1}; game.refresh_arrange_controls()
	game.correct_bar.fx_list.count_frames=0
	for i in 3: await process_frame
	game.correct_bar.fx_list.toggle(); await shot("fx_list"); game.correct_bar.fx_list.close()
	var saved_sections=game.prefs.get_value("recorder","sections",[])
	game.prefs.set_value("recorder","sections",[{"name":"Chorus run","bpm":120.0,"notes":[SynkChart.note(0.0,4),SynkChart.note(.5,8)]}])
	game.correct_bar.sections.open_list(); await shot("sections"); game.correct_bar.sections.close_list()
	game.prefs.set_value("recorder","sections",saved_sections)
	game.open_shape_picker(); await shot("shapes"); game.close_shape_picker()
	game.open_stage_fx_picker("",func(_s): pass); await shot("stage_fx")
	game.stage_fx_picker.get_parent().queue_free(); game.stage_fx_picker=null
	# Recording setup and a colour picker, from Chart Studio (no pause screen over them).
	game.stop_take(); for i in 10: await process_frame
	if game.mode=="paused": game.return_home()
	game.set_mode("editor")
	game.recorder.show_setup(); await shot("recording_setup")
	game.recorder.setup.queue_free(); game.recorder.setup=null
	var sheet=preload("res://scripts/color_picker_sheet.gd").open(game.ui,"Rail colour",Color("ff8a5b"),func(_c): pass,Callable(),Callable(),game)
	await shot("color_picker"); sheet.queue_free()
	# The pause menu of a Test from here run.
	game.set_mode("editor"); game.cursor=9.5; game.test_editor_here()
	for i in 20: await process_frame
	game.toggle_pause(); await shot("pause")
	var w=1200; var h=540
	var out=Image.create(w*2,h*int(ceil(names.size()/2.0)),false,Image.FORMAT_RGB8)
	for i in names.size():
		var img=Image.load_from_file(ProjectSettings.globalize_path("%s/%s.png" % [OUT,names[i]])); img.resize(w,h,Image.INTERPOLATE_LANCZOS)
		out.blit_rect(img,Rect2i(0,0,w,h),Vector2i((i%2)*w,(i/2)*h))
	out.save_png("%s/sheet.png" % OUT)
	quit(0)
