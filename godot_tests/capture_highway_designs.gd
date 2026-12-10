extends SceneTree
# Still frames of every SYNK mode highway design during autoplay: recordings/highway_designs/<key>.png
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1280,720)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	var notes=[]
	for i in 64: notes.append(SynkChart.note(2.0+i*.25,[0,4,8,12,2,6,10,1,5,9,3,7,11][i%13]))
	for key in (OS.get_cmdline_user_args() if OS.get_cmdline_user_args().size()>0 else game.SYNK_HIGHWAY_DESIGNS.keys()):
		game.highway_style="synk";game.stage_intro_enabled=false
		# "vinyl_mode": the whole Vinyl mode stage; anything else is a SYNK highway design.
		game.vinyl_mode=key=="vinyl_mode"
		if key!="vinyl_mode": game.synk_highway_design=key
		game.start_game(notes.duplicate(true),true)
		var world=game.field.world
		world.refresh_highway_look()
		var start=Time.get_ticks_msec()
		while game.song_time<4.1 and Time.get_ticks_msec()-start<15000: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://recordings/highway_designs/"+key+".png")
		print("captured ",key," at ",game.song_time)
		game.set_mode("menu");await process_frame
	game.vinyl_mode=false
	quit(0)
