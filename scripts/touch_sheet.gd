extends Control
# A choice made by touch: the options of a drop-down as big rows on a sheet in the middle of the
# screen, the chosen one filled in. A tap outside, or Back, closes it.
#     TouchSheet.open_for(game, option_button)
const Arcade = preload("res://scripts/arcade_style.gd")
const Soft = preload("res://scripts/soft_button.gd")
const DragScroll = preload("res://scripts/drag_scroll.gd")
const ROW = 92.0
var game: Control
var option: OptionButton
var card: Panel
var scroll: ScrollContainer
var rows: Array = []
var chosen: Callable

class Row extends Button:
	var picked = false
	func _init() -> void:
		focus_mode = Control.FOCUS_NONE; mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size.y = ROW
		for state in ["normal","hover","pressed","focus","disabled","hover_pressed"]: add_theme_stylebox_override(state, StyleBoxEmpty.new())
		for state in ["font_color","font_hover_color","font_pressed_color","font_disabled_color","font_focus_color","font_hover_pressed_color"]: add_theme_color_override(state, Color(1, 1, 1, 0))
		button_down.connect(queue_redraw); button_up.connect(queue_redraw)
	func _draw() -> void:
		var plate = StyleBoxFlat.new(); plate.set_corner_radius_all(22)
		plate.bg_color = Soft.CREAM if picked else Color(1, 1, 1, .16 if is_pressed() else .06)
		draw_style_box(plate, Rect2(0, 4, size.x, size.y - 8))
		var tint = Soft.INK if picked else (Color(Soft.TEXT, .35) if disabled else Soft.TEXT)
		var font = Arcade.semi(); var fit = 28
		while fit > 20 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x > size.x - 110: fit -= 1
		draw_string(font, Vector2(30, size.y * .5 + fit * .36), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 100, fit, tint)
		if picked: draw_polyline(PackedVector2Array([Vector2(size.x - 58, size.y * .5), Vector2(size.x - 48, size.y * .5 + 10), Vector2(size.x - 28, size.y * .5 - 11)]), tint, 4, true)

static func open_for(owner_game: Control, source: OptionButton) -> Control:
	var titles: Array = []; var off: Array = []
	for i in source.item_count: titles.append(source.get_item_text(i)); off.append(source.is_item_disabled(i))
	var sheet = open(owner_game, titles, source.selected, func(index):
		if not is_instance_valid(source): return
		if index != source.selected: source.select(index); source.item_selected.emit(index), off)
	sheet.option = source
	return sheet

static func open(owner_game: Control, titles: Array, current: int, on_choose: Callable, off: Array = []) -> Control:
	var sheet = load("res://scripts/touch_sheet.gd").new(); sheet.game = owner_game; sheet.chosen = on_choose
	sheet.build(titles, current, off)
	return sheet

func build(titles: Array, current: int, off: Array) -> void:
	name = "TouchSheet"; theme = preload("res://scripts/game_theme.gd").arcade()
	# On its own layer, above Settings, the tools and every other card.
	var layer = CanvasLayer.new(); layer.layer = 1010; game.add_child(layer); layer.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preload("res://scripts/modal_input.gd").register(self)
	var shade = Button.new(); shade.focus_mode = Control.FOCUS_NONE; add_child(shade); shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim = StyleBoxFlat.new(); dim.bg_color = Color(0, 0, 0, .62)
	for state in ["normal","hover","pressed","focus"]: shade.add_theme_stylebox_override(state, dim)
	shade.pressed.connect(close)
	card = Panel.new(); add_child(card)
	var box = StyleBoxFlat.new(); box.bg_color = Color("1d1f24"); box.set_corner_radius_all(34); box.shadow_color = Color(0, 0, 0, .5); box.shadow_size = 30
	card.add_theme_stylebox_override("panel", box)
	scroll = ScrollContainer.new(); card.add_child(scroll); scroll.set_meta("touch_ready", true)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	DragScroll.attach(scroll)
	var list = VBoxContainer.new(); scroll.add_child(list); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; list.add_theme_constant_override("separation", 6)
	for i in titles.size():
		var row = Row.new(); row.text = str(titles[i]); row.picked = i == current; row.disabled = i < off.size() and off[i]; list.add_child(row); rows.append(row)
		row.pressed.connect(func():
			if DragScroll.was_dragged(scroll): return
			preload("res://scripts/ui_sound.gd").play(row, "click"); close(); chosen.call(i))
	fit(); get_viewport().size_changed.connect(fit)
	if current >= 0 and current < rows.size():
		await get_tree().process_frame
		if is_inside_tree(): scroll.scroll_vertical = roundi(current * (ROW + 6) - scroll.size.y * .5 + ROW * .5)

func fit() -> void:
	var safe: Rect2 = game.safe_area_rect if game.safe_area_rect.has_area() else Rect2(Vector2.ZERO, game.size)
	var width = 420.0; var font = Arcade.semi()
	for row in rows: width = maxf(width, font.get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 160)
	width = minf(minf(width, 900), safe.size.x - 40)
	var height = minf(rows.size() * (ROW + 6) - 6 + 40, safe.size.y - 40)
	card.position = safe.position + (safe.size - Vector2(width, height)) * .5; card.size = Vector2(width, height)
	scroll.position = Vector2(20, 20); scroll.size = card.size - Vector2(40, 40)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"): get_viewport().set_input_as_handled(); close()

func close() -> void:
	if is_queued_for_deletion(): return
	get_parent().queue_free(); queue_free()
