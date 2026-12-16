extends RefCounted
## Static APK ordinary-note appearance. See docs/SSRG_NOTE_ANIMATION_FINDINGS.md.

const BEAT_FRAME_MULTIPLIER := 11.989999771118164
const FRAME_ORDER := [1, 2, 3, 4, 5, 5, 5, 5, 5, 5, 5, 0]
const MISSED_TINT := Color(0.2, 0.2, 0.2, 0.25)
const CONNECTOR_TINT := Color(1.0, 1.0, 1.0, 0.2)
const TAP_FRAMES := [
	preload("res://assets/ssrg/imported/note_animation/na1.png"),
	preload("res://assets/ssrg/imported/note_animation/na2.png"),
	preload("res://assets/ssrg/imported/note_animation/na3.png"),
	preload("res://assets/ssrg/imported/note_animation/na4.png"),
	preload("res://assets/ssrg/imported/note_animation/na5.png"),
	preload("res://assets/ssrg/imported/note_animation/na6.png"),
]
const HOLD_HEAD_FRAMES := [
	preload("res://assets/ssrg/imported/note_animation/nb1.png"),
	preload("res://assets/ssrg/imported/note_animation/nb2.png"),
	preload("res://assets/ssrg/imported/note_animation/nb3.png"),
	preload("res://assets/ssrg/imported/note_animation/nb4.png"),
	preload("res://assets/ssrg/imported/note_animation/nb5.png"),
	preload("res://assets/ssrg/imported/note_animation/nb6.png"),
]
const HOLD_TAIL_FRAMES := [
	preload("res://assets/ssrg/imported/note_animation/nc1.png"),
	preload("res://assets/ssrg/imported/note_animation/nc2.png"),
	preload("res://assets/ssrg/imported/note_animation/nc3.png"),
	preload("res://assets/ssrg/imported/note_animation/nc4.png"),
	preload("res://assets/ssrg/imported/note_animation/nc5.png"),
	preload("res://assets/ssrg/imported/note_animation/nc6.png"),
]
const OLD_TAP_FRAMES := [
	preload("res://assets/ssrg/old_ui/normal/na1.png"), preload("res://assets/ssrg/old_ui/normal/na2.png"),
	preload("res://assets/ssrg/old_ui/normal/na3.png"), preload("res://assets/ssrg/old_ui/normal/na4.png"),
	preload("res://assets/ssrg/old_ui/normal/na5.png"), preload("res://assets/ssrg/old_ui/normal/na6.png"),
]
const OLD_HOLD_HEAD_FRAMES := [
	preload("res://assets/ssrg/old_ui/normal/nb1.png"), preload("res://assets/ssrg/old_ui/normal/nb2.png"),
	preload("res://assets/ssrg/old_ui/normal/nb3.png"), preload("res://assets/ssrg/old_ui/normal/nb4.png"),
	preload("res://assets/ssrg/old_ui/normal/nb5.png"), preload("res://assets/ssrg/old_ui/normal/nb6.png"),
]
const OLD_HOLD_TAIL_FRAMES := [
	preload("res://assets/ssrg/old_ui/long/nc1.png"), preload("res://assets/ssrg/old_ui/long/nc2.png"),
	preload("res://assets/ssrg/old_ui/long/nc3.png"), preload("res://assets/ssrg/old_ui/long/nc4.png"),
	preload("res://assets/ssrg/old_ui/long/nc5.png"), preload("res://assets/ssrg/old_ui/long/nc6.png"),
]

