class_name SynkWildScenes
extends RefCounted
# Stage FX (its name for players; "wild" in the code and the chart data): a note marked with one of
# these scenes sets the stage off when it is hit. note.wild holds the scene's id; an older mark of
# `true` is Prism.
#
#   glow       mild      the rails and bar breathe brighter in the song's colour, a soft wave per beat
#   pulse      moderate  rails strobing on the beat, a flashing lane checkerboard, a few bursts
#   prism      wild      rainbow rails and waves, fanned bursts, sweeping searchlights, a jolt
#   ripple     flowing   rings of light spreading over the road from the hit note, one per beat
#   dust       festive   a shimmering shower of gold dust over the stage, glinting rails
#   spotlights showtime  two stage spotlights swinging across, crossing over the bar on the beat
#   shimmer    mild      a glossy sheen sweeping across the road on each beat, glinting off the rails
#   heartbeat  moderate  the stage thumping twice per beat (lub-dub) with a warm glow
#   lanechase  lively    light columns racing across the lanes on each beat, like a scanner
#   comets     lively    bright comets with tails racing down both rails on every beat
#   aurora     calm      northern-lights curtains waving across the backdrop
#   starfall   calm      shooting stars streaking across the sky beside the road
#   bloom      elegant   a slowly turning flower of light opening from the judgment bar
#   equalizer  festive   bars beside the road bouncing to the music's bass and melody
#   neongrid   retro     glowing synthwave lane and beat lines, flashing on the beat
#   fireflies  calm      soft glowing orbs drifting up over the stage, pulsing gently
#   sunrise    calm      a warm sun rising at the road's far end, rays fanning, light flooding down
#   rain       moody     glowing rain streaking down over the stage, splash rings on the road
#   hyperspace lively    star streaks rushing out from the horizon, speed lines down the lanes
#   lasers     energetic thin concert lasers fanning from the far end, sweeping and flickering
#   haze       dreamy    a soft glowing fog drifting low across the stage
#   breeze     gentle    soft bands of light drifting sideways across the road and the sky
#   candle     warm      the stage warms and flickers softly, like candlelight
#   moonlight  calm      a pale moon over the far end, its silver path down the road
#   sparkle    gentle    tiny glints twinkling here and there over the stage
#   tide       flowing   a slow wash of light rolling up the road and back
#   halo       soft      a soft ring of light breathing round the judgment bar
#   petals     gentle    soft petals drifting down over the stage
#   bubbles    light     soft bubbles of light rising and swaying
#   afterglow  warm      the sky blushing rose and violet, a faint warmth on the road
#   echo       soft      the hit note's lane glowing up the road, fading like an echo
# Note focus: these start from the hit note itself, wherever it is on the bar (a slide's as it moves):
#   blossom    elegant   a turning flower of light opening from the note
#   starburst  lively    star streaks rushing out from the note in every direction
#   shockwave  intense   one sharp ring blasting out from the note, its edge split into colours
#   fountain   festive   sparks shooting up from the note, arcing out and falling back
#   lightning  intense   forked bolts crackling from the note up into the sky
#   vortex     hypnotic  spiral arms of light swirling into the note
#   pillar     showtime  a column of light shooting up from the note, rings rising along it
#   firework   festive   a shell launched from the note, bursting into colours overhead
#   flare      warm      a sun flaring at the note, its rays fanning out
#   laserfan   energetic green concert lasers fanning up from the note
#   ring       soft      a ring of light opening round the note, then breathing
#   spotlight  showtime  one stage spotlight landing on the note, the stage dimming round it
#   throb      moderate  the note thumping twice per beat (lub-dub), a ring going out with each
#   glitter    gentle    glints twinkling round the note, spreading wider
#   petalburst gentle    petals bursting out of the note and drifting down
#   fizz       light     bubbles fizzing up from the note
#   confetti   festive   confetti bursting from the note, fluttering down in colours
#   radar      retro     a radar sweep turning round the note, blips lighting as it passes
#   crystal    elegant   ice crystal shards growing out of the note
#   flame      warm      a flame rising from the note, flickering
#   orbit      lively    three orbs circling the note with comet trails
#   rocket     lively    a rocket shooting from the note up the road to its far end
#   mandala    elegant   turning rings of geometric light round the note
#   soundwave  energetic a waveform rippling out sideways from the note along the bar
#   hearts     sweet     hearts floating up from the note
#   rainbow    vivid     a fan of rainbow light rising from the note
#   portal     mystic    a glowing portal opening at the note, swirling inside
#   shatter    intense   the screen cracking like glass from the note
# (ripple and echo above start from the note too, and are in this section of the picker.)
# Highway: these move or repaint the road itself, starting from the hit note (notes, rails and touches
# all move with the road, so judging is unchanged):
#   sway       flowing   the road swings sideways, a wave running up it from the note toward its side
#   twang      lively    the road quivers like a plucked string, ringing out after the hit
#   swell      moderate  the road breathes wider on the beat, a glow rising from the note
#   lanesurge  energetic the note's lane lights up to the far end, then the lanes beside it, one by one
#   dancefloor festive   the road turns to coloured tiles, lighting up in a wave from the note
# The shaders number the scenes by their place in ORDER, so new scenes go on the end.
const ORDER = ["glow", "pulse", "prism", "ripple", "dust", "spotlights",
	"shimmer", "heartbeat", "lanechase", "comets", "aurora", "starfall", "bloom", "equalizer", "neongrid", "fireflies",
	"sunrise", "rain", "hyperspace", "lasers", "haze",
	"breeze", "candle", "moonlight", "sparkle", "tide", "halo", "petals", "bubbles", "afterglow", "echo",
	"blossom", "starburst", "shockwave", "fountain", "lightning", "vortex", "pillar", "firework",
	"flare", "laserfan", "ring", "spotlight", "throb", "glitter", "petalburst", "fizz",
	"confetti", "radar", "crystal", "flame", "orbit", "rocket", "mandala", "soundwave", "hearts", "rainbow", "portal", "shatter",
	"sway", "twang", "swell", "lanesurge", "dancefloor"]
