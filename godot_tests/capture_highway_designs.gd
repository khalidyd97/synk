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
		game.highway_style="ssrg" if key=="ssrg" else "synk";game.stage_intro_enabled=false
		# "ssrg": the SSRG stage; "glass" / "glass_horizon": SYNK mode's Glass notes on the Classic /
		# Horizon highway; anything else is a SYNK highway design.
		var glass:bool=key.begins_with("glass") or key.begins_with("champagne") or key.begins_with("pill") or key.begins_with("circle")
		game.synk_note_design=key.split("_")[0] if glass else "disc"
		if glass: game.synk_highway_design="horizon" if key.ends_with("_horizon") else "classic"
		elif key!="ssrg": game.synk_highway_design=key
		var run_notes=notes.duplicate(true)
		# The SSRG capture mixes in holds so the hold head and tail show too.
		if key=="ssrg" or glass:
			for i in range(1,run_notes.size(),4): run_notes[i].kind="hold";run_notes[i].duration=.6
			for i in range(3,run_notes.size(),4): run_notes[i].kind="flick"
		game.start_game(run_notes,true)
		var world=game.field.world
		world.refresh_highway_look()
		var start=Time.get_ticks_msec()
		while game.song_time<4.1 and Time.get_ticks_msec()-start<15000: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://recordings/highway_designs/"+key+".png")
		print("captured ",key," at ",game.song_time)
		game.set_mode("menu");await process_frame
	quit(0)
