extends "res://scripts/neon_action.gd"
# Pause card button (scripts/pause_card.gd): a rounded plate with a drawn icon beside its label.
# The icon follows the label, so recorder pauses (RESUME REC / RETRY TAKE / REVIEW TAKE) and
# practice (‹ EDITOR) get matching symbols without extra wiring.
const CYAN = Color("50daec")
var hover_amount = 0.0
var press_amount = 0.0

func _ready() -> void:
	super._ready()
	backdrop.visible = false
	caption.add_theme_constant_override("outline_size", 0)
	button_down.connect(func(): press_amount = 1.0)

# The icon and the label sit side by side, centred as one group; long labels shrink to fit.
const SIDE = 13.0
var icon_side = 30.0
var icon_x = 0.0
func fit_caption() -> void:
	fitted_for = caption.text + str(size) + str(caption_size)
	if size.x <= 0: return
	var font = caption.get_theme_font("font"); var font_size = caption_size
	var gap = 14.0; var wide = 0.0
	while true:
		icon_side = font_size * 1.1
		wide = font.get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if font_size <= 16 or icon_side + gap + wide <= size.x - SIDE * 2: break
		font_size -= 1
	caption.add_theme_font_size_override("font_size", font_size)
	var left = (size.x - icon_side - gap - wide) * .5
	icon_x = left + icon_side * .5
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	caption.anchor_left = 0; caption.anchor_right = 0; caption.anchor_top = 0; caption.anchor_bottom = 1
	caption.offset_left = left + icon_side + gap; caption.offset_right = size.x; caption.offset_top = -1; caption.offset_bottom = -1

func _process(delta: float) -> void:
	super._process(delta)
	if not is_visible_in_tree(): return
	hover_amount = lerpf(hover_amount, 1.0 if preload("res://scripts/ui_motion.gd").hovered(self) else 0.0, 1 - exp(-delta * 14))
	press_amount = move_toward(press_amount, 0.0, delta * 4)
	queue_redraw()

# Captions match the Settings look: Inter Tight in sentence case.
const NAMES = {"RESUME REC": "Resume recording", "RETRY TAKE": "Retry take", "REVIEW TAKE": "Review take"}
func shown_caption(value: String) -> String:
	var shown = super.shown_caption(value)
	return NAMES.get(value, preload("res://scripts/ui_icons.gd").menu_case(shown))

func icon_kind() -> String:
	var label = text.to_upper()
	if "RECORDER" in label or "CORRECT" in label: return "editor"   # a test's ways back to the take
	if "REC" in label: return "record"
	if "RESUME" in label or "PLAY" in label: return "play"
	if "RESTART" in label or "RETRY" in label: return "restart"
	if "REVIEW" in label: return "review"
	if "EDITOR" in label: return "editor"
	return "home"

# Resume is the cream primary tile; the others are raised graphite tiles.
func soft_role() -> String: return "primary" if variant == "primary" else "surface"

func _draw() -> void:
	var role = soft_role()
	Soft.draw_plate(self, size, role, hover_amount, press_amount, 0.0, disabled, 24.0)
	var center = Vector2(icon_x, size.y * .5 - 1.0 + 2.0 * press_amount)
	var r = icon_side * .5 * (1.0 + .04 * hover_amount)
	draw_icon(icon_kind(), center, r, Soft.text_color(role, 0.0, disabled))

# Rounded rectangle with a smooth left-to-right gradient (each outline point coloured by x).
func draw_rounded_gradient(rect: Rect2, radius: float, left: Color, right: Color) -> void:
	radius = minf(radius, minf(rect.size.x, rect.size.y) * .5)
	var outline = PackedVector2Array()
	var corners = [[rect.position + Vector2(radius, radius), PI], [rect.position + Vector2(rect.size.x - radius, radius), PI * 1.5],
		[rect.end - Vector2(radius, radius), 0.0], [rect.position + Vector2(radius, rect.size.y - radius), PI * .5]]
	for corner in corners:
		for step in 9: outline.append(corner[0] + Vector2.from_angle(corner[1] + step * PI * .5 / 8) * radius)
	var center = rect.get_center(); var mid = left.lerp(right, .5)
	for i in outline.size():
		var a = outline[i]; var b = outline[(i + 1) % outline.size()]
		draw_polygon(PackedVector2Array([center, a, b]), PackedColorArray([mid, left.lerp(right, (a.x - rect.position.x) / rect.size.x), left.lerp(right, (b.x - rect.position.x) / rect.size.x)]))

func draw_icon(kind: String, c: Vector2, r: float, color: Color) -> void:
	var w = maxf(2.0, r * .2)
	match kind:
		"play":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * .55, -r * .8), c + Vector2(r * .85, 0), c + Vector2(-r * .55, r * .8)]), color)
		"record":
			draw_circle(c, r * .62, Color("ff5f7e")); draw_arc(c, r * .9, 0, TAU, 40, color, w * .7, true)
		"restart":
			draw_arc(c, r * .72, -PI * .15, PI * 1.55, 40, color, w, true)
			var tip = c + Vector2.from_angle(-PI * .15) * r * .72
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-r * .05, -r * .42), tip + Vector2(r * .38, r * .08), tip + Vector2(-r * .32, r * .22)]), color)
		"home":
			var roof = PackedVector2Array([c + Vector2(-r * .95, -r * .05), c + Vector2(0, -r * .9), c + Vector2(r * .95, -r * .05)])
			draw_polyline(roof, color, w, true)
			draw_polyline(PackedVector2Array([c + Vector2(-r * .65, -r * .25), c + Vector2(-r * .65, r * .8), c + Vector2(r * .65, r * .8), c + Vector2(r * .65, -r * .25)]), color, w, true)
			var door = StyleBoxFlat.new(); door.bg_color = color; door.set_corner_radius_all(roundi(r * .1))
			draw_style_box(door, Rect2(c + Vector2(-r * .2, r * .25), Vector2(r * .4, r * .55)))
		"review":
			for i in 3:
				var y = c.y + (i - 1) * r * .6
				draw_circle(Vector2(c.x - r * .7, y), w * .7, color)
				draw_line(Vector2(c.x - r * .35, y), Vector2(c.x + r * .85, y), color, w, true)
		"editor":
			for i in 3:
				var x = c.x + (i - 1) * r * .65
				draw_line(Vector2(x, c.y - r * .85), Vector2(x, c.y + r * .85), Color(color, .6), w * .6, true)
				var knob = StyleBoxFlat.new(); knob.bg_color = color; knob.set_corner_radius_all(roundi(r * .12))
				draw_style_box(knob, Rect2(Vector2(x - r * .25, c.y + [-.45, .3, -.05][i] * r - r * .13), Vector2(r * .5, r * .26)))
