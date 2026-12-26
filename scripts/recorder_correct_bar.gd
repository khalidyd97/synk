extends Control
# The recorder's buttons, stacked in rows on both sides of the highway so nothing covers the track.
# Every button is a full finger tall. The road is a triangle on screen, so the rows follow its edge:
# the lowest row holds two buttons, the rows above it more, and the stacks stand on the lowest
# height where two buttons still fit beside the road. The most used buttons sit lowest, where
# thumbs rest, and never move when the rows above them come and go:
#   left:   note types (record: what to listen for; correct: change the selected note to),
#           Undo Redo, then Correct / Record with All at the very bottom.
#   right:  recording: Loop and Redo 2 bars (recorder_loop.gd). Otherwise correct mode's tools. A selected note: sections and Stage FX, how to edit its shape,
#           then the lane and timing nudges and Delete at the bottom. More swaps them for the
#           arranger's reshaping tools (recorder_note_arranger.gd). Nothing selected: sections,
#           Copy and Stagger, Type text and Number, Draw slide, and Step entry at the bottom.
#   top:    Aids, beside Zoom and Snap (main.gd) on one plate, and ✦ with the number of Stage
#           FX (notes and timed), which opens their list (recorder_fx_list.gd): a Notes tab to
#           jump to any of them, and a Timed tab for Stage FX that run from a start to an end.
#           Test plays the chart from the line and comes back (recorder_test.gd).
# Every button calls the recorder's existing actions; this file only decides what shows.

const ACTION = preload("res://scripts/recorder_action.gd")
const A = preload("res://scripts/arcade_style.gd")
var game: Control
var buttons: Dictionary = {}
var layout_key = ""
const KINDS = ["tap", "hold", "slide", "flick"]
const MODES = {"move": "Move", "shape": "Bend", "draw": "Draw", "points": "Connector"}
# Which row a button lives in, top to bottom; a row shows only the buttons wanted now.
const LEFT_ROWS = [["tap", "hold"], ["slide", "flick"], ["undo", "redo"], ["mode", "all"]]
const RIGHT_ROWS = [["section", "paste_section", "copy", "stagger", "letter", "wild"],
	["move", "shape", "draw", "points", "paste"], ["overlaps", "text", "number", "more", "lane_left", "lane_right"],
	["back", "rest", "earlier", "later"], ["up", "down"], ["zigzag", "alternate"],
	["loop", "again"], ["step"], ["start"], ["end"], ["delete"], ["cancel"]]
# Sizes in design units (2.3 to a point on a phone).
const ROW = 90.0          # a button's height
const ROW_LEAST = 60.0    # when the rows would not fit otherwise
const GAP = 8.0
const CELL = 150.0        # a button's width where there is room
const CELL_LEAST = 112.0
const EDGE = .012         # the stacks start this share of the width in from the sides
const LOWEST = .975
const HIGHEST = .45
# While recording a thumb taps the outer lanes from beside the rails (highway.gd input_position), so
# the rows end above that place: the left ones always, as they never move, the right ones then.
const LEFT_LOWEST = .63
# Aids sits in the top bar; in Correct mode the bar's plate also holds Zoom and Snap (main.gd).
const TOP_ORDER = ["aids", "fx", "test"]
const TOP_X = [[.462, .528], [.534, .596], [.602, .68]]
const TOP_Y = [.014, .12]
const TOP_LEFT_CORRECT = .114
# The rows never reach over the track (judgement bar and rails included). Where it runs depends on
# the screen's shape, its safe area and the camera, so it is measured, not fixed.
const OFF_TRACK_MARGIN = .4   # world units beyond the rail's outer edge (its glow)
const LEFT_TOP_LIMIT = .24    # under the seek strip, with room for the caption
const RIGHT_TOP_LIMIT = .135  # under Stop & review
const STRIP_BOTTOM = .2       # above this the right rows keep clear of the seek strip
const STRIP_RIGHT = .68
var column_bottom = LOWEST
var bottom_frames = 0
var track_edge = {-1: PackedVector2Array(), 1: PackedVector2Array()}   # each side's edge, top to bottom, in this control's units
var top_plate: Panel
var sections: Control   # named sections: save one from a first and last note, paste it at a note
var popup_layer: CanvasLayer
var fx_list: Control    # every Stage FX note, to jump to

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style = StyleBoxFlat.new(); style.bg_color = Color(.05, .05, .06, .92)
	style.border_color = Color(1, 1, 1, .07); style.set_border_width_all(1); style.set_corner_radius_all(22)
	top_plate = Panel.new(); add_child(top_plate); top_plate.mouse_filter = Control.MOUSE_FILTER_STOP
	top_plate.add_theme_stylebox_override("panel", style)
	# The full-screen popups (Sections list, Stage FX list) live on their own canvas layer, over every
	# recorder control, and show only while the bar does.
	popup_layer = CanvasLayer.new(); popup_layer.name = "RecorderPopups"; popup_layer.layer = 90; add_child(popup_layer)
	visibility_changed.connect(func(): popup_layer.visible = is_visible_in_tree())
	sections = preload("res://scripts/recorder_sections.gd").new(); sections.game = game
	sections.theme = preload("res://scripts/game_theme.gd").arcade(); popup_layer.add_child(sections)
	add("mode", "Correct", game.toggle_arrange)
	add("all", "All", game.select_all_record_types)
	add("again", "Redo 2 bars", func(): game.recorder_loop.again())
	add("loop", "Loop", func(): game.recorder_loop.cycle())
	buttons.again.tooltip_text = "Drop the last bars and record them again after a run-up"
	buttons.loop.tooltip_text = "Record the same 2 or 4 bars round and round; a round you play replaces the one before"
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
	add("test", "Test", func(): game.recorder_test.start())
	buttons.test.tooltip_text = "Play the chart from here with real judging, then come straight back"
	add("delete", "Delete", game.delete_arrange_note)
	buttons.delete.variant = "danger"
	add("earlier", "Earlier", func(): game.nudge_arrange_note(-1, 0))
	add("later", "Later", func(): game.nudge_arrange_note(1, 0))
	add("lane_left", "◂ Lane", func(): game.nudge_arrange_note(0, -1))
	add("lane_right", "Lane ▸", func(): game.nudge_arrange_note(0, 1))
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
	add("section", "+ Section", func(): sections.begin())
	add("paste_section", "Sections", func(): sections.open_list())
	buttons.section.tooltip_text = "Tap the first note, then the last note, and name the part to keep it"
	buttons.paste_section.tooltip_text = "Paste a saved section so its first note lands on the selected note"
	fx_list = preload("res://scripts/recorder_fx_list.gd").new(); fx_list.game = game
	add("fx", "✦", func(): fx_list.toggle())
	buttons.fx.tooltip_text = "Stage FX: the notes that set off a light show, and timed Stage FX that run from a start to an end"
	fx_list.theme = preload("res://scripts/game_theme.gd").arcade(); popup_layer.add_child(fx_list)

