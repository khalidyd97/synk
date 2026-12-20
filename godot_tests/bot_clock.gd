extends SceneTree
# Plays a chart in real time (the game's own _process, real audio clock, autoplay) and logs every
# frame's clocks: how far the drawn notes (visual_song_time) move per frame against the wall clock,
# and how far they are from the music heard. Reports stalls, jumps, backward steps and drift.
#   godot --path . -s godot_tests/bot_clock.gd -- <chart.json> [--seconds 30] [--imported] [--input]
var game
var seconds := 30.0
var game_us: Array = []
var world_us: Array = []

func _initialize(): run.call_deferred()

func run():
	var args = OS.get_cmdline_user_args()
	var path = args[0]
	var imported = "--imported" in args
	var input = "--input" in args
	var pause_at = -1.0; var latency = -1.0
	for i in args.size():
		if args[i] == "--seconds": seconds = float(args[i + 1])
		if args[i] == "--pause": pause_at = float(args[i + 1])
		if args[i] == "--latency": latency = float(args[i + 1])
	root.size = Vector2i(540, 1170)
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	for k in 10: await process_frame
	AudioServer.set_bus_volume_db(0, -80)
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	game.stage_intro_enabled = false
	if imported: game.ssrg_playable_run = true; game.ssrg_forced_run = false; game.ssrg_lane_count = 13
	game.start_game(data.notes, not input)
	if latency >= 0.0: game.cached_output_latency = latency
	var paused_at_us = -1
	var resume_rows: Array = []
	var rows: Array = []
	var world = game.field.world
	game.set_process(false); world.set_process(false)
	var prev_tick = Time.get_ticks_usec()
	var start_us = Time.get_ticks_usec()
	var last_visual = -INF; var last_us = start_us
	while (Time.get_ticks_usec() - start_us) / 1e6 < seconds + 8:
		await process_frame
		var tick = Time.get_ticks_usec(); var delta = (tick - prev_tick) / 1e6; prev_tick = tick
		var el = (tick - start_us) / 1e6
		if pause_at > 0 and paused_at_us < 0 and el > pause_at and game.mode == "play" and game.countdown <= 0:
			game.toggle_pause(false); paused_at_us = tick
		elif paused_at_us > 0 and game.mode == "paused" and (tick - paused_at_us) / 1e6 > 1.0:
			game.toggle_pause()
			if latency >= 0.0: game.cached_output_latency = latency
		var t0 = Time.get_ticks_usec(); game._process(delta); var t1 = Time.get_ticks_usec(); world._process(delta); var t2 = Time.get_ticks_usec()
		game_us.append(t1 - t0); world_us.append(t2 - t1)
		var now = Time.get_ticks_usec()
		var playing = game.audio.playing and not game.audio.stream_paused and game.countdown <= 0 and game.gameplay_start_lead <= 0
		rows.append({"proc": Performance.get_monitor(Performance.TIME_PROCESS), "objs": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "us": now, "dt": (now - last_us) / 1e6, "song": game.song_time, "visual": game.visual_song_time, "heard": game.chart_time(), "playing": playing, "lead": game.gameplay_start_lead, "countdown": game.countdown})
		last_us = now
		if paused_at_us > 0 and game.mode == "play" and (game.resume_countdown > 0 and game.resume_countdown < .25 or game.resume_countdown == 0 and resume_rows.size() < 45):
			resume_rows.append("resume_cd=%.3f song=%.4f visual=%.4f heard=%.4f dv=%s playing=%s" % [game.resume_countdown, game.song_time, game.visual_song_time, game.chart_time(), "%.4f" % (game.visual_song_time - float(rows[-2].visual)) if rows.size() > 1 else "-", game.audio.playing and not game.audio.stream_paused])
		if game.mode not in ["play", "paused"]: break
	# Analysis over frames while the music plays.
	var stalls = 0; var backs = 0; var jumps = 0; var worst_rate = 0.0; var drift_max = 0.0; var drift_sum = 0.0; var n = 0
	var notes: Array = []
	for i in range(1, rows.size()):
		var a = rows[i - 1]; var b = rows[i]
		if not (a.playing and b.playing): continue
		var dv = b.visual - a.visual; var dt = b.dt
		n += 1
		var drift = b.visual - b.heard
		drift_max = maxf(drift_max, absf(drift)); drift_sum += drift
		if dv < -.0005: backs += 1; notes.append("back %.4f at %.3f" % [dv, b.song])
		elif dv < dt * .2: stalls += 1; notes.append("stall dv=%.4f dt=%.4f at %.3f" % [dv, dt, b.song])
		elif dv > dt * 1.8 + .004: jumps += 1; notes.append("jump dv=%.4f dt=%.4f at %.3f" % [dv, dt, b.song])
		worst_rate = maxf(worst_rate, absf(dv - dt))
	var procs: Array = []; var draws: Array = []; var nodes_max = 0
	for r in rows:
		if r.playing: procs.append(float(r.proc) * 1000.0); draws.append(int(r.draws)); nodes_max = maxi(nodes_max, int(r.objs))
	procs.sort(); draws.sort()
	if not procs.is_empty(): print("PROCESS ms: median %.2f  p95 %.2f  max %.2f   draw calls median %d max %d   nodes max %d" % [procs[procs.size() / 2], procs[int(procs.size() * .95)], procs[-1], draws[draws.size() / 2], draws[-1], nodes_max])
	for pair in [["game._process", game_us], ["world._process", world_us]]:
		var v: Array = pair[1].slice(300); v.sort()
		if not v.is_empty(): print("%s us: median %d p95 %d max %d" % [pair[0], v[v.size() / 2], v[int(v.size() * .95)], v[-1]])
	print("CLOCK %s frames=%d stalls=%d backs=%d jumps=%d worst |dv-dt|=%.1f ms  visual-heard: max %.1f ms mean %.1f ms" % [path.get_file(), n, stalls, backs, jumps, worst_rate * 1000, drift_max * 1000, (drift_sum / maxf(1, n)) * 1000])
	for line in notes.slice(0, 20): print("   ", line)
	for line in resume_rows: print("   R ", line)
	# The start: from the countdown's end until the music has run a second.
	var shown = 0
	for i in range(1, rows.size()):
		var r = rows[i]
		if r.countdown > 0: continue
		if shown < 40 and r.song < float(data.notes[0].time) + 1.0 and (r.lead < .4 or r.playing):
			print("   start t=%.3f dt=%.4f song=%.4f visual=%.4f heard=%.4f lead=%.3f playing=%s" % [(r.us - start_us) / 1e6, r.dt, r.song, r.visual, r.heard, r.lead, r.playing]); shown += 1
	game.queue_free(); await process_frame; quit(0)
