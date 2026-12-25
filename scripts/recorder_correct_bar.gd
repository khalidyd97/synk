extends Control
# The recorder's buttons, in two columns beside the highway so nothing covers the track.
# Both columns stack up from the bottom of the screen, so the buttons used most sit lowest,
# where thumbs rest, and never move when the column above them grows or shrinks:
#   left:   note types (record: what to listen for; correct: change the selected note to)
#           then Undo Redo, then Correct / Record at the very bottom.
#   right:  correct mode's tools. A selected note: its shape tools, Stage FX, then the lane
#           and timing nudges and Delete at the bottom. Nothing selected: saved sections,
#           Copy and Stagger, then Type text and Number (a 0-9 drawn by at most two slides)
#           and Step entry at the bottom.
#   top:    Aids, beside Zoom and Snap (main.gd) on one plate, and ✦ with the number of Stage
#           FX (notes and timed), which opens their list (recorder_fx_list.gd): a Notes tab to
#           jump to any of them, and a Timed tab for Stage FX that run from a start to an end.
# Every button calls the recorder's existing actions; this file only decides what shows.

const ACTION = preload("res://scripts/recorder_action.gd")
const A = preload("res://scripts/arcade_style.gd")
var game: Control
var plate: Panel
var buttons: Dictionary = {}
var layout_key = ""
const KINDS = ["tap", "hold", "slide", "flick"]
const MODES = {"move": "Move", "shape": "Bend", "draw": "Draw", "points": "Connector"}
# Column placement (fractions of the screen): the room left of and right of the highway.
# Columns end at COLUMN_BOTTOM and grow upwards.
const COLUMN_BOTTOM = .975
const ROW = .072
const LEFT_X = [.012, .115]
const RIGHT_X = [.885, .988]
const GROUP_GAP = .012
# Which column a button lives in, top to bottom; "|" marks a gap between groups.
# Two keys in one entry share a row. The most used rows come last, so they sit lowest.
const LEFT_ORDER = ["all", "tap", "hold", "slide", "flick", "|", ["undo", "redo"], "mode"]
const RIGHT_ORDER = ["overlaps", "|", ["section", "paste_section"], "|",
	["move", "shape"], ["draw", "points"], ["letter", "more"], "|",
	["copy", "stagger"], "paste", "up", "down", "zigzag", "alternate", "|",
	"wild", "|", ["text", "number"], "step", ["back", "rest"],
	["lane_left", "lane_right"], ["earlier", "later"], "start", "end", "delete", "cancel"]
