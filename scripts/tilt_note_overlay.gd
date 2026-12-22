extends Control
# Tilt notes (note_variants.gd "tilt") are not on the road. Beside the highway, on each side of
# the screen, is a triangular area: its top runs along the top of the screen, its outer edge
# down the side, and its long edge runs parallel to the road's rail. A tilt note is a triangle
# of that shape that comes out of the back of the area, straight toward the player, growing
# with perspective. The moment it fills the area exactly is the note's time: tilt the phone
# toward that side then for the top judgement. The area's outline lights while the phone is
# tilted its way, so the player can see the tilt is read. It is drawn under the HUD.
const Variants = preload("res://scripts/note_variants.gd")
const AREA_TOP = .045      # the area's top edge, as a share of the screen height
const AREA_MARGIN = .022   # gap kept from the screen edge, and at least from the road, as a share of the width
const AREA_MAX_REACH = .44 # how far in the top edge may run, as a share of the screen width
const ROAD_EDGE_LANES = 2.75  # the road's outer rail, in lanes beyond the outermost lane's centre
const FAR = 9.0            # how far back a triangle starts, in area distances (it starts 1/10 size)
const BURST_TIME = .45
const MISS_TIME = .5

var game: Node

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	var shown = game != null and game.mode in ["play", "paused"] and game.variants.tilt_in_chart
	if visible != shown: visible = shown
	if shown: queue_redraw()

# Seconds a triangle takes from the back to filling its area: a little quicker than the road
# at slow speeds, never so quick it can't be read.
func approach() -> float:
	return clampf(game.note_travel_seconds()*.75, .6, 1.5)

# The road's left rail on screen: its point on the judgement line, and how far x moves per
# pixel of height (negative: the rail leans in toward the top).
func rail() -> Dictionary:
	var world = game.field.world
	var view = Vector2(game.field.viewport.size)
	var edge = world.note_x(0.0)-ROAD_EDGE_LANES*world.SSRG_STEP
	var points: Array = []
	for z in [0.0, -world.TRACK_LENGTH*.35]:
		var q = world.ssrg_approach(z)
		points.append(world.camera.unproject_position(Vector3(edge*world.width_at(q), 0.0, world.ssrg_warped_z(z)))/view*size)
	var a: Vector2 = points[0]
	var b: Vector2 = points[1]
	return {"at": a, "slope": (b.x-a.x)/(b.y-a.y) if absf(b.y-a.y) >= 1.0 else -1.0}

# A side's area as three corners: top outer, top inner, bottom outer. The bottom corner sits at
# the judgement line's height (higher on screens where the road reaches the edge before that),
# and the long edge from it runs parallel to the rail, whatever the screen's shape.
func area(side: int) -> PackedVector2Array:
	var margin = AREA_MARGIN*size.x
	var safe: Rect2 = game.safe_area_rect
	var inset = maxf(0.0, safe.position.x) if safe.size.x > 0.0 else 0.0
	var left = maxf(margin, inset+margin*.5)
	var top = AREA_TOP*size.y
	var line = rail()
	var slope: float = minf(line.slope, -.05)
	var bottom: float = line.at.y
	# Keep the bottom corner a margin clear of the rail.
	if line.at.x-left < margin: bottom = line.at.y+(left+margin-line.at.x)/slope
	bottom = maxf(bottom, top+size.y*.2)
	var reach = minf(left+slope*(top-bottom), AREA_MAX_REACH*size.x)
	var corners = PackedVector2Array([Vector2(left, top), Vector2(reach, top), Vector2(left, bottom)])
	if side > 0:
		for i in corners.size(): corners[i].x = size.x-corners[i].x
	return corners

static func centre(shape: PackedVector2Array) -> Vector2:
	return (shape[0]+shape[1]+shape[2])/3.0

# Perspective: a triangle's size at progress p (0 at the back, 1 filling the area). It grows
# slowly at first and quickly at the end, like the notes on the road.
static func depth_scale(p: float) -> float:
	return 1.0/(1.0+(1.0-p)*FAR)

