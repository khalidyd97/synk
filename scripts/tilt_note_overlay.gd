extends Control
# Tilt notes (note_variants.gd "tilt") are not on the road: each is a shape that slides in from
# the edge of the screen, in the empty space beside the highway, to a target ring. When it
# reaches the ring, tilt the phone toward that side. The ring lights while the phone is tilted
# its way, so the player can see the tilt is read.
const Variants = preload("res://scripts/note_variants.gd")
const TARGET = Vector2(.125, .52)   # the left target, as a share of the screen (the right mirrors it)
const START_X = -.06                # where a shape enters, just off the left edge
const RADIUS = .062                 # the shape's size, as a share of the screen height
const BURST_TIME = .45
const MISS_TIME = .5

var game: Node

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	var shown = game != null and game.mode in ["play", "paused"] and game.variants.tilt_in_chart
	if visible != shown: visible = shown
	if shown: queue_redraw()

# Seconds a shape takes from the edge to its ring: a little quicker than the road at slow
# speeds, never so quick it can't be read.
func approach() -> float:
	return clampf(game.note_travel_seconds()*.75, .6, 1.5)

func target(side: int) -> Vector2:
	var x = TARGET.x if side < 0 else 1.0-TARGET.x
	return Vector2(x, TARGET.y)*size

func entry_point(side: int) -> Vector2:
	var x = START_X if side < 0 else 1.0-START_X
	return Vector2(x, TARGET.y)*size

func _draw() -> void:
	var now: float = game.field.world.render_time()
	var lead = approach()
	var r = RADIUS*size.y
	var tint: Color = Variants.TINTS.tilt
	var coming = {-1: false, 1: false}
	var shapes: Array = []
	for i in range(game.first_live_index(), game.live.size()):
		var entry: Dictionary = game.live[i]
		var at = float(entry.note.time)
		if at > now+lead: break
		if entry.done or Variants.of(entry.note) != "tilt": continue
		var side = Variants.tilt_dir(entry.note)
		coming[side] = true
		shapes.append({"side": side, "p": 1.0-(at-now)/lead})
	for flash in game.variants.tilt_flashes:
		if now-float(flash.time) < maxf(BURST_TIME, MISS_TIME): coming[int(flash.side)] = true
	# Target rings, shown while a shape is on its way; lit while the phone leans that way.
	for side in [-1, 1]:
		if not coming[side]: continue
		var lit = game.variants.tilt_side == side
		var c = target(side)
		draw_circle(c, r*1.18, Color(tint, .16 if lit else .05))
		draw_arc(c, r*1.18, 0, TAU, 48, Color(tint.lerp(Color.WHITE, .5), .95 if lit else .4), maxf(2.0, r*.07), true)
		draw_chevrons(c, side, r*.42, Color(1, 1, 1, .5 if lit else .18))
	# Shapes sliding in, a little past the ring if the tilt comes late.
	for shape in shapes:
		var p: float = shape.p
		var c = entry_point(shape.side).lerp(target(shape.side), minf(p, 1.08))
		var alpha = clampf(p/.15, 0.0, 1.0)
		draw_gem(c, r, shape.side, tint, alpha)
	# A hit bursts out of the ring; a miss drops away grey.
	for flash in game.variants.tilt_flashes:
		var age = now-float(flash.time)
		var c = target(int(flash.side))
		if str(flash.grade) == "MISS":
			if age < 0.0 or age > MISS_TIME: continue
			var k = age/MISS_TIME
			draw_gem(c+Vector2(0, k*r*1.4), r*(1.0-.4*k), int(flash.side), Color(.55, .55, .6), 1.0-k)
		else:
			if age < 0.0 or age > BURST_TIME: continue
			var k = age/BURST_TIME
			var ease = 1.0-pow(1.0-k, 3.0)
			draw_circle(c, r*(1.0+.5*ease), Color(tint.lerp(Color.WHITE, .55), .6*(1.0-k)))
			draw_arc(c, r*(1.2+1.3*ease), 0, TAU, 64, Color(tint.lerp(Color.WHITE, .4), 1.0-k), maxf(2.0, r*.16*(1.0-k)), true)
			for n in 8:
				var a = n*TAU/8.0+.2
				var d = Vector2(cos(a), sin(a))
				draw_line(c+d*r*(1.1+ease), c+d*r*(1.4+1.6*ease), Color(Color.WHITE, .8*(1.0-k)), maxf(1.5, r*.06), true)

# A glowing rounded diamond with chevrons pointing the way to tilt.
func draw_gem(c: Vector2, r: float, side: int, tint: Color, alpha: float) -> void:
	for k in 4:
		draw_circle(c, r*(1.55-k*.13), Color(tint, .07*alpha))
	var body = PackedVector2Array()
	for k in 32:
		var a = k*TAU/32.0
		var d = Vector2(cos(a), sin(a))
		# A superellipse between a circle and a diamond.
		var s = pow(pow(absf(d.x), 1.4)+pow(absf(d.y), 1.4), -1.0/1.4)
		body.append(c+d*s*r)
	draw_colored_polygon(body, Color(tint.darkened(.35), alpha))
	var rim = body.duplicate(); rim.append(body[0])
	draw_polyline(rim, Color(tint.lerp(Color.WHITE, .6), alpha), maxf(2.0, r*.08), true)
	draw_circle(c+Vector2(-r*.22, -r*.28), r*.2, Color(1, 1, 1, .18*alpha))
	draw_chevrons(c, side, r*.42, Color(1, 1, 1, alpha))

func draw_chevrons(c: Vector2, side: int, s: float, color: Color) -> void:
	for k in 2:
		var x = c.x+side*(k-.5)*s*.95
		var tip = Vector2(x+side*s*.42, c.y)
		draw_polyline(PackedVector2Array([Vector2(x-side*s*.42, c.y-s*.75), tip, Vector2(x-side*s*.42, c.y+s*.75)]), color, maxf(2.0, s*.32), true)
