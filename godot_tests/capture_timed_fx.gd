extends SceneTree
# The recorder's Stage FX list with its Notes and Timed tabs, and marking a timed Stage FX's end
# on the highway, on a phone-shaped window (2400x1080) with safe-area insets. Writes
# recordings/timed_fx/<name>.png and sheet.png. Run with a window and a scratch APPDATA.
const OUT="res://recordings/timed_fx"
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
	var marked=SynkChart.note(10.0,9); marked.wild="shockwave"
	var timed=[{"scene":"lasers","start":4.0,"end":9.5},{"scene":"dancefloor","start":12.0,"end":20.0},{"scene":"aurora","start":24.5,"end":31.0}]
	game.document.load_notes([SynkChart.note(9.4,3),marked],{"bpm":120.0,"beat_offset":0.0,"stage_fx":timed})
	game.refresh_editor(); game.seek_to(8)
	game.record_here(); game.countdown=0; game.countdown_label.visible=false; game.countdown_ring.visible=false
	var hold=SynkChart.note(14.2,6,"hold"); hold.duration=.6; hold.wild="glow"
	game.capture.notes=[SynkChart.note(13.55,10),hold]
	game.song_time=14.0; game.visual_song_time=14.0; game.visual_clock_ready=true
	game.toggle_arrange(); game.song_time=14.0; game.visual_song_time=14.0
	game.refresh_arrange_controls()
	var fx=game.correct_bar.fx_list
	fx.count_frames=0
	for i in 3: await process_frame
	fx.open("timed"); await shot("timed_tab")
	fx.show_tab("notes"); await shot("notes_tab")
	fx.close()
	# Adding one: Start here at 14.0 s, then scrolled on, waiting for End here.
	fx.begin_marking(-1); game.correct_bar.mark_start()
	game.song_time=16.5; game.visual_song_time=16.5; game.refresh_arrange_controls()
	await shot("marking_end")
	game.correct_bar.cancel_copy()
	var w=1200; var h=540
	var out=Image.create(w*2,h*2,false,Image.FORMAT_RGB8)
	for i in names.size():
		var img=Image.load_from_file(ProjectSettings.globalize_path("%s/%s.png" % [OUT,names[i]])); img.resize(w,h)
		out.blit_rect(img,Rect2i(0,0,w,h),Vector2i((i%2)*w,(i/2)*h))
	out.save_png("%s/sheet.png" % OUT)
	quit(0)