static func scaled(shape: PackedVector2Array, s: float) -> PackedVector2Array:
	var c = centre(shape)
	var out = PackedVector2Array()
	for point in shape: out.append(c+(point-c)*s)
	return out

func outline(shape: PackedVector2Array, color: Color, width: float) -> void:
	var closed = shape.duplicate(); closed.append(shape[0]); closed.append(shape[1])
	draw_polyline(closed, color, width, true)

func _draw() -> void:
	var now: float = game.field.world.render_time()
	var lead = approach()
	var tint: Color = Variants.TINTS.tilt
	var bright = tint.lerp(Color.WHITE, .55)
	var line = maxf(2.0, size.y*.004)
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
	# The areas, shown while a triangle is on its way: an outline, with faint lines running back
	# from its corners so the triangle reads as coming from behind it.
	for side in [-1, 1]:
		if not coming[side]: continue
		var lit = game.variants.tilt_side == side
		var frame = area(side)
		var back = scaled(frame, depth_scale(0.0))
		draw_colored_polygon(frame, Color(tint, .1 if lit else .03))
		for corner in 3:
			draw_line(frame[corner], back[corner], Color(bright, .3 if lit else .13), maxf(1.0, line*.5), true)
		outline(back, Color(bright, .2), maxf(1.0, line*.5))
		outline(frame, Color(bright, 1.0 if lit else .45), line*(1.5 if lit else 1.0))
	# Triangles coming from the back, farthest first so nearer ones draw on top. A late tilt
	# lets one come a little past the outline, toward the player, as it fades.
	shapes.sort_custom(func(a, b): return a.p < b.p)
	for shape in shapes:
		var p: float = shape.p
		var alpha = clampf(p/.2, 0.0, 1.0)*(1.0 if p <= 1.0 else clampf(1.0-(p-1.0)/.12, 0.0, 1.0))
		draw_note(scaled(area(shape.side), depth_scale(minf(p, 1.08))), shape.side, tint, alpha, line)
	# A hit flashes the whole area and throws its outline outward; a miss greys it out.
	for flash in game.variants.tilt_flashes:
		var age = now-float(flash.time)
		var frame = area(int(flash.side))
		if str(flash.grade) == "MISS":
			if age < 0.0 or age > MISS_TIME: continue
			var k = age/MISS_TIME
			draw_colored_polygon(frame, Color(.5, .5, .56, .25*(1.0-k)))
			outline(frame, Color(.7, .7, .76, 1.0-k), line)
		else:
			if age < 0.0 or age > BURST_TIME: continue
			var k = age/BURST_TIME
			var ease = 1.0-pow(1.0-k, 3.0)
			draw_colored_polygon(frame, Color(bright, .55*(1.0-k)))
			for ring in 2:
				outline(scaled(frame, 1.0+(.07+.07*ring)*ease), Color(Color.WHITE if ring == 0 else bright, (1.0-k)*(1.0 if ring == 0 else .6)), line*1.6*(1.0-k)+1.0)

# The note: a triangle of tinted glass with a bright edge and chevrons pointing the way to tilt.
func draw_note(shape: PackedVector2Array, side: int, tint: Color, alpha: float, line: float) -> void:
	draw_colored_polygon(shape, Color(tint.darkened(.3), .4*alpha))
	outline(shape, Color(tint, .25*alpha), maxf(3.0, line*3.0))
	outline(shape, Color(tint.lerp(Color.WHITE, .7), alpha), maxf(1.5, line*1.3))
	var reach = absf(shape[1].x-shape[0].x)
	var drop = absf(shape[2].y-shape[0].y)
	draw_chevrons(centre(shape), side, minf(reach, drop)*.11, Color(1, 1, 1, alpha))

func draw_chevrons(c: Vector2, side: int, s: float, color: Color) -> void:
	if s < 2.0: return
	for k in 2:
		var x = c.x+side*(k-.5)*s*.95
		var tip = Vector2(x+side*s*.42, c.y)
		draw_polyline(PackedVector2Array([Vector2(x-side*s*.42, c.y-s*.75), tip, Vector2(x-side*s*.42, c.y+s*.75)]), color, maxf(1.5, s*.3), true)
