extends SceneTree
# Pill notes on slanted slides: recordings/highway_designs/pill_slides_<time>.png
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1280,720)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	var notes=[]
	for i in 6:
		var s=SynkChart.note(2.0+i*1.2,[2,10,4][i%3],"slide");s.duration=.8;s.ssrg_path=true
		var to=[8,4,10][i%3]
		s.end_lane=to;s.path=[{"offset":0.0,"lane":float([2,10,4][i%3])},{"offset":.4,"lane":float([7,5,9][i%3])},{"offset":.8,"lane":float(to)}]
		notes.append(s)
	game.highway_style="synk";game.stage_intro_enabled=false;game.synk_note_design="pill";game.synk_highway_design="classic"
	game.start_game(notes,true)
	game.field.world.refresh_highway_look()
	for t in [2.9,3.3]:
		var start=Time.get_ticks_msec()
		while game.song_time<t and Time.get_ticks_msec()-start<15000: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://recordings/highway_designs/pill_slides_%s.png"%str(t))
		print("captured ",t)
	quit(0)
