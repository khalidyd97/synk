extends SceneTree
# Frame cost of the screens outside play: opens each in turn on a phone-sized window with vsync off
# and reports the slowest frame while it opens (a freeze you feel as a stall) and the steady frame
# time once it is open (wall clock, so drawing counts). Run with a window and a scratch APPDATA
# holding a copy of the user's songs (it opens charts and the recorder).
#   godot --path . -s godot_tests/bench_screens.gd -- [--size 2532x1170] [--only settings,library,ssrg,editor,recorder,play]
#       [--profile "pause menu;chart library"]
var game
var only: Array = []
var rows: Array = []
var profiled: Array = []   # --profile "name;name": these screens are broken down (profile())

func _initialize(): run.call_deferred()

func hide_login(node: Node) -> void:
	var script = node.get_script()
	if script and str(script.resource_path).ends_with("app_login.gd") and (node is CanvasItem or node is CanvasLayer): node.visible = false
	for child in node.get_children(): hide_login(child)

# Times the frames after an action: the worst of the first `settle` (the opening) and the median of
# the next `steady` frames.
func measure(name: String, settle: int = 40, steady: int = 150) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0
	var opening: Array = []; var after: Array = []
	var t0 = Time.get_ticks_usec()
	for k in settle + steady:
		await process_frame
		var t1 = Time.get_ticks_usec(); var ms = (t1 - t0) / 1000.0; t0 = t1
		if k < settle: opening.append(ms)
		else: after.append(ms)
		if k == 2: hide_login(root)
		if k < 6 and ms > 60.0: print("SCREEN   frame %d took %.0f ms" % [k, ms])
	after.sort()
	var first_three = opening.slice(0, 3).reduce(func(a, b): return a + b, 0.0)
	var row = "%-28s opening: first 3 frames %6.0f ms, worst %5.0f ms | open: median %5.2f ms, p90 %5.2f ms | draws %d | mode %s" % [
		name, first_three, opening.max(), after[after.size() / 2], after[int(after.size() * .9)],
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), game.mode]
	rows.append(row); print("SCREEN ", row)
	if profiled.has(name): await profile(name)

func wanted(name: String) -> bool: return only.is_empty() or only.has(name)

func median(count: int) -> float:
	var walls: Array = []
	var t0 = Time.get_ticks_usec()
	for k in count:
		await process_frame
		var t1 = Time.get_ticks_usec(); walls.append((t1 - t0) / 1000.0); t0 = t1
	walls.sort()
	return walls[walls.size() / 2]

# What an open screen spends its frame on: each script's processing switched off, each shader-drawn
# or animated piece hidden, and each render view stopped, one at a time.
func profile(label: String) -> void:
	var processing: Dictionary = {}
	var drawn: Array = []
	var views: Array = []
	var walk = func(node: Node, again: Callable) -> void:
		if node.is_processing():
			var script = node.get_script()
			var key = script.resource_path.get_file() if script else node.get_class()
			if not processing.has(key): processing[key] = []
			processing[key].append(node)
		if node is SubViewport and node.render_target_update_mode != SubViewport.UPDATE_DISABLED: views.append(node)
		if node is CanvasItem and node.visible and node.is_visible_in_tree() and node != game and (node.material is ShaderMaterial or node is GPUParticles2D or node is CPUParticles2D):
			drawn.append(node)
		for child in node.get_children(): again.call(child, again)
	walk.call(root, walk)
	var base = await median(150)
	print("PROFILE %s: %.2f ms; processing %d scripts, %d shader pieces, %d views" % [label, base, processing.size(), drawn.size(), views.size()])
	var results: Array = []
	for key in processing:
		for n in processing[key]: n.set_process(false)
		var off = await median(90)
		for n in processing[key]: if is_instance_valid(n): n.set_process(true)
		results.append([off - base, "script %s x%d" % [key, processing[key].size()]])
	for item in drawn:
		item.visible = false
		var off = await median(90)
		if is_instance_valid(item): item.visible = true
		var shader = item.material.shader.resource_path.get_file() if item.material is ShaderMaterial and item.material.shader else item.get_class()
		results.append([off - base, "hide %s (%s) %s" % [item.name, shader, item.get("size") if item is Control else ""]])
	for v in views:
		var m = v.render_target_update_mode
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var off = await median(90)
		v.render_target_update_mode = m
		results.append([off - base, "stop view %s %s" % [str(v.get_path()).right(60), v.size]])
	results.sort_custom(func(a, b): return a[0] < b[0])
	for r in results.slice(0, 12): print("  %+6.2f ms  %s" % r)

