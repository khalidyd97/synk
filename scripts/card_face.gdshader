shader_type canvas_item;
// One SYNK card: a record sleeve on coloured stock. The square picture is drawn here (ten kinds) or is a
// song's cover. Gold and Platinum are foil; `sheen` (0..1) moves the light across. The back carries SYNK's S, the same
// either way up, with its lanes running on outwards like the grooves of a record.
uniform int kind = 0;
uniform vec3 ground : source_color = vec3(.2);
uniform vec3 shade : source_color = vec3(.1);
uniform vec3 light : source_color = vec3(.9);
uniform int grade = 0;
uniform bool back = false;
uniform bool locked = false;
uniform bool use_cover = false;
uniform sampler2D cover : source_color, filter_linear_mipmap;
uniform float sheen = .35;
uniform vec2 rect_size = vec2(250.0, 350.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float hash1(float n) { return fract(sin(n * 91.345) * 47453.5453); }
vec3 rainbow(float t) { return .5 + .5 * cos(6.28318 * (t + vec3(0.0, .33, .67))); }
float edge(float d, float px) { return smoothstep(px, -px, d); }
float box(vec2 p, vec2 centre, vec2 half_size, float r) {
	vec2 d = abs(p - centre) - half_size + r;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - r;
}

vec3 picture(vec2 q, float px) {
	vec3 col = mix(ground, mix(ground, shade, .55), q.y);
	if (kind == 0) { // eclipse
		float d = length(q - vec2(.5, .48));
		col = mix(ground, shade, smoothstep(.1, .75, d));
		float side = smoothstep(-.3, .35, (q.x - .5) - (q.y - .48));
		col += light * exp(-max(d - .25, 0.0) * 9.0) * (.25 + .75 * side) * .85;
		col = mix(col, shade * .55, edge(d - .25, px));
		col = mix(col, light, edge(abs(d - .252) - .006 * (.3 + side), px));
	} else if (kind == 1) { // tide
		col = ground;
		float sun = length(q - vec2(.68, .24));
		col = mix(col, mix(ground, light, .55), edge(sun - .1, px));
		for (int i = 0; i < 6; i++) {
			float f = float(i);
			float y = .36 + f * .115 + (.05 - f * .004) * sin(q.x * (4.5 + f * .9) + f * 2.1);
			vec3 layer = mix(shade, light, f / 5.0);
			col = mix(col, layer * (1.0 - .18 * smoothstep(0.0, .16, q.y - y)), edge(y - q.y, px));
		}
	} else if (kind == 2) { // sunrise
		col = mix(ground, shade, smoothstep(0.0, .8, q.y));
		float d = length(q - vec2(.5, .5));
		float cut = smoothstep(.42, .8, q.y);
		float band = step(cut * .75, fract(q.y * 15.0));
		vec3 sun = mix(light, mix(light, shade, .7), smoothstep(.2, .8, q.y));
		col += light * .28 * exp(-max(d - .3, 0.0) * 8.0);
		col = mix(col, sun, edge(d - .3, px) * mix(1.0, band, step(.42, q.y)));
		float ground_line = step(.8, q.y);
		float rows = edge(abs(fract(pow((q.y - .8) / .2, .6) * 5.0) - .5) - .06, .04);
		col = mix(col, mix(shade * .35, light, rows * .45), ground_line);
	} else if (kind == 3) { // record
		vec2 c = q - vec2(.5);
		float d = length(c); float a = atan(c.y, c.x);
		col = mix(ground, ground * .82, q.y);
		float groove = .5 + .5 * sin(d * 260.0);
		vec3 disc = shade * (.8 + .16 * groove);
		disc += light * pow(abs(cos(a - .8)), 14.0) * .30;
		disc = mix(disc, shade * .6, edge(abs(d - .3) - .004, px));
		col = mix(col, disc, edge(d - .43, px));
		col = mix(col, light, edge(d - .16, px));
		col = mix(col, mix(light, shade, .75), edge(abs(d - .125) - .003, px));
		col = mix(col, ground, edge(d - .018, px));
	} else if (kind == 4) { // halftone
		col = mix(ground, shade, q.y * .7 + q.x * .3);
		vec2 cell = q * 13.0; vec2 id = floor(cell); vec2 f = fract(cell) - .5;
		float wave = .5 + .5 * sin((id.x + id.y * .6) * .55 + 1.2 * sin(id.y * .5));
		float r = .06 + .42 * wave * (1.1 - id.y / 16.0);
		vec3 dot_color = mix(light, mix(light, ground, .5), step(.72, hash(id)));
		col = mix(col, dot_color, edge(length(f) - r, px * 13.0));
	} else if (kind == 5) { // beams
		vec2 c = q - vec2(.5, 1.02);
		float a = atan(c.x, -c.y); float d = length(c);
		float ray = abs(fract(a * 3.2 + .5) - .5);
		float beam = smoothstep(.29, .2, ray);
		col = mix(ground, shade, smoothstep(1.1, .1, d));
		col = mix(col, light, beam * smoothstep(1.2, .15, d) * .72);
		col = mix(col, light, edge(d - .2, px));
		col = mix(col, shade, edge(d - .13, px));
	} else if (kind == 6) { // skyline
		col = mix(ground, mix(ground, shade, .8), smoothstep(.1, .9, q.y));
		col = mix(col, light, edge(length(q - vec2(.74, .22)) - .075, px));
		float x = q.x * 9.0; float i = floor(x);
		float tall = .28 + .46 * hash1(i + 3.0);
		float inside = step(1.0 - tall, q.y) * step(.09, fract(x)) * step(fract(x), .91);
		vec2 pane = vec2(fract(fract(x) * 3.0), fract(q.y * 22.0));
		float lit = step(.45, hash(vec2(i * 3.0 + floor(fract(x) * 3.0), floor(q.y * 22.0))));
		float window_mask = step(.22, pane.x) * step(pane.x, .8) * step(.3, pane.y) * step(pane.y, .8);
		vec3 tower = mix(shade * .55, shade, (q.y - 1.0 + tall) / tall * .4);
		tower = mix(tower, light, window_mask * lit * .85);
		col = mix(col, tower, inside);
	} else if (kind == 7) { // orbit
		col = mix(ground, shade, smoothstep(.0, .7, length(q - .5)));
		vec2 s = q * 22.0; float star = hash(floor(s));
		col += light * step(.93, star) * smoothstep(.14, .02, length(fract(s) - .5)) * .8;
		vec2 c = q - vec2(.5);
		vec2 r = vec2(c.x * .88 + c.y * .47, -c.x * .47 + c.y * .88);
		float e = length(vec2(r.x, r.y * 3.4));
		float ring = max(edge(abs(e - .37) - .022, px * 2.0), edge(abs(e - .435) - .007, px * 2.0) * .7);
		vec3 ring_color = mix(light, mix(light, ground, .4), smoothstep(-.4, .4, r.x));
		float globe = length(c);
		col = mix(col, ring_color, ring * step(r.y, 0.0));
		vec3 body = mix(light, shade, smoothstep(-.12, .26, c.x * .6 + c.y * .8));
		body = mix(body, mix(body, ground, .4), .5 + .5 * sin(r.y * 60.0));
		col = mix(col, body, edge(globe - .2, px));
		col = mix(col, ring_color, ring * step(0.0, r.y));
	} else if (kind == 8) { // ridges
		col = mix(ground, light, smoothstep(.0, .55, q.y));
		col = mix(col, light, edge(length(q - vec2(.3, .26)) - .085, px));
		for (int i = 0; i < 5; i++) {
			float f = float(i);
			float x = q.x * (3.0 + f * .8) + f * 4.7;
			float peak = .09 * abs(fract(x * .5) - .5) * 2.0 + .035 * sin(x * 2.7) + .012 * sin(x * 9.0);
			float y = .42 + f * .115 - peak;
			vec3 layer = mix(mix(light, ground, .55), shade, (f + .6) / 5.0);
			col = mix(col, layer, edge(y - q.y, px));
		}
	} else { // tunnel
		vec2 c = q - vec2(.5, .46);
		float d = max(abs(c.x), abs(c.y));
		float ring = fract(log(max(d, .001)) * 2.6);
		col = mix(ground, shade, step(.5, ring));
		col = mix(col, light, edge(abs(ring - .5) - .05, .03) * smoothstep(.02, .3, d));
		float diagonal = abs(abs(c.x) - abs(c.y));
		col = mix(col, light, edge(diagonal - .004 - d * .006, px) * .55);
		col = mix(col, light, exp(-d * 13.0));
	}
	return col;
}

// How far a point is from the middle line of the S: two open rings, one the other turned half round.
float s_line(vec2 c, float r) {
	float best = 9.0;
	for (int i = 0; i < 2; i++) {
		vec2 q = (i == 0 ? c : -c) + vec2(0.0, r);
		// The ring is open on its right, from the middle of the S up to its tip.
		bool open = q.x > 0.0 && q.y > -q.x * 1.05;
		vec2 tip = vec2(.6897, -.7241) * r;
		best = min(best, open ? min(length(q - tip), length(q - vec2(0.0, r))) : abs(length(q) - r));
	}
	return best;
}
vec3 back_side(vec2 c, float tall, float px, float band) {
	const vec3 PAPER = vec3(.957, .925, .865); const vec3 GLOW = vec3(1.0, .80, .52);
	vec3 col = PAPER * (1.0 - .06 * (c.y / tall + .5));
	float panel = box(c, vec2(0.0), vec2(.445, tall * .5 - .055), .026);
	const float R = .175; const float HALF = .070; const float LANE = .02625;
	float d = s_line(c, R) - HALF;
	// Coral at the middle, deep red at the corners.
	vec3 felt = mix(vec3(.86, .33, .20), vec3(.33, .060, .095), smoothstep(.05, .74, length(c * vec2(1.15, .92))));
	float groove = abs(fract(d / LANE) - .5) * LANE;
	float cut = edge(groove - .0027, px) * step(LANE * .4, d) * edge(panel + .022, px);
	felt = mix(felt, GLOW, cut * (.20 + .34 * exp(-d * 7.0) + .75 * band));
	felt += vec3(.10, .055, .03) * band;
	felt *= 1.0 - .42 * exp(-max(d + .004, 0.0) * 34.0) * smoothstep(-.02, .0, d);
	// The S itself: paper, with two lanes along it.
	vec3 mark = mix(PAPER, vec3(1.0, .86, .68), .5 - .5 * cos((c.x + c.y) * 7.0)) + .10 * band;
	float lane = abs(abs(d + HALF) - HALF * .36) - .0026;
	mark = mix(mark, vec3(.70, .24, .15), edge(lane, px) * .75);
	felt = mix(felt, mark, edge(d, px));
	// A fine frame just inside the panel.
	felt = mix(felt, GLOW, edge(abs(panel + .022) - .0022, px) * .70);
	return mix(col, felt, edge(panel, px));
}

void fragment() {
	vec2 p = UV * vec2(1.0, rect_size.y / rect_size.x);
	float tall = rect_size.y / rect_size.x;
	float px = .9 / rect_size.x;
	float body = box(p, vec2(.5, tall * .5), vec2(.5, tall * .5) - px, .05);
	float alpha = edge(body, px);
	vec3 col;
	float band = exp(-pow((p.x + p.y * .35 - mix(-.5, 1.9, sheen)) / .13, 2.0));
	if (back) {
		col = back_side(p - vec2(.5, tall * .5), tall, px, band);
	} else if (locked) {
		float frame = abs(body + .006) - .003;
		float window = box(p, vec2(.5, .5), vec2(.44), .02);
		col = vec3(.957, .945, .918);
		alpha *= max(.05 + .04 * edge(window, px), edge(frame, px) * .22);
	} else {
		vec3 stock = vec3(.941, .922, .878);
		if (grade == 1) stock = vec3(.765, .875, .845);
		else if (grade == 2) stock = vec3(.108, .112, .132);
		float turn = p.x * .5 + p.y * .45 + sheen * .9;
		if (grade == 3) stock = mix(vec3(.72, .48, .13), vec3(1.0, .90, .58), .5 + .5 * sin(turn * 9.0));
		else if (grade == 4) stock = mix(vec3(.93, .95, 1.0), rainbow(turn * .8), .34);
		col = stock * (1.0 - .05 * p.y);
		vec2 q = (p - vec2(.06)) / .88;
		float window = box(p, vec2(.5, .5), vec2(.44), .018);
		vec3 art = use_cover ? texture(cover, clamp(q, 0.0, 1.0)).rgb : picture(clamp(q, 0.0, 1.0), px / .88);
		if (!use_cover) art += (hash(floor(q * 260.0)) - .5) * .045;
		if (grade == 3) art = mix(art, art * vec3(1.15, 1.0, .72) + vec3(.10, .07, .0), .5) + vec3(1.0, .82, .42) * band * .42;
		else if (grade == 4) {
			vec3 film = rainbow(q.x * .7 + q.y * .55 + sheen * 1.3);
			art += film * (.10 + .34 * pow(.5 + .5 * sin((q.x - q.y) * 9.0 + sheen * 9.0), 4.0)) + band * .30;
			float glint = hash(floor(q * 46.0));
			art += step(.985, glint) * pow(.5 + .5 * sin(sheen * 25.0 + glint * 900.0), 6.0) * .8;
		} else art += band * (.05 + .05 * float(grade));
		col = mix(col, art, edge(window, px));
		// The picture sits in the stock: a thin line around it.
		col = mix(col, col * .72, edge(abs(window) - .0025, px));
		if (grade >= 3) col += band * .16;
	}
	COLOR = vec4(col, alpha) * COLOR;
}
