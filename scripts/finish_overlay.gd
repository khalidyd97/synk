extends Control
# The song's finish. The cover lifts from the end of the road to the middle of the screen while its blurred
# art (the results screen's own background) blooms over the stage, so nothing ever goes black. How the run
# went is said under it with the best combo counting up. Then the words leave, and the cover glides into its
# place on the results screen (cover_flight.gd) while the results come in around it (results_screen.gd).
# A tap after the first moment moves it along.
const Arcade = preload("res://scripts/arcade_style.gd")
const RESULTS_AT = 1.45        # seconds into the finish when the results take over
const PRAISE_TIME = .45        # a full combo is held a little longer
const TAP_FROM = .7
const WORDS_OUT = .24
const SAID = {"ALL PERFECT": "All perfect", "FULL COMBO": "Full combo", "CLEAR": "Song complete", "AUTO PLAY": "Auto play"}
const COVER_SIDE = .42         # of the screen's height
const COVER_MIDDLE = Vector2(.5, .345)
const ROUND = .085             # corner radius, of the cover's side

var game: Control
var elapsed = 0.0
var results_at = RESULTS_AT
var running = false
var start_combo = 0
var max_combo = 0
var banner_text = ""
var praise = false
var accent = Color("ff8a5b")
var banner: Label
var combo_line: Label
var cover: TextureRect
var cover_shape: ShaderMaterial
var shadow: Panel
var glow: TextureRect
var start_rect: Rect2
var sparks: Array = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow = TextureRect.new(); glow.mouse_filter = Control.MOUSE_FILTER_IGNORE; glow.show_behind_parent = true; add_child(glow)
	var ramp = Gradient.new(); ramp.offsets = PackedFloat32Array([0, .4, .72, 1]); ramp.colors = PackedColorArray([Color(1, 1, 1, .8), Color(1, 1, 1, .34), Color(1, 1, 1, .08), Color(1, 1, 1, 0)])
	var soft = GradientTexture2D.new(); soft.width = 256; soft.height = 256; soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(.5, .5); soft.fill_to = Vector2(1, .5); soft.gradient = ramp
	glow.texture = soft; glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shadow = Panel.new(); shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(shadow)
	shadow.add_theme_stylebox_override("panel", StyleBoxFlat.new())
	cover = TextureRect.new(); cover.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(cover)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover_shape = ShaderMaterial.new(); cover_shape.shader = preload("res://scripts/rounded_image.gdshader"); cover.material = cover_shape
	banner = words(Arcade.SERIF); combo_line = words(Arcade.sans(600))
	visible = false

func words(font: Font) -> Label:
	var label = Label.new(); label.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(label)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font); return label

static func banner_for(counts: Dictionary, automated: bool) -> String:
	if automated: return "AUTO PLAY"
	if int(counts.get("MISS",0))==0 and int(counts.get("GREAT",0))==0 and int(counts.get("GOOD",0))==0 and int(counts.get("PERFECT",0))>0: return "ALL PERFECT"
	if int(counts.get("MISS",0))==0 and int(counts.get("PERFECT",0))+int(counts.get("GREAT",0))+int(counts.get("GOOD",0))>0: return "FULL COMBO"
	return "CLEAR"

# from: where the cover is on the stage, in this overlay's coordinates. wait: seconds before it starts.
func begin(from: Rect2, art: Texture2D, tint: Color, current_combo: int, best_combo: int, title: String, color: Color, wait: float = 0.0) -> void:
	start_rect = from; start_combo = mini(current_combo, best_combo); max_combo = best_combo; banner_text = title
	praise = title in ["ALL PERFECT", "FULL COMBO"]; accent = Arcade.GOLD if praise else color
	results_at = RESULTS_AT + (PRAISE_TIME if praise else 0.0)
	banner.text = str(SAID.get(title, title)); banner.add_theme_color_override("font_color", Color("ffe3a0") if praise else Arcade.TEXT)
	combo_line.add_theme_color_override("font_color", Arcade.SUBTLE)
	cover.texture = art; cover.self_modulate = tint; glow.self_modulate = accent
	# Above the results screen, which lends its background from the start.
	move_to_front()
	elapsed = -wait; running = true; visible = true; mouse_filter = Control.MOUSE_FILTER_STOP
	sparks.clear()
	var random = RandomNumberGenerator.new(); random.seed = best_combo * 31 + 7
	for i in (54 if praise else 0):
		var way = Vector2.from_angle(TAU * i / 54.0 + random.randf_range(-.1, .1))
		sparks.append({"way": way, "far": random.randf_range(.35, 1.0), "size": random.randf_range(.003, .0075), "turn": random.randf() * TAU,
			"color": [Arcade.GOLD, Arcade.TEXT, Arcade.MAGENTA][i % 3]})
	advance(0.0)

func stop() -> void:
	running = false; visible = false; mouse_filter = Control.MOUSE_FILTER_IGNORE

# The stage's own cover steps aside while this one carries on from it.
func carries_cover() -> bool: return running and elapsed >= 0.0
# How much of the results screen's background covers the stage.
func background() -> float: return ease_in_out((elapsed - .08) / .62)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and elapsed > TAP_FROM: hurry()
func hurry() -> void: results_at = minf(results_at, elapsed + WORDS_OUT)

