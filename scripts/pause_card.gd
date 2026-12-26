extends Panel
# The pause card: a compact card in the middle of the screen, over the dimmed stage (main.gd pause_layer).
# Album art and song on top, how far the run got, one wide Resume beside the other ways out, and the note
# speed. The same card serves a run, a failed run, the editor's Test from here and a recording; it is only
# as tall as what it shows.
# Sizes are canvas units: the canvas is at least 1600 x 900, and an iPhone's 44 pt touch target is about 100.
const WIDTH = 880.0
const PAD = 36.0
const GAP = 14.0
const COVER = 136.0
const BUTTON = 104.0
const RADIUS = 36.0
const GEAR = 100.0
const CARD_COLOR = Color("17181c")
const TEXT = Color("f4f1ea")
const SOFT = Color("bcb7ad")
const CORAL = Color("ff8a5b")
const Arcade = preload("res://scripts/arcade_style.gd")
const ROUNDED = preload("res://scripts/rounded_image.gdshader")

var game: Control
var wash: TextureRect      # the album art's colours, spread softly over the card
var cover: TextureRect
var state_label: Label     # "Paused" / "Failed"
var song_label: Label
var info: Label
var progress: Control
var speed_label: Label
var speed: Control
var gear: Button
var primary: Button
var restart: Button
var home: Button
var editor_here: Button
var body: Label            # messages of screens that share this card's old label; empty while paused
var shown_art: Texture2D

func build(main: Control) -> void:
	game = main
	var plate = StyleBoxFlat.new(); plate.bg_color = CARD_COLOR; plate.set_corner_radius_all(int(RADIUS)); plate.corner_detail = 14
	plate.shadow_color = Color(0, 0, 0, .55); plate.shadow_size = 48; plate.shadow_offset = Vector2(0, 14)
	add_theme_stylebox_override("panel", plate)
	wash = picture(RADIUS); wash.stretch_mode = TextureRect.STRETCH_SCALE; wash.self_modulate = Color(1, 1, 1, .34)
	# A hairline keeps the card's edge clear over a dark stage.
	var rim = Panel.new(); add_child(rim); rim.mouse_filter = Control.MOUSE_FILTER_IGNORE; rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line = StyleBoxFlat.new(); line.draw_center = false; line.border_color = Color(1, 1, 1, .10); line.set_border_width_all(2); line.set_corner_radius_all(int(RADIUS)); line.corner_detail = 14
	rim.add_theme_stylebox_override("panel", line)
	cover = picture(20.0)
	state_label = text(26, SOFT, 600); song_label = text(42, TEXT, 700); info = text(26, SOFT, 500)
	progress = Control.new(); add_child(progress); progress.mouse_filter = Control.MOUSE_FILTER_IGNORE; progress.draw.connect(draw_progress)
	speed_label = text(28, TEXT, 600); speed_label.text = "Note speed"
	speed = preload("res://scripts/settings_screen.gd").Stepper.new(1, 10, .1, 3, "", 1); add_child(speed)
	speed.readout.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	speed.readout.add_theme_font_size_override("font_size", 36); speed.readout.add_theme_font_override("font", Arcade.sans(700))
	speed.minus.caption_size = 34; speed.plus.caption_size = 34
	body = text(24, SOFT, 500)

func picture(radius: float) -> TextureRect:
	var view = TextureRect.new(); add_child(view); view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var round_corners = ShaderMaterial.new(); round_corners.shader = ROUNDED; round_corners.set_shader_parameter("radius", radius)
	view.material = round_corners
	return view

func text(font_size: int, color: Color, weight: int) -> Label:
	var made = Label.new(); add_child(made); made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; made.clip_text = true; made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	made.add_theme_font_size_override("font_size", font_size); made.add_theme_color_override("font_color", color)
	made.add_theme_font_override("font", Arcade.sans(weight))
	return made

func place(node: Control, x: float, y: float, w: float, h: float) -> void:
	node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	node.position = Vector2(x, y); node.size = Vector2(w, h)
	if node is TextureRect: node.material.set_shader_parameter("rect_size", Vector2(w, h))

static func clock(seconds: float) -> String:
	var whole = maxi(0, int(seconds)); return "%d:%02d" % [whole / 60, whole % 60]