# SYNK mode's notes (tools/make_synk_mode_art.py): coral taps, amber holds and tails.
const SYNK_TAP_FRAMES := [
	preload("res://assets/synk_mode/tap1.png"), preload("res://assets/synk_mode/tap2.png"),
	preload("res://assets/synk_mode/tap3.png"), preload("res://assets/synk_mode/tap4.png"),
	preload("res://assets/synk_mode/tap5.png"), preload("res://assets/synk_mode/tap6.png"),
]
const SYNK_HOLD_HEAD_FRAMES := [
	preload("res://assets/synk_mode/hold1.png"), preload("res://assets/synk_mode/hold2.png"),
	preload("res://assets/synk_mode/hold3.png"), preload("res://assets/synk_mode/hold4.png"),
	preload("res://assets/synk_mode/hold5.png"), preload("res://assets/synk_mode/hold6.png"),
]
const SYNK_HOLD_TAIL_FRAMES := [
	preload("res://assets/synk_mode/tail1.png"), preload("res://assets/synk_mode/tail2.png"),
	preload("res://assets/synk_mode/tail3.png"), preload("res://assets/synk_mode/tail4.png"),
	preload("res://assets/synk_mode/tail5.png"), preload("res://assets/synk_mode/tail6.png"),
]

# SYNK mode's art notes ("synk_<design>" skins, e.g. synk_glass): tap1-6, hold1-6, tail1-6 and flick1-6 (768 px squares, disc centred at y 553)
# in assets/synk_mode/<design>/, loaded the first time they are drawn.
static var art_note_frames := {}
static func art_note_set(design: String, kind: String) -> Array:
	var key := design + "/" + kind
	if not art_note_frames.has(key):
		var frames: Array = []
		for i in 6: frames.append(load("res://assets/synk_mode/%s/%s%d.png" % [design, kind, i + 1]))
		art_note_frames[key] = frames
	return art_note_frames[key]

# The SBTS look's gem notes (tools/make_sbts_art.py): tap1-6 blue (na), hold1-6 gold (nb, for slides too) and
# tail1-6 small gold (nc), in SKD's own sprite slots (212x116, tails 132x72), loaded the first time they are drawn.
static var skin_frames := {}
static func sbts_set(kind: String) -> Array:
	return skin_set("sbts", kind)
# A skin's own six frames, res://assets/ssrg/<skin>/<kind>1-6.png.
static func skin_set(skin: String, kind: String) -> Array:
	var key := skin + "/" + kind
	if not skin_frames.has(key):
		var frames: Array = []
		for i in 6: frames.append(load("res://assets/ssrg/%s/%s%d.png" % [skin, kind, i + 1]))
		skin_frames[key] = frames
	return skin_frames[key]

static func frame_index(beat01: float) -> int:
	# Caller supplies the beat phase, shared by all visible notes.
	return FRAME_ORDER[clampi(int(clampf(beat01, 0.0, 1.0) * BEAT_FRAME_MULTIPLIER), 0, 11)]

# skin: "" for the stock SSRG notes, "old" for the 2014 UI, "sbts" for SuperStar BTS's gems, "synk" for SYNK mode, "synk_<design>" for its art notes (Glass, Champagne).
static func artwork(is_long: bool, is_long_start: bool, beat01: float, skin: String = "") -> Texture2D:
	var frames = TAP_FRAMES if not is_long else (HOLD_HEAD_FRAMES if is_long_start else HOLD_TAIL_FRAMES)
	if skin == "old": frames = OLD_TAP_FRAMES if not is_long else (OLD_HOLD_HEAD_FRAMES if is_long_start else OLD_HOLD_TAIL_FRAMES)
	elif skin == "sbts": frames = sbts_set("tap" if not is_long else ("hold" if is_long_start else "tail"))
	elif skin.begins_with("synk_"): frames = art_note_set(skin.substr(5), "tap" if not is_long else ("hold" if is_long_start else "tail"))
	elif skin == "synk": frames = SYNK_TAP_FRAMES if not is_long else (SYNK_HOLD_HEAD_FRAMES if is_long_start else SYNK_HOLD_TAIL_FRAMES)
	return frames[frame_index(beat01)]

static func note_tint(is_long: bool, chain_missed: bool, judged: bool, judgment_is_miss: bool) -> Color:
	# Already successful long heads stay white when a later part of the chain misses.
	return MISSED_TINT if is_long and chain_missed and (not judged or judgment_is_miss) else Color.WHITE

static func connector_tint(chain_missed: bool) -> Color:
	return MISSED_TINT if chain_missed else CONNECTOR_TINT
