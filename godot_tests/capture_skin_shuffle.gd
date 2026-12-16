extends SceneTree
# Stills of Shuffle skin in one run: before a change, at the dim, and after
# (recordings/ssrg_compare/shuffle_before.png, shuffle_dim.png, shuffle_after.png). Preferences are restored.
func _initialize() -> void: run.call_deferred()
func shot(name:String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/ssrg_compare/"+name+".png")
func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size=Vector2i(1280,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	var notes=[]
	for i in 80: notes.append(SynkChart.note(2.0+i*.25,[0,4,8,12][i%4]))
	game.ssrg_playable_run=true;game.ssrg_lane_count=4;game.highway_style="ssrg"
	game.change_ssrg_look("shuffle")
	game.start_game(notes,true)
	game.shuffle_look="sbts";game.apply_shuffle_look("sbts")
	var start=Time.get_ticks_msec()
	while game.song_time<4.0 and Time.get_ticks_msec()-start<20000: await process_frame
	await shot("shuffle_before")
	game.shuffle_to("pledis")
	for i in 5: await process_frame
	await shot("shuffle_dim")
	for i in 30: await process_frame
	await shot("shuffle_after")
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("captured shuffle")
	quit(0)
