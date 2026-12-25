extends Node
# The song's melody for the recorder: which pitch is sung or led at every moment, and where its
# notes start, worked out on the device itself (no PC, no AI model, nothing leaves the phone).
#
# How: singers are mixed to the centre, so each frame's spectrum keeps what both channels share.
# Every pitch from A2 to C6 is scored by how strongly its overtones stand out, and the smoothest
# strong path through those scores is the melody. Checked against stems split on a PC
# (Demucs + pYIN): right on roughly 75-90% of sung moments, best where the line is shown.
# The result is kept in user://melody, so each song is worked out once.
const VERSION = 1
const N = 1024
const TARGET_RATE = 11025.0
const LOW = 45.0
const HIGH = 84.0
const STEP = 1.0 / 3.0
const HARMONICS = 12
const FALLOFF = .88
const TOP_HZ = 5000.0
const LOWEST_HZ = 90.0
# Moving between pitches from one frame to the next costs this much per grid step, up to a cap
# (a new note may start anywhere).
const MOVE_COST = .35 * STEP
const MOVE_CAP = 24 * MOVE_COST
# How far the chosen pitch stands above the others, and what that is worth: from about 3.2 it was
# right 75-90% of the time in every song checked, from 4 almost always, below 2.8 half the time.
# A line shows from SHOWN, if it gets as clear as CLEAR somewhere.
const SHOWN = 2.8
const CLEAR = 3.4
const CERTAIN = 4.0
const MIN_FRAMES = 4
const GLIDE = 2
const START_LEVEL = .5
const LONGEST = 1200.0

signal finished
var game: Control
var enabled = false
var source: AudioStream
var source_id = ""
# {frame: seconds per frame, first: time of frame 0, lanes, shown, linked, starts} or empty.
var result: Dictionary = {}
var failed = ""
var button: Button
var worker = Thread.new()
var working_on: AudioStream
var working_id = ""
var guard = Mutex.new()
var cancel = false
var progress = 0.0

func _ready() -> void:
	enabled = bool(game.prefs.get_value("editor", "melody_guide", false))
	refresh_button()

func set_source(stream: AudioStream, id: String) -> void:
	if stream == source and id == source_id: return
	source = stream; source_id = id; result = {}; failed = ""
	if worker.is_started(): stop_worker()
	refresh_button()

func toggle() -> void:
	enabled = not enabled
	game.prefs.set_value("editor", "melody_guide", enabled); game.prefs.save("user://preferences.cfg")
	refresh_button()

func wanted() -> bool:
	return enabled and (game.mode == "record" or (game.mode == "paused" and game.paused_mode == "record"))

func refresh_button() -> void:
	if button == null or not is_instance_valid(button): return
	var text = "Melody: off"
	if enabled:
		if not failed.is_empty(): text = "Melody: n/a"
		elif result.is_empty() and worker.is_started(): text = "Melody %d%%" % roundi(progress * 100)
		else: text = "Melody: on"
	if button.text != text: button.text = text
	button.set_selected(enabled and failed.is_empty())

func _process(_delta: float) -> void:
	if worker.is_started() and not worker.is_alive():
		var done: Dictionary = worker.wait_to_finish()
		if working_on == source and not done.has("cancelled"):
			if done.has("error"):
				failed = done.error; game.tell(failed)
			else:
				result = done; store(working_id, done); finished.emit()
		working_on = null
	if wanted() and result.is_empty() and failed.is_empty() and source != null and not worker.is_started():
		result = recall(source_id, source.get_length())
		if result.is_empty(): begin()
		else: finished.emit()
	refresh_button()

func begin() -> void:
	working_on = source; working_id = source_id; progress = 0.0
	guard.lock(); cancel = false; guard.unlock()
	if worker.start(analyse.bind(source, float(AudioServer.get_mix_rate())), Thread.PRIORITY_LOW) != OK:
		failed = "The melody guide could not start on this device."; working_on = null

func stop_worker() -> void:
	guard.lock(); cancel = true; guard.unlock()
func cancelled() -> bool:
	guard.lock(); var stop = cancel; guard.unlock(); return stop

func _exit_tree() -> void:
	if worker.is_started(): stop_worker(); worker.wait_to_finish()

