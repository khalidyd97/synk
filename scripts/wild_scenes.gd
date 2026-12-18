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
const ORDER = ["glow", "pulse", "prism", "ripple", "dust", "spotlights"]
const NAMES = {"glow": "Glow", "pulse": "Pulse", "prism": "Prism", "ripple": "Ripple", "dust": "Gold dust", "spotlights": "Spotlights"}
const LEVELS = {"glow": "mild", "pulse": "moderate", "prism": "wild", "ripple": "flowing", "dust": "festive", "spotlights": "showtime"}
# Seconds each scene lasts (the last second eases out).
const TIMES = {"glow": 2.4, "pulse": 3.0, "prism": 3.2, "ripple": 3.0, "dust": 3.5, "spotlights": 3.5}
# The colour of its star on the timeline and on recorder notes.
const TINTS = {"glow": Color("fff0c8"), "pulse": Color("5fd8ff"), "prism": Color("ffd257"), "ripple": Color("8fe9ff"), "dust": Color("ffc94a"), "spotlights": Color("fff6e2")}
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

static func apply(n: Dictionary, scene: String) -> void:
	if scene in ORDER: n.wild = scene
	else: n.erase("wild")
