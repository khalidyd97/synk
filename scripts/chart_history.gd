extends Control
# Version history of one chart level: every save as v1, v2, ... newest first. SWITCH makes
# any version the live chart for that level (the previous live chart is kept as a version).
const Action = preload("res://scripts/settings_action.gd")
const UiMotion = preload("res://scripts/ui_motion.gd")
const Arcade = preload("res://scripts/arcade_style.gd")
const CORAL = Color("ff8a5b")
const MUTED = Color("bcb7ad")

var game: Control
var song_id = ""
var level = "lv1"
var canvas: Control
var list: VBoxContainer
var heading: Label
var empty: Label

func style(fill: Color, edge: Color, radius: int) -> StyleBoxFlat:
	var box = StyleBoxFlat.new(); box.bg_color = fill; box.border_color = edge; box.set_corner_radius_all(radius); box.set_border_width_all(1); return box
func label(parent: Control, value: String, x: float, y: float, w: float, h: float, font_size: int, tint: Color = Color("f4f1ea")) -> Label:
	var n = Label.new(); parent.add_child(n); n.position = Vector2(x, y); n.size = Vector2(w, h); n.text = value
	n.add_theme_font_size_override("font_size", font_size); n.add_theme_color_override("font_color", tint)
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return n
func action(parent: Control, value: String, callback: Callable, primary: bool = false) -> Button:
	var n = Action.new(); n.text = value; n.primary = primary; n.caption_size = 24; parent.add_child(n)
	n.pressed.connect(func(): if not Action.was_dragged(n): callback.call())
	return n

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = preload("res://scripts/game_theme.gd").arcade()
	preload("res://scripts/modal_input.gd").register(self)
	var dim = ColorRect.new(); add_child(dim); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); dim.color = Color(0.006,0.006,0.006,.78)
	canvas = Control.new(); add_child(canvas); canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(layout); game.safe_area_changed.connect(layout); layout()
	# Full screen: the shade above covers the whole display, and the card fills the safe area.
	var card = Panel.new(); canvas.add_child(card); card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.offset_left = 16; card.offset_top = 16; card.offset_right = -16; card.offset_bottom = -16
	var frame = style(Color("16151a"), Color(0, 0, 0, 0), 28); frame.set_border_width_all(0); frame.shadow_color = Color(0, 0, 0, .45); frame.shadow_size = 28
	card.add_theme_stylebox_override("panel", frame)
	label(card, "Version history", 36, 18, 600, 32, 22, MUTED)
	heading = label(card, "", 36, 50, 700, 56, 40); heading.add_theme_font_override("font", Arcade.SERIF)
	label(card, "Every save is kept. Switch makes a version the live chart; the current one stays in this list.", 36, 106, 1100, 32, 22, MUTED)
	var close = action(card, "Close", func(): close_view())
	close.set_anchors_preset(Control.PRESET_TOP_RIGHT); close.offset_left = -200; close.offset_top = 16; close.offset_right = -20; close.offset_bottom = 108
	var scroll = ScrollContainer.new(); card.add_child(scroll); scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 36; scroll.offset_top = 152; scroll.offset_right = -36; scroll.offset_bottom = -28
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var drag = preload("res://scripts/song_list_scroll.gd").new(); drag.name = "DragScroll"; drag.scroll = scroll; scroll.add_child(drag)
	list = VBoxContainer.new(); scroll.add_child(list); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	empty = label(card, "No saved versions yet. Each save in Chart studio adds one.", 0, 0, 0, 0, 24, MUTED)
	empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); empty.offset_top = 146
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	refresh()
	UiMotion.pop(card)

func layout() -> void:
	if not canvas: return
	var available: Rect2 = game.safe_rect_for(self)
	var k = maxf(.1, minf(available.size.x / 1456.0, available.size.y / 819.0))
	canvas.scale = Vector2.ONE * k; canvas.size = available.size / k; canvas.position = available.position

func refresh() -> void:
	var entry: Dictionary = game.song_details_entry(song_id)
	var level_name: String = preload("res://scripts/chart_levels.gd").label(level) if not level.is_empty() else ""
	heading.text = preload("res://scripts/lobby.gd").display_title(str(entry.get("title", "Chart"))) + ("  ·  " + level_name if not level_name.is_empty() else "")
	for child in list.get_children(): child.queue_free()
	var versions = SynkChartVersions.list(song_id, level)
	var live = SynkChartVersions.current_number(song_id, level)
	empty.visible = versions.is_empty()
	for version in versions: list.add_child(row(version, int(version.number) == live))

func row(version: Dictionary, is_live: bool) -> Control:
	var panel = PanelContainer.new(); panel.custom_minimum_size = Vector2(0, 116)
	var plate = style(Color(1,1,1,.10) if is_live else Color(1,1,1,.05), Color(0, 0, 0, 0), 18); plate.set_border_width_all(0)
	panel.add_theme_stylebox_override("panel", plate)
	var holder = Control.new(); panel.add_child(holder); holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var number = label(holder, "v%d" % int(version.number), 26, 0, 100, 116, 42); number.add_theme_font_override("font", Arcade.SERIF)
	var when = str(version.saved_at).replace("T", "  ·  ").left(20)
	label(holder, "%d notes   ·   %s" % [int(version.notes), when], 140, 18, 900, 40, 26)
	label(holder, str(version.note) if not str(version.note).is_empty() else "Saved from Chart Studio", 140, 60, 900, 34, 22, MUTED)
	if is_live:
		# The live version wears a small coral chip, like "Ready" in the chart library.
		var chip = PanelContainer.new(); holder.add_child(chip); chip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		chip.offset_left = -152; chip.offset_top = 34; chip.offset_right = -22; chip.offset_bottom = 82
		var chip_style = style(Color(CORAL, .18), Color(0, 0, 0, 0), 999); chip_style.set_border_width_all(0); chip.add_theme_stylebox_override("panel", chip_style)
		var live = label(chip, "Live", 0, 0, 130, 48, 22, CORAL); live.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		var path = str(version.path)
		var b = action(holder, "Switch", func(): switch(path, int(version.number)), true)
		b.set_anchors_preset(Control.PRESET_TOP_RIGHT); b.offset_left = -212; b.offset_top = 13; b.offset_right = -18; b.offset_bottom = 103
	return panel

func switch(path: String, number: int) -> void:
	var loaded = str(game.song.id) == song_id and game.features.current_variant == level
	if loaded and game.document.dirty: game.features.autosave()
	if SynkChartVersions.switch_to(song_id, level, path) != OK:
		game.tell("Could not switch versions. Check storage."); return
	if loaded:
		game.document.dirty = false; game.features.load_variant()
	game.chart_library.cache.clear(); game.chart_library.refresh(); game.lobby.refresh()
	game.tell("Switched %s to v%d." % [preload("res://scripts/chart_levels.gd").label(level), number])
	refresh()

func close_view() -> void:
	queue_free()
