class_name SynkVariantSamples
extends RefCounted
# Short sample charts for the new note types, one per group, with a caption for each part.
# Used to record the demo videos; times are on a 128 BPM grid.
const BEAT = 60.0/128.0

static func tap(at: float, lane: float, variant: String = "") -> Dictionary:
	var n = SynkChart.note(at, 0, "tap"); n.lane = lane; n.end_lane = lane
	if variant != "": n.variant = variant
	return n

static func hold(at: float, lane: float, beats: float, variant: String = "") -> Dictionary:
	var n = SynkChart.note(at, 0, "hold"); n.lane = lane; n.end_lane = lane; n.duration = beats*BEAT
	if variant != "": n.variant = variant
	return n

static func slide(at: float, points: Array, variant: String = "", curved: bool = false) -> Dictionary:
	# points: [beat offset, lane] pairs from the head.
	var n = SynkChart.note(at, 0, "slide")
	n.lane = float(points[0][1]); n.end_lane = float(points[-1][1]); n.duration = float(points[-1][0])*BEAT
	n.path = []
	for i in points.size():
		var p = {"lane":float(points[i][1]),"offset":float(points[i][0])*BEAT}
		if curved and i > 0 and i < points.size()-1: p.curve = true
		n.path.append(p)
	SynkChart.sync_connectors(n)
	if variant != "": n.variant = variant
	return n

static func flick(at: float, lane: float, dir: String) -> Dictionary:
	var n = SynkChart.note(at, 0, "flick"); n.lane = lane; n.end_lane = lane
	n.variant = "dir"; n.flick_dir = dir
	return n

static func tilt(at: float, right: bool) -> Dictionary:
	return tap(at, SynkChart.MAX_LANE if right else 0, "tilt")

const GROUPS = 5
static func group(index: int) -> Dictionary:
	match index:
		1: return timing_twists()
		2: return movement()
		3: return hold_variants()
		4: return risk_and_reward()
		5: return tilt_notes()
	return {}

# Every group back to back in one chart, each starting on a beat of Eclipse's 128 BPM demo
# track, with about three seconds between groups (room for the next caption).
static func all_in_one() -> Dictionary:
	var notes: Array = []; var captions: Array = []
	var start_beat = 4.0
	for index in range(1, GROUPS+1):
		var sample = group(index)
		var shift = start_beat*BEAT - 3.0
		for n in sample.notes:
			var copy: Dictionary = n.duplicate(true); copy.time = float(copy.time) + shift; notes.append(copy)
		for c in sample.captions:
			var cap: Dictionary = c.duplicate(); cap.at = float(cap.at) + shift; captions.append(cap)
		start_beat = ceilf((float(sample.end) + shift)/BEAT)
	notes.sort_custom(func(a, b): return float(a.time) < float(b.time))
	return {"name":"New notes demo","notes":notes,"captions":captions,"end":start_beat*BEAT}

# A whole Eclipse chart about tilt notes, on the 128 BPM grid, in six sections that build up.
# Sides never swap less than two beats apart (a tilt takes a moment), and never both at once.
static func tilt_chart() -> Dictionary:
	var notes: Array = []
	# 1. Warm-up: one tilt every four beats, left then right, nothing else to do.
	for k in 8: notes.append(tilt((8+k*4)*BEAT, k%2 == 1))
	# 2. A tap on the road between each tilt.
	for k in 8:
		var beat = 40+k*4
		notes.append(tilt(beat*BEAT, k%2 == 0))
		notes.append(tap((beat+2)*BEAT, [4,8,5,7,3,9,6,6][k]))
	# 3. Twice as often: a tilt every two beats, a tap on the beat between.
	for k in 16:
		var beat = 72+k*2
		notes.append(tilt(beat*BEAT, k%2 == 1))
		notes.append(tap((beat+1)*BEAT, [5,7,4,8,6,6,3,9,5,7,4,8,6,6,2,10][k]))
	# 4. Lean: stay tilted through two notes on a side, while a hold runs on the road.
	for k in 8:
		var beat = 104+k*4
		var right = k%2 == 1
		notes.append(hold(beat*BEAT, 3 if right else 9, 3.0))
		notes.append(tilt((beat+1)*BEAT, right)); notes.append(tilt((beat+2)*BEAT, right))
	# 5. Together: each tilt lands with a tap, and a tap in the middle follows.
	for k in 16:
		var beat = 136+k*2
		var right = k%2 == 0
		notes.append(tilt(beat*BEAT, right)); notes.append(tap(beat*BEAT, 4 if right else 8))
		notes.append(tap((beat+1)*BEAT, 6))
	# 6. Finale: tilts every two beats with a quick pair of taps between, then a last hold
	# with a tilt each way.
	for k in 12:
		var beat = 168+k*2
		notes.append(tilt(beat*BEAT, k%2 == 1))
		notes.append(tap((beat+1)*BEAT, [4,8][k%2])); notes.append(tap((beat+1.5)*BEAT, [7,5][k%2]))
	notes.append(hold(192*BEAT, 6, 4.0))
	notes.append(tilt(193*BEAT, false)); notes.append(tilt(195*BEAT, true))
	notes.sort_custom(func(a, b): return float(a.time) < float(b.time))
	return {"name":"Tilt notes","notes":notes}

