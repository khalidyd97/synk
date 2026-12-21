extends SceneTree
# Frame cost of real play: autoplays a chart on the SYNK stage with vsync off and times every
# frame (wall clock, so the GPU counts), the scripts (Performance TIME_PROCESS) and draw calls,
# and lists the slow frames with the song time they happened at.
#   godot --path . -s godot_tests/bench_play.gd -- <chart.json> [--design horizon|classic]
#       [--size 2532x1170] [--from 8] [--seconds 20] [--hits 0|1] [--particles 0|1]
#       [--backdrop dust_only|none|...] [--fx scene] [--note pill|disc|...] [--imported]
var game
var world

func _initialize(): run.call_deferred()

func hide_login(node: Node) -> void:
	var script = node.get_script()
	if script and str(script.resource_path).ends_with("app_login.gd") and (node is CanvasItem or node is CanvasLayer): node.visible = false
	for child in node.get_children(): hide_login(child)

func arg(args: Array, key: String, fallback: String) -> String:
	var at = args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback

func median_frame(count: int) -> float:
	var walls: Array = []
	var t0 = Time.get_ticks_usec()
	for k in count:
		if game.mode == "paused": game.set_mode("play", false)
		await process_frame
		var t1 = Time.get_ticks_usec(); walls.append((t1 - t0) / 1000.0); t0 = t1
	walls.sort()
	return walls[walls.size() / 2]

func gather(node: Node, groups: Dictionary, stats: Dictionary) -> void:
	stats.nodes += 1
	if node is VisualInstance3D and node.is_visible_in_tree(): stats.visible3d += 1
	if node is CanvasItem and node.is_visible_in_tree(): stats.visible2d += 1
	if node.is_processing() or node.is_physics_processing():
		var script = node.get_script()
		var key = script.resource_path.get_file() if script else node.get_class()
		if not groups.has(key): groups[key] = []
		groups[key].append(node)
	for child in node.get_children(): gather(child, groups, stats)

