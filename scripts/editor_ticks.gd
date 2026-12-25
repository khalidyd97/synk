extends Node
# Hear the chart: a short tick for every note while the song plays in the chart editor, a brighter one for
# flicks and a soft one where a hold or slide ends.
# A tick is started a little early, from inside its clip's silent lead, so it sounds exactly on the note:
# the music's position is where the next mixed chunk begins, and that is where a new sound begins too.
# (Starting it when the note passes would put it up to a frame late, every time by another amount.)
const RATE = 44100
const LEAD = .08
# The music's reported position runs this many samples ahead of what is mixed next (Godot's look-ahead
# buffer), measured by test_editor_phone.gd from the mixed sound.
const AHEAD = 125.0
const KINDS = {"start": [1700.0, 11000.0], "flick": [2600.0, 11000.0], "end": [900.0, 5000.0]}
var game: Control
var enabled = true
var players: Dictionary = {}
var marks: Array = []        # [time, kind], in order, for the playback under way
var next = 0
var last_at = -1.0
var played = 0
var last_offset = 0.0        # for tests: where in its clip the last tick started

func _ready() -> void:
	enabled = bool(game.prefs.get_value("editor", "note_ticks", true))
	for kind in KINDS:
		var count = int(RATE * (LEAD + .06)); var data = PackedByteArray(); data.resize(count * 2)
		for i in range(int(RATE * LEAD), count):
			var t = float(i) / RATE - LEAD
			data.encode_s16(i * 2, roundi((sin(TAU * KINDS[kind][0] * t) + .4 * sin(TAU * KINDS[kind][0] * 2.7 * t)) * exp(-t * 90.0) * minf(1.0, t * 4000.0) * KINDS[kind][1]))
		var stream = AudioStreamWAV.new(); stream.format = AudioStreamWAV.FORMAT_16_BITS; stream.mix_rate = RATE; stream.data = data
		var player = AudioStreamPlayer.new(); player.stream = stream; player.max_polyphony = 8; player.volume_db = -5; add_child(player)
		players[kind] = player

func toggle() -> void:
	enabled = not enabled; last_at = -1.0
	game.prefs.set_value("editor", "note_ticks", enabled); game.prefs.save("user://preferences.cfg")

static func marks_for(notes: Array) -> Array:
	var found: Array = []
	for n in notes:
		found.append([float(n.time), "flick" if n.kind == "flick" else "start"])
		if float(n.duration) > .05: found.append([float(n.time) + float(n.duration), "end"])
	found.sort_custom(func(a, b): return a[0] < b[0])
	return found

func _process(_delta: float) -> void:
	if not (enabled and game.mode == "editor" and game.audio.playing and not game.audio.stream_paused): last_at = -1.0; return
	var at = game.audio.get_playback_position()
	# Started, looped or jumped: begin again from here.
	if last_at < 0.0 or at < last_at - .02 or at > last_at + .4:
		marks = marks_for(game.document.notes); next = 0
		while next < marks.size() and marks[next][0] < at - .002: next += 1
	last_at = at
	var speed = maxf(.05, game.audio.pitch_scale); var sounded = {}
	while next < marks.size() and (marks[next][0] - at) / speed <= LEAD - .02:
		var mark = marks[next]; next += 1
		# Notes struck together make one tick.
		var key = "%s%d" % [mark[1], roundi(mark[0] * 200)]
		if sounded.has(key): continue
		sounded[key] = true
		last_offset = clampf(LEAD - (mark[0] - at) / speed - AHEAD / AudioServer.get_mix_rate(), 0.0, LEAD + .02)
		players[mark[1]].play(last_offset); played += 1
