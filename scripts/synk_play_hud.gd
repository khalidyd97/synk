extends RefCounted
# The HUD of SYNK's own stage, drawn by ssrg_score_hud.gd: one dark glass plate at the top left with
# the pause button, the score and the life bar, and the best score at the top right.
# - The pause button's ring fills as the song plays.
# - The score is the biggest thing on the plate; it needs no caption.
# - Life is a solid bar warming from coral to cream. Life just lost stays behind for a moment as a
#   pale piece that drains away. Below a quarter the bar, the heart and the plate's rim turn red.
# Sizes are in stage units, like the rest of the stage's HUD: about 1.4 pixels each on a 900 px
# tall screen, so 16 units is the smallest text a phone should show.
const Arcade = preload("res://scripts/arcade_style.gd")
const CORAL = Color("ff7a4d")
const AMBER = Color("ffc36b")
const CREAM = Color("f4f1ea")
const DANGER = Color("ff3d52")
const PLATE = Rect2(0, 17, 366, 92)
const PAUSE_CENTER = Vector2(44, 63)   # the middle of the touch area (ssrg_screens.gd pause_icon_rect)
const PAUSE_RADIUS = 29.0
const TEXT_LEFT = 92.0
const RIGHT = 346.0
const LOW_LIFE = .25

var hud: Control
var game: Control
var screens: Control
var lost_life = -1.0      # life just lost, draining down to the life left
var digits: FontVariation # figures of one width, so the score does not shiver as it counts
var plate_box = StyleBoxFlat.new()
var bar_box = StyleBoxFlat.new()
var heart = PackedVector2Array()

func _init(owner: Control) -> void:
	hud = owner; game = owner.game
	digits = Arcade.sans(650).duplicate()
	digits.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	for i in 36:
		var t = TAU * i / 36.0
		heart.append(Vector2(16 * pow(sin(t), 3), -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t))) / 16.0)

# With adaptive colours the warm tones follow the song cover (the danger red stays).
func toned(gold: Color) -> Color:
	return game.field.world.synk_toned("stage", gold)

func life(presentation: Node, active: bool) -> float:
	return clampf(float(presentation.life) / 100.0, 0, 1) if active else clampf(float(game.score_panel.shown_energy), 0, 1)

func step(delta: float) -> void:
	var presentation = game.ssrg_presentation
	var now = life(presentation, presentation and presentation.active)
	if lost_life < now or not game.mode in ["play", "paused"]: lost_life = now
	elif game.mode == "play": lost_life = maxf(now, lost_life - delta * .35)

func draw(presentation: Node, active: bool, origin: Vector2, unit: float, alpha: float) -> void:
	var now = life(presentation, active)
	var low = now < LOW_LIFE
	var pulse = .5 + .5 * sin(float(game.field.world.animation_time) * 7.0) if low else 0.0
	draw_plate(origin, unit, alpha, pulse if low else -1.0)
	draw_pause(origin, unit, alpha)
	var value: String = game.format_score(maxi(0, roundi(game.displayed_score)))
	hud.draw_string(digits, origin + Vector2(TEXT_LEFT - 1, 66) * unit, value, HORIZONTAL_ALIGNMENT_LEFT, -1, score_px(value, unit), Color(CREAM, alpha))
	draw_life(now, origin, unit, alpha, low, pulse)
	if active: draw_best(int(presentation.best_score), origin, unit, alpha)

# The score's text size: smaller only when a very long score would leave the plate.
func score_px(value: String, unit: float) -> int:
	var px = roundi(43 * unit)
	var width = digits.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return mini(px, floori(px * (RIGHT - TEXT_LEFT) * unit / maxf(1.0, width)))

func draw_plate(origin: Vector2, unit: float, alpha: float, danger: float) -> void:
	plate_box.bg_color = Color(Arcade.INK, .62 * alpha)
	plate_box.set_corner_radius_all(roundi(28 * unit)); plate_box.corner_detail = 12
	plate_box.set_border_width_all(maxi(1, roundi(1.2 * unit)))
	plate_box.border_color = Color(CREAM, .14 * alpha) if danger < 0.0 else Color(DANGER, (.35 + .4 * danger) * alpha)
	plate_box.shadow_color = Color(0, 0, 0, .28 * alpha); plate_box.shadow_size = roundi(14 * unit)
	hud.draw_style_box(plate_box, Rect2(origin + PLATE.position * unit, PLATE.size * unit))