# Aids sits in the top bar; in Correct mode the bar's plate also holds Zoom and Snap (main.gd).
const TOP_ORDER = ["aids", "fx"]
const TOP_X = [[.462, .54], [.546, .616]]
const TOP_Y = [.03, .1]
const TOP_LEFT_CORRECT = .114
# The columns never reach over the track: each ends above the point where the track's edge
# (judgement bar and rails included) would pass under its inner side. How far that is depends
# on the screen's shape, its safe area and the camera, so it is measured, not fixed.
const OFF_TRACK_MARGIN = .4   # world units beyond the rail's outer edge (its glow)
const LEFT_TOP_LIMIT = .17    # under the pause button, with room for the caption
const RIGHT_TOP_LIMIT = .125  # under Stop & review
var column_bottom = COLUMN_BOTTOM
var bottom_frames = 0
var right_plate: Panel
var top_plate: Panel
var sections: Control   # named sections: save one from a first and last note, paste it at a note
var popup_layer: CanvasLayer
var fx_list: Control    # every Stage FX note, to jump to

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style = StyleBoxFlat.new(); style.bg_color = Color(.05, .05, .06, .92)
	style.border_color = Color(1, 1, 1, .07); style.set_border_width_all(1); style.set_corner_radius_all(22)
	plate = Panel.new(); add_child(plate); plate.mouse_filter = Control.MOUSE_FILTER_STOP
	plate.add_theme_stylebox_override("panel", style)
	right_plate = Panel.new(); add_child(right_plate); right_plate.mouse_filter = Control.MOUSE_FILTER_STOP
	right_plate.add_theme_stylebox_override("panel", style)
	top_plate = Panel.new(); add_child(top_plate); top_plate.mouse_filter = Control.MOUSE_FILTER_STOP
	top_plate.add_theme_stylebox_override("panel", style)
	# The full-screen popups (Sections list, Stage FX list) live on their own canvas layer, over every
	# recorder control, and show only while the bar does.
	popup_layer = CanvasLayer.new(); popup_layer.name = "RecorderPopups"; popup_layer.layer = 90; add_child(popup_layer)
	visibility_changed.connect(func(): popup_layer.visible = is_visible_in_tree())
	sections = preload("res://scripts/recorder_sections.gd").new(); sections.game = game
	sections.theme = preload("res://scripts/game_theme.gd").arcade(); popup_layer.add_child(sections)
	add("mode", "Correct", game.toggle_arrange)
	buttons.mode.variant = "surface"
	add("all", "All", game.select_all_record_types)
	add("undo", "Undo", game.undo_record_note)
	add("redo", "Redo", game.redo_record_note)
	add("text", "Type text", game.open_text_slides)
	add("number", "Number", game.open_number_picker)
	# Record mode: listen for this type. Correct mode: turn the selected note into it.
	for kind in KINDS: add(kind, kind.capitalize(), func():
		if game.arranging: game.change_arrange_note_type(kind)
		else: game.toggle_record_type(kind))
	for key in MODES: add(key, MODES[key], func(): choose_mode(key))
	add("more", "More", func(): game.note_arranger.expanded = not game.note_arranger.expanded)
	add("letter", "Letter", game.open_shape_picker)
	add("overlaps", "", func(): game.overlap_tools.toggle_open())
	add("aids", "Aids", game.toggle_record_aids)
	add("delete", "Delete", game.delete_arrange_note)
	buttons.delete.variant = "danger"
	add("earlier", "Earlier", func(): game.nudge_arrange_note(-1, 0))
	add("later", "Later", func(): game.nudge_arrange_note(1, 0))
	add("lane_left", "◂ Lane", func(): game.nudge_arrange_note(0, -1))
	add("lane_right", "Lane ▸", func(): game.nudge_arrange_note(0, 1))
	for key in ["earlier", "later", "lane_left", "lane_right", "undo", "redo"]: buttons[key].caption_size = 15
	# Stage FX: any note can be marked to set off a light show when it is hit (as in the editor).
	add("wild", "Stage FX", func():
		var note = selected_note()
		if not note.is_empty(): game.open_stage_fx_picker(SynkWildScenes.of(note), game.set_arrange_wild))
	buttons.wild.tooltip_text = "Stage FX: pick the light show this note sets off when it is hit"
	buttons.earlier.tooltip_text = "Move the note one grid step earlier"
	buttons.later.tooltip_text = "Move the note one grid step later"
	add("copy", "Copy", begin_copy)
	add("start", "Start here", mark_start)
	add("end", "End here", mark_end)
	add("paste", "Paste here", paste_here)
	add("cancel", "Cancel", cancel_copy)
	# Step entry: tap lanes to place notes one grid step apart, with no timing needed.
	add("step", "Step entry", func(): game.toggle_step_entry())
	add("back", "Back", func(): game.step_entry_advance(-1))
	add("rest", "Rest", func(): game.step_entry_advance(1))
	for key in ["back", "rest"]: buttons[key].caption_size = 15
	buttons.step.tooltip_text = "Tap a lane to place a note at the line; each tap moves one grid step on"
	buttons.back.tooltip_text = "Go back one grid step"
	buttons.rest.tooltip_text = "Skip one grid step without a note"
	# Stagger: keep the timing of a marked part and lay its notes out as a pattern.
	add("stagger", "Stagger", begin_stagger)
	add("up", "Stairs up", func(): apply_pattern("up"))
	add("down", "Stairs down", func(): apply_pattern("down"))
	add("zigzag", "Zigzag", func(): apply_pattern("zigzag"))
	add("alternate", "Alternate", func(): apply_pattern("alternate"))
	buttons.stagger.tooltip_text = "Mark a part, then turn its notes into stairs, a zigzag or alternating lanes"
	buttons.copy.tooltip_text = "Copy a part: mark its start and end at the line"
	buttons.paste.tooltip_text = "Paste the copied part so it starts at the line"
	buttons.text.tooltip_text = "Insert typed letters or numbers as shaped slides"
	buttons.number.tooltip_text = "Insert a number (0-9) drawn by at most two slides"
	buttons.letter.tooltip_text = "Turn this hold or slide into a letter or number"
	buttons.shape.tooltip_text = "Drag a point to move it, or drag the trail to add one"
	buttons.draw.tooltip_text = "Trace a slide on the road with your finger; it lands on whole lanes and the grid"
	buttons.points.tooltip_text = "Tap the trail to add or remove a connector"
	buttons.more.tooltip_text = "Snap, curves, endpoints and one-tap shapes"
	buttons.mode.tooltip_text = "Pause the music to move or correct notes; tap again to resume recording"
	buttons.all.tooltip_text = "Listen for every note type"
	for key in ["copy", "stagger"]: buttons[key].caption_size = 15
	for key in ["text", "number", "step"]: buttons[key].caption_size = 15
	add("section", "+ Section", func(): sections.begin())
	add("paste_section", "Sections", func(): sections.open_list())
	for key in ["section", "paste_section"]: buttons[key].caption_size = 15
	for key in ["move", "shape", "draw", "points", "more", "letter"]: buttons[key].caption_size = 15
	buttons.section.tooltip_text = "Tap the first note, then the last note, and name the part to keep it"
	buttons.paste_section.tooltip_text = "Paste a saved section so its first note lands on the selected note"
	fx_list = preload("res://scripts/recorder_fx_list.gd").new(); fx_list.game = game
	add("fx", "✦", func(): fx_list.toggle())
	buttons.fx.tooltip_text = "Stage FX: the notes that set off a light show, and timed Stage FX that run from a start to an end"
	fx_list.theme = preload("res://scripts/game_theme.gd").arcade(); popup_layer.add_child(fx_list)

