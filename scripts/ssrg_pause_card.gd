extends Control
# The pause of an imported SSRG song: a compact card over the dimmed stage, in the look of SYNK's pause but on
# its own (SYNK's is pause_card.gd; neither uses the other, so one can change without the other).
# Album art and song, how far the run got, Resume beside Restart and Song list, the note speed, and the skin:
# a tap changes it at once on the stage behind. Song list asks first, on a small card in the same look.
# ssrg_skd_flow.gd shows it, and gives each button its action and sound.
# Sizes are canvas units: the canvas is at least 1600 x 900, and an iPhone's 44 pt touch target is about 100.
const WIDTH = 880.0
const ASK_WIDTH = 640.0
const PAD = 36.0
const GAP = 14.0
const COVER = 136.0
const BUTTON = 104.0
const ROW = 96.0
const CARD = Color("17181c")
const CREAM = Color("f4f1ea")
const DARK = Color("17181c")
const SOFT = Color("bcb7ad")
const TILE = Color(1, 1, 1, .09)
const Arcade = preload("res://scripts/arcade_style.gd")
const ROUNDED = preload("res://scripts/rounded_image.gdshader")
const DIFFICULTIES = {4: "Easy", 7: "Normal", 13: "Hard"}

var game: Control
var buttons: Dictionary = {}   # "pause_resume", "pause_retry", "pause_lobby", "pause_speed_down/up", "lobby_cancel", "lobby_ok"
var skin_buttons: Dictionary = {}   # skin ("smtown", "pledis", "sbts", "", "loop") -> its button
var menu: Panel
var ask: Panel
var wash: TextureRect
var cover: TextureRect
var title: Label
var info: Label
var progress: Control
var speed: Label
var shown_art: Texture2D
var entrance: Tween

# A rounded button: an optional drawn icon beside its label. `chosen` turns it cream, as the main one is.
class CardButton extends Button:
	var caption := ""
	var icon_name := ""
	var chosen := false:
		set(on): chosen = on; queue_redraw()
	var flat_plate := false   # one of a strip: only the chosen one has a plate
	var font_size := 30
	var radius := 24.0
	func _init() -> void:
		focus_mode = Control.FOCUS_NONE; mouse_filter = Control.MOUSE_FILTER_STOP
		for state in ["normal", "hover", "pressed", "disabled", "focus"]: add_theme_stylebox_override(state, StyleBoxEmpty.new())
		button_down.connect(queue_redraw); button_up.connect(queue_redraw)
	func _draw() -> void:
		var down := button_pressed or is_pressed()
		var plate := StyleBoxFlat.new(); plate.set_corner_radius_all(int(radius)); plate.corner_detail = 12
		plate.bg_color = CREAM if chosen else (Color(1, 1, 1, 0) if flat_plate else TILE)
		if down: plate.bg_color = CREAM.darkened(.18) if chosen else Color(1, 1, 1, .17)
		draw_style_box(plate, Rect2(Vector2.ZERO, size))
		var ink := DARK if chosen else CREAM
		var font := Arcade.sans(600); var fitted := font_size; var icon := 0.0; var gap := 0.0; var wide := 0.0
		while true:
			icon = fitted * 1.05 if icon_name != "" else 0.0
			gap = 14.0 if icon_name != "" and caption != "" else 0.0
			wide = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x if caption != "" else 0.0
			if fitted <= 16 or icon + gap + wide <= size.x - 24.0: break
			fitted -= 1
		var left := (size.x - icon - gap - wide) * .5
		if icon_name != "": draw_mark(Vector2(left + icon * .5, size.y * .5), icon * .5, ink)
		if caption != "": draw_string(font, Vector2(left + icon + gap, (size.y + font.get_ascent(fitted) - font.get_descent(fitted)) * .5), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted, ink)
	func draw_mark(c: Vector2, r: float, ink: Color) -> void:
		var w := maxf(3.0, r * .22)
		match icon_name:
			"play": draw_colored_polygon(PackedVector2Array([c + Vector2(-.55, -.8) * r, c + Vector2(.85, 0) * r, c + Vector2(-.55, .8) * r]), ink)
			"again":
				draw_arc(c, r * .72, -PI * .15, PI * 1.55, 40, ink, w, true)
				var tip := c + Vector2.from_angle(-PI * .15) * r * .72
				draw_colored_polygon(PackedVector2Array([tip + Vector2(-.05, -.42) * r, tip + Vector2(.38, .08) * r, tip + Vector2(-.32, .22) * r]), ink)
			"list":
				for i in 3:
					var y := c.y + (i - 1) * r * .62
					draw_circle(Vector2(c.x - r * .75, y), w * .7, ink, true, -1, true)
					draw_line(Vector2(c.x - r * .35, y), Vector2(c.x + r * .9, y), ink, w, true)
			"minus", "plus":
				draw_line(c - Vector2(r * .7, 0), c + Vector2(r * .7, 0), ink, w)
				if icon_name == "plus": draw_line(c - Vector2(0, r * .7), c + Vector2(0, r * .7), ink, w)

