extends SceneTree
# SynkCoverPalette.from_image on made-up covers: how many colours a cover really has decides the
# palette (cover_palette.gd). Single-colour covers give shades of their colour, not invented hues.
var failures = 0
func _initialize() -> void:
	var blue = Color.from_hsv(.62, .85, .75)
	var red = Color.from_hsv(.0, .85, .85)
	var green = Color.from_hsv(.33, .8, .8)
	var gold = Color.from_hsv(.12, .7, .95)

	var solid = make(func(_x, _y): return blue)
	var p = SynkCoverPalette.from_image(solid)
	expect(p.from_cover and p.hues == 1, "solid blue cover: one colour", p)
	expect_shades(p, .62, "solid blue cover")

	# A blue cover with a little gold lettering: still one colour.
	var lettered = make(func(x, y): return gold if y == 16 and x > 6 and x < 22 else blue)
	p = SynkCoverPalette.from_image(lettered)
	expect(p.hues == 1, "blue cover with small gold text: one colour", p)
	expect_shades(p, .62, "blue cover with small gold text")

	# A red cover with a small green accent (about 1 part in 7 of its colour): still one colour.
	var accent = make(func(x, y): return green if x < 5 else red)
	p = SynkCoverPalette.from_image(accent)
	expect(p.hues == 1, "red cover with a small green accent: one colour", p)

	# A green cover with a large blue area: two colours.
	var sky = make(func(x, y): return Color.from_hsv(.6, .85, .85) if x < 11 else green)
	p = SynkCoverPalette.from_image(sky)
	expect(p.hues == 2, "green cover with a large blue area: two colours", p)

	var halves = make(func(x, _y): return red if x < 16 else blue)
	p = SynkCoverPalette.from_image(halves)
	expect(p.hues == 2, "red and blue cover: two colours", p)
	expect(hue_near(p.notes[2].h, p.notes[0].h, .02) and p.notes[2].s < .4, "two colours: flick is a pale shade of the main colour", p)

	var bands = make(func(x, _y): return red if x < 11 else (green if x < 22 else blue))
	p = SynkCoverPalette.from_image(bands)
	expect(p.hues == 3, "red, green and blue cover: three colours", p)

	var grey = make(func(x, y): return Color(.2 + .02 * (x % 5), .2 + .02 * (x % 5), .2 + .02 * (x % 5)))
	p = SynkCoverPalette.from_image(grey)
	expect(not p.from_cover, "grey cover: house palette", p)

	# A grey cover with a small vivid red logo: shades of the logo's red.
	var logo = make(func(x, y): return red if x >= 14 and x < 18 and y >= 14 and y < 18 else Color(.5, .5, .5))
	p = SynkCoverPalette.from_image(logo)
	expect(p.from_cover and p.hues == 1, "grey cover with a red logo: one colour", p)
	expect_shades(p, 0.0, "grey cover with a red logo")

	# Sepia: a faint warm tint everywhere, nothing vivid.
	var sepia = make(func(x, y): return Color.from_hsv(.08, .14, .35 + .4 * float(x) / 32.0))
	p = SynkCoverPalette.from_image(sepia)
	expect(p.from_cover and p.hues == 1, "sepia cover: its one tint", p)
	expect_shades(p, .08, "sepia cover")

	# Faint tints that cancel out (no one tint dominates): grey.
	var mixed = make(func(x, y): return Color.from_hsv(float((x * 7 + y * 3) % 24) / 24.0, .12, .5))
	p = SynkCoverPalette.from_image(mixed)
	expect(not p.from_cover, "cover of mixed faint tints: house palette", p)

	print("cover palette case failures: ", failures)
	quit(failures)

func make(pixel: Callable) -> Image:
	var image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32: image.set_pixel(x, y, pixel.call(x, y))
	return image

func hue_near(a: float, b: float, within: float) -> bool:
	var d = absf(a - b); return minf(d, 1.0 - d) <= within

func expect_shades(p: Dictionary, hue: float, name: String) -> void:
	for i in 3: expect(hue_near(p.notes[i].h, hue, .05), "%s: colour %d is a shade of its hue" % [name, i], p)
	var tap: Color = p.notes[0]; var hold: Color = p.notes[1]; var flick: Color = p.notes[2]
	# Readable apart: the flick clearly paler, the hold clearly deeper than the tap.
	expect(flick.s < tap.s - .2, "%s: flick paler than tap" % name, p)
	expect(hold.v < tap.v - .08 and hold.s >= tap.s, "%s: hold deeper than tap" % name, p)

func expect(ok: bool, what: String, p: Dictionary) -> void:
	if ok: return
	failures += 1
	push_error("FAIL %s  (hues=%s notes=%s)" % [what, p.get("hues"), p.notes])
