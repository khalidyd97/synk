shader_type canvas_item;
// A foil card pack: crimped ends, a record on the front, light sliding over the wrap. The strip across the
// top tears off from the left: the body leaves out what is torn, and `part` 1 draws just the torn strip.
uniform vec3 ground : source_color = vec3(.7, .3, .2);
uniform vec3 shade : source_color = vec3(.3, .1, .1);
uniform vec3 light : source_color = vec3(1.0, .7, .5);
uniform float tear = 0.0;
uniform int part = 0;
uniform bool foil = false;
uniform bool use_cover = false;
uniform sampler2D cover : source_color, filter_linear_mipmap;
uniform float sheen = 0.0;
uniform vec2 rect_size = vec2(300.0, 430.0);

float edge(float d, float px) { return smoothstep(px, -px, d); }

void fragment() {
	float tall = rect_size.y / rect_size.x;
	vec2 p = UV * vec2(1.0, tall);
	float px = .9 / rect_size.x;
	float zig = .012 * abs(fract(p.x * 26.0) - .5) * 2.0;
	float alpha = edge(zig - p.y, px) * edge(p.y - tall + zig, px) * edge(.004 - p.x, px) * edge(p.x - .996, px);
	// The tear is a little ragged.
	float rip = .165 + .006 * sin(p.x * 61.0) + .004 * sin(p.x * 143.0 + 1.0);
	float above = edge(p.y - rip, px);
	float torn = above * edge(p.x - tear, px);
	alpha *= part == 1 ? torn : 1.0 - torn;

	// Soft creases: the wrap is never flat.
	float crease = sin(p.x * 7.0 + 1.6 * sin(p.y * 3.1)) * .5 + sin(p.y * 9.0 + p.x * 4.0 + 1.1 * sin(p.x * 6.0)) * .5;
	vec3 col = mix(ground, shade, smoothstep(.1, tall, p.y));
	if (foil) col = mix(col, mix(shade, light, .5 + .5 * sin((p.x + p.y * .6 + sheen) * 7.0)), .42);
	col *= 1.0 + .10 * crease;
	col += light * .10 * pow(max(0.0, crease), 3.0);
	// Rounded sides: darker towards the edges, a highlight just inside the left one.
	col *= 1.0 - .55 * pow(abs(p.x - .5) * 2.0, 5.0);
	col += light * .22 * exp(-pow((p.x - .07) / .022, 2.0));

	// The record.
	vec2 c = p - vec2(.5, .70); float d = length(c); float a = atan(c.y, c.x);
	vec3 disc = vec3(.045) + .014 * sin(d * 250.0) + light * pow(abs(cos(a - .8 - sheen)), 14.0) * .22;
	col *= 1.0 - .35 * smoothstep(.40, .33, length(c - vec2(.0, .025)));
	col = mix(col, disc, edge(d - .335, px));
	vec3 centre = use_cover ? texture(cover, clamp(c / .30 + .5, 0.0, 1.0)).rgb : light;
	col = mix(col, centre, edge(d - .15, px));
	col = mix(col, shade, edge(abs(d - .15) - .003, px));
	col = mix(col, shade * .5, edge(d - .016, px));

	// Crimped ends.
	float ends = max(edge(p.y - .10, px), edge(tall - .10 - p.y, px));
	col = mix(col, col * (.78 + .34 * (.5 + .5 * sin(p.x * 210.0))), ends * .8);
	col = mix(col, shade * .6, edge(min(abs(p.y - .10), abs(p.y - tall + .10)) - .0025, px) * .7);
	// Where to tear: a dotted line.
	float dots = edge(abs(p.y - .165) - .0022, px) * step(.5, fract(p.x * 30.0));
	col = mix(col, light, dots * .75 * (1.0 - step(p.x, tear)));
	// The bright paper core along a torn edge.
	col = mix(col, vec3(.96, .94, .90), edge(abs(p.y - rip) - .006, px) * edge(p.x - tear, px));

	float band = exp(-pow((p.x + p.y * .4 - mix(-.5, 2.1, fract(sheen))) / .12, 2.0));
	col += light * band * (foil ? .42 : .20);
	COLOR = vec4(col, alpha) * COLOR;
}