# The scenes that move or repaint the road itself (the picker's Highway section).
const HIGHWAY = ["sway", "twang", "swell", "lanesurge", "dancefloor"]
# The scenes that start from the hit note (the picker's Note focus section).
const NOTE_FOCUS = ["ripple", "echo", "blossom", "starburst", "shockwave", "fountain", "lightning", "vortex", "pillar", "firework",
	"flare", "laserfan", "ring", "spotlight", "throb", "glitter", "petalburst", "fizz",
	"confetti", "radar", "crystal", "flame", "orbit", "rocket", "mandala", "soundwave", "hearts", "rainbow", "portal", "shatter"]
const NAMES = {"glow": "Glow", "pulse": "Pulse", "prism": "Prism", "ripple": "Ripple", "dust": "Gold dust", "spotlights": "Spotlights",
	"shimmer": "Shimmer", "heartbeat": "Heartbeat", "lanechase": "Lane chase", "comets": "Comets", "aurora": "Aurora",
	"starfall": "Starfall", "bloom": "Bloom", "equalizer": "Equalizer", "neongrid": "Neon grid", "fireflies": "Fireflies",
	"sunrise": "Sunrise", "rain": "Rain", "hyperspace": "Hyperspace", "lasers": "Lasers", "haze": "Haze",
	"breeze": "Breeze", "candle": "Candlelight", "moonlight": "Moonlight", "sparkle": "Sparkle", "tide": "Tide",
	"halo": "Halo", "petals": "Petals", "bubbles": "Bubbles", "afterglow": "Afterglow", "echo": "Echo",
	"blossom": "Blossom", "starburst": "Starburst", "shockwave": "Shockwave", "fountain": "Fountain",
	"lightning": "Lightning", "vortex": "Vortex", "pillar": "Pillar", "firework": "Firework",
	"flare": "Flare", "laserfan": "Laser fan", "ring": "Ring", "spotlight": "Spotlight", "throb": "Throb",
	"glitter": "Glitter", "petalburst": "Petal burst", "fizz": "Fizz", "confetti": "Confetti", "radar": "Radar",
	"crystal": "Crystal", "flame": "Flame", "orbit": "Orbit", "rocket": "Rocket", "mandala": "Mandala",
	"soundwave": "Soundwave", "hearts": "Hearts", "rainbow": "Rainbow", "portal": "Portal", "shatter": "Shatter",
	"sway": "Sway", "twang": "Twang", "swell": "Swell", "lanesurge": "Lane surge", "dancefloor": "Dance floor"}
