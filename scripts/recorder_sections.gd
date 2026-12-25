extends Control
# Named sections in the recorder's Correct mode.
#   Save section:  tap the first note of the part, then its last note, then name it. Every note
#                  from the first note's start to the last note's start is kept, whole.
#   Paste section: select a note, tap Sections and choose a section. The selected note is
#                  replaced: the section's first note lands exactly on its time, the rest keep
#                  their beat spacing, and every note keeps the lane it was saved with.
# Sections are saved in the preferences (not the chart), so they work in every chart and song.
# They remember the BPM they were copied at; pasting into a chart with another BPM keeps the
# rhythm in beats.

const ACTION = preload("res://scripts/recorder_action.gd")
const A = preload("res://scripts/arcade_style.gd")
const MAX_SECTIONS = 40
var game: Control

var stage = ""                 # "" · "first" (tap the first note) · "last" (tap the last note) · "name"
var first_note: Dictionary = {}
var picked: Array = []         # the notes of the part being saved, copied, times relative to the first
var picked_bpm = 120.0
var name_field: LineEdit
var list_card: Control
var list_box: VBoxContainer
var last_seen = null           # the selection already handled while picking

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name_field = LineEdit.new(); add_child(name_field)
	name_field.modulate.a = 0.0; name_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_field.max_length = 24; name_field.size = Vector2(4, 4)
	name_field.placeholder_text = "Name this section"
	name_field.text_submitted.connect(func(value: String): save_named(value))

# --- Saved sections -------------------------------------------------------------------------
func sections() -> Array:
	var stored = game.prefs.get_value("recorder", "sections", [])
	return stored if stored is Array else []

func store(list: Array) -> void:
	game.prefs.set_value("recorder", "sections", list); game.prefs.save("user://preferences.cfg")

# --- Picking the first and last note ---------------------------------------------------------
func begin() -> void:
	close_list()
	first_note = {}; picked = []; last_seen = null
	# A note that is already selected is taken as the first note.
	var note = selected()
	if not note.is_empty():
		take_first(note)
	else:
		stage = "first"
	game.refresh_arrange_controls()

func cancel() -> void:
	stage = ""; first_note = {}; picked = []; last_seen = null
	game.refresh_arrange_controls()

func selected() -> Dictionary: return game.arrange_selection.get("note", {})

func take_first(note: Dictionary) -> void:
	first_note = note; stage = "last"; last_seen = note
	game.arrange_selection = {}
	game.tell("First note at %.2f s. Now tap the last note of the section." % float(note.time))

func take_last(note: Dictionary) -> void:
	last_seen = note
	game.arrange_selection = {}
	var from = minf(float(first_note.time), float(note.time)); var to = maxf(float(first_note.time), float(note.time))
	var found: Array = []
	for n in game.capture.notes + game.document.notes:
		if float(n.time) >= from - .001 and float(n.time) <= to + .001:
			var copy: Dictionary = n.duplicate(true); copy.time = float(n.time) - from; found.append(copy)
	found.sort_custom(func(a, b): return float(a.time) < float(b.time))
	picked = found; picked_bpm = float(game.chart_bpm())
	stage = "name"
	name_field.text = ""
	game.floating_text_input.open_for(name_field)
	game.refresh_arrange_controls()

# Called every frame by the correct bar while picking: a tapped note becomes the next mark.
func watch_taps() -> void:
	if stage == "name":
		# The name box was closed without saving.
		if not game.floating_text_input.overlay.visible: cancel(); game.tell("Section not saved.")
		return
	if stage not in ["first", "last"]: return
	var note = selected()
	if note.is_empty() or is_same(note, last_seen): return
	if stage == "first": take_first(note)
	else: take_last(note)

func save_named(value: String) -> void:
	if stage != "name" or picked.is_empty(): return
	var title = value.strip_edges()
	var list = sections()
	if title.is_empty(): title = "Section %d" % (list.size() + 1)
	var entry = {"name": title, "bpm": picked_bpm, "notes": picked.duplicate(true)}
	var replaced = false
	for i in list.size():
		if str(list[i].get("name", "")) == title: list[i] = entry; replaced = true
	if not replaced: list.append(entry)
	while list.size() > MAX_SECTIONS: list.remove_at(0)
	store(list)
	var count = picked.size()
	stage = ""; first_note = {}; picked = []; last_seen = null
	game.refresh_arrange_controls()
	game.tell("Saved \"%s\": %d note%s%s." % [title, count, "" if count == 1 else "s", " (replaced the old one)" if replaced else ""])

