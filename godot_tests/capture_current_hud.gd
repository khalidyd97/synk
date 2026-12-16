extends SceneTree
# The Current skin's HUD (SKD's) beside Old's, mid-song with auto play:
# recordings/ssrg_compare/current_hud.png (Current on top, Old below). Preferences are restored.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size=Vector2i(1280,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	# Unified UI off/on for this run: cmdline "unified=0" shows SKD's own art.
	if "unified=0" in OS.get_cmdline_user_args():game.change_unified_ui(false)
	var shots=[]
	for look in ["","old"]:
		var notes=[]
		for i in 80: notes.append(SynkChart.note(2.0+i*.25,[0,4,8,12][i%4]))
		game.ssrg_playable_run=true;game.ssrg_lane_count=4;game.highway_style="ssrg"
		game.change_ssrg_look(look)
		game.start_game(notes,true)
		var start=Time.get_ticks_msec()
		while game.song_time<12.0 and Time.get_ticks_msec()-start<20000: await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
		game.set_mode("menu")
		for i in 5: await process_frame
	var out=Image.create(1280,1440,false,Image.FORMAT_RGBA8)
	for i in 2:
		var shot:Image=shots[i];shot.convert(Image.FORMAT_RGBA8);out.blit_rect(shot,Rect2i(0,0,1280,720),Vector2i(0,720*i))
	out.save_png("res://recordings/ssrg_compare/current_hud%s.png" % ("_skd" if "unified=0" in OS.get_cmdline_user_args() else ""))
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("captured current hud, unified ",SsrgGameArt.unified)
	quit(0)
