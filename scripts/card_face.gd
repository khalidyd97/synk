extends Control
# One card: its stock, picture and light come from card_face.gdshader, its name and grade are written here.
# `card` is a card_store.gd card. show_back turns it over; `locked` is the empty place of one not found yet.
const Arcade = preload("res://scripts/arcade_style.gd")
const Store = preload("res://scripts/card_store.gd")
const FACE = preload("res://scripts/card_face.gdshader")
const TALL = 1.4   # height over width
const SMALLEST_TEXT = 22

var card: Dictionary = {}
var copies = 0   # above 1: shown as "x3" on the picture
var show_back = false: set = set_back
var locked = false
var sheen = .35: set = set_sheen
var sheet: ColorRect
var words: Control
var look: ShaderMaterial

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet = ColorRect.new(); sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	look = ShaderMaterial.new(); look.shader = FACE; sheet.material = look
	words = Control.new(); words.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(words)
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); words.draw.connect(write)
	resized.connect(func(): look.set_shader_parameter("rect_size", size); words.queue_redraw())

func show_card(which: Dictionary, picture: Texture2D = null) -> void:
	card = which
	look.set_shader_parameter("grade", int(card.get("grade", 0))); look.set_shader_parameter("locked", locked)
	look.set_shader_parameter("use_cover", card.has("song"))
	if card.has("colors"):
		look.set_shader_parameter("kind", int(card.art))
		for i in 3: look.set_shader_parameter(["ground", "shade", "light"][i], card.colors[i])
	if picture: look.set_shader_parameter("cover", picture)
	look.set_shader_parameter("rect_size", size); look.set_shader_parameter("sheen", sheen); words.queue_redraw()

func set_back(on: bool) -> void:
	show_back = on; look.set_shader_parameter("back", on); words.visible = not on
func set_sheen(value: float) -> void:
	sheen = value; look.set_shader_parameter("sheen", value)

static func shorten(font: Font, text: String, font_size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width: return text
	while text.length() > 1 and font.get_string_size(text + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width: text = text.left(-1)
	return text.strip_edges() + "…"

func write() -> void:
	if card.is_empty(): return
	var w = size.x
	if locked:
		var mark = int(w * .3)
		words.draw_string(Arcade.SERIF, Vector2(0, w * .5 + mark * .33), "?", HORIZONTAL_ALIGNMENT_CENTER, w, mark, Color(Arcade.TEXT, .28))
		words.draw_string(Arcade.sans(500), Vector2(0, w * 1.2), Store.GRADES[int(card.grade)].name, HORIZONTAL_ALIGNMENT_CENTER, w, maxi(SMALLEST_TEXT, int(w * .085)), Color(Arcade.TEXT, .45))
		return
	var grade = int(card.grade)
	var ink = Color("17181c") if grade != 2 else Color("f4f1ea")
	var left = w * .075; var room = w * .85
	var big = maxi(SMALLEST_TEXT + 2, int(w * .125)); var name_text = str(card.name)
	while big > SMALLEST_TEXT + 2 and Arcade.SERIF.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > room: big -= 1
	words.draw_string(Arcade.SERIF, Vector2(left, w * 1.105), shorten(Arcade.SERIF, name_text, big, room), HORIZONTAL_ALIGNMENT_LEFT, -1, big, ink)
	var small = maxi(SMALLEST_TEXT, int(w * .07)); var font = Arcade.sans(600)
	var grade_name = str(Store.GRADES[grade].name)
	var accent = {0: Color(ink, .62), 1: Color("1f5a50"), 2: Color("ff8a5b"), 3: Color("4a2f05"), 4: Color("2c3566")}[grade]
	words.draw_string(font, Vector2(left, w * 1.265), grade_name, HORIZONTAL_ALIGNMENT_LEFT, -1, small, accent)
	var artist = str(card.get("artist", ""))
	if artist != "":
		var from = font.get_string_size(grade_name, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + small * .7
		if room - from > small * 2.5: words.draw_string(Arcade.sans(500), Vector2(left + from, w * 1.265), shorten(Arcade.sans(500), artist, small, room - from), HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(ink, .62))
	if copies > 1:
		var text = "×%d" % copies; var wide = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + small
		var pill = StyleBoxFlat.new(); pill.bg_color = Color(.05, .05, .06, .82); pill.set_corner_radius_all(int(small * .8))
		var at = Rect2(w * .92 - wide, w * .09, wide, small * 1.55); words.draw_style_box(pill, at)
		words.draw_string(font, at.position + Vector2(small * .5, small * 1.14), text, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Arcade.TEXT)