# Which scripts' _process costs the frame: each group of processing nodes is switched off for a
# while and the frame time compared (pictures may go wrong meanwhile; only the time counts).
func profile() -> void:
	var groups: Dictionary = {}
	var stats = {"nodes": 0, "visible3d": 0, "visible2d": 0}
	gather(root, groups, stats)
	print("PROFILE nodes %d, visible 3D %d, visible 2D %d" % [stats.nodes, stats.visible3d, stats.visible2d])
	for key in groups: print("  processing: %-34s %d" % [key, groups[key].size()])
	var base = await median_frame(240)
	print("PROFILE all on: %.2f ms" % base)
	# Off-screen render views: every SubViewport that draws, and the cost of all but the stage's.
	var views: Array = []
	var find_views = func(node: Node, again: Callable) -> void:
		if node is SubViewport: views.append(node)
		for child in node.get_children(): again.call(child, again)
	find_views.call(root, find_views)
	var others: Array = []
	for v in views:
		var owner_path = str(v.get_path()).replace(str(game.get_path()), "")
		print("  view %-70s size %s update %d" % [owner_path.right(70), v.size, v.render_target_update_mode])
		if v != game.field.viewport and v.render_target_update_mode != SubViewport.UPDATE_DISABLED: others.append(v)
	var modes = others.map(func(v): return v.render_target_update_mode)
	for v in others: v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var no_views = await median_frame(240)
	for i in others.size(): others[i].render_target_update_mode = modes[i]
	print("PROFILE without the %d other views: %.2f ms (%+.2f)" % [others.size(), no_views, no_views - base])
	# The stage's own drawing: not drawn at all (what is left is scripts, UI and the engine).
	var field_view: SubViewport = game.field.viewport
	var field_mode = field_view.render_target_update_mode
	field_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var no_stage = await median_frame(240)
	field_view.render_target_update_mode = field_mode
	print("PROFILE stage not drawn: %.2f ms (%+.2f)" % [no_stage, no_stage - base])
	# The stage drawn at a tenth of the pixels: the drawing's per-pixel (GPU fill) share.
	var scale_before = field_view.scaling_3d_scale
	field_view.scaling_3d_scale = .3
	var small = await median_frame(240)
	field_view.scaling_3d_scale = scale_before
	print("PROFILE stage at 30%% scale (%s): %.2f ms (%+.2f)" % [field_view.size, small, small - base])
	# Each visible 3D piece of the stage, grouped by its shader, hidden in turn.
	var pieces: Dictionary = {}
	var find_pieces = func(node: Node, again: Callable) -> void:
		if node is GeometryInstance3D and node.is_visible_in_tree():
			var mat = node.material_override
			if mat == null and node is MeshInstance3D and node.mesh and node.mesh.get_surface_count() > 0:
				mat = node.get_active_material(0)
			var key = node.get_class()
			if mat is ShaderMaterial and mat.shader: key = mat.shader.resource_path.get_file() if mat.shader.resource_path != "" else "built " + mat.shader.code.substr(0, 0) + str(mat.shader.get_instance_id())
			elif mat: key = mat.get_class()
			if not pieces.has(key): pieces[key] = []
			pieces[key].append(node)
		for child in node.get_children(): again.call(child, again)
	find_pieces.call(game.field.world, find_pieces)
	var base2 = await median_frame(240)
	for key in pieces:
		for node in pieces[key]: node.visible = false
		var hidden = await median_frame(150)
		for node in pieces[key]:
			if is_instance_valid(node): node.visible = true
		print("PROFILE hide %-40s x%-3d %.2f ms (%+.2f)" % [key, pieces[key].size(), hidden, hidden - base2])
	var stage = world.ssrg_theme.original_stage if world.ssrg_theme else null
	if stage:
		for set_name in ["rails", "rail_overlays"]:
			var set_nodes: Array = stage.get(set_name).filter(func(n): return n.visible)
			for n in set_nodes: n.visible = false
			var without = await median_frame(150)
			for n in set_nodes: n.visible = true
			print("PROFILE hide stage.%s x%d: %.2f ms (%+.2f)" % [set_name, set_nodes.size(), without, without - base2])
	# The 2D side: every visible canvas item drawn with a shader, hidden in turn, then all the
	# interface over the stage at once.
	var canvas: Array = []
	var find_canvas = func(node: Node, again: Callable) -> void:
		if node is CanvasItem and node.is_visible_in_tree() and node.material is ShaderMaterial and not game.field.viewport.is_ancestor_of(node):
			canvas.append(node)
		for child in node.get_children(): again.call(child, again)
	find_canvas.call(root, find_canvas)
	var base3 = await median_frame(240)
	for item in canvas:
		item.visible = false
		var hidden = await median_frame(150)
		item.visible = true
		var shader_name = item.material.shader.resource_path.get_file() if item.material.shader else "?"
		print("PROFILE hide 2D %-28s %-30s %s %.2f ms (%+.2f)" % [item.name.left(28), shader_name, item.get("size") if item is Control else "", hidden, hidden - base3])
	if "--views-only" in OS.get_cmdline_user_args(): return
	for key in groups:
		for node in groups[key]: node.set_process(false); node.set_physics_process(false)
		var off = await median_frame(180)
		for node in groups[key]:
			if is_instance_valid(node): node.set_process(true)
		var again = await median_frame(120)
		print("PROFILE without %-34s %.2f ms (%+.2f), back on %.2f" % [key, off, off - base, again])

# Spikes: the game's, the road's and the hits' scripts run by hand and timed apart, so a slow
# frame shows whether a script or the drawing (the rest of the frame) took the time.
func timeline(seconds: float, whole: bool = false) -> void:
	var fx = world.ssrg_theme
	var parts = [game, world, fx]
	for p in parts: p.set_process(false)
	var rows: Array = []
	var t0 = Time.get_ticks_usec()
	var start = game.song_time
	var last_hits = fx.hits.size()
	var frames = 0
	while ((game.song_time < start + seconds and game.mode in ["play", "paused"]) or (whole and frames < 30)) and frames < 9000:
		if game.mode == "paused" and not whole: game.set_mode("play", false)
		await process_frame
		frames += 1
		var t1 = Time.get_ticks_usec()
		var dt = (t1 - t0) / 1e6
		var times: Array = []
		for p in parts:
			var a = Time.get_ticks_usec(); p._process(dt); times.append((Time.get_ticks_usec() - a) / 1000.0)
		var t2 = Time.get_ticks_usec()
		var total = (t2 - t0) / 1000.0
		rows.append({"total": total, "game": times[0], "world": times[1], "hits": times[2], "rest": total - (times[0] + times[1] + times[2]), "at": game.song_time, "spawned": fx.hits.size() - last_hits, "active": fx.hits.size()})
		last_hits = fx.hits.size()
		t0 = t2
	for key in ["total", "game", "world", "hits", "rest"]:
		var v = rows.map(func(r): return r[key]); v.sort()
		print("TIMELINE %-6s med %6.2f p90 %6.2f p99 %6.2f max %6.1f ms" % [key, v[v.size()/2], v[int(v.size()*.9)], v[int(v.size()*.99)], v.back()])
	var limit = 25.0 if whole else 20.0
	var slow = rows.filter(func(r): return r.total > limit)
	print("TIMELINE frames over %d ms: %d of %d, over 50 ms: %d, ended in mode %s at %.1f s" % [limit, slow.size(), rows.size(), rows.filter(func(r): return r.total > 50.0).size(), game.mode, game.song_time])
	var heavy = rows.duplicate(); heavy.sort_custom(func(x, y): return x.world + x.hits > y.world + y.hits)
	for r in heavy.slice(0, 12):
		print("  scripts spike %.2f s: road %.1f ms, hits %.1f ms (new hits %d, active %d)" % [r.at, r.world, r.hits, r.spawned, r.active])
	for r in slow.slice(0, 40):
		print("  %.2f s: total %.1f = game %.1f + road %.1f + hits %.1f + drawing/other %.1f  (new hits %d, active %d)" % [r.at, r.total, r.game, r.world, r.hits, r.rest, r.spawned, r.active])

