extends SceneTree
# Gem notes on a small zig-zag slide with connectors: recordings/pill/zigzag_<design>.png.
# The beam must flow smoothly through each connector (solid_trail.gdshader blends level-across to a
# perpendicular miter on the sideways stretches) instead of stepping or notching at the bends.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1560,720)
	var g=load("res://scenes/main.tscn").instantiate();root.add_child(g)
	await process_frame;await process_frame
	for design in ["pill","circle"]:
		var notes=[]
		# a small, tight zig-zag (lanes 5<->8) with a connector at each bend
		var a=SynkChart.note(2.6,5,"slide");a.duration=.9;a.ssrg_path=true;a.end_lane=8
		a.path=[{"offset":0.0,"lane":5.0},{"offset":.3,"lane":8.0},{"offset":.6,"lane":5.0},{"offset":.9,"lane":8.0}]
		a.checkpoints=[.3,.6];notes.append(a)
		g.highway_style="synk";g.stage_intro_enabled=false;g.synk_note_design=design;g.synk_highway_design="classic"
		g.start_game(notes,true)
		g.field.world.refresh_highway_look()
		var start=Time.get_ticks_msec()
		while g.song_time<3.0 and Time.get_ticks_msec()-start<15000: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://recordings/pill/zigzag_%s.png"%design)
		print("captured ",design)
	quit(0)
