extends SceneTree
# The song's background blended into SYNK mode's stage: recordings/synk_background/<case>.png
# Pass a background image path after "--"; without one only the album art case is captured.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1560,720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/synk_background"))
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	var cases=[["album_art",game.ECLIPSE_COVER,true]]
	var args=OS.get_cmdline_user_args()
	if args.size()>0:
		var image=Image.new()
		if image.load(args[0])==OK: cases.push_front(["background",ImageTexture.create_from_image(image),false])
	for c in cases:
		for design in ["classic","horizon"]:
			var notes=[]
			for i in 8:
				notes.append(SynkChart.note(2.0+i*.4,[2,6,10,4,8,1,11,6][i],"tap"))
			var h=SynkChart.note(2.2,8,"hold");h.duration=1.2;notes.append(h)
			game.highway_style="synk";game.stage_intro_enabled=false;game.synk_note_design="pill";game.synk_highway_design=design
			game.start_game(notes,true)
			game.field.world.set_cover(c[1],Color.WHITE,c[2])
			game.field.world.refresh_highway_look()
			var start=Time.get_ticks_msec()
			while game.song_time<2.6 and Time.get_ticks_msec()-start<15000: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://recordings/synk_background/%s_%s.png"%[c[0],design])
			print("captured ",c[0]," ",design)
	quit(0)
