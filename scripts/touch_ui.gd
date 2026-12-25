extends Node
# Makes every screen outside gameplay work by touch, whatever builds it: lists scroll with a finger
# and glide, sliders are dragged from anywhere along them, a drop-down opens a sheet of big rows and
# a number box gets big minus and plus buttons. Mounted once by main.gd; it looks after each control
# as it enters the screen, so new screens need nothing special.
# A control that brings its own touch handling opts out: set_meta("touch_ready", true).
const DragScroll = preload("res://scripts/drag_scroll.gd")
const FINGER = 84.0   # the least height of anything meant for a finger, in design units (about 38 pt)
var game: Control

func _ready() -> void:
	name = "TouchUi"
	get_tree().node_added.connect(added)
	watch(game)

func watch(node: Node) -> void:
	added(node)
	for child in node.get_children(): watch(child)

func added(node: Node) -> void:
	if node is ScrollContainer or node is HSlider or node is OptionButton or node is SpinBox or node is CheckBox: prepare.call_deferred(node.get_instance_id())

# One frame later, once the screen that made it has finished setting it up.
func prepare(id: int) -> void:
	if not is_instance_id_valid(id): return
	var node = instance_from_id(id)
	if not node.is_inside_tree() or node.has_meta("touch_ready") or not game.is_ancestor_of(node): return
	# Godot's own popups (menus, file windows) handle themselves.
	if node.get_viewport() != game.get_viewport(): return
	node.set_meta("touch_ready", true)
	if node is ScrollContainer: prepare_scroll(node)
	elif node is HSlider: add_grip(node)
	elif node is OptionButton: add_opener(node)
	elif node is SpinBox: add_steps(node)
	elif node is CheckBox: grow_check(node)

func prepare_scroll(scroll: ScrollContainer) -> void:
	if scroll.get_node_or_null("DragScroll"): return
	var drag = DragScroll.attach(scroll)
	drag.horizontal = scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED

func cover(over: Control, node: Control) -> void:
	over.set_meta("interface_life_decoration", true); over.focus_mode = Control.FOCUS_NONE
	node.add_child(over); over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

# The slider itself jumps to wherever it is touched, even when the finger only meant to scroll the
# page. The grip over it waits: a sideways drag moves the slider, a tap sets it, an up-and-down drag
# stays with the page.
class Grip extends Control:
	var slider: HSlider
	var down = false
	var dragging = false
	var start = Vector2.ZERO
	var from = 0.0
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				down = slider.editable; dragging = false; start = event.position; from = slider.value
			elif down:
				down = false
				if dragging: slider.drag_ended.emit(not is_equal_approx(from, slider.value))
				elif Rect2(Vector2.ZERO, size).grow(20).has_point(event.position): set_at(event.position.x)
				dragging = false
			accept_event()
		elif event is InputEventMouseMotion and down:
			var moved: Vector2 = event.position - start
			if absf(event.position.x) > 5000: down = false; return
			if not dragging and absf(moved.x) > 8 and absf(moved.x) > absf(moved.y):
				dragging = true; start.x = event.position.x; from = slider.value; slider.drag_started.emit(); hold_page()
			if dragging: slider.value = from + (event.position.x - start.x) / maxf(1, size.x - 40) * (slider.max_value - slider.min_value)
			accept_event()
	func set_at(x: float) -> void:
		slider.value = slider.min_value + clampf((x - 20) / maxf(1, size.x - 40), 0, 1) * (slider.max_value - slider.min_value)
	# The page around the slider lets go of this finger.
	func hold_page() -> void:
		var at = get_parent()
		while at:
			if at is ScrollContainer:
				var drag = at.get_node_or_null("DragScroll")
				if drag: drag.stop()
			at = at.get_parent()

func add_grip(slider: HSlider) -> void:
	slider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slider.custom_minimum_size.y = maxf(slider.custom_minimum_size.y, FINGER)
	var grip = Grip.new(); grip.name = "TouchGrip"; grip.slider = slider; grip.mouse_filter = Control.MOUSE_FILTER_PASS
	cover(grip, slider)

func clear_button() -> Button:
	var b = Button.new(); b.flat = true; b.mouse_filter = Control.MOUSE_FILTER_PASS
	for state in ["normal","hover","pressed","focus","disabled","hover_pressed"]: b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	return b