func run():
	var args = Array(OS.get_cmdline_user_args())
	var size = Vector2i(2532, 1170)
	var at = args.find("--size")
	if at >= 0: var s = args[at + 1].split("x"); size = Vector2i(int(s[0]), int(s[1]))
	at = args.find("--profile")
	if at >= 0: profiled = Array(args[at + 1].split(";"))
	at = args.find("--only")
	if at >= 0: only = Array(args[at + 1].split(","))
	root.size = size
	AudioServer.set_bus_mute(0, true)
	var t0 = Time.get_ticks_usec()
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	print("SCREEN startup: main scene built in %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	await measure("lobby (after start)", 240, 150)
	game.stage_intro_enabled = false
	if wanted("settings"):
		game.open_lobby_settings(); await measure("settings: open")
		var panel = game.settings_panel
		for page in panel.SUBPAGES:
			panel.show_page(page, false)
			for section in panel.SUBPAGES[page]:
				var a = Time.get_ticks_usec(); panel.show_section(section, false)
				print("SCREEN   (switching to %s/%s ran %.0f ms of script)" % [page, section, (Time.get_ticks_usec() - a) / 1000.0])
				await measure("settings: %s/%s" % [page, section], 30, 90)
		game.close_lobby_settings(); await measure("lobby (settings closed)", 30, 90)
	if wanted("library"):
		game.set_mode("library"); await measure("chart library")
		game.set_mode("menu"); await measure("lobby (back)", 30, 90)
	if wanted("ssrg"):
		game.open_ssrg_playables(); await measure("SSRG song select")
		game.close_ssrg_playables(); await measure("lobby (back)", 30, 90)
	if wanted("editor"):
		game.open_editor(); game.open_chart(0); await measure("chart studio")
	if wanted("recorder"):
		if game.mode != "editor": game.open_editor(); game.open_chart(0); await measure("chart studio")
		game.recorder.set_process(false)
		var a = Time.get_ticks_usec(); game.record_here()
		print("SCREEN   (opening the recorder ran %.0f ms of script)" % ((Time.get_ticks_usec() - a) / 1000.0))
		await measure("recorder (recording)")
		game.toggle_arrange(); await measure("recorder (correct mode)")
		game.stop_take(); for i in 10: await process_frame
		if game.mode == "paused": game.return_home()
		game.set_mode("menu"); await measure("lobby (back)", 30, 90)
	if wanted("play"):
		var notes = []
		for i in 40: notes.append(SynkChart.note(2.0 + i * .25, i % 13))
		game.highway_style = "synk"
		game.start_game(notes, true); await measure("play (loading + start)", 240, 150)
		game.set_mode("paused"); await measure("pause menu")
		game.open_lobby_settings(); await measure("settings over pause")
		game.close_lobby_settings()
		game.set_mode("play"); await measure("play (resumed)", 60, 90)
		# To the end of the song: the results screen.
		var end = game.length() - .4
		game.song_time = end; game.visual_song_time = end
		if game.audio.playing: game.audio.seek(end)
		var waited = 0
		while game.mode != "results" and waited < 900: await process_frame; waited += 1
		await measure("results")
	print("SCREENS done")
	game.queue_free(); await process_frame; quit(0)
