extends RefCounted
# How the chart editor draws each note type: its own colour and its own shape, the same on the grid, in the
# magnifier and on the tool buttons.
#   tap    a rounded cyan bar
#   hold   a violet bar over a straight body, closed by a bar at its end
#   slide  a green bar over a bending ribbon with a dot at every connector
#   flick  a pink bar with an arrow head above it
const COLORS = {"tap": Color("52dfff"), "hold": Color("b58aff"), "slide": Color("5fe3a1"), "flick": Color("ff6ddd")}
const INK = Color("101114")

# A rounded bar. Its corners come from one small picture per radius, stretched as a nine-patch: a rounded
# StyleBox is rebuilt on every draw, which cost most of the grid's time in a busy chart.
static var corners: Dictionary = {}
static func bar(canvas: CanvasItem, rect: Rect2, color: Color, radius: float) -> void:
	var r = mini(roundi(radius), floori(minf(rect.size.x, rect.size.y) * .5))
	if r < 1: canvas.draw_rect(rect, color); return
	if not corners.has(r): corners[r] = rounded(r)
	var picture: ImageTexture = corners[r]
	RenderingServer.canvas_item_add_nine_patch(canvas.get_canvas_item(), rect, Rect2(Vector2.ZERO, picture.get_size()), picture.get_rid(), Vector2(r, r), Vector2(r, r), RenderingServer.NINE_PATCH_STRETCH, RenderingServer.NINE_PATCH_STRETCH, true, color)
static func rounded(r: int) -> ImageTexture:
	var side = r * 2 + 2; var image = Image.create(side, side, false, Image.FORMAT_RGBA8)
	for y in side:
		for x in side:
			var away = Vector2(maxf(0, absf(x + .5 - side * .5) - 1), maxf(0, absf(y + .5 - side * .5) - 1)).length()
			image.set_pixel(x, y, Color(1, 1, 1, clampf(r - away + .5, 0, 1)))
	return ImageTexture.create_from_image(image)

static func color_of(note: Dictionary) -> Color: return COLORS.get(str(note.get("kind", "tap")), COLORS.tap)

static func arrow(canvas: CanvasItem, at: Vector2, w: float, color: Color, thick: float) -> void:
	canvas.draw_polyline(PackedVector2Array([at + Vector2(-w, w * .7), at, at + Vector2(w, w * .7)]), color, thick, true)

# The head: `size` is the bar. flash (0..1) lights it up as the playhead crosses it.
static func head(canvas: CanvasItem, kind: String, at: Vector2, size: Vector2, color: Color, flash: float = 0.0) -> void:
	if flash > 0.0:
		var grown = size + Vector2(26, 26) * flash
		bar(canvas, Rect2(at - grown * .5, grown), Color(color, snappedf(.45 * flash, .05)), grown.y * .5)
	var shown = color.lerp(Color.WHITE, snappedf(.75 * flash, .05))
	var rect = Rect2(at - size * .5, size)
	match kind:
		"hold":
			bar(canvas, rect, shown, size.y * .22)
			canvas.draw_rect(Rect2(at - Vector2(size.x * .22, size.y * .1), Vector2(size.x * .44, size.y * .2)), Color(INK, .75))
		"slide":
			bar(canvas, rect, shown, size.y * .22)
			var d = size.y * .3
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-d, 0), at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d)]), Color(INK, .75))
		"flick":
			bar(canvas, rect, shown, size.y * .5)
			arrow(canvas, at - Vector2(0, size.y * .5 + size.y * .62), size.y * .5, shown, maxf(2.0, size.y * .2))
		_: bar(canvas, rect, shown, size.y * .5)

