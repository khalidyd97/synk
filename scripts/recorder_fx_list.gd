extends Control
# The recorder's Stage FX list: every note that sets off a light show, in time order, from the
# take and the chart. Tapping one scrolls the take so the note sits just above the line, and
# selects it (switching to Correct mode if recording). Opened from the ✦ button in the top bar
# (recorder_correct_bar.gd), which also shows how many there are.

const ACTION = preload("res://scripts/recorder_action.gd")
const A = preload("res://scripts/arcade_style.gd")
const LEAD = .3   # seconds past the note after a jump: Correct mode shows played notes above the line
var game: Control
var card: Control
var list_box: VBoxContainer
var hint: Label
var cached_count = 0
var count_frames = 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = Control.new(); add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.mouse_filter = Control.MOUSE_FILTER_STOP; card.visible = false
	var dim = ColorRect.new(); dim.color = Color(A.INK, .72); card.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent):
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed: close())
	var panel = Panel.new(); card.add_child(panel)
	# Full screen: the dim covers the whole display, the card fills the safe area.
	preload("res://scripts/popup_fit.gd").attach(game, dim, panel)
	var box = StyleBoxFlat.new(); box.bg_color = Color(A.NIGHT, .96); box.set_corner_radius_all(roundi(A.CARD_RADIUS))
	box.shadow_color = Color(0, 0, 0, .5); box.shadow_size = 24
	panel.add_theme_stylebox_override("panel", box)
	var heading = Label.new(); panel.add_child(heading); heading.text = "Stage FX notes"
	heading.add_theme_font_override("font", A.SERIF); heading.add_theme_font_size_override("font_size", 28)
	heading.anchor_left = .05; heading.anchor_right = .7; heading.anchor_top = .04; heading.anchor_bottom = .14
	hint = Label.new(); panel.add_child(hint)
	hint.add_theme_font_size_override("font_size", 15); hint.add_theme_color_override("font_color", A.MUTED)
	hint.anchor_left = .05; hint.anchor_right = .95; hint.anchor_top = .14; hint.anchor_bottom = .21
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var close_button = ACTION.new(); panel.add_child(close_button); close_button.text = "Close"
	close_button.variant = "tool"; close_button.compact = true; close_button.caption_size = 16
	close_button.anchor_left = .76; close_button.anchor_right = .95; close_button.anchor_top = .045; close_button.anchor_bottom = .13
	close_button.pressed.connect(close)
	var scroll = ScrollContainer.new(); panel.add_child(scroll)
	scroll.anchor_left = .04; scroll.anchor_right = .96; scroll.anchor_top = .22; scroll.anchor_bottom = .96
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preload("res://scripts/drag_scroll.gd").attach(scroll)
	list_box = VBoxContainer.new(); scroll.add_child(list_box)
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 6)

# Every Stage FX note: {note, document, index}, in time order.
func entries() -> Array:
	var result: Array = []
	var sources = [game.capture.notes, game.document.notes]
	for source_index in sources.size():
		var source: Array = sources[source_index]
		for i in source.size():
			if SynkWildScenes.of(source[i]) != "":
				result.append({"note": source[i], "document": source_index == 1, "index": i})
	result.sort_custom(func(a, b): return float(a.note.time) < float(b.note.time))
	return result

# The count on the top bar's button, recounted every few frames.
func count() -> int:
	count_frames -= 1
	if count_frames <= 0:
		count_frames = 15
		cached_count = 0
		for source in [game.capture.notes, game.document.notes]:
			for n in source: if SynkWildScenes.of(n) != "": cached_count += 1
	return cached_count

func reachable(note: Dictionary) -> bool:
	if not game.recorder.active: return true
	return float(note.time) >= game.recorder.region.x and float(note.time) < game.recorder.region.y

func toggle() -> void:
	if card.visible: close()
	else: open()

func open() -> void:
	for child in list_box.get_children(): list_box.remove_child(child); child.queue_free()
	var list = entries()
	var outside = 0
	for entry in list:
		var note: Dictionary = entry.note
		var row = ACTION.new(); list_box.add_child(row)
		var scene = SynkWildScenes.of(note)
		row.text = "✦ %s   ·   %s   ·   %s   ·   lane %d%s" % [SynkWildScenes.NAMES.get(scene, scene), clock(float(note.time)), str(note.kind).capitalize(), int(round(float(note.lane))) + 1, "" if entry.document else "   ·   new"]
		row.variant = "tool"; row.compact = true; row.caption_size = 17
		row.custom_minimum_size = Vector2(0, 58); row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if reachable(note): row.pressed.connect(func(): jump(entry))
		else: row.disabled = true; outside += 1
	if list.is_empty(): hint.text = "No notes set off Stage FX yet. Select a note and tap Stage FX to add one."
	elif outside > 0: hint.text = "Tap one to jump to it and select it. Greyed notes are outside this take's range."
	else: hint.text = "Tap one to jump to it and select it."
	card.visible = true
	preload("res://scripts/ui_motion.gd").screen(card)

func close() -> void:
	card.visible = false

static func clock(seconds: float) -> String:
	return "%d:%05.2f" % [int(seconds) / 60, fmod(seconds, 60.0)]

# Scrolls the take so the note sits just above the line, then selects it.
func jump(entry: Dictionary) -> void:
	close()
	var note: Dictionary = entry.note
	game.seek_recording_to(float(note.time) + LEAD)
	# Find the note again: switching to Correct mode can rebuild the take's list.
	var source: Array = game.document.notes if entry.document else game.capture.notes
	var index = source.find(note)
	if index < 0: return
	game.arrange_selection = {"note": source[index], "document": entry.document, "index": index}
	game.refresh_arrange_controls()
