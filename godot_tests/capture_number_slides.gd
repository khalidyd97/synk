extends SceneTree
# Each number 0-9 inserted with the recorder's Number tool (Correct mode), on a phone-shaped
# window (2400x1080), plus the Number picker. Writes recordings/number_slides/<name>.png and
# sheet.png (the ten digits). Run with a window and a scratch APPDATA.
const OUT="res://recordings/number_slides"
var game
func safe() -> void:
	var full=game.size
	game.set_safe_area_pixels(Rect2(full.x*.05,0,full.x*.9,full.y*.95),full)
func hide_login(node: Node) -> void:
	var script=node.get_script()
	if script and str(script.resource_path).ends_with("app_login.gd") and (node is CanvasItem or node is CanvasLayer): node.visible=false
	for child in node.get_children(): hide_login(child)
func shot(name: String, frames: int = 20) -> Image:
	for i in frames:
		safe(); await process_frame
	hide_login(root)
	await process_frame; await RenderingServer.frame_post_draw
	var img: Image=root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [OUT,name]); print("captured ",name)
	return img
func _initialize(): run.call_deferred()
func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.size=Vector2i(2400,1080)
	AudioServer.set_bus_mute(0,true)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await create_timer(3.5).timeout
	game.recorder.set_process(false); game.stage_intro_enabled=false
	game.open_editor(); game.open_chart(0)
	game.document.load_notes([],{"bpm":120.0,"beat_offset":0.0})
	game.refresh_editor(); game.seek_to(8)
	game.record_here(); game.countdown=0; game.countdown_label.visible=false; game.countdown_ring.visible=false
	game.capture.notes=[]
	game.song_time=12.0; game.visual_song_time=12.0; game.visual_clock_ready=true
	game.toggle_arrange(); game.song_time=12.0; game.visual_song_time=12.0
	game.arrange_selection={}; game.refresh_arrange_controls()
	game.open_number_picker()
	await shot("picker", 45)
	var shots: Array=[]
	for digit in game.NUMBER_DIGITS:
		game.capture.notes=[]
		game.insert_number_slides(digit)
		game.song_time=12.0; game.visual_song_time=12.0
		game.judgement=""; game.flash=0
		shots.append(await shot("digit_"+digit))
	# The highway's middle, where the digits are drawn, five across and two down.
	var crop=Rect2i(560,80,1280,900)
	var w=640; var h=450
	var out=Image.create(w*5,h*2,false,Image.FORMAT_RGB8)
	for i in shots.size():
		var img: Image=shots[i].get_region(crop); img.resize(w,h)
		out.blit_rect(img,Rect2i(0,0,w,h),Vector2i((i%5)*w,(i/5)*h))
	out.save_png("%s/sheet.png" % OUT)
	quit(0)