func add(key: String, text: String, action: Callable) -> void:
	var b = ACTION.new(); b.text = text; b.caption_size = 17; b.compact = true; b.variant = "tool"
	add_child(b); b.pressed.connect(action); buttons[key] = b

func choose_mode(key: String) -> void:
	var arranger = game.note_arranger
	# Draw again turns drawing off.
	arranger.edit_mode = "shape" if key == "points" or (key == "draw" and arranger.edit_mode == "draw" and not game.dots_mode) else key
	arranger.clear_picked()
	if key == "draw" and game.step_entry: game.toggle_step_entry()
	game.dots_mode = key == "points" and not game.dots_mode
	game.refresh_arrange_controls()

func selected_note() -> Dictionary: return game.arrange_selection.get("note", {})

# Which buttons show, in order; "|" marks a gap between groups.
func wanted() -> Array:
	# The fixed part: the same buttons in the same places in Record and Correct mode.
	var keys: Array = ["mode", "undo", "redo", "aids"]
	# Always there: its Timed tab is where timed Stage FX are added.
	fx_list.count(); keys.append("fx")
	if not game.arranging: keys.append("all")
	keys.append_array(KINDS)
	if not game.arranging: return keys
	var note = selected_note()
	if sections.stage != "":
		keys.append("cancel")
		return keys
	# Sections sit in the same place whether or not a note is selected.
	if copy_stage == "": keys.append_array(["section", "paste_section"])
	if copy_stage == "pattern":
		keys.append_array(["up", "down", "zigzag", "alternate", "cancel"])
		return keys
	if copy_stage != "":
		keys.append_array(["start" if copy_stage == "start" else "end", "cancel"])
		return keys
	if not game.overlap_tools.groups.is_empty(): keys.append("overlaps")
	if note.is_empty():
		keys.append_array(["text", "number", "step", "copy", "stagger"])
		if game.note_arranger.can_draw_new(): keys.append("draw")
		if not clipboard.is_empty(): keys.append("paste")
		if game.step_entry: keys.append_array(["back", "rest"])
		return keys
	keys.append_array(["delete", "earlier", "later", "lane_left", "lane_right", "wild"])
	if note.kind in ["hold", "slide"]:
		if game.uses_skd_recorder_surface():
			# SKD authors an ordered chain of discrete channel nodes. A trace drawn here comes out
			# as such a chain (whole lanes, on the grid); text silhouettes and curves belong to
			# SYNK's Classic recorder, not the source format.
			keys.append_array(["move","shape","draw","points","more"])
		else: keys.append_array(MODES.keys()); keys.append_array(["more", "letter"])
	return keys

