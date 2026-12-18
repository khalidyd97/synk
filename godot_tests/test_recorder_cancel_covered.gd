extends SceneTree
# Recording setup "New notes over chart notes": a take note recorded on top of a note already in the
# chart is cancelled (capture.gd covered), whatever its type; near misses and the take's own chords
# are kept; with the option off such a note is moved aside as before.
var failures = 0

func x_for(lane: float) -> float: return (lane + .5) / SynkChart.LANES * .86 + .07

func play(c: SynkCapture, id: int, time: float, lane: float, duration := 0.0, to_lane := -1.0, fixed: Array = []) -> Dictionary:
	var p = Vector2(x_for(lane), .8)
	if not c.begin(id, time, p, "auto", fixed, ["tap", "hold", "slide"]): return {}
	if duration > 0.0:
		var end_lane = lane if to_lane < 0 else to_lane
		var steps = 12
		for i in range(1, steps + 1):
			c.move(id, time + duration * i / steps, Vector2(x_for(lerpf(lane, end_lane, float(i) / steps)), .8))
		return c.end(id, time + duration, Vector2(x_for(end_lane), .8))
	return c.end(id, time + .05, p)

func capture(cancel: bool) -> SynkCapture:
	var c = SynkCapture.new(); c.cancel_covered = cancel; c.cover_gap = 2.0; c.minimum_lane_gap = 2.4
	return c

func _initialize() -> void:
	var chart_hold = SynkChart.note(12.0, 8, "hold"); chart_hold.duration = 1.0
	var chart = [SynkChart.note(10.0, 5), chart_hold]

	var c = capture(true)
	expect(play(c, 1, 10.03, 5, 0.0, -1, chart).is_empty() and c.last_covered, "a tap on a chart tap (same moment and lane) is cancelled")
	expect(play(c, 2, 10.02, 5, .4, -1, chart).is_empty() and c.last_covered, "a hold starting on a chart tap is cancelled")
	expect(play(c, 3, 12.5, 8, 0.0, -1, chart).is_empty() and c.last_covered, "a tap on a chart hold's trail is cancelled")
	expect(play(c, 4, 9.5, 5, 1.0, -1, chart).is_empty() and c.last_covered, "a hold whose trail runs over a chart tap is cancelled")
	expect(play(c, 5, 9.4, 2, 1.0, 5, chart).is_empty() and c.last_covered, "a slide that ends over a chart tap is cancelled")
	expect(c.notes.is_empty(), "no cancelled note is kept in the take")

	var far = play(c, 6, 10.03, 10, 0.0, -1, chart)
	expect(not far.is_empty() and int(far.lane) == 10 and not c.last_covered, "a tap far from the chart tap at the same moment is kept where it was played")
	var later = play(c, 7, 10.5, 5, 0.0, -1, chart)
	expect(not later.is_empty(), "a tap in the chart tap's lane at another moment is kept")
	var beside = play(c, 8, 12.5, 1, 0.0, -1, chart)
	expect(not beside.is_empty(), "a tap well beside a chart hold is kept")

	# The take's own chord: two notes together, neither over the chart, both kept and spaced.
	var d = capture(true)
	d.begin(20, 15.0, Vector2(x_for(6), .8), "auto", chart, ["tap", "hold", "slide"])
	d.begin(21, 15.01, Vector2(x_for(6), .8), "auto", chart, ["tap", "hold", "slide"])
	var a = d.end(20, 15.05, Vector2(x_for(6), .8)); var b = d.end(21, 15.06, Vector2(x_for(6), .8))
	expect(not a.is_empty() and not b.is_empty() and absf(float(a.lane) - float(b.lane)) >= 2.0, "the take's own chord is kept and spaced apart")

	# Option off: the old behaviour, moved aside instead of cancelled.
	var e = capture(false)
	var moved = play(e, 30, 10.03, 5, 0.0, -1, chart)
	expect(not moved.is_empty() and int(moved.lane) != 5 and not e.last_covered, "with the option off, a tap on a chart tap is moved aside")

	print("recorder cancel covered failures: ", failures)
	quit(failures)

func expect(ok: bool, what: String) -> void:
	if ok: return
	failures += 1
	push_error("FAIL " + what)