func add(key: String, text: String, action: Callable) -> void:
	var b = ACTION.new(); b.text = text; b.caption_size = 23; b.compact = true; b.variant = "tool" if key in TOP_ORDER else "surface"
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
	# Marking a part (Copy, Stagger, Section) is finished or cancelled before a test.
	if copy_stage == "" and sections.stage == "": keys.append("test")
	if not game.arranging: keys.append_array(["all", "loop", "again"])
	keys.append_array(KINDS)
	if not game.arranging: return keys
	var note = selected_note()
	if sections.stage != "":
		keys.append("cancel")
		return keys
	# More: the arranger's reshaping tools take the right side until Back.
	if reshaping(): keys.append("more"); return keys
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

func reshaping() -> bool:
	return game.note_arranger.expanded and copy_stage == "" and selected_note().get("kind", "") in ["hold", "slide"]

func _process(_delta: float) -> void:
	visible = game.mode == "record" and not (game.aids_drawer and game.aids_drawer.visible)
	if not game.arranging and copy_stage != "": copy_stage = ""
	if not game.arranging and sections.stage != "": sections.cancel()
	if game.arranging: sections.watch_taps()
	if not visible: return
	bottom_frames -= 1
	if bottom_frames <= 0:
		bottom_frames = 20
		if measure_track(): layout_key = ""
	var keys = wanted()
	var key = ",".join(keys) + ("|c" if game.arranging else "")
	if reshaping(): for b in game.note_arranger.more_tools(): key += "," + str(b.get_instance_id())
	if key != layout_key: layout_key = key; arrange(keys)
	refresh()

# Samples the rail's outer edge on both sides, from the far end to past the judgement bar, through
# the stage's own projection (SKD's warp bends it). Returns true when it moved.
func measure_track() -> bool:
	var field: Control = game.field
	if field == null or field.get("viewport") == null or field.world == null or field.world.camera == null: return false
	var world = field.world
	var camera: Camera3D = world.camera
	var view = Vector2(field.viewport.size)
	var screen = field.get_global_rect()
	var area = get_global_rect()
	if view.x < 1 or screen.size.x < 1 or area.size.y < 1: return false
	var edge = world.HIGHWAY_HALF_WIDTH + world.RAIL_WIDTH + OFF_TRACK_MARGIN
	var moved = false
	for side in [-1, 1]:
		var points = PackedVector2Array()
		for i in 97:
			var p = world.warp_point(Vector3(side * edge, 0.0, lerpf(-world.TRACK_LENGTH, 16.0, i / 96.0)))
			if camera.is_position_behind(p): continue
			points.append(screen.position + camera.unproject_position(p) / view * screen.size - area.position)
		var old: PackedVector2Array = track_edge[side]
		moved = moved or old.size() != points.size() or range(points.size()).any(func(i): return points[i].distance_to(old[i]) > 3)
		track_edge[side] = points
	var bottom = LOWEST
	while bottom > HIGHEST and minf(room(-1, bottom * size.y), room(1, bottom * size.y)) < CELL_LEAST * 2 + GAP: bottom -= .005
	# A camera whose road is as wide everywhere (seen from above): the usual place, whatever the room.
	if bottom <= HIGHEST: bottom = LOWEST
	if absf(bottom - column_bottom) > .002: moved = true
	column_bottom = bottom
	return moved

