extends SceneTree
# The Pill slide connectors (flush collars) on a zig-zag slide: recordings/pill/connector_<time>.png
const TIMES=[1.9,2.3,2.7]
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1280,720)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	# One long zig-zag slide on the left, with a connector at every bend, away from the combo text.
	var lanes=[2.0,5.0,2.0,5.0,2.0,5.0]
	var s=SynkChart.note(2.0,2,"slide");s.duration=1.5;s.ssrg_path=true;s.end_lane=5
	s.path=[]
	for i in lanes.size(): s.path.append({"offset":i*.3,"lane":lanes[i]})
	s.checkpoints=[.3,.6,.9,1.2]
	game.highway_style="synk";game.stage_intro_enabled=false;game.synk_note_design="pill";game.synk_highway_design="classic"
	game.start_game([s],true)
	game.field.world.refresh_highway_look()
	for t in TIMES:
		var start=Time.get_ticks_msec()
		while game.song_time<t and Time.get_ticks_msec()-start<15000: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://recordings/pill/connector_%s.png"%str(t))
		print("captured ",t)
	quit(0)
