extends Node
# The recorder's Test button: a quick play of what is being charted, straight from the recorder and back.
# It plays the chart as Stop & review would keep it (the take so far merged into the chart, by the take's own
# snap and replace settings) with the game's real judging, and never saves or changes anything. There is no
# loading card and no 3-2-1. It starts just before the line; with nothing left to play from there, as while
# recording, it goes back over the last few seconds instead. It ends by itself after the last note, on End
# test, or from the pause card, and the recorder is back in Correct at the line it left, with the take, its
# undo steps and the selected note as they were.
const REPLAY_SECONDS = 10.0   # how far back a test goes when the line stands after the last note
const LEAD_BEATS = 2.0
const AFTER_LAST = 1.2
const LEAST_APPROACH = .8

var game: Control
var active = false
var from = 0.0
var kept: Dictionary = {}
var end_button: Button

func build(parent: Control) -> void:
	end_button = preload("res://scripts/recorder_action.gd").new(); end_button.text = "End test"
	end_button.variant = "surface"; end_button.caption_size = 23; end_button.compact = true; parent.add_child(end_button)
	# Under the life and score, over the tapping place.
	end_button.anchor_left = .02; end_button.anchor_right = .14; end_button.anchor_top = .235; end_button.anchor_bottom = .35
	end_button.tooltip_text = "Back to the recorder where you left it"
	end_button.pressed.connect(leave); end_button.visible = false

func _process(_delta: float) -> void:
	end_button.visible = active and game.mode == "play" and not game.finishing

# The notes to play, as finish() and merged() would leave them. All copies.
func chart() -> Array:
	var recorder = game.recorder
	var before: Array = recorder.baseline
	recorder.baseline = game.document.notes
	var notes: Array = recorder.merged(recorder.prepare(game.capture.notes))
	recorder.baseline = before
	return notes

# Where a test of these notes starts when the line is at `line`.
func start_point(notes: Array, line: float) -> float:
	var lead = LEAD_BEATS * 60.0 / game.chart_bpm()
	if notes.any(func(n): return float(n.time) >= line - .001): return maxf(0, line - lead)
	var last = notes.reduce(func(most, n): return maxf(most, float(n.time)), 0.0)
	var recent = notes.filter(func(n): return float(n.time) >= last - REPLAY_SECONDS)
	return maxf(0, float(recent[0].time) - lead)

func start() -> void:
	if active or game.mode != "record": return
	game.recorder.seal_gestures(); game.commit_take_history()
	var line = clampf(maxf(game.song_time, game.recorder.record_from), 0, game.length())
	var notes = chart()
	# While recording, only what has been played so far is worth a test, not the rest of an older chart.
	if not game.arranging: notes = notes.filter(func(n): return float(n.time) <= line)
	if notes.is_empty():
		game.tell("Nothing to test yet. Record a note first."); return
	kept = {"line": line, "selection": game.arrange_selection.duplicate(), "step_entry": game.step_entry,
		"start_position": game.start_position, "ready_point": game.ready_point}
	from = start_point(notes, line)
	active = true
	play(notes.filter(func(n): return float(n.time) >= from - .001))

func play(notes: Array) -> void:
	var intro = game.stage_intro_enabled
	game.stage_intro_enabled = false
	game.start_game(notes, false, "full")
	game.stage_intro_enabled = intro
	game.editor_test = true
	game.start_position = from
	if game.ssrg_playable_run and game.ssrg_presentation:
		game.ssrg_presentation.reset(game.total_judgements(), game.song.get("ssrg_presentation", {}), game.START_RAVE)
	# Straight into the approach: the first note still travels the whole road.
	game.countdown = 0; game.start_go_pending = true; game.judgement = ""; game.flash = 0
	game.gameplay_start_lead = maxf(LEAST_APPROACH, game.note_travel_seconds() - (float(notes[0].time) - from))
	game.song_time = from - game.gameplay_start_lead
	game.visual_song_time = game.song_time; game.visual_clock_ready = false
	var last = from
	for n in notes: last = maxf(last, float(n.time) + float(n.duration))
	game.play_finish_time = minf(game.length(), last + AFTER_LAST)

func restart() -> void:
	game.ssrg_failed = false
	play(game.last_play_notes)

# The last note has gone by.
func finished() -> void:
	var c: Dictionary = game.judgment_counts
	leave()
	game.tell("Test: %d perfect, %d great, %d good, %d missed." % [c.PERFECT, c.GREAT, c.GOOD, c.MISS])

# Back to the recorder, paused in Correct: at the line it was left at, or at `at`.
func leave(at: float = -1.0) -> void:
	if not active: return
	active = false
	if game.pause_tween and game.pause_tween.is_running(): game.pause_tween.kill()
	game.audio.stop(); game.audio.stream_paused = false; game.audio.pitch_scale = game.record_speed
	game.pointers.clear(); game.live.clear(); game.capture.gestures.clear()
	game.field.world.clear_hit_effects(); game.field.world.clear_notes()
	game.countdown = 0; game.resume_countdown = 0; game.ssrg_failed = false
	game.start_position = kept.start_position; game.ready_point = kept.ready_point
	game.arranging = false
	game.set_mode("record")
	game.modal.scale = Vector2.ONE; game.modal.modulate.a = 1
	var line = float(kept.line) if at < 0 else clampf(at, game.recorder.region.x, maxf(game.recorder.region.x, game.recorder.region.y - .001))
	game.recorder.record_from = -1.0
	game.song_time = line; game.visual_song_time = line; game.visual_clock_ready = false
	game.toggle_arrange()
	game.audio.stream_paused = false
	game.judgement = ""; game.flash = 0
	if at < 0:
		game.step_entry = kept.step_entry
		game.arrange_selection = kept.selection
	game.refresh_arrange_controls()
	if game.record_overview: game.record_overview.rebuild()