# --- Kept results ------------------------------------------------------------------------------
static func file_for(id: String) -> String: return "user://melody/%s.dat" % id.md5_text()
static func store(id: String, data: Dictionary) -> void:
	if id.is_empty(): return
	DirAccess.make_dir_recursive_absolute("user://melody")
	var file = FileAccess.open_compressed(file_for(id), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file: file.store_var({"version": VERSION, "data": data}); file.close()
static func recall(id: String, length: float) -> Dictionary:
	if id.is_empty() or not FileAccess.file_exists(file_for(id)): return {}
	var file = FileAccess.open_compressed(file_for(id), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null: return {}
	var kept = file.get_var(); file.close()
	if not kept is Dictionary or int(kept.get("version", 0)) != VERSION or not kept.get("data") is Dictionary: return {}
	# Another recording under the same id (its audio was replaced) is worked out again.
	return kept.data if absf(float(kept.data.get("length", -1.0)) - length) < .05 else {}

# --- The analysis (runs on the worker thread) --------------------------------------------------
func analyse(stream: AudioStream, mix_rate: float) -> Dictionary:
	var length = stream.get_length()
	if length < 1.0 or length > LONGEST: return {"error": "This track is too short or too long for the melody guide."}
	var ratio = maxi(1, roundi(mix_rate / TARGET_RATE))
	var rate = mix_rate / ratio
	var sound = decode(stream, length, ratio, rate)
	if sound.has("cancelled") or sound.has("error"): return sound
	var mid: PackedFloat32Array = sound.mid; var side: PackedFloat32Array = sound.side

	var tables = prepare_tables(rate)
	var hop: int = N >> 1
	var frames: int = 1 + (mid.size() - N) / hop
	var bins: int = tables.bins
	var pitches: int = tables.pitches
	var spectrum = PackedFloat32Array(); spectrum.resize(frames * bins)
	var clear = PackedFloat32Array(); clear.resize(frames * pitches)
	var came_from = PackedByteArray(); came_from.resize(frames * pitches)
	var best = PackedFloat32Array(); best.resize(pitches)
	for frame: int in frames:
		if frame % 16 == 0:
			if cancelled(): return {"cancelled": true}
			progress = .25 + .65 * frame / frames
		var bands = voice_spectrum(mid, side, frame * hop, tables)
		var at: int = frame * bins
		for i: int in bins: spectrum[at + i] = bands[i]
		var score = pitch_scores(bands, tables)
		at = frame * pitches
		for i: int in pitches: clear[at + i] = score[i]
		best = step_path(best, score, came_from, at)
	# Walk the best path back from the end.
	var path = PackedInt32Array(); path.resize(frames)
	var here: int = 0
	for i: int in pitches: if best[i] > best[here]: here = i
	for frame: int in range(frames - 1, -1, -1):
		path[frame] = here
		here = came_from[frame * pitches + here]
	var sure = PackedFloat32Array(); sure.resize(frames)
	for frame: int in frames:
		var total: float = 0.0; var count: int = 0
		for near: int in range(maxi(0, frame - 2), mini(frames, frame + 3)):
			total += clear[near * pitches + path[near]]; count += 1
		sure[frame] = total / count
	if cancelled(): return {"cancelled": true}
	var starts = note_starts(spectrum, bins, path, sure, mid, side, tables, hop, rate)
	progress = .98
	var pitch = PackedFloat32Array(); pitch.resize(frames)
	for frame: int in frames: pitch[frame] = LOW + path[frame] * STEP
	var guide = draw_plan(pitch, sure, starts, hop / rate, N * .5 / rate)
	guide.length = length
	progress = 1.0
	return guide

# The song at about 11 kHz: what both channels share, and what they do not.
func decode(stream: AudioStream, length: float, ratio: int, rate: float) -> Dictionary:
	var playback = stream.instantiate_playback()
	if playback == null: return {"error": "The melody guide could not read this audio."}
	playback.start()
	var count: int = int(length * rate)
	var mid = PackedFloat32Array(); mid.resize(count)
	var side = PackedFloat32Array(); side.resize(count)
	var written: int = 0
	var share: float = .5 / ratio
	while written < count:
		if cancelled(): playback.stop(); return {"cancelled": true}
		var want: int = mini(4096, count - written)
		var block: PackedVector2Array = playback.mix_audio(1.0, want * ratio)
		var got: int = block.size() / ratio
		if got == 0: break
		var from: int = 0
		for i: int in got:
			var sum = block[from]
			for k: int in range(1, ratio): sum += block[from + k]
			from += ratio
			mid[written] = (sum.x + sum.y) * share; side[written] = (sum.x - sum.y) * share
			written += 1
		progress = .25 * written / count
	playback.stop()
	if written < N * 4: return {"error": "The melody guide could not read this audio."}
	return {"mid": mid, "side": side}

static func prepare_tables(rate: float) -> Dictionary:
	var window = PackedFloat32Array(); var turn = PackedFloat32Array(); var lean = PackedFloat32Array(); var order = PackedInt32Array()
	for list in [window, turn, lean, order]: list.resize(N)
	var bits = roundi(log(N) / log(2.0))
	for i in N:
		window[i] = .5 - .5 * cos(TAU * i / (N - 1))
		turn[i] = cos(TAU * i / N); lean[i] = -sin(TAU * i / N)
		var flipped = 0
		for b in bits: if i & (1 << b): flipped |= 1 << (bits - 1 - b)
		order[i] = flipped
	var width = rate / N
	var bins = mini(N / 2 - 1, ceili(TOP_HZ / width) + 2)
	var pitches = roundi((HIGH - LOW) / STEP) + 1
	# For each pitch, where its overtones fall between the bins, and how much each counts.
	var where = PackedInt32Array(); var lower = PackedFloat32Array(); var upper = PackedFloat32Array(); var ends = PackedInt32Array()
	for p in pitches:
		var hz = 440.0 * pow(2.0, (LOW + p * STEP - 69.0) / 12.0)
		for h in range(1, HARMONICS + 1):
			if hz * h >= minf(TOP_HZ, (bins - 2) * width): break
			var spot = hz * h / width; var weight = pow(FALLOFF, h - 1)
			where.append(int(spot)); upper.append((spot - int(spot)) * weight); lower.append((1.0 - spot + int(spot)) * weight)
		ends.append(where.size())
	return {"window": window, "turn": turn, "lean": lean, "order": order, "bins": bins, "pitches": pitches, "width": width,
		"where": where, "lower": lower, "upper": upper, "ends": ends, "first": ceili(LOWEST_HZ / width)}

# Strength per frequency of what sits in the centre of the mix. One transform does both signals:
# the shared one goes in as the real part, the difference as the imaginary part.
static func voice_spectrum(mid: PackedFloat32Array, side: PackedFloat32Array, start: int, tables: Dictionary) -> PackedFloat32Array:
	var window: PackedFloat32Array = tables.window; var turn: PackedFloat32Array = tables.turn; var lean: PackedFloat32Array = tables.lean
	var order: PackedInt32Array = tables.order
	var re = PackedFloat32Array(); var im = PackedFloat32Array(); re.resize(N); im.resize(N)
	for i: int in N:
		var w: float = window[i]
		re[i] = mid[start + i] * w; im[i] = side[start + i] * w
	var half: int = N >> 1; var stride: int = 1
	while half > 0:
		var base: int = 0
		while base < N:
			var k: int = 0
			for a: int in range(base, base + half):
				var b: int = a + half
				var ar: float = re[a]; var ai: float = im[a]; var br: float = re[b]; var bi: float = im[b]
				re[a] = ar + br; im[a] = ai + bi
				var dr: float = ar - br; var di: float = ai - bi; var wr: float = turn[k]; var wi: float = lean[k]
				re[b] = dr * wr - di * wi; im[b] = dr * wi + di * wr
				k += stride
			base += half << 1
		half >>= 1; stride <<= 1
	var bins: int = tables.bins
	var out = PackedFloat32Array(); out.resize(bins)
	for i: int in range(int(tables.first), bins):
		var p: int = order[i]; var q: int = order[N - i]
		var sr: float = re[p] + re[q]; var si: float = im[p] - im[q]
		var tr: float = im[p] + im[q]; var ti: float = re[q] - re[p]
		out[i] = maxf(0.0, .5 * sqrt(sr * sr + si * si) - .25 * sqrt(tr * tr + ti * ti))
	return out

# How strongly each pitch's overtones stand out of their surroundings, levelled per frame.
static func pitch_scores(bands: PackedFloat32Array, tables: Dictionary) -> PackedFloat32Array:
	var bins: int = tables.bins
	const REACH = 15
	var loudest: float = 0.0
	for v: float in bands: loudest = maxf(loudest, v)
	var pitches: int = tables.pitches
	var score = PackedFloat32Array(); score.resize(pitches)
	if loudest < .0005: return score
	var around: float = 0.0
	for i: int in REACH: around += bands[i]
	var flat = PackedFloat32Array(); flat.resize(bins)
	var floor_level: float = .02 * loudest + .000001
	for i: int in bins:
		if i + REACH < bins: around += bands[i + REACH]
		if i > REACH: around -= bands[i - REACH - 1]
		flat[i] = sqrt(bands[i] / (maxf(0.0, around) / 31.0 + floor_level))
	var where: PackedInt32Array = tables.where; var lower: PackedFloat32Array = tables.lower; var upper: PackedFloat32Array = tables.upper; var ends: PackedInt32Array = tables.ends
	var k: int = 0; var total: float = 0.0
	for p: int in pitches:
		var sum: float = 0.0; var stop: int = ends[p]
		while k < stop:
			var spot: int = where[k]
			sum += flat[spot] * lower[k] + flat[spot + 1] * upper[k]
			k += 1
		score[p] = sum; total += sum
	var mean: float = total / pitches; var spread: float = 0.0
	for p: int in pitches: spread += (score[p] - mean) * (score[p] - mean)
	spread = maxf(.000001, sqrt(spread / pitches))
	for p: int in pitches: score[p] = (score[p] - mean) / spread
	return score

# One frame of the best-path search. The move cost is a capped slope, so two sweeps are enough.
static func step_path(best: PackedFloat32Array, score: PackedFloat32Array, came_from: PackedByteArray, at: int) -> PackedFloat32Array:
	var count: int = best.size()
	var top: int = 0
	for i: int in count: if best[i] > best[top]: top = i
	var reach = best.duplicate(); var from = PackedInt32Array(); from.resize(count)
	for i: int in count: from[i] = i
	for i: int in range(1, count):
		if reach[i - 1] - MOVE_COST > reach[i]: reach[i] = reach[i - 1] - MOVE_COST; from[i] = from[i - 1]
	for i: int in range(count - 2, -1, -1):
		if reach[i + 1] - MOVE_COST > reach[i]: reach[i] = reach[i + 1] - MOVE_COST; from[i] = from[i + 1]
	var leap: float = best[top] - MOVE_CAP; var level: float = best[top]
	for i: int in count:
		if leap > reach[i]: reach[i] = leap; from[i] = top
		came_from[at + i] = from[i]
		# Kept near zero so a long song loses no precision.
		reach[i] += score[i] - level
	return reach

static func percentile(values: PackedFloat32Array, part: float) -> float:
	if values.is_empty(): return 0.0
	var sorted = values.duplicate(); sorted.sort()
	return sorted[clampi(int(part * (sorted.size() - 1)), 0, sorted.size() - 1)]

# Loudness of one pitch's overtones in a spectrum.
static func voice_level(bands: PackedFloat32Array, at: int, bins: int, midi: float, width: float, even = false) -> float:
	var hz: float = 440.0 * pow(2.0, (midi - 69.0) / 12.0) / width
	var total: float = 0.0
	for h: int in range(1, 11):
		var spot: int = roundi(hz * h)
		if spot >= bins - 1: break
		var loud: float = maxf(bands[at + spot], maxf(bands[at + spot - 1], bands[at + spot + 1]))
		# Even: plain loudness, whose swell is centred on the note's start (the curve that evens out
		# quiet overtones rises some 30 ms too soon).
		total += loud if even else log(1.0 + 20.0 * loud)
	return total

# Where the melody's notes start: its own overtones swell, or it moves to another pitch.
func note_starts(spectrum: PackedFloat32Array, bins: int, path: PackedInt32Array, sure: PackedFloat32Array, mid: PackedFloat32Array, side: PackedFloat32Array, tables: Dictionary, hop: int, rate: float) -> PackedFloat32Array:
	var frames: int = path.size()
	var width: float = tables.width
	var rise = PackedFloat32Array(); rise.resize(frames)
	for frame: int in range(2, frames):
		# The pitch heard now, against how loud that same pitch was just before: a new note stands
		# out even when the last one ran straight into it.
		var midi: float = LOW + path[frame] * STEP
		rise[frame] = maxf(0.0, voice_level(spectrum, frame * bins, bins, midi, width) - voice_level(spectrum, (frame - 2) * bins, bins, midi, width))
	var usual: float = maxf(.000001, percentile(rise, .95))
	var push = PackedFloat32Array(); push.resize(frames)
	for frame: int in range(1, frames): push[frame] = rise[frame] / usual
	var starts = PackedFloat32Array()
	for frame: int in range(1, frames - 1):
		if push[frame] <= START_LEVEL or push[frame] < push[frame - 1] or push[frame] <= push[frame + 1]: continue
		# How sure the pitch is once the note has settled, not while it is still swelling.
		if maxf(sure[frame], sure[mini(frames - 1, frame + 3)]) < SHOWN: continue
		if frame % 32 == 0 and cancelled(): break
		# A closer look, 12 ms at a time, for the moment it swells most.
		var midi: float = LOW + path[frame] * STEP
		const FINE = 128
		var levels = PackedFloat32Array()
		var first: int = (frame - 1) * hop - 2 * FINE
		for k: int in 11:
			var start: int = first + k * FINE
			levels.append(voice_level(voice_spectrum(mid, side, start, tables), 0, bins, midi, width, true) if start >= 0 and start + N <= mid.size() else 0.0)
		var pick: int = 2; var most: float = -INF
		for k: int in range(1, 10):
			var gain: float = levels[k + 1] - levels[k - 1]
			if gain > most: most = gain; pick = k
		var at: float = (first + pick * FINE + N * .5) / rate
		if starts.is_empty() or at - starts[-1] > .06: starts.append(at)
	return starts

# What the recorder draws: a lane per frame. A steady note lies flat on one lane, as a hold does;
# a note that bends keeps its curve, as a slide does. Higher is further right.
static func draw_plan(pitch: PackedFloat32Array, sure: PackedFloat32Array, starts: PackedFloat32Array, frame_time: float, first: float) -> Dictionary:
	var frames: int = pitch.size()
	var shown = PackedByteArray(); shown.resize(frames)
	for i in frames: shown[i] = 1 if sure[i] >= SHOWN else 0
	# Close the smallest gaps, then drop specks too short to follow.
	for i in range(1, frames - 1): if shown[i] == 0 and shown[i - 1] == 1 and shown[i + 1] == 1: shown[i] = 1
	var i = 0
	while i < frames:
		if shown[i] == 0: i += 1; continue
		var stop = i; var clearest = 0.0
		while stop < frames and shown[stop] == 1: clearest = maxf(clearest, sure[stop]); stop += 1
		if stop - i < MIN_FRAMES or clearest < CLEAR: for f in range(i, stop): shown[f] = 0
		i = stop
	var heard = PackedFloat32Array()
	for f in frames: if shown[f]: heard.append(pitch[f])
	var low = percentile(heard, .04); var high = percentile(heard, .96)
	if high - low < 6.0: var middle = (low + high) * .5; low = middle - 3.0; high = middle + 3.0
	var begins = {}
	for at in starts: begins[clampi(ceili((at - first) / frame_time - .01), 0, frames - 1)] = true
	var lanes = PackedFloat32Array(); lanes.resize(frames)
	# 1 where the line runs on into the next frame, 0 where it breaks.
	var linked = PackedByteArray(); linked.resize(frames)
	var notes: Array = []
	i = 0
	while i < frames:
		if shown[i] == 0: i += 1; continue
		var stop = i + 1
		while stop < frames and shown[stop] == 1 and not begins.has(stop) and absf(pitch[stop] - pitch[stop - 1]) <= .8: stop += 1
		# "heard" is the part that tells the lane: the note itself, without the glide that led to it.
		notes.append({"from": i, "to": stop, "heard": i})
		i = stop
	# A frame or two between notes is only the voice on its way to the next one: part of that note,
	# unless that one has a start of its own, which must stay where it is.
	var k = 0
	while k < notes.size():
		var note = notes[k]
		var short = note.to - note.heard <= GLIDE
		if short and k + 1 < notes.size() and notes[k + 1].from == note.to and not begins.has(note.to):
			notes[k + 1].from = note.from; notes.remove_at(k)
		elif short and k > 0 and notes[k - 1].to == note.from and not begins.has(note.from):
			for f in range(note.from, note.to): pitch[f] = pitch[note.from - 1]
			notes[k - 1].to = note.to; notes.remove_at(k)
		else: k += 1
	for note in notes:
		var part = pitch.slice(note.heard, note.to)
		var steady = percentile(part, .9) - percentile(part, .1) < 1.2
		var flat = clampf(1.0 + 10.0 * (percentile(part, .5) - low) / (high - low), 0.0, 12.0)
		for f in range(note.from, note.to):
			lanes[f] = roundf(flat) if steady else clampf(1.0 + 10.0 * (pitch[maxi(f, note.heard)] - low) / (high - low), 0.0, 12.0)
			linked[f] = 1 if f < note.to - 1 else 0
	var kept = PackedFloat32Array()
	for at in starts: if shown[clampi(ceili((at - first) / frame_time) + 1, 0, frames - 1)] == 1: kept.append(at)
	return {"frame": frame_time, "first": first, "lanes": lanes, "shown": shown, "linked": linked, "starts": kept, "pitch": pitch, "sure": sure}
