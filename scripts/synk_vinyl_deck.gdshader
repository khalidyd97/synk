shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// Vinyl mode's stage (synk_backdrop.gd): the turntable deck the record sits on, filling the
// screen behind it. The record (synk_vinyl_floor.gdshader) covers most of it; what shows is
// the deck round its edge:
//   - a walnut plinth with its grain, lit by a warm lamp from the top left
//   - two backlit VU meters in the bottom corners, their needles swinging with the bass
//     (left) and the melody (right), kicking into the red on a hit
//   - a small power light that pulses on the beat, beside each meter
uniform vec2 vanish = vec2(0.5, 0.1);
uniform float aspect = 1.7778;
uniform float beat = 0.0;
uniform float energy = 0.0;
uniform float bass = 0.0;
uniform float mids = 0.0;
uniform float brightness = 1.0;
uniform float hit = 0.0;
uniform float hit_x = 0.5;
global uniform float synk_time;

float hash(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 v) {
	vec2 i = floor(v); vec2 f = fract(v); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float box(vec2 p, vec2 b, float r) {
	vec2 d = abs(p) - b + r;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

// One VU meter, centred at c (screen units, aspect-correct), its needle at level 0..1.
vec3 meter(vec2 p, vec2 c, float level, inout float cover) {
	vec2 m = (p - c) / 0.62;   // drawn at 62% so they fit the corners the record leaves open
	vec2 size = vec2(0.2, 0.12);
	float frame = box(m, size + 0.012, 0.022);
	float face = box(m, size, 0.016);
	vec3 col = vec3(0.0);
	if (frame > 0.004) return col;
	cover = 1.0;
	// A brushed metal bezel.
	col = vec3(0.42, 0.42, 0.44) * (0.7 + 0.3 * noise(vec2(m.x * 400.0, m.y * 8.0))) * (0.8 + 0.4 * smoothstep(-0.12, 0.12, -m.y));
	if (face < 0.0) {
		// The backlit cream face, warmer at its middle.
		vec3 paper = mix(vec3(0.95, 0.72, 0.38), vec3(1.0, 0.88, 0.62), exp(-dot(m, m) / 0.02));
		col = paper * (0.75 + 0.25 * energy);
		// The scale: an arc of ticks round the needle's pivot below the face.
		vec2 pivot = vec2(0.0, 0.2);
		vec2 v = m - pivot;
		float rad = length(v);
		float ang = atan(v.x, -v.y);       // 0 straight up
		float on_arc = smoothstep(0.004, 0.0, abs(rad - 0.25));
		float red = step(0.32, ang);
		col = mix(col, mix(vec3(0.12), vec3(0.75, 0.08, 0.05), red), on_arc * step(abs(ang), 0.62));
		float tick = smoothstep(0.012, 0.004, abs(fract(ang / 0.124 + 0.5) - 0.5) * 0.124 * rad) * step(abs(ang), 0.63);
		col = mix(col, mix(vec3(0.1), vec3(0.75, 0.08, 0.05), red), tick * step(0.25, rad) * step(rad, 0.275));
		// The needle.
		float needle_ang = mix(-0.62, 0.66, clamp(level, 0.0, 1.05));
		vec2 dir = vec2(sin(needle_ang), -cos(needle_ang));
		float along = dot(v, dir);
		float off = abs(v.x * dir.y - v.y * dir.x);
		float needle = smoothstep(0.0028, 0.001, off) * step(0.0, along) * step(along, 0.285);
		col = mix(col, vec3(0.08, 0.06, 0.05), needle);
		// Glass glare across the top.
		col += vec3(1.0) * 0.12 * smoothstep(0.02, -0.02, m.y + 0.02 - m.x * 0.25) * smoothstep(-0.13, -0.05, m.y);
		col *= 0.65 + 0.35 * smoothstep(size.y + 0.01, size.y - 0.05, abs(m.y) + 0.0);
	}
	return col;
}

void fragment() {
	vec2 at = SCREEN_UV;
	vec2 p = vec2(at.x * aspect, at.y);
	float kick = exp(-beat * 5.0);
	// Walnut: long grain running across the deck with slow figure, darker streaks and pores.
	vec2 g = vec2(p.x * 0.8, p.y * 9.0 + 0.6 * sin(p.x * 2.3) + 0.35 * noise(p * vec2(1.5, 3.0)) * 3.0);
	float grain = 0.5 + 0.5 * sin(g.y * 6.0 + noise(g * vec2(2.0, 1.0)) * 4.0);
	float streak = noise(vec2(g.x * 0.5, g.y * 2.0));
	float pores = step(0.985, hash(floor(vec2(p.x * 260.0, p.y * 900.0))));
	vec3 wood = mix(vec3(0.10, 0.05, 0.025), vec3(0.24, 0.13, 0.065), grain * 0.6 + streak * 0.4);
	wood *= 1.0 - 0.3 * pores;
	// The lamp from the top left, warm, and a soft varnish sheen.
	float lamp = exp(-length((p - vec2(0.2, -0.2)) * vec2(0.8, 1.2)) * 1.4);
	vec3 col = wood * (0.35 + 1.1 * lamp) + vec3(1.0, 0.8, 0.55) * pow(lamp, 4.0) * 0.08;
	col *= 0.85 + 0.15 * energy;
	// The meters, in the bottom corners.
	float cover = 0.0;
	float left_level = clamp(bass * 1.15 + hit * 0.35 * (1.0 - hit_x), 0.0, 1.05);
	float right_level = clamp(mids * 1.3 + hit * 0.35 * hit_x, 0.0, 1.05);
	vec3 m1 = meter(p, vec2(0.16, 0.87), left_level, cover);
	if (cover > 0.0) col = m1;
	cover = 0.0;
	vec3 m2 = meter(p, vec2(aspect - 0.16, 0.87), right_level, cover);
	if (cover > 0.0) col = m2;
	// Power lights beside each meter, pulsing on the beat.
	for (int s = 0; s < 2; s++) {
		vec2 c = s == 0 ? vec2(0.06, 0.75) : vec2(aspect - 0.06, 0.75);
		float d = length(p - c);
		vec3 led = vec3(1.0, 0.18, 0.08) * (0.55 + 0.45 * kick);
		col = mix(col, led, smoothstep(0.009, 0.006, d));
		col += led * exp(-d * d / 0.0006) * 0.35 * (0.5 + 0.5 * kick);
	}
	ALBEDO = col * brightness;
	ALPHA = 1.0;
}
