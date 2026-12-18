class_name SynkCoverPalette

# Turns cover art into the three gameplay colors (tap, sustained, flick) plus a dark stage tone.
# Note kinds stay readable: distinct hues where the cover has them, else shades of its one colour.
const DEFAULT = [Color("38baff"), Color("a36aff"), Color("ffd447")]
const HUE_BINS = 24
const MIN_SEPARATION = 50.0/360.0

static func hue_distance(a: float, b: float) -> float:
	var d = absf(a-b)
	return minf(d,1.0-d)

static func neon(hue: float, saturation: float) -> Color:
	# Bright, saturated enough to glow on the dark highway without washing out to white.
	return Color.from_hsv(fposmod(hue,1.0),clampf(saturation,.58,.85),1.0)

# Shades of one hue, told apart by depth and lightness rather than by hue: a vivid tap, a deep rich
# sustained beam (nudged a little along the wheel so it reads as its own colour) and a pale flick.
static func vivid(hue: float, saturation: float) -> Color: return neon(hue, saturation)
static func deep(hue: float, saturation: float) -> Color:
	# Toward the nearer of the hue's darker neighbours: reds to crimson, yellows to amber, blues to indigo.
	var drift = .03 if fposmod(hue, 1.0) > .5 else -.02
	return Color.from_hsv(fposmod(hue + drift, 1.0), clampf(saturation + .2, .82, .97), .86)
static func pale(hue: float) -> Color:
	return Color.from_hsv(fposmod(hue, 1.0), .3, 1.0)

# Returns {"notes": [tap, sustained, flick], "stage": Color, "from_cover": bool, "hues": int}.
# How many real colours the cover has decides the palette, instead of inventing hues to fill it:
#   3 or more distinct colours -> the three strongest, one per note kind;
#   2 colours -> both, and a pale shade of the main one for flicks;
#   1 colour (single-colour covers, a vivid logo on grey, a faint sepia or muted tint) -> shades of it;
#   no colour at all (grayscale) -> the house palette.
# "hues" is how many of the cover's own colours were used (shades: 1).
static func from_image(source: Image) -> Dictionary:
	if source == null or source.is_empty(): return fallback()
	var image = source.duplicate() as Image
	if image.is_compressed() and image.decompress() != OK: return fallback()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(32,32,Image.INTERPOLATE_BILINEAR)
	var weights: Array = []; weights.resize(HUE_BINS); weights.fill(0.0)
	var hue_x: Array = []; hue_x.resize(HUE_BINS); hue_x.fill(0.0)
	var hue_y: Array = []; hue_y.resize(HUE_BINS); hue_y.fill(0.0)
	var saturation_sum: Array = []; saturation_sum.resize(HUE_BINS); saturation_sum.fill(0.0)
	var total = 0.0
	# Faint tints (sepia, washed-out covers) count too, but only when nothing vivid is there.
	var tint_weights: Array = []; tint_weights.resize(HUE_BINS); tint_weights.fill(0.0)
	var tint_x: Array = []; tint_x.resize(HUE_BINS); tint_x.fill(0.0)
	var tint_y: Array = []; tint_y.resize(HUE_BINS); tint_y.fill(0.0)
	var tint_total = 0.0
	for y in image.get_height():
		for x in image.get_width():
			var c = image.get_pixel(x,y)
			if c.a < .5 or c.v < .18: continue
			var bin = mini(int(c.h*HUE_BINS),HUE_BINS-1)
			if c.s < .2:
				if c.s >= .07:
					var tw = c.s*c.v
					tint_weights[bin] += tw; tint_x[bin] += cos(c.h*TAU)*tw; tint_y[bin] += sin(c.h*TAU)*tw; tint_total += tw
				continue
			# Vivid pixels define the mood far more than muddy ones.
			var w = c.s*c.s*c.v
			weights[bin] += w; saturation_sum[bin] += c.s*w
			hue_x[bin] += cos(c.h*TAU)*w; hue_y[bin] += sin(c.h*TAU)*w
			total += w
	# Nothing vivid: a faint but even tint across the cover still gives its one colour, in shades.
	if total < 1.0:
		if tint_total < 40.0: return fallback()
		var top = 0
		for bin in HUE_BINS: if tint_weights[bin] > tint_weights[top]: top = bin
		if tint_weights[top] < tint_total*.45: return fallback()   # no one tint dominates: it is grey
		return shades(fposmod(atan2(tint_y[top],tint_x[top])/TAU,1.0), .6)
	var ranked: Array = []
	for bin in HUE_BINS:
		# Neighboring bins share their weight so a hue split across a boundary still wins.
		var score = weights[bin] + .5*(weights[(bin+1)%HUE_BINS] + weights[(bin+HUE_BINS-1)%HUE_BINS])
		if weights[bin] <= 0: continue
		ranked.append({"hue":fposmod(atan2(hue_y[bin],hue_x[bin])/TAU,1.0),"score":score,"saturation":saturation_sum[bin]/weights[bin],"weight":weights[bin]})
	ranked.sort_custom(func(a,b): return a.score > b.score)
	# A colour counts as the cover's own when it is a real part of it: a few vivid pixels (a logo on a
	# grey cover) is enough for the first. The others must hold a fair share of the colour there is and
	# at least a quarter of the main colour's family (its shades within MIN_SEPARATION together), so a
	# small accent (a green leaf on a red cover, gold lettering on blue) does not count as a colour.
	var family = func(hue: float) -> float:
		var sum = 0.0
		for entry in ranked: if hue_distance(entry.hue, hue) < MIN_SEPARATION: sum += entry.weight
		return sum
	var main_family: float = family.call(ranked[0].hue)
	var picked: Array = [ranked[0]]
	for candidate in ranked:
		if picked.size() >= 3: break
		if candidate.weight < maxf(total*.06, 1.2): continue
		if family.call(candidate.hue) < main_family*.25: continue
		var apart = true
		for chosen in picked:
			if hue_distance(candidate.hue,chosen.hue) < MIN_SEPARATION: apart = false
		if apart: picked.append(candidate)
	var saturation = picked[0].saturation
	var main_hue: float = picked[0].hue
	if picked.size() == 1: return shades(main_hue, saturation)
	var colors: Array
	if picked.size() == 2: colors = [neon(main_hue,saturation),neon(picked[1].hue,picked[1].saturation),pale(main_hue)]
	else: colors = [neon(main_hue,saturation),neon(picked[1].hue,saturation),neon(picked[2].hue,saturation+.1)]
	return {"notes":colors,"stage":stage_for(main_hue,saturation),"from_cover":true,"hues":picked.size()}

static func shades(hue: float, saturation: float) -> Dictionary:
	return {"notes":[vivid(hue,saturation),deep(hue,saturation),pale(hue)],"stage":stage_for(hue,saturation),"from_cover":true,"hues":1}

static func stage_for(hue: float, saturation: float) -> Color:
	return Color.from_hsv(hue,clampf(saturation,.5,.8),.17)

static func fallback() -> Dictionary:
	return {"notes":DEFAULT.duplicate(),"stage":Color("0b1030"),"from_cover":false,"hues":0}