func _process(_delta: float) -> void:
	visible = game.mode == "record" and not (game.aids_drawer and game.aids_drawer.visible)
	if not game.arranging and copy_stage != "": copy_stage = ""
	if not game.arranging and sections.stage != "": sections.cancel()
	if game.arranging: sections.watch_taps()
	if not visible: return
	bottom_frames -= 1
	if bottom_frames <= 0:
		bottom_frames = 20
		var measured = clear_bottom()
		if absf(measured - column_bottom) > .002: column_bottom = measured; layout_key = ""
	var keys = wanted()
	var key = ",".join(keys) + ("|c" if game.arranging else "")
	if key != layout_key: layout_key = key; arrange(keys)
	refresh()

# The lowest column bottom (a share of this control's height) at which neither column reaches
# the track. The rail's outer edge is sampled from the far end to past the judgement bar,
# through the stage's own projection (SKD's warp bends it), and each column must end above the
# highest point where that edge reaches its inner side.
func clear_bottom() -> float:
	var field: Control = game.field
	if field == null or field.get("viewport") == null or field.world == null or field.world.camera == null: return COLUMN_BOTTOM
	var world = field.world
	var camera: Camera3D = world.camera
	var view = Vector2(field.viewport.size)
	var screen = field.get_global_rect()
	var area = get_global_rect()
	if view.x < 1 or screen.size.x < 1 or area.size.y < 1: return COLUMN_BOTTOM
	var edge = world.HIGHWAY_HALF_WIDTH + world.RAIL_WIDTH + OFF_TRACK_MARGIN
	var bottom = COLUMN_BOTTOM
	for side in [-1.0, 1.0]:
		var inner = area.position.x + (LEFT_X[1] if side < 0 else RIGHT_X[0]) * area.size.x
		for i in 97:
			var p = world.warp_point(Vector3(side * edge, 0.0, lerpf(-world.TRACK_LENGTH, 16.0, i / 96.0)))
			if camera.is_position_behind(p): continue
			var at = screen.position + camera.unproject_position(p) / view * screen.size
			if (at.x <= inner) if side < 0 else (at.x >= inner):
				bottom = minf(bottom, (at.y - area.position.y) / area.size.y - .015)
	return clampf(bottom, .45, COLUMN_BOTTOM)

func arrange(keys: Array) -> void:
	# Zoom and Snap (main.gd) sit on the top plate, so they must draw after it.
	for node in game.correct_zoom_controls:
		if node.get_parent() != self: node.reparent(self, false)
	for b in buttons.values(): b.visible = false
	var left_top = column(keys, LEFT_ORDER, LEFT_X, plate, LEFT_TOP_LIMIT)
	column(keys, RIGHT_ORDER, RIGHT_X, right_plate, RIGHT_TOP_LIMIT)
	# The column's caption ("Listen for" / "Change to") rides just above it.
	var caption: Control = game.record_types_caption
	if caption:
		caption.anchor_top = left_top - .034; caption.anchor_bottom = left_top - .004
		caption.offset_top = 0; caption.offset_bottom = 0
	var top_right = TOP_X[0][1]
	for i in TOP_ORDER.size(): if TOP_ORDER[i] in keys: top_right = maxf(top_right, TOP_X[i][1])
	top_plate.anchor_left = (TOP_LEFT_CORRECT if game.arranging else TOP_X[0][0] - .006); top_plate.anchor_right = top_right + .006
	top_plate.anchor_top = TOP_Y[0] - .006; top_plate.anchor_bottom = TOP_Y[1] + .006
	top_plate.offset_left = 0; top_plate.offset_right = 0; top_plate.offset_top = 0; top_plate.offset_bottom = 0
	for i in TOP_ORDER.size():
		var key: String = TOP_ORDER[i]
		if key not in keys: continue
		var b: Control = buttons[key]; b.visible = true
		b.anchor_left = TOP_X[i][0]; b.anchor_right = TOP_X[i][1]; b.anchor_top = TOP_Y[0]; b.anchor_bottom = TOP_Y[1]
		b.offset_left = 0; b.offset_right = 0; b.offset_top = 0; b.offset_bottom = 0