# Fills in and lays out the card for the pause it is shown for.
func present() -> void:
	var failed: bool = game.ssrg_failed
	var recording: bool = game.paused_mode == "record"
	var testing: bool = game.editor_test and not recording and not failed
	var from_recorder: bool = testing and game.recorder_test.active
	state_label.text = "Failed" if failed else "Paused"
	state_label.add_theme_color_override("font_color", CORAL if failed else SOFT)
	song_label.text = str(game.song.get("title", ""))
	var part = "Life reached zero" if failed else ("Recording" if recording else preload("res://scripts/chart_levels.gd").label(game.features.current_variant))
	info.text = part + "   ·   " + clock(game.song_time) + " / " + clock(game.length())
	show_art()
	var inner = WIDTH - PAD * 2
	place(cover, PAD, PAD, COVER, COVER)
	place(gear, WIDTH - PAD - GEAR + 8, PAD - 8, GEAR, GEAR)
	var left = PAD + COVER + 26; var wide = WIDTH - left - PAD
	place(state_label, left, PAD + 2, wide - GEAR, 34)
	place(song_label, left, PAD + 38, wide - GEAR, 56)
	place(info, left, PAD + 98, wide, 36)
	var y = PAD + COVER + 24
	place(progress, PAD, y, inner, 8); y += 8 + 26
	# Resume is the wide one. A failed run cannot be resumed, so Retry takes its place.
	primary.visible = not failed; editor_here.visible = testing
	restart.variant = "primary" if failed else "secondary"
	primary.text = "RESUME REC" if recording else "RESUME"
	restart.text = "RETRY" if failed else ("RETRY TAKE" if recording else "RESTART")
	home.text = "SONG LIST" if failed else ("REVIEW TAKE" if recording else (("BACK TO RECORDER" if from_recorder else "BACK TO EDITOR") if testing else ("EDITOR" if game.practice.active else "HOME")))
	editor_here.text = "CORRECT AT THIS POINT" if from_recorder else "EDITOR AT THIS POINT"
	var half = (inner - GAP) * .5
	if failed or testing:
		# Two to a row. Test from here: BACK TO EDITOR (the test's start) beside EDITOR AT THIS POINT.
		place(primary, PAD, y, half, BUTTON)
		place(restart, PAD if failed else PAD + half + GAP, y, half, BUTTON)
		if testing: y += BUTTON + GAP
		place(home, PAD + half + GAP if failed else PAD, y, half, BUTTON)
		place(editor_here, PAD + half + GAP, y, half, BUTTON)
	else:
		var side = (inner - GAP * 2) * .29; var main_wide = inner - (side + GAP) * 2
		place(primary, PAD, y, main_wide, BUTTON)
		place(restart, PAD + main_wide + GAP, y, side, BUTTON)
		place(home, PAD + main_wide + GAP * 2 + side, y, side, BUTTON)
	y += BUTTON
	speed.visible = not recording; speed_label.visible = not recording
	if not recording:
		y += 22
		place(speed_label, PAD + 6, y, 300, BUTTON - 8)
		place(speed, WIDTH - PAD - 440, y, 440, BUTTON - 8)
		speed.sync_value(game.pause_speed_setting())
		y += BUTTON - 8
	var tall = y + PAD
	anchor_left = .5; anchor_right = .5; anchor_top = .5; anchor_bottom = .5
	offset_left = -WIDTH * .5; offset_right = WIDTH * .5; offset_top = -tall * .5; offset_bottom = tall * .5
	place(wash, 0, 0, WIDTH, tall)
	pivot_offset = Vector2(WIDTH, tall) * .5
	for button in [primary, restart, home, editor_here]:
		button.caption_size = 27 if recording else 30   # the recorder's labels are longer
		button.refresh_caption_color()
	progress.queue_redraw()

# The song's cover, and its colours blurred into a wash behind everything.
func show_art() -> void:
	var id = str(game.song.get("id", "")); var art: Texture2D = game.cover_texture_for_id(id)
	var tint = Color.WHITE if id == "eclipse" or game.has_custom_cover(id) else game.cover_tint_for_id(id)
	cover.self_modulate = tint; wash.self_modulate = Color(tint, .34)
	if art == shown_art: return
	shown_art = art; cover.texture = art; wash.texture = null
	var image = art.get_image() if art else null
	if image == null or image.is_empty(): return
	image = image.duplicate()
	if image.is_compressed() and image.decompress() != OK: return
	image.clear_mipmaps(); image.convert(Image.FORMAT_RGB8)
	image.resize(6, 4, Image.INTERPOLATE_LANCZOS); image.resize(96, 64, Image.INTERPOLATE_CUBIC)
	wash.texture = ImageTexture.create_from_image(image)

func draw_progress() -> void:
	var at = clampf(game.song_time / maxf(1.0, game.length()), 0.0, 1.0)
	var round_radius = int(progress.size.y * .5)
	var track = StyleBoxFlat.new(); track.bg_color = Color(1, 1, 1, .14); track.set_corner_radius_all(round_radius)
	progress.draw_style_box(track, Rect2(Vector2.ZERO, progress.size))
	if at <= 0.0: return
	var fill = StyleBoxFlat.new(); fill.bg_color = CORAL if game.ssrg_failed else TEXT; fill.set_corner_radius_all(round_radius)
	progress.draw_style_box(fill, Rect2(0, 0, maxf(progress.size.y, progress.size.x * at), progress.size.y))
