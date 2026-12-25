extends Node
# A fine waveform for the chart editor: how loud the song is every 5 ms, and how sharply it rises (a drum
# or a new word), so notes can be lined up with what is heard. The song browser's waveform has only 512
# points for a whole song. Worked out on a background thread each time another song is opened.
const RATE = 200.0          # points a second
const COARSE = 8            # one coarse point covers this many
var game: Control
var source: AudioStream
var working_on: AudioStream
var worker = Thread.new()
var guard = Mutex.new()
var cancel = false
var level = PackedFloat32Array()    # 0..1
var rise = PackedFloat32Array()     # 0..1
var coarse = PackedFloat32Array()
var coarse_rise = PackedFloat32Array()

func ready_for(stream: AudioStream) -> bool: return source == stream and not level.is_empty()

func _process(_delta: float) -> void:
	if worker.is_started() and not worker.is_alive():
		var done: Dictionary = worker.wait_to_finish()
		if done.has("level") and working_on == game.mr.original:
			source = working_on; level = done.level; rise = done.rise; coarse = done.coarse; coarse_rise = done.coarse_rise
		working_on = null
	# The song itself, not its reduced-vocals copy (mr_audio.gd).
	var wanted: AudioStream = game.mr.original
	if game.mode != "editor" or wanted == null or source == wanted: return
	if worker.is_started():
		if working_on != wanted: guard.lock(); cancel = true; guard.unlock()
		return
	level = PackedFloat32Array(); source = wanted; working_on = wanted
	guard.lock(); cancel = false; guard.unlock()
	if worker.start(analyse.bind(wanted, float(AudioServer.get_mix_rate())), Thread.PRIORITY_LOW) != OK: working_on = null

func _exit_tree() -> void:
	guard.lock(); cancel = true; guard.unlock()
	if worker.is_started(): worker.wait_to_finish()

func analyse(stream: AudioStream, mix_rate: float) -> Dictionary:
	var playback = stream.instantiate_playback()
	if playback == null: return {}
	playback.start()
	var count = int(stream.get_length() * RATE); var step = mix_rate / RATE
	var found = PackedFloat32Array(); found.resize(count)
	var at: int = 0; var loudest: float = .001
	const BLOCK = 40
	while at < count:
		guard.lock(); var stop = cancel; guard.unlock()
		if stop: break
		var from: int = roundi(at * step); var many: int = mini(BLOCK, count - at)
		var frames: PackedVector2Array = playback.mix_audio(1.0, roundi((at + many) * step) - from)
		if frames.is_empty(): break
		for i: int in many:
			var a: int = roundi((at + i) * step) - from; var b: int = mini(frames.size(), roundi((at + i + 1) * step) - from)
			var peak: float = 0.0
			while a < b:
				var frame: Vector2 = frames[a]
				peak = maxf(peak, absf(frame.x + frame.y)); a += 5
			found[at + i] = peak; loudest = maxf(loudest, peak)
		at += many
	playback.stop()
	guard.lock(); var stopped = cancel; guard.unlock()
	if stopped: return {}
	return summarise(found, loudest)

static func summarise(found: PackedFloat32Array, loudest: float) -> Dictionary:
	var count = found.size(); var steep = PackedFloat32Array(); steep.resize(count)
	var before: float = 0.0; var strongest: float = .001
	for i: int in count:
		found[i] = sqrt(found[i] / loudest)
		steep[i] = maxf(0.0, found[i] - before); strongest = maxf(strongest, steep[i])
		before = maxf(found[i], before * .97)
	var rough = PackedFloat32Array(); var rough_steep = PackedFloat32Array()
	rough.resize(ceili(float(count) / COARSE)); rough_steep.resize(rough.size())
	for i: int in count:
		steep[i] = minf(1.0, steep[i] / strongest * 1.6)
		var j: int = i / COARSE
		rough[j] = maxf(rough[j], found[i]); rough_steep[j] = maxf(rough_steep[j], steep[i])
	return {"level": found, "rise": steep, "coarse": rough, "coarse_rise": rough_steep}

# The loudest point and the sharpest rise between two times.
func between(from: float, to: float) -> Vector2:
	var fine = to - from < COARSE * 3 / RATE
	var levels = level if fine else coarse; var rises = rise if fine else coarse_rise
	var rate = RATE if fine else RATE / COARSE
	var i = maxi(0, int(from * rate)); var last = mini(levels.size() - 1, maxi(i, int(to * rate) - (1 if to - from > 1.0 / rate else 0)))
	var found = Vector2.ZERO
	while i <= last:
		found.x = maxf(found.x, levels[i]); found.y = maxf(found.y, rises[i]); i += 1
	return found