# Stacks the wanted buttons of one column upwards from column_bottom and fits its plate around
# them; rows get shorter if the column would rise past top_limit. Returns the plate's top.
func column(keys: Array, order: Array, x: Array, panel: Panel, top_limit: float) -> float:
	var rows: Array = []  # [keys in the row, gap above it, a pair left with one key]
	var gap = false
	for entry in order:
		if entry is String and entry == "|": gap = not rows.is_empty(); continue
		var row: Array = (entry if entry is Array else [entry]).filter(func(k): return k in keys)
		if row.is_empty(): continue
		var half = entry is Array and row.size() == 1
		# Two pairs that each lost a key share one row (SKD's Connector and More).
		if half and not gap and not rows.is_empty() and rows[-1][2]:
			rows[-1][0].append(row[0]); rows[-1][2] = false; continue
		rows.append([row, gap, half]); gap = false
	var height = .008 + .004
	for r in rows: height += ROW + (GROUP_GAP if r[1] else 0.0)
	var fit = clampf((column_bottom - top_limit - .012) / maxf(.001, height - .012), .7, 1.0)
	var row_height = ROW * fit
	height = .012 + (height - .012) * fit
	var top = column_bottom - height
	var y = top + .008
	for r in rows:
		var row: Array = r[0]
		if r[1]: y += GROUP_GAP * fit
		var width = (x[1] - x[0] - .012) / row.size()
		for i in row.size():
			var b: Control = buttons[row[i]]; b.visible = true
			b.anchor_left = x[0] + .006 + width * i + (.002 if i > 0 else 0.0); b.anchor_right = x[0] + .006 + width * (i + 1) - (.002 if i < row.size() - 1 else 0.0)
			b.anchor_top = y; b.anchor_bottom = y + row_height - .012
			b.offset_left = 0; b.offset_right = 0; b.offset_top = 0; b.offset_bottom = 0
		y += row_height
	panel.visible = not rows.is_empty()
	panel.anchor_left = x[0]; panel.anchor_right = x[1]; panel.anchor_top = top; panel.anchor_bottom = column_bottom
	panel.offset_left = 0; panel.offset_right = 0; panel.offset_top = 0; panel.offset_bottom = 0
	return top

# --- Copy a part and paste it somewhere else --------------------------------------------
# Correct mode's line is "here": scroll so the start of the part is on the line and mark it,
# scroll to its end and mark that, then scroll anywhere and paste. The copy keeps its place
# on the beat grid, so a part copied on the beat lands on the beat.
var copy_stage = ""          # "" · "start" (waiting for the start mark) · "end" (waiting for the end)
var copy_start = 0.0
var clipboard: Array = []    # copied notes, times relative to copy_start
var clipboard_span = 0.0

func here() -> float: return float(game.song_time)

func begin_copy() -> void:
	game.arrange_selection = {}
	mark_purpose = "copy"; copy_stage = "start"; game.refresh_arrange_controls()

func cancel_copy() -> void:
	if sections.stage != "": sections.cancel()
	copy_stage = ""; stagger_notes = []; game.refresh_arrange_controls()

# --- Stagger a part ---------------------------------------------------------------------
# Mark a part the same way as for a copy, then pick a pattern. The notes keep their times;
# only their lanes change, so a rhythm that was played right can be laid out as stairs.
var mark_purpose = "copy"     # what the start and end marks are for: "copy" or "stagger"
var stagger_notes: Array = [] # the marked notes themselves (not copies), in time order
func begin_stagger() -> void:
	game.arrange_selection = {}
	mark_purpose = "stagger"; copy_stage = "start"; game.refresh_arrange_controls()

# Notes that start together (a chord) move as one step of the pattern.
func stagger_groups() -> Array:
	var groups: Array = []
	for note in stagger_notes:
		if groups.is_empty() or float(note.time) - float(groups[-1][0].time) > .012: groups.append([note])
		else: groups[-1].append(note)
	return groups

# Lane of step `i` for a pattern that starts on `base`.
func pattern_lane(kind: String, base: int, i: int, second: int) -> int:
	var top = SynkChart.MAX_LANE
	if kind == "alternate":
		var other = second if second != base else (base + 2 if base + 2 <= top else base - 2)
		return base if i % 2 == 0 else other
	if kind == "zigzag":
		# Three lanes out and back: 0 1 2 3 2 1 0 ..., toward whichever side has the room.
		var along = i % 6
		var offset = along if along <= 3 else 6 - along
		return base + offset if base + 3 <= top else base - offset
	# Stairs run to the edge of the highway and come back.
	var walk = posmod(base + (i if kind == "up" else -i), top * 2)
	return walk if walk <= top else top * 2 - walk