const LEVELS = {"glow": "mild", "pulse": "moderate", "prism": "wild", "ripple": "flowing", "dust": "festive", "spotlights": "showtime",
	"shimmer": "mild", "heartbeat": "moderate", "lanechase": "lively", "comets": "lively", "aurora": "calm",
	"starfall": "calm", "bloom": "elegant", "equalizer": "festive", "neongrid": "retro", "fireflies": "calm",
	"sunrise": "calm", "rain": "moody", "hyperspace": "lively", "lasers": "energetic", "haze": "dreamy",
	"breeze": "gentle", "candle": "warm", "moonlight": "calm", "sparkle": "gentle", "tide": "flowing",
	"halo": "soft", "petals": "gentle", "bubbles": "light", "afterglow": "warm", "echo": "soft",
	"blossom": "elegant", "starburst": "lively", "shockwave": "intense", "fountain": "festive",
	"lightning": "intense", "vortex": "hypnotic", "pillar": "showtime", "firework": "festive",
	"flare": "warm", "laserfan": "energetic", "ring": "soft", "spotlight": "showtime", "throb": "moderate",
	"glitter": "gentle", "petalburst": "gentle", "fizz": "light", "confetti": "festive", "radar": "retro",
	"crystal": "elegant", "flame": "warm", "orbit": "lively", "rocket": "lively", "mandala": "elegant",
	"soundwave": "energetic", "hearts": "sweet", "rainbow": "vivid", "portal": "mystic", "shatter": "intense",
	"sway": "flowing", "twang": "lively", "swell": "moderate", "lanesurge": "energetic", "dancefloor": "festive"}
# The picker's sections: the note-focused scenes, then the rest by how strong the scene is.
const GROUPS = [
	["Note focus", NOTE_FOCUS],
	["Highway", HIGHWAY],
	["Subtle", ["glow", "shimmer", "aurora", "starfall", "fireflies", "sunrise", "haze",
		"breeze", "candle", "moonlight", "sparkle", "tide", "halo", "petals", "bubbles", "afterglow"]],
	["Moderate", ["bloom", "dust", "spotlights", "heartbeat", "rain", "comets", "lanechase", "equalizer"]],
	["Intense", ["pulse", "neongrid", "hyperspace", "lasers", "prism"]]]
# Seconds each scene's preview covers (in play its length follows the note: highway_3d.gd go_wild).
const TIMES = {"glow": 2.4, "pulse": 3.0, "prism": 3.2, "ripple": 3.0, "dust": 3.5, "spotlights": 3.5,
	"shimmer": 2.8, "heartbeat": 3.0, "lanechase": 3.0, "comets": 3.0, "aurora": 4.0,
	"starfall": 3.5, "bloom": 3.5, "equalizer": 3.5, "neongrid": 3.5, "fireflies": 4.0,
	"sunrise": 3.5, "rain": 3.5, "hyperspace": 3.5, "lasers": 3.5, "haze": 3.5,
	"breeze": 4.0, "candle": 3.5, "moonlight": 4.0, "sparkle": 3.5, "tide": 4.0,
	"halo": 3.5, "petals": 4.0, "bubbles": 4.0, "afterglow": 4.0, "echo": 3.0,
	"blossom": 3.5, "starburst": 3.0, "shockwave": 2.6, "fountain": 3.0,
	"lightning": 3.0, "vortex": 3.5, "pillar": 3.0, "firework": 3.0,
	"flare": 3.0, "laserfan": 3.0, "ring": 3.0, "spotlight": 3.0, "throb": 3.0,
	"glitter": 3.0, "petalburst": 3.0, "fizz": 3.0, "confetti": 3.0, "radar": 3.0,
	"crystal": 3.0, "flame": 3.0, "orbit": 3.0, "rocket": 3.0, "mandala": 3.5,
	"soundwave": 3.0, "hearts": 3.0, "rainbow": 3.0, "portal": 3.0, "shatter": 2.6,
	"sway": 3.0, "twang": 2.6, "swell": 3.0, "lanesurge": 3.0, "dancefloor": 3.5}
