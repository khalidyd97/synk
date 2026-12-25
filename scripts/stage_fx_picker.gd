extends Control
# The Stage FX picker (editor inspector and recorder Correct mode): a card per scene with its looping
# preview (wild_scenes.gd preview), its name and its feel, plus "Off", in sections by intensity
# (wild_scenes.gd GROUPS). Tapping a card picks it and closes the picker; dragging scrolls the list;
# the current choice is outlined. Opened by main.gd open_stage_fx_picker.

signal picked(scene: String)
const DRAG_SCROLL = preload("res://scripts/drag_scroll.gd")
const MODAL = preload("res://scripts/modal_input.gd")
const COLUMNS = 4
var scroll: ScrollContainer
const FPS = 6.0
const GOLD = Color("ffd257")
var current = ""
var cards: Array = []          # {scene, atlas: AtlasTexture, frames}
var time = 0.0

func setup(selected: String) -> void:
	current = selected
	theme = preload("res://scripts/game_theme.gd").arcade()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Dim the screen; a tap outside the panel closes the picker without changing anything.
	var dim = ColorRect.new(); add_child(dim); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, .62)
	dim.gui_input.connect(func(event): if event is InputEventMouseButton and event.pressed: close(false))
	var panel = Panel.new(); add_child(panel)
	panel.anchor_left = .07; panel.anchor_right = .93; panel.anchor_top = .07; panel.anchor_bottom = .93
	# Full screen: the dim covers the whole display, the card fills the safe area.
	var fit_game = preload("res://scripts/popup_fit.gd").find_game(self)
	if fit_game: preload("res://scripts/popup_fit.gd").attach(fit_game, dim, panel)
	var look = StyleBoxFlat.new(); look.bg_color = Color(.07, .07, .085, .98); look.set_corner_radius_all(26)
	look.border_color = Color(1, 1, 1, .08); look.set_border_width_all(1); look.shadow_color = Color(0, 0, 0, .55); look.shadow_size = 24
	panel.add_theme_stylebox_override("panel", look)
	var title = Label.new(); panel.add_child(title); title.text = "Stage FX"
	title.anchor_left = .035; title.anchor_top = .035; title.anchor_right = .6; title.anchor_bottom = .11
	title.add_theme_font_size_override("font_size", 30); title.add_theme_color_override("font_color", Color("f6f2ea"))
	var hint = Label.new(); panel.add_child(hint); hint.text = "The light show this note sets off when it is hit"
	hint.anchor_left = .035; hint.anchor_top = .1; hint.anchor_right = .85; hint.anchor_bottom = .155
	hint.add_theme_font_size_override("font_size", 22); hint.add_theme_color_override("font_color", Color(1, 1, 1, .5))
	var close_button = Button.new(); panel.add_child(close_button); close_button.text = "✕"; close_button.flat = true
	close_button.anchor_left = .915; close_button.anchor_right = .98; close_button.anchor_top = .02; close_button.anchor_bottom = .15
	close_button.add_theme_font_size_override("font_size", 34); close_button.pressed.connect(func(): close(false))
	scroll = ScrollContainer.new(); panel.add_child(scroll)
	scroll.anchor_left = .03; scroll.anchor_right = .97; scroll.anchor_top = .175; scroll.anchor_bottom = .97
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Dragging anywhere on the list scrolls it, cards included (a drag never picks the card under it).
	DRAG_SCROLL.attach(scroll)
	MODAL.register(self)
	var list = VBoxContainer.new(); scroll.add_child(list); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	add_card(add_section(list, ""), "")
	# A section per intensity (wild_scenes.gd GROUPS), each with its scenes.
	for group in SynkWildScenes.GROUPS:
		var grid = add_section(list, group[0])
		for scene in group[1]: add_card(grid, scene)

# A section's heading (none for "") and the grid its cards go in.
func add_section(list: VBoxContainer, heading: String) -> GridContainer:
	if heading != "":
		var label = Label.new(); list.add_child(label); label.text = heading.to_upper()
		label.add_theme_font_size_override("font_size", 23); label.add_theme_color_override("font_color", GOLD)
		label.custom_minimum_size = Vector2(0, 40); label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	var grid = GridContainer.new(); list.add_child(grid); grid.columns = COLUMNS
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16); grid.add_theme_constant_override("v_separation", 16)
	return grid

