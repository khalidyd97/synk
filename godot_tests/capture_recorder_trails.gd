extends SceneTree
# Recorder trail edges: a take with a hold and curved slides while recording, once on the SYNK stage
# and once on the stock SSRG highway. Writes recordings/recorder_trails/<style>.png. Prefs restored.
# Run with a window (no --headless), with APPDATA pointed at a scratch folder so real drafts stay out.
func _initialize() -> void: run.call_deferred()

func slide(at: float, points: Array, dur: float) -> Dictionary:
	var n = SynkChart.note(at, int(points[0][1]), "slide"); n.duration = dur
	n.path = []
	for p in points: n.path.append({"offset": float(p[0]), "lane": float(p[1])})
	n.end_lane = int(points[-1][1])
	return n

func hide_login(node: Node) -> void:
	var script = node.get_script()
	if script and str(script.resource_path).ends_with("app_login.gd") and (node is CanvasItem or node is CanvasLayer): node.visible = false
	for child in node.get_children(): hide_login(child)

func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size = Vector2i(2000, 921)
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://recordings/recorder_trails"))
	for style in OS.get_cmdline_user_args() if not OS.get_cmdline_user_args().is_empty() else ["synk", "ssrg"]:
		var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
		# Past the start-up intro (about 2.6 s).
		await create_timer(3.5).timeout
		game.recorder.set_process(false); game.stage_intro_enabled = false
		game.highway_style = style
		if style == "synk": game.synk_note_design = "pill"; game.synk_highway_design = "horizon"
		game.open_editor(); game.open_chart(0)
		game.document.load_notes([SynkChart.note(6, 2)], {"bpm": 120.0, "beat_offset": 0.0})
		game.refresh_editor(); game.seek_to(8)
		game.record_here(); game.countdown = 0; game.countdown_label.visible = false; game.countdown_ring.visible = false
		var hold = SynkChart.note(9.6, 1, "hold"); hold.duration = 1.4
		game.capture.notes = [hold,
			slide(9.7, [[0, 3], [.5, 6], [1.0, 3], [1.5, 6]], 1.5),
			slide(9.8, [[0, 8], [.7, 11], [1.4, 9]], 1.4),
			slide(10.0, [[0, 12], [.3, 12], [.5, 7], [1.1, 7]], 1.1)]
		game.song_time = 11.3; game.visual_song_time = 11.3; game.visual_clock_ready = true
		game.refresh_arrange_controls()
		game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for _i in 150: await process_frame
		await RenderingServer.frame_post_draw
		# The whole window, with a scratch profile's sign-in screen hidden.
		hide_login(root)
		await process_frame; await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
		img.save_png("res://recordings/recorder_trails/%s.png" % style)
		print("captured ", style, " ", img.get_size())
		print("  mode=", game.mode, " field.visible=", game.field.visible, " in_tree_visible=", game.field.is_visible_in_tree(), " notes=", game.field.world.notes.size() if "notes" in game.field.world else -1, " recorder_colors=", game.uses_recorder_colors(), " skd_surface=", game.uses_skd_recorder_surface())
		var w = game.field.world; var vp = game.field.viewport
		var cam = vp.get_camera_3d()
		print("  world.visible=", w.visible, " vp.size=", vp.size, " update=", vp.render_target_update_mode, " cam=", cam, " cam_current=", cam.current if cam else null, " disable_3d=", vp.disable_3d, " own_world=", vp.own_world_3d)
		var shown = 0; var total = 0
		for c in w.get_children():
			if c is Node3D: total += 1; shown += int(c.is_visible_in_tree())
		print("  world 3d children shown ", shown, "/", total, " ssrg_theme.active=", w.ssrg_theme.active if w.get("ssrg_theme") else null)
		var fimg: Image = game.field.viewport.get_texture().get_image(); fimg.convert(Image.FORMAT_RGB8); fimg.save_png("res://recordings/recorder_trails/%s_field.png" % style)
		game.queue_free(); await process_frame; await process_frame
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	quit(0)