func build(main: Control) -> void:
	game = main; name = "SsrgPauseCard"; mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu = plate(); ask = plate()
	# The song.
	cover = picture(menu, 20.0)
	var state = text(menu, "Paused", 26, SOFT, 600); title = text(menu, "", 42, CREAM, 700); info = text(menu, "", 26, SOFT, 500)
	var left = PAD + COVER + 26; var wide = WIDTH - left - PAD
	place(cover, PAD, PAD, COVER, COVER)
	place(state, left, PAD + 2, wide, 34); place(title, left, PAD + 38, wide, 56); place(info, left, PAD + 98, wide, 36)
	var inner = WIDTH - PAD * 2; var y = PAD + COVER + 24
	progress = Control.new(); menu.add_child(progress); progress.mouse_filter = Control.MOUSE_FILTER_IGNORE; progress.draw.connect(draw_progress)
	place(progress, PAD, y, inner, 8); y += 8 + 26
	# The ways on.
	var side = (inner - GAP * 2) * .29; var main_wide = inner - (side + GAP) * 2
	add("pause_resume", menu, "Resume", "play", PAD, y, main_wide, BUTTON).chosen = true
	add("pause_retry", menu, "Restart", "again", PAD + main_wide + GAP, y, side, BUTTON)
	add("pause_lobby", menu, "Song list", "list", PAD + main_wide + GAP * 2 + side, y, side, BUTTON)
	y += BUTTON + 22
	# Note speed.
	place(text(menu, "Note speed", 28, CREAM, 600), PAD + 6, y, 300, ROW)
	var right = WIDTH - PAD
	add("pause_speed_down", menu, "", "minus", right - 440, y, 110, ROW)
	add("pause_speed_up", menu, "", "plus", right - 110, y, 110, ROW)
	speed = text(menu, "", 36, CREAM, 700); speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; place(speed, right - 330, y, 220, ROW)
	y += ROW + 14
	# The skin, every one a tap away: one strip with the worn one in cream.
	place(text(menu, "Skin", 28, CREAM, 600), PAD + 6, y, 110, ROW)
	var strip = Panel.new(); menu.add_child(strip); strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var groove = StyleBoxFlat.new(); groove.bg_color = Color(1, 1, 1, .06); groove.set_corner_radius_all(26); strip.add_theme_stylebox_override("panel", groove)
	var strip_left = PAD + 100.0; var each = (right - strip_left) / game.SSRG_LOOKS.size()
	place(strip, strip_left, y, right - strip_left, ROW)
	for i in game.SSRG_LOOKS.size():
		var look: String = game.SSRG_LOOKS[i]
		var button = add("skin_" + look, menu, game.SSRG_LOOK_NAMES[look], "", strip_left + each * i, y, each, ROW)
		button.font_size = 25; button.radius = 26.0; button.flat_plate = true
		button.pressed.connect(wear.bind(look)); skin_buttons[look] = button
	y += ROW
	size_card(menu, WIDTH, y + PAD)
	# Leaving asks first.
	var question = text(ask, "Leave this song?", 38, CREAM, 700); question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; place(question, PAD, PAD, ASK_WIDTH - PAD * 2, 50)
	var says = text(ask, "You go back to the song list. This run is not saved.", 24, SOFT, 500); says.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; place(says, PAD, PAD + 58, ASK_WIDTH - PAD * 2, 34)
	var half = (ASK_WIDTH - PAD * 2 - GAP) * .5
	add("lobby_cancel", ask, "Cancel", "", PAD, PAD + 122, half, BUTTON)
	add("lobby_ok", ask, "Leave", "", PAD + half + GAP, PAD + 122, half, BUTTON).chosen = true
	size_card(ask, ASK_WIDTH, PAD * 2 + 122 + BUTTON)
	menu.visible = false; ask.visible = false

func plate() -> Panel:
	var made = Panel.new(); add_child(made); made.mouse_filter = Control.MOUSE_FILTER_STOP
	var style = StyleBoxFlat.new(); style.bg_color = CARD; style.set_corner_radius_all(36); style.corner_detail = 14
	style.shadow_color = Color(0, 0, 0, .55); style.shadow_size = 48; style.shadow_offset = Vector2(0, 14)
	made.add_theme_stylebox_override("panel", style)
	if wash == null: wash = picture(made, 36.0); wash.stretch_mode = TextureRect.STRETCH_SCALE
	# A hairline keeps the card's edge clear over a dark stage.
	var rim = Panel.new(); made.add_child(rim); rim.mouse_filter = Control.MOUSE_FILTER_IGNORE; rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line = StyleBoxFlat.new(); line.draw_center = false; line.border_color = Color(1, 1, 1, .10); line.set_border_width_all(2); line.set_corner_radius_all(36); line.corner_detail = 14
	rim.add_theme_stylebox_override("panel", line)
	preload("res://scripts/modal_input.gd").register(made)
	return made

