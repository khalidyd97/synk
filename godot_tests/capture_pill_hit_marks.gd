extends SceneTree
# Pill hit marks in the outermost lanes: recordings/pill/hit_marks_<design>_<width>.png
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	for width in [1280,1560]:
		root.size=Vector2i(width,720)
		for design in ["horizon","classic"]:
			var notes=[]
			for lane in [0,12,3,9]: notes.append(SynkChart.note(2.0,lane,"tap"))
			game.highway_style="synk";game.stage_intro_enabled=false;game.synk_note_design="pill";game.synk_highway_design=design
			game.start_game(notes,true)
			game.field.world.refresh_highway_look()
			var start=Time.get_ticks_msec()
			while game.song_time<1.85 and Time.get_ticks_msec()-start<15000: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://recordings/pill/hit_marks_%s_%d.png"%[design,width])
			print("captured ",design," ",width)
	quit(0)