func draw_pause(origin: Vector2, unit: float, alpha: float) -> void:
	if not is_instance_valid(screens): screens = game.ui.find_child("SSRGPresentationScreens", true, false)
	# The button leaves while the pause card is open; the song's ring stays, so the plate keeps its shape.
	var usable = screens != null and screens.pause_icon.visible
	var pressed = usable and screens.pause_icon.get_draw_mode() == BaseButton.DRAW_PRESSED
	var c = origin + PAUSE_CENTER * unit
	var r = PAUSE_RADIUS * unit * (.93 if pressed else 1.0)
	hud.draw_circle(c, r - 4 * unit, Color(CREAM, (.26 if pressed else .12) * alpha), true, -1.0, true)
	hud.draw_arc(c, r, 0, TAU, 72, Color(CREAM, .18 * alpha), 3.4 * unit, true)
	var played = clampf(float(game.score_panel.progress), 0, 1)
	if played > .002:
		hud.draw_arc(c, r, -PI * .5, -PI * .5 + TAU * played, 72, Color(toned(AMBER), alpha), 3.4 * unit, true)
	for side in [-1.0, 1.0]:
		bar(Rect2(c + Vector2(side * 6.5 - 3.2, -10.5) * unit, Vector2(6.4, 21) * unit), Color(CREAM, alpha * (1.0 if usable else .35)), 2.4 * unit)

func draw_life(now: float, origin: Vector2, unit: float, alpha: float, low: bool, pulse: float) -> void:
	var start: Color = DANGER if low else toned(CORAL)
	var end: Color = DANGER.lerp(CREAM, .3 * pulse) if low else toned(AMBER).lerp(CREAM, .35)
	var middle = 87.0
	# The heart.
	var at = Transform2D(0.0, Vector2.ONE * (8.6 + 1.2 * pulse) * unit, 0.0, origin + Vector2(TEXT_LEFT + 9, middle - 1.6) * unit)
	var shape = at * heart
	var red = Color(start, alpha)
	hud.draw_colored_polygon(shape, red)
	shape.append(shape[0]); hud.draw_polyline(shape, red, maxf(1.0, .8 * unit), true)
	# The bar: a track, the life just lost, the life left.
	var track = Rect2(origin + Vector2(TEXT_LEFT + 26, middle - 5.5) * unit, Vector2(RIGHT - 58 - TEXT_LEFT - 26, 11) * unit)
	var round_ends = track.size.y * .5
	bar(track, Color(CREAM, .16 * alpha), round_ends)
	var lost = maxf(now, lost_life)
	if lost > now + .002: bar(part(track, lost), Color(CREAM, .5 * alpha), round_ends)
	if now > .002: gradient_bar(part(track, now), Color(start, alpha), Color(end, alpha))
	hud.draw_string(digits, origin + Vector2(RIGHT - 50, middle + 6) * unit, "%d%%" % roundi(now * 100), HORIZONTAL_ALIGNMENT_RIGHT, 50 * unit, roundi(17 * unit), Color(DANGER.lerp(CREAM, .35) if low else CREAM, alpha))

func draw_best(best: int, origin: Vector2, unit: float, alpha: float) -> void:
	var edge = hud.size.x - origin.x - 120 * unit
	# The combo (ssrg_judgement.gd) hangs under the best score, right-aligned to it.
	hud.best_anchor = hud.get_global_transform_with_canvas() * Vector2(edge, 47 * unit); hud.best_unit = unit
	if best <= 0: return   # nothing to beat yet
	var beaten = game.displayed_score > best
	var text: String = game.format_score(roundi(game.displayed_score) if beaten else best)
	var px = roundi(23 * unit); var word_px = roundi(17 * unit)
	var word = "New best" if beaten else "Best"
	var width = digits.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var word_width = digits.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, word_px).x
	var places = [[Vector2(edge - width, 47 * unit), text, px, Arcade.GOLD if beaten else CREAM],
		[Vector2(edge - width - word_width - 9 * unit, 47 * unit), word, word_px, Arcade.GOLD if beaten else Arcade.SUBTLE]]
	for item in places:
		hud.draw_string_outline(digits, item[0], item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, item[2], roundi(5 * unit), Color(0, 0, 0, .28 * alpha))
		hud.draw_string(digits, item[0], item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, item[2], Color(item[3], alpha))

# The part of a bar that is filled; never shorter than its round ends.
func part(track: Rect2, amount: float) -> Rect2:
	return Rect2(track.position, Vector2(maxf(track.size.y, track.size.x * amount), track.size.y))

func bar(area: Rect2, tint: Color, radius: float) -> void:
	bar_box.bg_color = tint; bar_box.set_corner_radius_all(roundi(radius))
	hud.draw_style_box(bar_box, area)

func gradient_bar(area: Rect2, from: Color, to: Color) -> void:
	var r = area.size.y * .5
	var points = PackedVector2Array(); var tints = PackedColorArray()
	for i in 13: points.append(Vector2(area.end.x - r, area.position.y + r) + Vector2.from_angle(-PI * .5 + PI * i / 12.0) * r)
	for i in 13: points.append(Vector2(area.position.x + r, area.position.y + r) + Vector2.from_angle(PI * .5 + PI * i / 12.0) * r)
	for p in points: tints.append(from.lerp(to, clampf((p.x - area.position.x) / maxf(1.0, area.size.x), 0, 1)))
	hud.draw_polygon(points, tints)
	points.append(points[0]); tints.append(tints[0])
	hud.draw_polyline_colors(points, tints, 1.0, true)