func run():
	var args = Array(OS.get_cmdline_user_args())
	var path: String = args[0]
	var design = arg(args, "--design", "classic")
	var s = arg(args, "--size", "2532x1170").split("x")
	var from = float(arg(args, "--from", "8"))
	var seconds = float(arg(args, "--seconds", "20"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(int(s[0]), int(s[1]))
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	for k in 10: await process_frame
	hide_login(root)
	AudioServer.set_bus_volume_db(0, -80)
	game.highway_style = "synk"; game.synk_highway_design = design
	game.synk_note_design = arg(args, "--note", game.synk_note_design)
	game.synk_backdrop_style = arg(args, "--backdrop", game.synk_backdrop_style)
	game.hit_style = "ssrg"; game.hit_color = ""; game.hit_size = 1.0
	game.features.set_effect("Hit flashes", float(arg(args, "--hits", "1")))
	game.features.set_effect("Particles", float(arg(args, "--particles", "1")))
	game.ssrg_playable_run = true; game.ssrg_lane_count = 13
	game.ssrg_forced_run = not "--imported" in args
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	game.stage_intro_enabled = false
	game.start_game(data.notes, true)
	world = game.field.world
	if "--vsync" in args:
		# As on a phone: frames wait for the screen, so a frame over 1.5 refreshes is a visible stutter.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		await timeline(9999.0, true)
		game.queue_free(); await process_frame; quit(0); return
	var waited = 0
	while (game.countdown > 0 or game.gameplay_start_lead > 0 or world.warming) and waited < 3000:
		await process_frame; waited += 1
	# Run to the start of the timed stretch (frames at full speed, unrecorded).
	while game.song_time < from and game.mode in ["play", "paused"]:
		if game.mode == "paused": game.set_mode("play", false)
		await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0
	if "--profile" in args:
		await profile()
		game.queue_free(); await process_frame; quit(0); return
	if "--timeline" in args:
		await timeline(float(arg(args, "--seconds", "20")))
		game.queue_free(); await process_frame; quit(0); return
	var fx = arg(args, "--fx", "")
	var walls: Array = []; var scripts: Array = []; var draws: Array = []
	var slow: Array = []
	var nodes_before = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var start_time = game.song_time
	var t0 = Time.get_ticks_usec()
	while game.song_time < start_time + seconds and game.mode in ["play", "paused"]:
		if game.mode == "paused": game.set_mode("play", false)
		if fx != "" and (world.wild_age < 0.0 or world.wild_age > 2.5): world.go_wild(fx, 6.0, {})
		await process_frame
		var t1 = Time.get_ticks_usec()
		var ms = (t1 - t0) / 1000.0; t0 = t1
		var script_ms = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		walls.append(ms); scripts.append(script_ms)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		if ms > 25.0: slow.append("%.1f ms at %.2f s (scripts %.1f)" % [ms, game.song_time, script_ms])
	var nodes_after = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	if walls.is_empty(): print("BENCH nothing timed (mode %s)" % game.mode); quit(1); return
	var sorted = walls.duplicate(); sorted.sort()
	var ss = scripts.duplicate(); ss.sort()
	var ds = draws.duplicate(); ds.sort()
	var pick = func(a: Array, f: float): return a[mini(a.size() - 1, int(a.size() * f))]
	print("BENCH %s | frame med %.2f p90 %.2f p99 %.2f max %.1f ms | scripts med %.2f p99 %.2f | draws med %d max %d | >25ms %d of %d | nodes %d -> %d" % [
		" ".join(args.slice(1)), pick.call(sorted, .5), pick.call(sorted, .9), pick.call(sorted, .99), sorted.back(),
		pick.call(ss, .5), pick.call(ss, .99), pick.call(ds, .5), ds.back(), slow.size(), walls.size(), nodes_before, nodes_after])
	for line in slow.slice(0, 12): print("  slow ", line)
	game.queue_free(); await process_frame; quit(0)
