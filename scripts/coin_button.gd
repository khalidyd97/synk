extends Button
# A soft pill that can show an amount of SYNK coins: "Shop (coin) 1,000", a pack's price, or just the balance.
const Soft = preload("res://scripts/soft_button.gd")
const Arcade = preload("res://scripts/arcade_style.gd")
const UiMotion = preload("res://scripts/ui_motion.gd")
var caption = "": set = set_caption
const ENDLESS = 1 << 40                 # an amount shown as "∞"
var amount = -1: set = set_amount       # -1: no coins shown
var tail = ""                           # after the amount: "Need (coin) 500 more"
var role = "surface": set = set_role
var font_size = 30
var plain = false   # the balance: not something to press
var press = 0.0
var hover = 0.0

func _init() -> void:
	focus_mode = Control.FOCUS_NONE; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]: add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button_down.connect(func(): press = 1.0; queue_redraw())

func set_caption(value: String) -> void: caption = value; queue_redraw()
func set_amount(value: int) -> void: amount = value; queue_redraw()
func set_role(value: String) -> void: role = value; queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	var to_press = 1.0 if is_pressed() and not disabled else 0.0
	var to_hover = 1.0 if not disabled and not plain and UiMotion.hovered(self) else 0.0
	if is_equal_approx(press, to_press) and is_equal_approx(hover, to_hover): return
	press = move_toward(press, to_press, delta * 6.0); hover = move_toward(hover, to_hover, delta * 6.0); queue_redraw()

static func grouped(value: int) -> String:
	if value == ENDLESS: return "∞"
	var text = str(absi(value)); var at = text.length() - 3
	while at > 0: text = text.insert(at, ","); at -= 3
	return ("-" if value < 0 else "") + text

# A gold coin with SYNK's bars on it.
static func draw_coin(canvas: CanvasItem, centre: Vector2, radius: float, faded: bool = false) -> void:
	var see = .45 if faded else 1.0
	canvas.draw_circle(centre, radius, Color(Color("b9791f"), see), true, -1, true)
	canvas.draw_circle(centre - Vector2(0, radius * .07), radius * .93, Color(Color("ffd36a"), see), true, -1, true)
	canvas.draw_arc(centre - Vector2(0, radius * .07), radius * .72, 0, TAU, 32, Color(Color("b9791f"), .7 * see), maxf(1.2, radius * .09), true)
	for i in 3:
		var tall = radius * [.42, .78, .55][i]; var x = centre.x + (i - 1) * radius * .32
		canvas.draw_line(Vector2(x, centre.y - radius * .07 - tall * .5), Vector2(x, centre.y - radius * .07 + tall * .5), Color(Color("7a4a10"), see), radius * .17)

func _draw() -> void:
	if not plain: Soft.draw_plate(self, size, role, hover, press, 0.0, disabled)
	var font = Arcade.sans(650); var ink = Soft.text_color(role, 0.0, disabled, self)
	var figures = (grouped(amount) + (" " + tail if tail != "" else "")) if amount >= 0 else ""
	var fitted = font_size; var parts = Vector2.ZERO; var coin = 0.0; var gap = 0.0; var wide = 0.0
	while true:
		coin = fitted * .50 if amount >= 0 else 0.0
		gap = fitted * .42
		parts = Vector2(font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x if caption != "" else 0.0, font.get_string_size(figures, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x if figures != "" else 0.0)
		wide = parts.x + (gap * 1.5 if caption != "" and amount >= 0 else 0.0) + (coin * 2.0 + gap + parts.y if amount >= 0 else 0.0)
		if fitted <= 22 or wide <= size.x - fitted * 1.2: break
		fitted -= 1
	var middle = size.y * .5 - 1.0 + 2.0 * press; var base = middle + (font.get_ascent(fitted) - font.get_descent(fitted)) * .5
	var x = (size.x - wide) * .5 if not plain else size.x - wide
	if caption != "": draw_string(font, Vector2(x, base), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted, ink); x += parts.x + gap * 1.5
	if amount >= 0:
		draw_coin(self, Vector2(x + coin, middle), coin, disabled)
		draw_string(font, Vector2(x + coin * 2.0 + gap, base), figures, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted, ink)