func add_card(grid: GridContainer, scene: String) -> void:
	var card = Button.new(); grid.add_child(card)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 0)
	card.focus_mode = Control.FOCUS_NONE
	var selected = scene == current
	for state in ["normal", "hover", "pressed", "disabled"]:
		var look = StyleBoxFlat.new(); look.set_corner_radius_all(18)
		look.bg_color = Color(1, 1, 1, .09 if state == "hover" else (.12 if state == "pressed" else .05))
		look.border_color = GOLD if selected else Color(1, 1, 1, .06); look.set_border_width_all(3 if selected else 1)
		look.content_margin_left = 10; look.content_margin_right = 10; look.content_margin_top = 10; look.content_margin_bottom = 10
		card.add_theme_stylebox_override(state, look)
	var box = VBoxContainer.new(); card.add_child(box); box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	box.add_theme_constant_override("separation", 6)
	# The preview: a frame of the scene's strip, stepped through in _process.
	var art = TextureRect.new(); box.add_child(art); art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var strip = SynkWildScenes.preview(scene) if scene != "" else null
	var atlas: AtlasTexture = null
	if strip:
		atlas = AtlasTexture.new(); atlas.atlas = strip
		atlas.region = Rect2(Vector2.ZERO, Vector2(SynkWildScenes.PREVIEW_SIZE))
		art.texture = atlas
	else:
		var off = Label.new(); art.add_child(off); off.text = "No effect"; off.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		off.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; off.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		off.add_theme_color_override("font_color", Color(1, 1, 1, .35)); off.add_theme_font_size_override("font_size", 22)
		var blank = GradientTexture2D.new(); blank.gradient = Gradient.new()
		blank.gradient.set_color(0, Color(.11, .11, .13)); blank.gradient.set_color(1, Color(.06, .06, .07))
		blank.fill_from = Vector2(0, 0); blank.fill_to = Vector2(0, 1); art.texture = blank
	var row = HBoxContainer.new(); box.add_child(row); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot = ColorRect.new(); row.add_child(dot); dot.custom_minimum_size = Vector2(10, 10)
	dot.color = SynkWildScenes.TINTS.get(scene, Color(1, 1, 1, .25)); dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label = Label.new(); row.add_child(name_label); name_label.text = SynkWildScenes.NAMES.get(scene, "Off")
	name_label.add_theme_font_size_override("font_size", 24); name_label.add_theme_color_override("font_color", Color("f6f2ea"))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var feel = Label.new(); row.add_child(feel); feel.text = SynkWildScenes.LEVELS.get(scene, "")
	feel.size_flags_horizontal = Control.SIZE_EXPAND_FILL; feel.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	feel.add_theme_font_size_override("font_size", 22); feel.add_theme_color_override("font_color", Color(1, 1, 1, .45))
	feel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.pressed.connect(func(): if not DRAG_SCROLL.was_dragged(scroll): choose(scene))
	cards.append({"scene": scene, "atlas": atlas, "card": card, "art": art})

func _ready() -> void:
	resized.connect(fit_cards)
	fit_cards.call_deferred()

# Cards keep the previews' shape whatever the screen size.
func fit_cards() -> void:
	if cards.is_empty(): return
	var width = (scroll.size.x - 16.0 * (COLUMNS - 1)) / COLUMNS
	var art_h = width * SynkWildScenes.PREVIEW_SIZE.y / SynkWildScenes.PREVIEW_SIZE.x
	for c in cards:
		c.art.custom_minimum_size = Vector2(0, art_h - 20.0)
		c.card.custom_minimum_size = Vector2(width, art_h + 42.0)

func _process(delta: float) -> void:
	time += delta
	var frame = int(time * FPS) % SynkWildScenes.PREVIEW_FRAMES
	var size = Vector2(SynkWildScenes.PREVIEW_SIZE)
	for c in cards:
		if c.atlas: c.atlas.region = Rect2(Vector2(size.x * frame, 0), size)

func choose(scene: String) -> void:
	current = scene
	picked.emit(scene)
	close(true)

func close(_chose: bool) -> void:
	var host = get_parent()
	if host is CanvasLayer: host.queue_free()
	else: queue_free()
