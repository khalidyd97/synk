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
const ORDER = ["glow", "pulse", "prism", "ripple", "dust", "spotlights",
	"shimmer", "heartbeat", "lanechase", "comets", "aurora", "starfall", "bloom", "equalizer", "neongrid", "fireflies"]
const NAMES = {"glow": "Glow", "pulse": "Pulse", "prism": "Prism", "ripple": "Ripple", "dust": "Gold dust", "spotlights": "Spotlights",
	"shimmer": "Shimmer", "heartbeat": "Heartbeat", "lanechase": "Lane chase", "comets": "Comets", "aurora": "Aurora",
	"starfall": "Starfall", "bloom": "Bloom", "equalizer": "Equalizer", "neongrid": "Neon grid", "fireflies": "Fireflies"}
const LEVELS = {"glow": "mild", "pulse": "moderate", "prism": "wild", "ripple": "flowing", "dust": "festive", "spotlights": "showtime",
	"shimmer": "mild", "heartbeat": "moderate", "lanechase": "lively", "comets": "lively", "aurora": "calm",
	"starfall": "calm", "bloom": "elegant", "equalizer": "festive", "neongrid": "retro", "fireflies": "calm"}
# Seconds each scene's preview covers (in play its length follows the note: highway_3d.gd go_wild).
const TIMES = {"glow": 2.4, "pulse": 3.0, "prism": 3.2, "ripple": 3.0, "dust": 3.5, "spotlights": 3.5,
	"shimmer": 2.8, "heartbeat": 3.0, "lanechase": 3.0, "comets": 3.0, "aurora": 4.0,
	"starfall": 3.5, "bloom": 3.5, "equalizer": 3.5, "neongrid": 3.5, "fireflies": 4.0}
# The colour of its star on the timeline and on recorder notes.
const TINTS = {"glow": Color("fff0c8"), "pulse": Color("5fd8ff"), "prism": Color("ffd257"), "ripple": Color("8fe9ff"), "dust": Color("ffc94a"), "spotlights": Color("fff6e2"),
	"shimmer": Color("f2f6ff"), "heartbeat": Color("ff6f7d"), "lanechase": Color("ffb347"), "comets": Color("ffe08a"), "aurora": Color("7dffc8"),
	"starfall": Color("c9d4ff"), "bloom": Color("ffb6e0"), "equalizer": Color("9cff8a"), "neongrid": Color("ff5fd2"), "fireflies": Color("e8ff8a")}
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

static func apply(n: Dictionary, scene: String) -> void:
	if scene in ORDER: n.wild = scene
	else: n.erase("wild")
