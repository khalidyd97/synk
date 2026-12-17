extends SceneTree
# Circle notes landing in their hit marks: recordings/pill/circle_marks.png
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1560,720)
	var g=load("res://scenes/main.tscn").instantiate();root.add_child(g)
	await process_frame;await process_frame
	var notes=[]
	for lane in [1,4,8,11]: notes.append(SynkChart.note(2.0,lane,"tap"))
	g.highway_style="synk";g.stage_intro_enabled=false;g.synk_note_design="circle";g.synk_highway_design="classic"
	g.start_game(notes,false)
	g.field.world.refresh_highway_look()
	for t in [1.94]:
		var start=Time.get_ticks_msec()
		while g.song_time<t and Time.get_ticks_msec()-start<15000: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://recordings/pill/circle_marks_%s.png"%str(t))
	print("captured")
	quit(0)
