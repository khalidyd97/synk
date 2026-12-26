extends Node
# Going over a part again without leaving the recorder.
# Redo 2 bars: drops what was just recorded, from the start of the bar before this one, and records it again
# after the run-up; again during the run-up goes one bar further back. Undo brings the notes back.
# Loop: records the same 2 or 4 bars round and round, from the bar it was turned on in. A round with notes in
# it replaces the round before; a round left empty keeps it. The chart's own notes are never touched.
var game: Control
var bars = 0
var part = Vector2.ZERO
var before: Array = []   # the take as this round began

func bar() -> float: return 4.0 * 60.0 / maxf(1.0, float(game.chart_bpm()))
func bar_start(at: float) -> float:
	return game.chart_offset() + floorf((at - game.chart_offset()) / bar() + .001) * bar()
func inside(n: Dictionary) -> bool: return float(n.time) >= part.x - .001 and float(n.time) < part.y

func ready_to_record() -> bool:
	return game.mode == "record" and not game.arranging and game.recorder.active and game.countdown <= 0 and game.resume_countdown <= 0

func stop() -> void: bars = 0

# Off, 2 bars, 4 bars, off.
func cycle() -> void:
	if game.mode != "record": return
	var from = part.x if bars > 0 else maxf(game.recorder.region.x, bar_start(maxf(game.song_time, game.recorder.record_from)))
	bars = {0: 2, 2: 4}.get(bars, 0)
	if bars == 0: return
	part = Vector2(from, minf(from + bars * bar(), minf(game.recorder.region.y, game.length()) - .02))
	if part.y - part.x < bar() * .5: bars = 0; game.tell("There is no room left to loop here."); return
	if bars == 2: before = game.capture.notes.filter(func(n): return float(n.time) < part.x).duplicate(true)

func again() -> void:
	if not ready_to_record(): return
	game.recorder.seal_gestures(); game.commit_take_history()
	var from = 0.0
	var until = maxf(game.song_time, game.recorder.record_from) + .001
	if bars > 0: from = part.x
	else:
		var waiting: bool = game.recorder.record_from > game.song_time
		from = maxf(game.recorder.region.x, (bar_start(game.recorder.record_from - .01) if waiting else bar_start(game.song_time) - bar()))
	game.capture.notes = game.capture.notes.filter(func(n): return float(n.time) < from - .001 or float(n.time) > until or (bars > 0 and before.has(n)))
	game.commit_take_history()
	roll(from)

func wrap_round() -> void:
	game.recorder.seal_gestures(); game.commit_take_history()
	var played = game.capture.notes.any(func(n): return inside(n) and not before.has(n))
	if played: game.capture.notes = game.capture.notes.filter(func(n): return not inside(n) or not before.has(n))
	game.commit_take_history()
	before = game.capture.notes.duplicate(true)
	roll(part.x)

# There is always some run-up here, even with the setting off.
func roll(from: float) -> void:
	game.capture.gestures.clear()
	game.record_from_line(from, maxf(1.0, float(game.recorder.resume_lead)))

func _process(_delta: float) -> void:
	if bars == 0 or game.mode in ["paused", "play"]: return
	if game.mode != "record" or not game.recorder.active: stop(); return
	if not ready_to_record() or game.song_time < part.y: return
	# Recording was taken up again somewhere past the loop: it is over.
	if game.song_time > part.y + 1.0: stop(); return
	wrap_round()
