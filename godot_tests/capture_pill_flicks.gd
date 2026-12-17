extends SceneTree
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1560,720)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	var notes=[]
	for lane in [1,4,8,11]: notes.append(SynkChart.note(2.0,lane,"flick"))
	game.highway_style="synk";game.stage_intro_enabled=false;game.synk_note_design="pill";game.synk_highway_design="classic"
	game.start_game(notes,true)
	game.field.world.refresh_highway_look()
	var start=Time.get_ticks_msec()
	while game.song_time<1.85 and Time.get_ticks_msec()-start<15000: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/pill/flicks_new_arrow.png")
	print("captured")
	quit(0)