func ease_out(t: float) -> float:
	t = clampf(t,0,1); return 1.0-pow(1.0-t,3.0)
func ease_in_out(t: float) -> float:
	t = clampf(t,0,1); return t*t*(3.0-2.0*t)

func cover_rect() -> Rect2:
	var side = size.y * COVER_SIDE; var middle = size * COVER_MIDDLE
	var rise = ease_in_out((elapsed - .04) / .60)
	var now = lerpf(start_rect.size.x, side, rise)
	# It swings up a little before it settles, and breathes while it is held.
	now *= 1.0 + .035 * sin(clampf((elapsed - .50) / .34, 0, 1) * PI) + .012 * ease_out((elapsed - .8) / 1.2)
	var at = start_rect.get_center().lerp(middle, rise)
	return Rect2(at - Vector2.ONE * now * .5, Vector2.ONE * now)

# Driven by main.gd advance_finish, so the finish and the hand-over share one clock.
func advance(delta: float) -> void:
	if not running: return
	elapsed += delta
	var on = elapsed >= 0.0
	for part in [cover, shadow, glow, banner, combo_line]: part.visible = on
	if not on: return
	var area = cover_rect(); var grown = clampf((area.size.x - start_rect.size.x) / maxf(1.0, size.y * COVER_SIDE - start_rect.size.x), 0, 1)
	var leaving = ease_in_out((elapsed - results_at + WORDS_OUT) / WORDS_OUT)
	cover.position = area.position; cover.size = area.size
	cover_shape.set_shader_parameter("rect_size", area.size); cover_shape.set_shader_parameter("radius", area.size.x * lerpf(.14, ROUND, grown))
	shadow.position = area.position; shadow.size = area.size
	var cast: StyleBoxFlat = shadow.get_theme_stylebox("panel")
	cast.bg_color = Color(0, 0, 0, 0); cast.set_corner_radius_all(int(area.size.x * ROUND)); cast.shadow_color = Color(0, 0, 0, .5 * grown)
	cast.shadow_size = int(size.y * .05 * grown) + 1; cast.shadow_offset = Vector2(0, size.y * .022 * grown)
	# Light swells behind the cover as it lands.
	var light = ease_out((elapsed - .42) / .25) * (.42 + .38 * (1.0 - ease_out((elapsed - .67) / .7)))
	glow.size = Vector2.ONE * area.size.x * 2.7; glow.position = area.get_center() - glow.size * .5; glow.modulate.a = light * (1.0 - leaving) * (1.0 if praise else .6)
	# The words rise into place, one line after the other, and leave upwards.
	var h = size.y
	say(banner, h * .655, h * .125, h * .115, (elapsed - .52) / .42, leaving)
	say(combo_line, h * .760, h * .06, h * .040, (elapsed - .64) / .42, leaving)
	var count = roundi(lerpf(start_combo, max_combo, ease_out((elapsed - .64) / .55)))
	combo_line.text = "%d max combo" % count
	queue_redraw()

func say(label: Label, middle: float, tall: float, letters: float, come: float, leaving: float) -> void:
	var here = ease_out(come)
	label.add_theme_font_size_override("font_size", maxi(22, roundi(letters)))
	label.size = Vector2(size.x, tall); label.position = Vector2(0, middle - tall * .5 + size.y * (.035 * (1.0 - here) - .025 * leaving))
	label.modulate.a = here * (1.0 - leaving)

func _draw() -> void:
	if not running or elapsed < .42: return
	var middle = size * COVER_MIDDLE; var gone = 1.0 - ease_in_out((elapsed - results_at + WORDS_OUT) / WORDS_OUT)
	# One soft ring from behind the cover, and foil for a full combo.
	var t = clampf((elapsed - .46) / .85, 0, 1)
	if t > 0.0 and t < 1.0:
		var half = size.y * COVER_SIDE * .5 + size.y * .30 * ease_out(t)
		var ring = StyleBoxFlat.new(); ring.bg_color = Color.TRANSPARENT; ring.set_corner_radius_all(int(half * lerpf(ROUND * 2.0, .55, t)))
		ring.set_border_width_all(maxi(1, int(lerpf(size.y * .009, 1.0, t)))); ring.border_color = Color(accent, .6 * pow(1.0 - t, 1.6) * gone)
		draw_style_box(ring, Rect2(middle - Vector2.ONE * half, Vector2.ONE * half * 2.0))
	var burst = clampf((elapsed - .48) / 1.5, 0, 1)
	if burst <= 0.0 or burst >= 1.0: return
	for s in sparks:
		var out = ease_out(burst * 1.25)
		var at = middle + s.way * size.y * (COVER_SIDE * .42 + .62 * s.far * out) + Vector2(0, size.y * .30 * burst * burst)
		var r = size.y * s.size; var spin = s.turn + burst * 9.0 * (1.0 if s.far > .6 else -1.0)
		# Little squares of foil, turning as they fall.
		draw_set_transform(at, spin, Vector2(1.0, absf(cos(spin * 1.7)) * .8 + .2))
		draw_rect(Rect2(-r, -r, r * 2.0, r * 2.0), Color(s.color, (1.0 - burst * burst) * gone))
	draw_set_transform(Vector2.ZERO)