# --- Pasting at a selected note ----------------------------------------------------------------
func open_list() -> void:
	if selected().is_empty(): game.tell("Select the note to paste at first."); return
	if sections().is_empty(): game.tell("Save a section first."); return
	if list_card == null: build_list()
	fill_list()
	list_card.visible = true
	preload("res://scripts/ui_motion.gd").screen(list_card)

func close_list() -> void:
	if list_card: list_card.visible = false

# The notes of a section placed so its first note starts at `at`, scaled from its own BPM to
# the chart's so the rhythm stays the same in beats.
static func placed(section: Dictionary, at: float, chart_bpm: float) -> Array:
	var scale = maxf(1.0, float(section.get("bpm", chart_bpm))) / maxf(1.0, chart_bpm)
	var result: Array = []
	for source in section.get("notes", []):
		var note: Dictionary = source.duplicate(true)
		note.time = at + float(source.time) * scale
		note.duration = float(source.get("duration", 0.0)) * scale
		for point in note.get("path", []): point.offset = float(point.offset) * scale
		if note.has("checkpoints"): note.checkpoints = note.checkpoints.map(func(o): return float(o) * scale)
		result.append(note)
	return result

func paste(index: int) -> int:
	close_list()
	var list = sections()
	if index < 0 or index >= list.size(): return 0
	var target = selected()
	if target.is_empty(): game.tell("Select the note to paste at first."); return 0
	var section: Dictionary = list[index]
	var notes = placed(section, float(target.time), float(game.chart_bpm()))
	var locks = game.recorder.locks()
	if target.kind in locks: game.tell("The selected note's type is locked."); return 0
	# The selected note is replaced by the section; every other note stays.
	var existing: Array = (game.capture.notes + game.document.notes).filter(func(other): return not is_same(other, target))
	var copies: Array = []
	for note in notes:
		if note.kind in locks: continue
		if float(note.time) + float(note.duration) > game.length() + .001:
			game.tell("\"%s\" doesn't fit before the end of the song." % section.name); return 0
		# A note identical to one already there is not doubled.
		if existing.any(func(other): return other.kind == note.kind and absf(float(other.time) - float(note.time)) < .002 and absf(float(other.lane) - float(note.lane)) < .01): continue
		copies.append(note)
	if copies.is_empty(): game.tell("Nothing new to paste: those notes are already there or locked."); return 0
	# Removed in place, so every reference to the note lists stays valid.
	var at_document = index_of(game.document.notes, target)
	if at_document >= 0:
		game.document.checkpoint()
		game.document.notes.remove_at(at_document)
		game.document.selected = -1; game.document.dirty = true
	else:
		var at_capture = index_of(game.capture.notes, target)
		if at_capture >= 0: game.capture.notes.remove_at(at_capture)
	# The notes keep the exact lanes they were saved with (no automatic spacing).
	game.capture.notes.append_array(copies)
	game.capture.notes.sort_custom(func(a, b): return float(a.time) < float(b.time))
	game.arrange_selection = {}
	game.commit_take_history()
	if game.overlap_tools: game.overlap_tools.refresh()
	game.refresh_arrange_controls()
	game.tell("Pasted \"%s\" at %.2f s: %d note%s." % [section.name, float(target.time), copies.size(), "" if copies.size() == 1 else "s"])
	return copies.size()

static func index_of(list: Array, note: Dictionary) -> int:
	for i in list.size():
		if is_same(list[i], note): return i
	return -1

func delete(index: int) -> void:
	var list = sections()
	if index < 0 or index >= list.size(): return
	var title = str(list[index].name)
	list.remove_at(index); store(list)
	if list.is_empty(): close_list()
	else: fill_list()
	game.refresh_arrange_controls()
	game.tell("Deleted \"%s\"." % title)

