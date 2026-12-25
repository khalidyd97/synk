extends Control
# The recorder's Stage FX list, opened from the ✦ button in the top bar (recorder_correct_bar.gd),
# which also shows how many there are. Two tabs:
#   Notes: every note that sets off a light show, in time order, from the take and the chart.
#          Tapping one scrolls the take so the note sits just above the line, and selects it
#          (switching to Correct mode if recording).
#   Timed: the chart's timed Stage FX (wild_scenes.gd timed), each running from a start point to
#          an end point whatever notes are played. Add one by marking its start and end on the
#          highway (the bar's Start here / End here, as for copying a part), then picking the
#          effect. Each row jumps to its start, changes its effect, marks it again, or deletes it.

const ACTION = preload("res://scripts/recorder_action.gd")
const A = preload("res://scripts/arcade_style.gd")
const ROW_HEIGHT = 92   # each row, tall enough for its larger text and an easy tap
const LEAD = .3   # seconds past the note after a jump: Correct mode shows played notes above the line
var game: Control
var card: Control
var list_box: VBoxContainer
var hint: Label
var heading: Label
var tabs = {}          # "notes" / "timed": their tab buttons
var tab = "notes"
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
	heading = Label.new(); panel.add_child(heading); heading.text = "Stage FX"
	heading.add_theme_font_override("font", A.SERIF); heading.add_theme_font_size_override("font_size", 42)
	heading.anchor_left = .05; heading.anchor_right = .5; heading.anchor_top = .04; heading.anchor_bottom = .12
	# The tabs, on their own row under the heading (clear of the messages along the top).
	var tab_specs = [["notes", "Notes", .05, .24], ["timed", "Timed", .25, .44]]
	for spec in tab_specs:
		var button = ACTION.new(); panel.add_child(button); button.text = spec[1]
		button.variant = "surface"; button.compact = true; button.caption_size = 26
		button.anchor_left = spec[2]; button.anchor_right = spec[3]; button.anchor_top = .125; button.anchor_bottom = .235
		var key: String = spec[0]
		button.pressed.connect(func(): show_tab(key))
		tabs[key] = button
	hint = Label.new(); panel.add_child(hint)
	hint.add_theme_font_size_override("font_size", 23); hint.add_theme_color_override("font_color", A.MUTED)
	hint.anchor_left = .05; hint.anchor_right = .95; hint.anchor_top = .24; hint.anchor_bottom = .325
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var close_button = ACTION.new(); panel.add_child(close_button); close_button.text = "Close"
	close_button.variant = "surface"; close_button.compact = true; close_button.caption_size = 26
	close_button.anchor_left = .80; close_button.anchor_right = .95; close_button.anchor_top = .018; close_button.anchor_bottom = .13
	close_button.pressed.connect(close)
	var scroll = ScrollContainer.new(); panel.add_child(scroll)
	scroll.anchor_left = .04; scroll.anchor_right = .96; scroll.anchor_top = .33; scroll.anchor_bottom = .96
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preload("res://scripts/drag_scroll.gd").attach(scroll)
	list_box = VBoxContainer.new(); scroll.add_child(list_box)
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 10)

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

# The chart's timed Stage FX, in start order.
func timed() -> Array: return SynkWildScenes.timed(game.document.settings)

# The count on the top bar's button (Stage FX notes and timed Stage FX), recounted every few frames.
func count() -> int:
	count_frames -= 1
	if count_frames <= 0:
		count_frames = 15
		cached_count = timed().size()
		for source in [game.capture.notes, game.document.notes]:
			for n in source: if SynkWildScenes.of(n) != "": cached_count += 1
	return cached_count

func reachable(time: float) -> bool:
	if not game.recorder.active: return true
	return time >= game.recorder.region.x and time < game.recorder.region.y

func toggle() -> void:
	if card.visible: close()
	else: open()

func open(on_tab: String = "") -> void:
	if on_tab != "": tab = on_tab
	fill()
	card.visible = true
	preload("res://scripts/ui_motion.gd").screen(card)

func show_tab(key: String) -> void:
	tab = key; fill()

func fill() -> void:
	for child in list_box.get_children(): list_box.remove_child(child); child.queue_free()
	var notes = entries(); var periods = timed()
	tabs.notes.text = "Notes  %d" % notes.size()
	tabs.timed.text = "Timed  %d" % periods.size()
	for key in tabs: tabs[key].set_selected(key == tab)
	if tab == "timed": fill_timed(periods)
	else: fill_notes(notes)