func apply_pattern(kind: String) -> void:
	var groups = stagger_groups()
	if groups.is_empty(): cancel_copy(); return
	var lowest = func(group: Array) -> int:
		var low = SynkChart.MAX_LANE
		for note in group: low = mini(low, int(note.lane))
		return low
	var base: int = lowest.call(groups[0])
	var second: int = lowest.call(groups[1]) if groups.size() > 1 else base
	var in_document = false
	for note in stagger_notes:
		if game.document.notes.any(func(other): return is_same(other, note)): in_document = true
	if in_document: game.document.checkpoint()
	for i in groups.size():
		var change = pattern_lane(kind, base, i, second) - int(lowest.call(groups[i]))
		for note in groups[i]:
			# Keep every note of a chord on the highway.
			var shift = clampi(change, -int(note.lane), SynkChart.MAX_LANE - int(note.lane))
			note.lane = int(note.lane) + shift
			note.end_lane = clampi(int(note.end_lane) + shift, 0, SynkChart.MAX_LANE)
			for point in note.get("path", []): point.lane = clampf(float(point.lane) + shift, 0, SynkChart.MAX_LANE)
	if in_document: game.document.dirty = true
	var count = stagger_notes.size()
	copy_stage = ""; stagger_notes = []
	game.commit_take_history()
	if game.overlap_tools: game.overlap_tools.refresh()
	game.refresh_arrange_controls()
	game.tell("%d note%s laid out as %s." % [count, "" if count == 1 else "s", {"up": "stairs up", "down": "stairs down", "zigzag": "a zigzag", "alternate": "alternating lanes"}[kind]])

# --- Timed Stage FX: marking where one starts and ends ---------------------------------------
# From the Stage FX list's Timed tab (recorder_fx_list.gd): Start here, then End here, as for a
# copy. index -1 adds a new one (the effect is picked next), else marks that one again.
var timed_index = -1
func begin_mark_timed(index: int) -> void:
	if not game.arranging: game.seek_recording_to(here())
	game.arrange_selection = {}
	mark_purpose = "timed_fx"; timed_index = index; copy_stage = "start"; game.refresh_arrange_controls()

func mark_start() -> void:
	copy_start = here(); copy_stage = "end"; game.refresh_arrange_controls()

func mark_end() -> void:
	var from = minf(copy_start, here()); var to = maxf(copy_start, here())
	if to - from < .05: game.tell("Scroll to the end of the part first."); return
	if mark_purpose == "timed_fx":
		copy_stage = ""; game.refresh_arrange_controls()
		fx_list.timed_marked(timed_index, from, to)
		return
	if mark_purpose == "stagger":
		stagger_notes = []
		for note in game.capture.notes + game.document.notes:
			if float(note.time) >= from - .001 and float(note.time) <= to + .001 and game.recorder.writable(note): stagger_notes.append(note)
		if stagger_notes.size() < 2: stagger_notes = []; game.tell("Mark a part with at least two notes to stagger."); return
		stagger_notes.sort_custom(func(a, b): return float(a.time) < float(b.time))
		copy_start = from; copy_stage = "pattern"
		game.refresh_arrange_controls(); return
	var found: Array = []
	for note in game.capture.notes + game.document.notes:
		if float(note.time) >= from - .001 and float(note.time) <= to + .001:
			var copy: Dictionary = note.duplicate(true); copy.time = float(note.time) - from; found.append(copy)
	if found.is_empty(): game.tell("There are no notes between %.2f and %.2f s." % [from, to]); return
	found.sort_custom(func(a, b): return float(a.time) < float(b.time))
	clipboard = found; clipboard_span = to - from; copy_start = from; copy_stage = ""
	game.refresh_arrange_controls()
	game.tell("Copied %d note%s. Scroll to a new place and tap Paste here." % [found.size(), "" if found.size() == 1 else "s"])

# One step of the recorder's grid (its subdivision of the beat).
func grid_step() -> float:
	return 60.0 / maxf(1.0, float(game.chart_bpm())) / maxf(1.0, float(game.recorder.division))