# The colour of its star on the timeline and on recorder notes.
const TINTS = {"glow": Color("fff0c8"), "pulse": Color("5fd8ff"), "prism": Color("ffd257"), "ripple": Color("8fe9ff"), "dust": Color("ffc94a"), "spotlights": Color("fff6e2"),
	"shimmer": Color("f2f6ff"), "heartbeat": Color("ff6f7d"), "lanechase": Color("ffb347"), "comets": Color("ffe08a"), "aurora": Color("7dffc8"),
	"starfall": Color("c9d4ff"), "bloom": Color("ffb6e0"), "equalizer": Color("9cff8a"), "neongrid": Color("ff5fd2"), "fireflies": Color("e8ff8a"),
	"sunrise": Color("ffb35c"), "rain": Color("9fc6ff"), "hyperspace": Color("d8e6ff"), "lasers": Color("c46bff"), "haze": Color("e6d2b8"),
	"breeze": Color("d6f5ef"), "candle": Color("ffc078"), "moonlight": Color("dfe8ff"), "sparkle": Color("fffbe0"), "tide": Color("9fe3e0"),
	"halo": Color("fff2d6"), "petals": Color("ffc2d4"), "bubbles": Color("bfe9ff"), "afterglow": Color("f7a8c4"), "echo": Color("ffe7b0"),
	"blossom": Color("ffc8ea"), "starburst": Color("e4ecff"), "shockwave": Color("ff8ad8"), "fountain": Color("ffd37a"),
	"lightning": Color("a8c8ff"), "vortex": Color("b58cff"), "pillar": Color("fff4c2"), "firework": Color("ff9f6b"),
	"flare": Color("ffb35c"), "laserfan": Color("7dff9a"), "ring": Color("fff2d6"), "spotlight": Color("fff6e2"), "throb": Color("ff6f7d"),
	"glitter": Color("fffbe0"), "petalburst": Color("ffc2d4"), "fizz": Color("bfe9ff"), "confetti": Color("ffd257"), "radar": Color("6dff9e"),
	"crystal": Color("bdf4ff"), "flame": Color("ff8a3d"), "orbit": Color("8fd0ff"), "rocket": Color("ffe08a"), "mandala": Color("ffd98a"),
	"soundwave": Color("7de8ff"), "hearts": Color("ff7aa8"), "rainbow": Color("c9a2ff"), "portal": Color("6fe3d6"), "shatter": Color("e8f2ff"),
	"sway": Color("9fe3e0"), "twang": Color("ffe08a"), "swell": Color("fff0c8"), "lanesurge": Color("ffb347"), "dancefloor": Color("ff5fd2")}
# Its animated preview for the picker (tools: godot_tests/make_stage_fx_previews.gd): PREVIEW_FRAMES
# frames side by side, each PREVIEW_SIZE.
const PREVIEW_DIR = "res://assets/synk_mode/stage_fx/"
const PREVIEW_FRAMES = 12
const PREVIEW_SIZE = Vector2i(256, 118)
static func preview(scene: String) -> Texture2D:
	var path = PREVIEW_DIR + scene + ".png"
	return load(path) if ResourceLoader.exists(path) else null
# The shaders' scene number (synk_horizon_floor.gdshader / synk_stage_aura.gdshader wild_scene).
static func index(scene: String) -> int: return maxi(0, ORDER.find(scene))