static var _chevron: ImageTexture
static func chevron() -> ImageTexture:
	if _chevron: return _chevron
	var image = Image.create(28, 28, false, Image.FORMAT_RGBA8)
	for x in 28:
		for y in 28:
			var d = absf((y - 8.0) - (10.0 - absf(x - 13.5) * .9)) * .74
			if absf(x - 13.5) < 11.5: image.set_pixel(x, y, Color(1, 1, 1, clampf(2.4 - d, 0, 1)))
	_chevron = ImageTexture.create_from_image(image)
	return _chevron

func add_opener(option: OptionButton) -> void:
	option.mouse_filter = Control.MOUSE_FILTER_IGNORE
	option.custom_minimum_size.y = maxf(option.custom_minimum_size.y, FINGER)
	option.add_theme_icon_override("arrow", chevron()); option.add_theme_constant_override("arrow_margin", 26)
	var opener = clear_button(); opener.name = "TouchOpener"; cover(opener, option)
	opener.pressed.connect(func():
		if not option.disabled and not was_dragged(option): preload("res://scripts/touch_sheet.gd").open_for(game, option))

# A tick box big enough to see and to hit.
static var _ticks: Dictionary = {}
static func tick(on: bool, dim: bool) -> ImageTexture:
	var key = "%s%s" % [on, dim]
	if not _ticks.has(key):
		var alpha = .35 if dim else 1.0
		var svg = "<svg xmlns='http://www.w3.org/2000/svg' width='46' height='46'><rect x='3' y='3' width='40' height='40' rx='11' fill='#f4f1ea' fill-opacity='%s' stroke='#f4f1ea' stroke-opacity='%s' stroke-width='3'/>%s</svg>" % [alpha if on else .06 * alpha, alpha if on else .5 * alpha, "<path d='M13 24l7 7 13-15' fill='none' stroke='#101014' stroke-width='5' stroke-linecap='round' stroke-linejoin='round'/>" if on else ""]
		var image = Image.new(); image.load_svg_from_string(svg)
		_ticks[key] = ImageTexture.create_from_image(image)
	return _ticks[key]
func grow_check(box: CheckBox) -> void:
	box.custom_minimum_size.y = maxf(box.custom_minimum_size.y, FINGER)
	box.custom_minimum_size.x = maxf(box.custom_minimum_size.x, FINGER)
	box.add_theme_icon_override("checked", tick(true, false)); box.add_theme_icon_override("unchecked", tick(false, false))
	box.add_theme_icon_override("checked_disabled", tick(true, true)); box.add_theme_icon_override("unchecked_disabled", tick(false, true))
	box.add_theme_constant_override("h_separation", 14)
	box.add_theme_font_size_override("font_size", maxi(22, box.get_theme_font_size("font_size")))

static func was_dragged(node: Node) -> bool:
	var at = node.get_parent()
	while at:
		if at is ScrollContainer:
			var drag = at.get_node_or_null("DragScroll")
			if drag and drag.dragged: return true
		at = at.get_parent()
	return false

func add_steps(box: SpinBox) -> void:
	var field = box.get_line_edit(); field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var blank = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	for part in ["updown","up","up_hover","up_pressed","up_disabled","down","down_hover","down_pressed","down_disabled"]: box.add_theme_icon_override(part, blank)
	box.add_theme_constant_override("buttons_width", 0); box.add_theme_constant_override("field_and_buttons_separation", 0)
	box.custom_minimum_size.y = maxf(box.custom_minimum_size.y, FINGER)
	box.custom_minimum_size.x = maxf(box.custom_minimum_size.x, 280)
	for way in [-1, 1]:
		var b = preload("res://scripts/settings_action.gd").new(); b.text = "−" if way < 0 else "+"; b.caption_size = 30
		b.name = "Less" if way < 0 else "More"; b.mouse_filter = Control.MOUSE_FILTER_PASS
		cover(b, box)
		if way < 0: b.anchor_right = 0; b.offset_right = 88
		else: b.anchor_left = 1; b.offset_left = -88
		b.pressed.connect(func(): if not was_dragged(box): box.value += way * maxf(box.step, .0001))