static func timing_twists() -> Dictionary:
	var notes: Array = []; var captions: Array = []
	var t = 3.0
	captions.append({"at":t-1.6,"title":"Double tap","hint":"Tap twice: on the beat, then a quarter beat later"})
	for k in 6:
		var lane = [3,9,6,2,10,6][k]
		notes.append(tap(t+k*2*BEAT, lane, "double")); notes.append(tap(t+k*2*BEAT+BEAT*.5, lane, "double"))
	t += 14*BEAT
	captions.append({"at":t-1.6,"title":"Charge note","hint":"Hold it down, let go exactly as the ring crosses the line"})
	for k in 3:
		notes.append(hold(t+k*4*BEAT, [4,8,6][k], 3.0, "charge"))
		notes.append(tap(t+k*4*BEAT+3*BEAT, [9,3,1][k]))
	t += 14*BEAT
	captions.append({"at":t-1.6,"title":"Ghost note","hint":"It fades out on the way down: hit it from memory and the beat"})
	for k in 10:
		notes.append(tap(t+k*BEAT, [2,4,6,8,10,8,6,4,2,6][k], "ghost"))
	t += 13*BEAT
	captions.append({"at":t-1.6,"title":"Echo note","hint":"A tap that repeats on its own lane, on the rhythm"})
	for k in 3:
		var lane = [3,9,6][k]
		var at = t+k*4*BEAT
		notes.append(tap(at, lane))
		notes.append(tap(at+BEAT, lane, "echo")); notes.append(tap(at+2*BEAT, lane, "echo"))
	t += 13*BEAT
	return {"name":"Timing twists","notes":notes,"captions":captions,"end":t+1.5}

static func movement() -> Dictionary:
	var notes: Array = []; var captions: Array = []
	var t = 3.0
	captions.append({"at":t-1.6,"title":"Directional flick","hint":"Swipe the way the arrow points: a wrong way misses"})
	var dirs = [["left",4],["right",8],["upleft",3],["upright",9],["up",6],["down",6],["left",9],["right",3]]
	for k in dirs.size(): notes.append(flick(t+k*BEAT*1.5, dirs[k][1], dirs[k][0]))
	t += 14*BEAT
	captions.append({"at":t-1.6,"title":"Spin","hint":"Draw circles on the pad until the ring fills"})
	var spin = hold(t, 6, 6.0, "spin"); spin.turns = 3.0; notes.append(spin)
	t += 9*BEAT
	captions.append({"at":t-1.6,"title":"Pinch / spread","hint":"Two fingers slide together, then apart"})
	notes.append(slide(t, [[0,1],[2,5]], "pinch")); notes.append(slide(t, [[0,11],[2,7]], "pinch"))
	notes.append(slide(t+3*BEAT, [[0,5],[2,1]], "pinch")); notes.append(slide(t+3*BEAT, [[0,7],[2,11]], "pinch"))
	t += 8*BEAT
	captions.append({"at":t-1.6,"title":"Swap slide","hint":"Two slides cross over: your hands swap sides"})
	notes.append(slide(t, [[0,2],[3,10]], "swap")); notes.append(slide(t, [[0,10],[3,2]], "swap"))
	notes.append(slide(t+4*BEAT, [[0,4],[2,8]], "swap")); notes.append(slide(t+4*BEAT, [[0,8],[2,4]], "swap"))
	t += 9*BEAT
	return {"name":"Movement","notes":notes,"captions":captions,"end":t+1.5}