func fill_notes(list: Array) -> void:
	var outside = 0
	for entry in list:
		var note: Dictionary = entry.note
		var row = ACTION.new(); list_box.add_child(row)
		var scene = SynkWildScenes.of(note)
		row.text = "✦ %s   ·   %s   ·   %s   ·   lane %d%s" % [SynkWildScenes.NAMES.get(scene, scene), clock(float(note.time)), str(note.kind).capitalize(), int(round(float(note.lane))) + 1, "" if entry.document else "   ·   new"]
		row.variant = "surface"; row.compact = true; row.caption_size = 26
		row.custom_minimum_size = Vector2(0, ROW_HEIGHT); row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if reachable(float(note.time)): row.pressed.connect(func(): jump(entry))
		else: row.disabled = true; outside += 1
	if list.is_empty(): hint.text = "No notes set off Stage FX yet. Select a note and tap Stage FX to add one."
	elif outside > 0: hint.text = "Tap one to jump to it and select it. Greyed notes are outside this take's range."
	else: hint.text = "Tap one to jump to it and select it."

func fill_timed(list: Array) -> void:
	var add_button = ACTION.new(); list_box.add_child(add_button)
	add_button.text = "+  Add timed Stage FX"; add_button.variant = "surface"; add_button.compact = true; add_button.caption_size = 26
	add_button.custom_minimum_size = Vector2(0, ROW_HEIGHT); add_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_button.pressed.connect(func(): begin_marking(-1))
	if list.size() >= SynkWildScenes.MAX_TIMED: add_button.disabled = true
	var now = SynkWildScenes.timed_at(list, float(game.song_time))
	for i in list.size():
		var period: Dictionary = list[i]
		var start = float(period.start); var end = float(period.end)
		var row = HBoxContainer.new(); list_box.add_child(row)
		row.add_theme_constant_override("separation", 8)
		var main_button = ACTION.new(); row.add_child(main_button)
		main_button.text = "✦ %s   ·   %s → %s   ·   %.1f s%s" % [SynkWildScenes.NAMES.get(str(period.scene), str(period.scene)), clock(start), clock(end), end - start, "   ·   here" if i == now else ""]
		main_button.variant = "surface"; main_button.compact = true; main_button.caption_size = 26
		main_button.custom_minimum_size = Vector2(0, ROW_HEIGHT); main_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		main_button.set_selected(i == now)
		var index = i
		if reachable(start): main_button.pressed.connect(func(): jump_to(start))
		else: main_button.disabled = true
		for spec in [["Effect", func(): change_effect(index)], ["Re-mark", func(): begin_marking(index)], ["Delete", func(): delete_timed(index)]]:
			var button = ACTION.new(); row.add_child(button); button.text = spec[0]
			button.variant = "surface"; button.compact = true; button.caption_size = 24
			button.custom_minimum_size = Vector2(170, ROW_HEIGHT)
			button.pressed.connect(spec[1])
	if list.is_empty(): hint.text = "Timed Stage FX run from a start point to an end point, whatever notes are played. Tap Add, then mark where it starts and ends on the highway."
	else: hint.text = "Each runs from its start to its end in play. Tap one to jump to its start; Re-mark sets new start and end points."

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

func jump_to(time: float) -> void:
	close()
	game.seek_recording_to(time)

# --- Timed Stage FX: adding, changing and removing ---------------------------------------------
# Marking the start and end on the highway: the correct bar's Start here / End here (index -1 adds
# a new one, else marks that one again). The bar calls timed_marked once both are set.
func begin_marking(index: int) -> void:
	close()
	game.correct_bar.begin_mark_timed(index)

func timed_marked(index: int, from: float, to: float) -> void:
	var list = timed()
	if index >= 0 and index < list.size():
		list[index].start = snappedf(from, .01); list[index].end = snappedf(to, .01)
		store(list, "%s now runs %s → %s." % [SynkWildScenes.NAMES[str(list[index].scene)], clock(from), clock(to)])
		return
	game.open_stage_fx_picker("", func(scene: String):
		if scene == "": return
		var added = timed()
		added.append({"scene": scene, "start": snappedf(from, .01), "end": snappedf(to, .01)})
		store(added, "%s runs %s → %s." % [SynkWildScenes.NAMES[scene], clock(from), clock(to)]))

func change_effect(index: int) -> void:
	var list = timed()
	if index < 0 or index >= list.size(): return
	close()
	game.open_stage_fx_picker(str(list[index].scene), func(scene: String):
		var current = timed()
		if index >= current.size(): return
		if scene == "": current.remove_at(index); store(current, "Timed Stage FX removed.")
		else: current[index].scene = scene; store(current, "Now %s." % SynkWildScenes.NAMES[scene]))

func delete_timed(index: int) -> void:
	var list = timed()
	if index < 0 or index >= list.size(): return
	var title = SynkWildScenes.NAMES.get(str(list[index].scene), "Stage FX")
	list.remove_at(index)
	store(list, "Removed %s." % title)

# Saves the list in the chart's settings (undoable with the chart), then shows it on the Timed tab.
func store(list: Array, message: String) -> void:
	list.sort_custom(func(a, b): return float(a.start) < float(b.start))
	var value = list if not list.is_empty() else []
	if not game.features.set_chart_value("stage_fx", value):
		game.tell("Couldn't save that timed Stage FX."); return
	game.features.autosave()
	count_frames = 0
	game.tell(message)
	game.refresh_arrange_controls()
	if card.visible: tab = "timed"; fill()
	else: open("timed")
