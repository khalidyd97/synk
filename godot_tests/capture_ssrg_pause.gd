extends SceneTree
# A still of the SSRG pause popup over an imported SSRG run: recordings/ssrg_compare/pause.png (1280x720).
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1280,720)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	var notes=[]
	for i in 40: notes.append(SynkChart.note(2.0+i*.25,[0,4,8,12][i%4]))
	game.ssrg_playable_run=true;game.ssrg_lane_count=4;game.highway_style="ssrg"
	game.field.world.refresh_highway_look()
	game.start_game(notes,false)
	var start=Time.get_ticks_msec()
	while game.song_time<3.0 and Time.get_ticks_msec()-start<20000: await process_frame
	game.toggle_pause()
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/ssrg_compare/pause.png")
	var flow=[game.skd_flow]
	if not flow.is_empty():
		flow[0].buttons.pause_lobby.pressed.emit()
		for i in 30: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://recordings/ssrg_compare/pause_leave.png")
	print("captured pause, mode ",game.mode)
	quit(0)
