extends Control
# A card pack that can be torn open: `tear` (0..1) is how far along the top the finger has torn it, and the
# loose strip lifts from the left as it goes. Drawn by card_pack.gdshader.
const Arcade = preload("res://scripts/arcade_style.gd")
const WRAP = preload("res://scripts/card_pack.gdshader")
const TALL = 1.45
const RIP = .165   # where it tears, in pack widths from the top (as in the shader)

var pack: Dictionary = {}
var tear = 0.0: set = set_tear
var sheen = 0.0: set = set_sheen
var body: ColorRect
var strip: ColorRect
var words: Control

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	body = layer(0); words = Control.new(); words.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(words)
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); words.draw.connect(write)
	strip = layer(1); strip.visible = false
	resized.connect(func():
		for rect in [body, strip]: rect.material.set_shader_parameter("rect_size", size)
		set_tear(tear); words.queue_redraw())

func layer(part: int) -> ColorRect:
	var rect = ColorRect.new(); rect.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var look = ShaderMaterial.new(); look.shader = WRAP; look.set_shader_parameter("part", part); rect.material = look
	return rect

func show_pack(which: Dictionary, cover: Texture2D = null) -> void:
	pack = which
	for rect in [body, strip]:
		for i in 3: rect.material.set_shader_parameter(["ground", "shade", "light"][i], Color(str(pack.colors[i])))
		rect.material.set_shader_parameter("foil", str(pack.id) == "gold")
		rect.material.set_shader_parameter("use_cover", cover != null)
		if cover: rect.material.set_shader_parameter("cover", cover)
	words.queue_redraw()

func set_tear(value: float) -> void:
	tear = clampf(value, 0.0, 1.0)
	for rect in [body, strip]: rect.material.set_shader_parameter("tear", tear)
	strip.visible = tear > .01
	strip.pivot_offset = Vector2(tear * size.x, RIP * size.x); strip.rotation = .06 + .24 * tear
func set_sheen(value: float) -> void:
	sheen = value
	for rect in [body, strip]: rect.material.set_shader_parameter("sheen", value)

func write() -> void:
	if pack.is_empty(): return
	var w = size.x; var light = Color(str(pack.colors[2])).lerp(Color.WHITE, .35)
	words.draw_string(Arcade.sans(700), Vector2(w * .09, w * .285), "synk", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(22, int(w * .085)), light)
	words.draw_string(Arcade.sans(600), Vector2(0, w * .285), "5 cards", HORIZONTAL_ALIGNMENT_RIGHT, w * .91, maxi(22, int(w * .07)), light)
	words.draw_string(Arcade.SERIF, Vector2(0, w * 1.235), str(pack.name), HORIZONTAL_ALIGNMENT_CENTER, w, int(w * .165), light)