# The scene a note is marked with, or "" for none.
static func of(n: Dictionary) -> String:
	var value = n.get("wild", "")
	if value is bool: return "prism" if value else ""
	return str(value) if str(value) in ORDER else ""

static func label(scene: String) -> String:
	return "%s · %s" % [NAMES[scene], LEVELS[scene]] if scene in ORDER else "No stage effect"

# The next scene in turn after this one ("" after the last), for a button that cycles through them.
static func next(scene: String) -> String:
	var i = ORDER.find(scene)
	return ORDER[0] if i < 0 else ("" if i == ORDER.size() - 1 else ORDER[i + 1])

# --- Timed Stage FX -----------------------------------------------------------------------------
# A scene that runs for a stretch of the song, from its start to its end, whatever notes are played
# (the chart's settings, key "stage_fx": [{scene, start, end}] in seconds). In play it runs as a
# held scene and eases out at its end (main.gd update_timed_fx); a note's own Stage FX takes over
# for its moment, then the timed one carries on.
const MAX_TIMED = 64
# The chart's timed Stage FX, in start order (copies).
static func timed(config: Dictionary) -> Array:
	var list: Array = config.get("stage_fx", [])
	var result: Array = list.duplicate(true) if list is Array else []
	result.sort_custom(func(a, b): return float(a.start) < float(b.start))
	return result
static func valid_timed(list: Variant, song_length: float) -> bool:
	if not list is Array or list.size() > MAX_TIMED: return false
	for period in list:
		if not period is Dictionary or str(period.get("scene", "")) not in ORDER: return false
		for key in ["start", "end"]:
			if not (period.get(key) is float or period.get(key) is int) or not is_finite(float(period[key])): return false
		if float(period.start) < 0.0 or float(period.end) <= float(period.start) or float(period.end) > song_length + .001: return false
	return true
# The timed Stage FX running at time t (the latest to start, if they overlap), or -1.
static func timed_at(list: Array, t: float) -> int:
	var found = -1
	for i in list.size():
		if t >= float(list[i].start) and t < float(list[i].end) and (found < 0 or float(list[i].start) >= float(list[found].start)): found = i
	return found

# --- Shaders with the chart's scenes built in ---------------------------------------------------
# The road and the stage behind it (synk_horizon_floor.gdshader, synk_stage_aura.gdshader) hold every
# scene, picked by their wild_scene number. A phone's GPU runs that whole program, so each scene was
# paying for all the others, and the stage was a little slower even with none playing. A copy with
# one scene built in (WILD_SCENE) or none (WILD_NONE) leaves the rest out. In play the stage takes the
# copy for what is playing (highway_3d.gd stage_fx_shader); the loading card prepares the copies for
# the scenes its chart uses. Copies are kept for the whole run, so each is prepared only once.
static var built: Dictionary = {}
# The copy of base with this scene's number built in, or with none for scene -1.
static func shader_with(base: Shader, scene: int) -> Shader:
	var key = "%s|%d" % [base.resource_path, scene]
	if built.has(key): return built[key]
	var code: String = base.code
	var define = "#define WILD_NONE\n" if scene < 0 else "#define WILD_SCENE %d\n" % scene
	# After the render_mode line (shader_type has to come first).
	var at = code.find("\n", code.find("render_mode")) + 1
	var shader = Shader.new()
	shader.code = code.insert(at, define)
	built[key] = shader
	return shader
# The scene numbers a chart can set off (its notes' and its timed ones), and -1 for none playing.
static func used(notes: Array, config: Dictionary) -> Array:
	var found: Array = [-1]
	for n in notes:
		var scene = of(n)
		if scene != "" and not found.has(index(scene)): found.append(index(scene))
	for period in timed(config):
		var i = index(str(period.get("scene", "")))
		if str(period.get("scene", "")) in ORDER and not found.has(i): found.append(i)
	return found

static func apply(n: Dictionary, scene: String) -> void:
	if scene in ORDER: n.wild = scene
	else: n.erase("wild")
