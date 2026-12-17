extends SceneTree
# Gem notes on sideways slides: recordings/pill/sideways_<design>.png
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1560,720)
	var g=load("res://scenes/main.tscn").instantiate();root.add_child(g)
	await process_frame;await process_frame
	for design in ["circle","pill"]:
		var notes=[]
		var a=SynkChart.note(2.0,11,"slide");a.duration=.5;a.ssrg_path=true;a.end_lane=1
		a.path=[{"offset":0.0,"lane":11.0},{"offset":.25,"lane":4.0},{"offset":.5,"lane":1.0}];a.checkpoints=[.25];notes.append(a)
		var b=SynkChart.note(2.8,2,"slide");b.duration=.4;b.ssrg_path=true;b.end_lane=10
		b.path=[{"offset":0.0,"lane":2.0},{"offset":.4,"lane":10.0}];notes.append(b)
		g.highway_style="synk";g.stage_intro_enabled=false;g.synk_note_design=design;g.synk_highway_design="horizon"
		g.start_game(notes,true)
		g.field.world.refresh_highway_look()
		var start=Time.get_ticks_msec()
		while g.song_time<1.75 and Time.get_ticks_msec()-start<15000: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://recordings/pill/sideways_%s.png"%design)
		print("captured ",design)
	quit(0)