func size_card(card: Panel, wide: float, tall: float) -> void:
	card.size = Vector2(wide, tall); card.pivot_offset = card.size * .5
	if card == menu: place(wash, 0, 0, wide, tall)

func picture(parent: Control, radius: float) -> TextureRect:
	var view = TextureRect.new(); parent.add_child(view); view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	view.material = ShaderMaterial.new(); view.material.shader = ROUNDED; view.material.set_shader_parameter("radius", radius)
	return view

func text(parent: Control, value: String, font_size: int, color: Color, weight: int) -> Label:
	var made = Label.new(); parent.add_child(made); made.text = value; made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; made.clip_text = true; made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	made.add_theme_font_size_override("font_size", font_size); made.add_theme_color_override("font_color", color)
	made.add_theme_font_override("font", Arcade.sans(weight))
	return made

func add(key: String, parent: Control, caption: String, icon: String, x: float, y: float, w: float, h: float) -> CardButton:
	var made = CardButton.new(); parent.add_child(made); made.name = key; made.caption = caption; made.icon_name = icon
	place(made, x, y, w, h); buttons[key] = made
	return made

func place(node: Control, x: float, y: float, w: float, h: float) -> void:
	node.position = Vector2(x, y); node.size = Vector2(w, h)
	if node is TextureRect: node.material.set_shader_parameter("rect_size", Vector2(w, h))

static func clock(seconds: float) -> String:
	var whole = maxi(0, int(seconds)); return "%d:%02d" % [whole / 60, whole % 60]

# Called every frame by the flow: which card shows (the menu, the question, or neither).
func show_state(paused: bool, asking: bool) -> void:
	var opening = paused and not asking and not menu.visible
	var fresh = paused and not menu.visible and not ask.visible
	menu.visible = paused and not asking; ask.visible = paused and asking
	if not paused: return
	if fresh: fill()
	var safe: Rect2 = game.safe_rect_for(self)
	for card in [menu, ask]: card.position = safe.get_center() - card.size * .5
	speed.text = "%.1f" % game.ssrg_speed_setting()
	var look: String = game.ssrg_look_setting()
	for key in skin_buttons:
		if skin_buttons[key].chosen != (key == look): skin_buttons[key].chosen = key == look
	if opening and fresh:
		if entrance: entrance.kill()
		menu.scale = Vector2.ONE * .86; menu.modulate.a = 0.0
		entrance = create_tween().set_parallel(true)
		entrance.tween_property(menu, "scale", Vector2.ONE, .28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		entrance.tween_property(menu, "modulate:a", 1.0, .18)

func fill() -> void:
	title.text = str(game.song.get("title", ""))
	info.text = "%s   ·   %s / %s" % [DIFFICULTIES.get(int(game.ssrg_lane_count), "Hard"), clock(game.song_time), clock(game.length())]
	var id = str(game.song.get("id", "")); var art: Texture2D = game.cover_texture_for_id(id)
	var tint: Color = Color.WHITE if game.has_custom_cover(id) else game.cover_tint_for_id(id)
	cover.self_modulate = tint; wash.self_modulate = Color(tint, .34)
	progress.queue_redraw()
	if art == shown_art: return
	# The cover's colours, blurred into a wash behind the card.
	shown_art = art; cover.texture = art; wash.texture = null
	var image = art.get_image() if art else null
	if image == null or image.is_empty(): return
	image = image.duplicate()
	if image.is_compressed() and image.decompress() != OK: return
	image.clear_mipmaps(); image.convert(Image.FORMAT_RGB8)
	image.resize(6, 4, Image.INTERPOLATE_LANCZOS); image.resize(96, 64, Image.INTERPOLATE_CUBIC)
	wash.texture = ImageTexture.create_from_image(image)

func draw_progress() -> void:
	var part = clampf(game.song_time / maxf(1.0, game.length()), 0.0, 1.0)
	var bar = StyleBoxFlat.new(); bar.set_corner_radius_all(4); bar.bg_color = Color(1, 1, 1, .14)
	progress.draw_style_box(bar, Rect2(Vector2.ZERO, progress.size))
	bar = bar.duplicate(); bar.bg_color = CREAM
	if part > 0.0: progress.draw_style_box(bar, Rect2(0, 0, maxf(8.0, progress.size.x * part), 8))

# Puts a skin on. It is the setting of the SSRG list too, so the next songs wear it as well.
func wear(look: String) -> void:
	if look == game.ssrg_look_setting(): return
	preload("res://scripts/ssrg_skd_audio.gd").play(self, "select")
	game.change_ssrg_look(look)
	if look == "loop": game.begin_skin_loop()   # its skins are made ready now, not at each change mid-song
