extends SceneTree
# Autoplay frames of a 4-lane SSRG run (taps, holds, a slide), for side-by-side checks against
# SKD screen recordings: recordings/ssrg_compare/f<N>.png every ~1/30 s from song time 3.6.
# A user argument picks the SSRG look ("old", "sbts"): ... --script ... -- sbts
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	# A second user argument sets the window, e.g. -- sbts 1280x720 for a 16:9 screen.
	var args=OS.get_cmdline_user_args()
	root.size=Vector2i(int(args[1].split("x")[0]),int(args[1].split("x")[1])) if args.size()>1 else Vector2i(1320,606)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	var notes=[]
	var lanes=[0,4,8,12,4,8,0,12]
	for i in 48:
		var t=2.0+i*.2
		var n=SynkChart.note(t,lanes[i%8])
		if i%6==2: n.kind="hold";n.duration=.6
		notes.append(n)
		if i%4==1: notes.append(SynkChart.note(t,(lanes[i%8]+8)%16))
	var s=SynkChart.note(4.1,0,"slide");s.duration=.8;s.end_lane=8;s.ssrg_path=true
	s.path=[{"offset":0.0,"lane":0.0},{"offset":.4,"lane":4.0},{"offset":.8,"lane":8.0}]
	notes.append(s)
	notes.sort_custom(func(a,b):return a.time<b.time)
	var saved_old=game.prefs.get_value("highway","old_ssrg_ui",false)
	var saved_look=game.prefs.get_value("highway","ssrg_look","")
	var look=OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size()>0 else ""
	game.prefs.set_value("highway","old_ssrg_ui",look=="old");game.prefs.set_value("highway","ssrg_look",look)
	game.ssrg_playable_previous_style=game.highway_style
	game.ssrg_playable_run=true;game.ssrg_lane_count=4;game.highway_style="ssrg"
	game.field.world.refresh_highway_look()
	game.start_game(notes,true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/ssrg_compare"))
	var start=Time.get_ticks_msec()
	while game.song_time<3.6 and Time.get_ticks_msec()-start<20000: await process_frame
	for i in 36:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://recordings/ssrg_compare/f%02d.png"%i)
		var t=game.song_time
		while game.song_time<t+1.0/30.0 and Time.get_ticks_msec()-start<30000: await process_frame
	game.prefs.set_value("highway","old_ssrg_ui",saved_old);game.prefs.set_value("highway","ssrg_look",saved_look)
	game.prefs.save("user://preferences.cfg")
	print("captured to ",game.song_time)
	quit(0)
