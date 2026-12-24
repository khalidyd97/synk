extends SceneTree
# A perfect player: plays real charts frame by frame with touches exactly on each note (taps, holds
# held to their end, slides followed along their path, flicks swiped up) and reports every judgment
# that is not the best. With perfect input, a MISS or a GOOD means the game misjudged a touch.
#   godot --path . -s godot_tests/bot_play.gd -- <chart.json> [...] [--imported] [--fps 60] [--jitter ms] [--fx scene]
var game
var fps := 60.0
var jitter_ms := 0.0
var imported := false
var fx := ""
var lane_off := 0.0
var up_off := 0.0
var lag := 0.0
var early_lift := 0.0
var rng := RandomNumberGenerator.new()

func freeze(node: Node):
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

var side := 1.0
func lane_point(lane: float, off: float = 0.0) -> Vector2:
	var world = game.field.world
	if up_off > 0.0:
		# Where the note is drawn this far (seconds) before it reaches the line.
		return game.field.project(clampf(lane + off, 0.0, 12.0), up_off / game.note_travel_seconds()) / Vector2(game.field.viewport.size)
	return world.camera.unproject_position(world.warp_point(Vector3(world.note_x(clampf(lane + off, 0.0, 12.0)), .035, 0))) / Vector2(game.field.viewport.size)

func _initialize(): run.call_deferred()

func run():
	var files: Array = []
	var args = OS.get_cmdline_user_args()
	var i = 0
	while i < args.size():
		var a = args[i]
		if a == "--imported": imported = true
		elif a == "--fps": i += 1; fps = float(args[i])
		elif a == "--jitter": i += 1; jitter_ms = float(args[i])
		elif a == "--fx": i += 1; fx = args[i]
		elif a == "--lane-off": i += 1; lane_off = float(args[i])
		elif a == "--up": i += 1; up_off = float(args[i])
		elif a == "--lag": i += 1; lag = float(args[i])
		elif a == "--early-lift": i += 1; early_lift = float(args[i])
		else: files.append(a)
		i += 1
	rng.seed = 7
	AudioServer.set_bus_mute(0, true)
	root.size = Vector2i(1080, 2340) / 2
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	var total_bad = 0
	for path in files: total_bad += await play(path)
	print("BOT TOTAL non-perfect judgments: %d" % total_bad)
	game.queue_free(); await process_frame; quit(0)

func play(path: String) -> int:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	var notes: Array = data.notes
	game.stage_intro_enabled = false
	game.ssrg_touch_sync_ms = 0.0; game.synk_touch_sync_ms = 0.0
	if imported:
		game.ssrg_playable_run = true; game.ssrg_forced_run = false; game.ssrg_lane_count = 13
	else:
		game.ssrg_playable_run = false; game.ssrg_forced_run = false
	game.song = {"id": "bot", "title": "bot"}
	game.start_game(notes, false)
	freeze(game)
	game.countdown = 0; game.gameplay_start_lead = 0; game.start_go_pending = false; game.resume_grace = 0
	var world = game.field.world
	world.prebuilding = false
	game.field.sync_projection_style(); world.apply_camera()
	var live: Array = game.live
	# Plan each note's finger: press, path, release.
	var plans: Array = []
	for entry in live:
		var n: Dictionary = entry.note
		var off = rng.randf_range(-jitter_ms, jitter_ms) / 1000.0
		plans.append({"entry": entry, "press": float(n.time) + off, "end": float(n.time) + float(n.duration), "finger": -1, "state": 0, "flick_step": 0})
	var dt = 1.0 / fps
	var t = float(live[0].note.time) - 1.0 if not live.is_empty() else 0.0
	var last = 0.0
	for p in plans: last = maxf(last, float(p.end))
	var used: Dictionary = {}
	var bad: Array = []
	var counts_before: Dictionary = game.judgment_counts.duplicate()
	var plan_cursor = 0
	if fx != "": world.go_wild(fx, 6.0, {"note": {"kind": "hold", "time": t, "duration": last - t + 2.0}})
	while t <= last + 1.0:
		game.song_time = t; game.visual_song_time = t
		if fx != "":
			world.wild_age = maxf(world.wild_age, 0.0) + dt
			world.update_ssrg_warp()
		var releases: Array = []; var presses: Array = []; var moves: Array = []
		for k in range(plan_cursor, plans.size()):
			var p: Dictionary = plans[k]
			if p.press > t + dt * .5 + .5: break
			var n: Dictionary = p.entry.note
			if p.state == 0 and t >= p.press - dt * .5:
				p.state = 1; presses.append(p)
			elif p.state == 1:
				var finish = (p.end - early_lift if early_lift > 0.0 else p.end + lag + dt) if n.kind in ["hold", "slide"] else p.press + dt * 2.5
				if n.kind == "flick": finish = p.press + dt * 3.5
				if t >= finish - dt * .5: p.state = 2; releases.append(p)
				else: moves.append(p)
		while plan_cursor < plans.size() and plans[plan_cursor].state == 2: plan_cursor += 1
		for p in releases:
			var n: Dictionary = p.entry.note
			var at = lane_point(SynkChart.lane_at(n, t - lag), p.get("off", 0.0))
			if n.kind == "flick": at.y -= .02 * 4
			game.pointer_event(p.finger, at, false, true, false)
			used.erase(p.finger)
		for p in presses:
			side = -side
			var id = 0
			while used.has(id): id += 1
			used[id] = true; p.finger = id
			p.off = lane_off * side
			game.pointer_event(id, lane_point(float(p.entry.note.lane), p.off), true, false, false)
		for p in moves:
			var n: Dictionary = p.entry.note
			var at = lane_point(SynkChart.lane_at(n, t - lag), p.get("off", 0.0))
			if n.kind == "flick": p.flick_step += 1; at.y -= .02 * p.flick_step
			game.pointer_event(p.finger, at, false, false, false)
		var before = game.judgment_counts.duplicate()
		var done_before: Dictionary = {}
		for k in range(maxi(0, plan_cursor - 40), mini(plans.size(), plan_cursor + 40)):
			done_before[plans[k].entry.key] = plans[k].entry.done
		game.update_game()
		for grade in ["MISS", "GOOD"]:
			if int(game.judgment_counts[grade]) > int(before[grade]):
				var near: Array = []
				for k in range(maxi(0, plan_cursor - 40), mini(plans.size(), plan_cursor + 40)):
					var e = plans[k].entry
					if absf(float(e.note.time) - t) < 3.0 or (float(e.note.time) < t and float(e.note.time) + float(e.note.duration) > t - .5):
						if e.done and not done_before.get(e.key, false) or e.get("missed_at", -1.0) == t: near.append("%s %s@%.3f dur %.2f lane %.1f→%.1f started=%s" % [e.key, e.note.kind, float(e.note.time), float(e.note.duration), float(e.note.lane), float(e.note.get("end_lane", e.note.lane)), e.started])
				bad.append("t=%.3f %s ×%d  %s" % [t, grade, int(game.judgment_counts[grade]) - int(before[grade]), "; ".join(near)])
		t += dt
	var c = game.judgment_counts
	print("BOT %s%s fps=%d jitter=%dms fx=%s notes=%d  P=%d G=%d Good=%d MISS=%d combo=%d/%d" % [path.get_file(), " (imported)" if imported else "", fps, jitter_ms, fx, live.size(), c.PERFECT, c.GREAT, c.GOOD, c.MISS, game.max_combo, game.judged])
	for line in bad.slice(0, 25): print("   ", line)
	if bad.size() > 25: print("   ... %d more" % (bad.size() - 25))
	return int(c.MISS) + int(c.GOOD)