func paste_here() -> void:
	if clipboard.is_empty(): return
	var step = grid_step()
	var shift = roundf((here() - copy_start) / step) * step
	var at = copy_start + shift
	var copies: Array = []
	var locks = game.recorder.locks()
	for source in clipboard:
		if source.kind in locks: continue
		var note: Dictionary = source.duplicate(true); note.time = float(source.time) + at
		if float(note.time) < 0 or float(note.time) + float(note.duration) > game.length() + .001:
			game.tell("The copied part doesn't fit before the end of the song."); return
		copies.append(note)
	if copies.is_empty(): game.tell("Those note types are locked."); return
	game.space_authored_notes(copies, game.capture.notes + game.document.notes)
	game.capture.notes.append_array(copies)
	game.capture.notes.sort_custom(func(a, b): return float(a.time) < float(b.time))
	game.commit_take_history()
	if game.overlap_tools: game.overlap_tools.refresh()
	game.refresh_arrange_controls()
	game.tell("Pasted %d note%s at %.2f s." % [copies.size(), "" if copies.size() == 1 else "s", at])

# The help line while copying, or "" when not copying.
func copy_help() -> String:
	if sections.help() != "": return sections.help()
	if copy_stage == "pattern": return "%d notes marked. Choose a pattern; their timing stays as recorded." % stagger_notes.size()
	if mark_purpose == "timed_fx" and copy_stage == "start": return "Timed Stage FX: scroll to where it should start, then tap Start here."
	if mark_purpose == "timed_fx" and copy_stage == "end": return "Starts at %.2f s. Scroll to where it should end, then tap End here." % copy_start
	if copy_stage == "start": return "Scroll so the start of the part is on the line, then tap Start here."
	if copy_stage == "end": return "Start at %.2f s. Scroll to the end of the part, then tap End here." % copy_start
	return ""

func refresh() -> void:
	buttons.mode.text = "Record" if game.arranging else "Correct"
	buttons.undo.disabled = game.take_undo.is_empty()
	buttons.redo.disabled = game.take_redo.is_empty()
	buttons.aids.set_selected(game.aids_drawer.visible)
	buttons.fx.text = "✦ %d" % fx_list.cached_count if fx_list.cached_count > 0 else "✦ FX"
	buttons.fx.set_selected(fx_list.card.visible)
	buttons.step.set_selected(game.step_entry)
	var arranger_now = game.note_arranger
	buttons.draw.text = "Draw slide" if selected_note().is_empty() else "Redraw"
	buttons.draw.set_selected(game.arranging and not game.dots_mode and arranger_now.edit_mode == "draw")
	buttons.delete.text = "Delete point" if arranger_now.picked().get("kind", "") == "point" else "Delete"
	var locks = game.recorder.locks()
	var pass_name = game.recorder.current_pass()
	if not game.arranging:
		# Record mode: the types the recorder listens for are lit.
		buttons.all.set_selected(game.record_types.size() == 4)
		buttons.all.disabled = pass_name != "all"
		for kind in KINDS:
			buttons[kind].set_selected(kind in game.record_types)
			buttons[kind].disabled = kind in locks or (pass_name != "all" and kind != pass_name)
		return
	var tools = game.overlap_tools
	var n = tools.groups.size()
	buttons.overlaps.text = "%d overlap%s" % [n, "" if n == 1 else "s"]
	buttons.overlaps.set_selected(tools.open)
	var note = selected_note()
	buttons.paste_section.disabled = note.is_empty() or sections.sections().is_empty()
	buttons.number.disabled = "slide" in locks or (pass_name != "all" and pass_name != "slide")
	if note.is_empty():
		# Nothing selected: the type buttons and Delete keep their places, waiting for a note.
		for kind in KINDS: buttons[kind].set_selected(false); buttons[kind].disabled = true
		buttons.delete.disabled = true
		return
	for kind in KINDS:
		buttons[kind].set_selected(note.kind == kind)
		buttons[kind].disabled = note.kind in locks or kind in locks or (pass_name != "all" and kind != pass_name)
	var arranger = game.note_arranger
	for key in MODES:
		buttons[key].set_selected(game.dots_mode if key == "points" else (not game.dots_mode and arranger.edit_mode == key))
	buttons.more.set_selected(arranger.expanded)
	buttons.letter.disabled = "slide" in locks or note.kind in locks
	buttons.delete.disabled = note.kind in locks
	var wild = SynkWildScenes.of(note)
	buttons.wild.set_selected(wild != ""); buttons.wild.text = "✦ " + SynkWildScenes.NAMES[wild] if wild != "" else "Stage FX"
	buttons.wild.disabled = note.kind in locks