# A tool button's picture of a type.
static func icon(canvas: CanvasItem, kind: String, c: Vector2, s: float, color: Color) -> void:
	var w = maxf(2.0, s * .09); var r = s * .5
	match kind:
		"tap": head(canvas, "tap", c, Vector2(s, s * .32), color)
		"flick": head(canvas, "flick", c + Vector2(0, s * .22), Vector2(s, s * .32), color)
		"hold":
			canvas.draw_rect(Rect2(c + Vector2(-s * .26, -s * .3), Vector2(s * .52, s * .7)), Color(color, .4))
			head(canvas, "hold", c + Vector2(0, -s * .32), Vector2(s, s * .3), color)
			canvas.draw_rect(Rect2(c + Vector2(-s * .34, s * .34), Vector2(s * .68, s * .12)), color)
		"slide":
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-s * .28, -s * .3), c + Vector2(-s * .2, 0), c + Vector2(s * .2, s * .12), c + Vector2(s * .3, s * .42)]), color, w * 1.5, true)
			head(canvas, "slide", c + Vector2(-s * .22, -s * .32), Vector2(s * .62, s * .28), color)
			canvas.draw_circle(c + Vector2(s * .3, s * .4), s * .1, color)
		"select": canvas.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * .5, -r * .8), c + Vector2(r * .65, r * .15), c + Vector2(r * .08, r * .25), c + Vector2(-r * .2, r * .8)]), color)
		"box":
			var rect = Rect2(c - Vector2(r, r) * .8, Vector2(r, r) * 1.6)
			for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
				var inward = (c - corner).sign()
				canvas.draw_line(corner, corner + Vector2(inward.x * r * .5, 0), color, w, true); canvas.draw_line(corner, corner + Vector2(0, inward.y * r * .5), color, w, true)
			canvas.draw_circle(c, r * .22, color)
		"range":
			canvas.draw_rect(Rect2(c - Vector2(r * .9, r * .4), Vector2(r * 1.8, r * .8)), Color(color, .35))
			for y in [-r * .45, r * .45]: canvas.draw_line(c + Vector2(-r * .9, y), c + Vector2(r * .9, y), color, w, true)
		"left", "right", "up", "down":
			var way: Vector2 = {"left": Vector2.LEFT, "right": Vector2.RIGHT, "up": Vector2.UP, "down": Vector2.DOWN}[kind]
			var across = way.orthogonal()
			canvas.draw_line(c - way * r * .7, c + way * r * .6, color, w, true)
			canvas.draw_polyline(PackedVector2Array([c + way * r * .1 + across * r * .55, c + way * r * .7, c + way * r * .1 - across * r * .55]), color, w, true)
		"copy", "duplicate":
			box_line(canvas, Rect2(c + Vector2(-r * .75, -r * .75), Vector2(r, r)), color, w)
			bar(canvas, Rect2(c + Vector2(-r * .25, -r * .25), Vector2(r, r)), color, r * .15)
			if kind == "duplicate":
				var m = c + Vector2(r * .25, r * .25)
				canvas.draw_line(m - Vector2(r * .28, 0), m + Vector2(r * .28, 0), INK, w, true); canvas.draw_line(m - Vector2(0, r * .28), m + Vector2(0, r * .28), INK, w, true)
		"mirror":
			canvas.draw_line(c - Vector2(0, r * .85), c + Vector2(0, r * .85), Color(color, .6), w * .8, true)
			canvas.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * .2, -r * .55), c + Vector2(-r * .2, r * .55), c + Vector2(-r * .9, r * .55)]), color)
			canvas.draw_polyline(PackedVector2Array([c + Vector2(r * .2, -r * .55), c + Vector2(r * .2, r * .55), c + Vector2(r * .9, r * .55), c + Vector2(r * .2, -r * .55)]), color, w * .8, true)
		"delete":
			canvas.draw_line(c + Vector2(-r * .75, -r * .5), c + Vector2(r * .75, -r * .5), color, w, true)
			canvas.draw_line(c + Vector2(-r * .25, -r * .78), c + Vector2(r * .25, -r * .78), color, w, true)
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-r * .55, -r * .5), c + Vector2(-r * .42, r * .8), c + Vector2(r * .42, r * .8), c + Vector2(r * .55, -r * .5)]), color, w, true)
		"details":
			for i in 3:
				var y = c.y + (i - 1) * r * .6
				canvas.draw_line(Vector2(c.x - r * .8, y), Vector2(c.x + r * .8, y), Color(color, .6), w * .8, true)
				canvas.draw_circle(Vector2(c.x + [-.35, .4, -.05][i] * r, y), w * 1.5, color)
		"undo", "redo":
			var flip = 1.0 if kind == "undo" else -1.0
			var line = PackedVector2Array()
			for i in 15:
				var a = -PI * .5 + PI * i / 14.0
				line.append(c + Vector2((r * .15 + cos(a) * r * .5) * flip, r * .15 + sin(a) * r * .5))
			line.insert(0, c + Vector2(-r * .65 * flip, -r * .35)); line.append(c + Vector2(-r * .3 * flip, r * .65))
			canvas.draw_polyline(line, color, w, true)
			canvas.draw_polyline(PackedVector2Array([c + Vector2(-r * .25 * flip, -r * .78), c + Vector2(-r * .7 * flip, -r * .35), c + Vector2(-r * .25 * flip, r * .08)]), color, w, true)
		"paste":
			box_line(canvas, Rect2(c + Vector2(-r * .6, -r * .65), Vector2(r * 1.2, r * 1.45)), color, w)
			bar(canvas, Rect2(c + Vector2(-r * .3, -r * .85), Vector2(r * .6, r * .4)), color, r * .1)
			for y in [0.0, r * .35]: canvas.draw_line(c + Vector2(-r * .3, y), c + Vector2(r * .3, y), color, w * .8, true)
		"more":
			for i in 3: canvas.draw_circle(c + Vector2((i - 1) * r * .6, 0), w * 1.25, color)
		"loop":
			canvas.draw_arc(c, r * .62, -PI * .35, PI * .75, 24, color, w, true); canvas.draw_arc(c, r * .62, PI * .65, PI * 1.75, 24, color, w, true)
			arrow(canvas, c + Vector2(r * .62, -r * .12), r * .28, color, w)
		_: preload("res://scripts/ui_icons.gd").draw(canvas, kind, c, s, color)

static func box_line(canvas: CanvasItem, rect: Rect2, color: Color, w: float) -> void:
	canvas.draw_rect(rect, color, false, w)