# --- The section list --------------------------------------------------------------------------
func build_list() -> void:
	list_card = Control.new(); add_child(list_card)
	list_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	list_card.mouse_filter = Control.MOUSE_FILTER_STOP; list_card.visible = false
	var dim = ColorRect.new(); dim.color = Color(A.INK, .72); list_card.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent):
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed: close_list())
	var card = Panel.new(); list_card.add_child(card)
	# Full screen: the dim covers the whole display, the card fills the safe area.
	preload("res://scripts/popup_fit.gd").attach(game, dim, card)
	var box = StyleBoxFlat.new(); box.bg_color = Color(A.NIGHT, .96); box.set_corner_radius_all(roundi(A.CARD_RADIUS))
	box.shadow_color = Color(0, 0, 0, .5); box.shadow_size = 24
	card.add_theme_stylebox_override("panel", box)
	var heading = Label.new(); card.add_child(heading); heading.text = "Paste a section"
	heading.add_theme_font_override("font", A.SERIF); heading.add_theme_font_size_override("font_size", 40)
	heading.anchor_left = .05; heading.anchor_right = .7; heading.anchor_top = .04; heading.anchor_bottom = .14
	var hint = Label.new(); card.add_child(hint); hint.name = "Hint"
	hint.add_theme_font_size_override("font_size", 22); hint.add_theme_color_override("font_color", A.MUTED)
	hint.anchor_left = .05; hint.anchor_right = .95; hint.anchor_top = .14; hint.anchor_bottom = .22
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var close = ACTION.new(); card.add_child(close); close.text = "Cancel"; close.variant = "surface"; close.compact = true; close.caption_size = 26
	close.anchor_left = .76; close.anchor_right = .95; close.anchor_top = .018; close.anchor_bottom = .13
	close.pressed.connect(close_list)
	var scroll = ScrollContainer.new(); card.add_child(scroll)
	scroll.anchor_left = .04; scroll.anchor_right = .96; scroll.anchor_top = .24; scroll.anchor_bottom = .95
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_box = VBoxContainer.new(); scroll.add_child(list_box)
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 8)

func fill_list() -> void:
	for child in list_box.get_children(): list_box.remove_child(child); child.queue_free()
	var target = selected()
	var hint: Label = list_card.find_child("Hint", true, false)
	hint.text = "Replaces the selected note at %.2f s. The section's notes keep their lanes and beat spacing." % float(target.get("time", 0.0))
	var list = sections()
	for i in list.size():
		var section: Dictionary = list[i]
		var notes: Array = section.get("notes", [])
		var beats = 0.0
		for n in notes: beats = maxf(beats, float(n.time) * float(section.get("bpm", 120.0)) / 60.0)
		var row = HBoxContainer.new(); list_box.add_child(row)
		row.add_theme_constant_override("separation", 8)
		var index = i
		var paste_button = ACTION.new(); row.add_child(paste_button)
		paste_button.text = "%s  ·  %d note%s  ·  %s beat%s" % [section.get("name", "Section"), notes.size(), "" if notes.size() == 1 else "s", str(snappedf(beats, .25)), "" if is_equal_approx(beats, 1.0) else "s"]
		paste_button.variant = "surface"; paste_button.compact = true; paste_button.caption_size = 25
		paste_button.custom_minimum_size = Vector2(0, 92); paste_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		paste_button.pressed.connect(func(): paste(index))
		var delete_button = ACTION.new(); row.add_child(delete_button)
		delete_button.text = "Delete"; delete_button.variant = "danger"; delete_button.compact = true; delete_button.caption_size = 24
		delete_button.custom_minimum_size = Vector2(170, 92)
		delete_button.pressed.connect(func(): delete(index))

# --- Help line while picking -----------------------------------------------------------------
func help() -> String:
	if stage == "first": return "Save section: tap the first note of the part."
	if stage == "last": return "First note at %.2f s. Tap the last note of the part." % float(first_note.get("time", 0.0))
	if stage == "name": return "Name the section to save its %d note%s." % [picked.size(), "" if picked.size() == 1 else "s"]
	return ""