# How wide a row whose bottom is at height y may be on that side.
func room(side: int, y: float) -> float:
	var free = size.x * .35
	var points: PackedVector2Array = track_edge[side]
	for i in points.size():
		if points[i].y > y: break
		var x = points[i].x
		if i + 1 < points.size() and points[i + 1].y > y: x = lerpf(x, points[i + 1].x, (y - points[i].y) / maxf(.001, points[i + 1].y - points[i].y))
		free = minf(free, x - EDGE * size.x if side < 0 else size.x * (1 - EDGE) - x)
	return free

func arrange(keys: Array) -> void:
	# Zoom and Snap (main.gd) sit on the top plate, so they must draw after it.
	for node in game.correct_zoom_controls:
		if node.get_parent() != self: node.reparent(self, false)
	for b in buttons.values(): b.visible = false
	# All steps away in Correct mode, but keeps its place beside the mode button (null: an empty spot).
	var left: Array = LEFT_ROWS.map(func(row): return row.map(func(k): return buttons[k] if k in keys else null))
	var left_top = stack(left, -1, LEFT_TOP_LIMIT)
	var right: Array = game.note_arranger.more_rows(buttons.more) if reshaping() else RIGHT_ROWS.map(func(row): return row.filter(func(k): return k in keys).map(func(k): return buttons[k]))
	stack(right, 1, RIGHT_TOP_LIMIT)
	# The column's caption ("Listen for" / "Change to") rides just above it.
	var caption: Control = game.record_types_caption
	if caption:
		caption.anchor_left = EDGE; caption.anchor_right = EDGE + (CELL * 2 + GAP) / size.x
		caption.anchor_top = left_top - .042; caption.anchor_bottom = left_top - .006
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

# Stacks rows of buttons upwards from column_bottom, each as wide as the road leaves room for; a row
# with too many buttons for its height becomes two. The rows get shorter if they would rise past
# top_limit. Returns the top of the stack, as a share of the height.
func stack(rows: Array, side: int, top_limit: float) -> float:
	rows = rows.filter(func(row): return row.any(func(b): return b != null))
	var lowest = (minf(column_bottom, LEFT_LOWEST) if side < 0 or not game.arranging else column_bottom) * size.y
	var height = ROW
	var spots: Array = []
	var top = lowest
	while true:
		spots = []
		var y = lowest
		for r in range(rows.size() - 1, -1, -1):
			var row: Array = rows[r].duplicate()
			while not row.is_empty():
				var width = room(side, y)
				if side > 0 and y - height < STRIP_BOTTOM * size.y: width = minf(width, (1 - EDGE - STRIP_RIGHT) * size.x)
				width = maxf(width, CELL_LEAST * 2 + GAP)
				var fit = clampi(int((width + GAP) / (CELL_LEAST + GAP)), 2, row.size() if row.size() > 1 else 2)
				var line: Array = row.slice(maxi(0, row.size() - fit)); row = row.slice(0, maxi(0, row.size() - fit))
				var cells = line.size()
				var cell = minf(CELL, (width - GAP * (cells - 1)) / cells)
				if cells == 1: cell = minf(CELL * 2 + GAP, width)
				var from = EDGE * size.x if side < 0 else size.x * (1 - EDGE) - cell * cells - GAP * (cells - 1)
				for i in cells: if line[i] != null: spots.append([line[i], Rect2(from + i * (cell + GAP), y - height, cell, height)])
				top = y - height
				y -= height + GAP
		if top >= top_limit * size.y or height <= ROW_LEAST: break
		height -= 3
	for spot in spots:
		var b: Control = spot[0]; var r: Rect2 = spot[1]
		b.visible = true
		b.anchor_left = r.position.x / size.x; b.anchor_right = r.end.x / size.x
		b.anchor_top = r.position.y / size.y; b.anchor_bottom = r.end.y / size.y
		b.offset_left = 0; b.offset_right = 0; b.offset_top = 0; b.offset_bottom = 0
	return top / size.y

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
		var loop = game.recorder_loop
		buttons.loop.text = "Loop %d bars" % loop.bars if loop.bars > 0 else "Loop"; buttons.loop.set_selected(loop.bars > 0)
		buttons.again.text = "Redo round" if loop.bars > 0 else "Redo 2 bars"; buttons.again.disabled = not loop.ready_to_record()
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
	buttons.more.text = "Back" if arranger.expanded else "More"
	buttons.letter.disabled = "slide" in locks or note.kind in locks
	buttons.delete.disabled = note.kind in locks
	var wild = SynkWildScenes.of(note)
	buttons.wild.set_selected(wild != ""); buttons.wild.text = "✦ " + SynkWildScenes.NAMES[wild] if wild != "" else "Stage FX"
	buttons.wild.disabled = note.kind in locks