static func hold_variants() -> Dictionary:
	var notes: Array = []; var captions: Array = []
	var t = 3.0
	captions.append({"at":t-1.6,"title":"Pulse hold","hint":"Lift and press again on every ring along the trail"})
	for k in 2:
		var h = hold(t+k*6*BEAT, [5,8][k], 4.0, "pulse")
		h.checkpoints = [BEAT, 2*BEAT, 3*BEAT]
		notes.append(h)
	t += 13*BEAT
	captions.append({"at":t-1.6,"title":"Wobble hold","hint":"Follow the trail as it drifts left and right"})
	notes.append(slide(t, [[0,6],[1,7],[2,5],[3,7],[4,5],[5,6]], "wobble", true))
	notes.append(slide(t+6*BEAT, [[0,3],[1,4],[2,2],[3,4],[4,3]], "wobble", true))
	t += 12*BEAT
	captions.append({"at":t-1.6,"title":"Burst hold","hint":"Keep holding, and tap the star with a second finger"})
	for k in 2:
		var at = t+k*6*BEAT
		notes.append(hold(at, [4,8][k], 4.0, "burst"))
		notes.append(tap(at+2*BEAT, [8,4][k], "burst_tap"))
	t += 13*BEAT
	return {"name":"Hold variants","notes":notes,"captions":captions,"end":t+1.5}

static func risk_and_reward() -> Dictionary:
	var notes: Array = []; var captions: Array = []
	var t = 3.0
	captions.append({"at":t-1.6,"title":"Bonus note","hint":"Optional: a hit adds score, a miss costs nothing"})
	for k in 8:
		notes.append(tap(t+k*BEAT, [3,9,3,9,4,8,4,8][k]))
		if k % 2 == 1: notes.append(tap(t+k*BEAT+BEAT*.5, 6, "bonus"))
	t += 11*BEAT
	captions.append({"at":t-1.6,"title":"Fever note","hint":"Hit the whole chain well to start double score"})
	for k in 6:
		var n = tap(t+k*BEAT*.5, [4,5,6,7,8,9][k], "fever"); n.chain = "a"
		if k == 5: n.chain_end = true
		notes.append(n)
	for k in 8: notes.append(tap(t+4*BEAT+k*BEAT*.5, [2,10,4,8,2,10,6,6][k]))
	t += 10*BEAT
	captions.append({"at":t-1.6,"title":"Lane shift","hint":"The band warns you: the pattern moves to the other side"})
	for k in 4: notes.append(tap(t+k*BEAT, [2,3,2,4][k]))
	var shift = tap(t+4.5*BEAT, 6, "shift"); shift.decor = true; notes.append(shift)
	for k in 6: notes.append(tap(t+5*BEAT+k*BEAT, [10,9,10,8,9,10][k]))
	t += 13*BEAT
	return {"name":"Risk and reward","notes":notes,"captions":captions,"end":t+1.5}

static func tilt_notes() -> Dictionary:
	var notes: Array = []; var captions: Array = []
	var t = 3.0
	captions.append({"at":t-1.6,"title":"Tilt note","hint":"Tilt the phone toward the side the note runs down"})
	# One side at a time, then back and forth, with a tap in the middle between them.
	var sides = [false,true,false,true,true,false]
	for k in sides.size():
		var at = t+k*2*BEAT
		notes.append(tilt(at, sides[k]))
		notes.append(tap(at+BEAT, 6))
	t += 13*BEAT
	return {"name":"Tilt notes","notes":notes,"captions":captions,"end":t+1.5}
