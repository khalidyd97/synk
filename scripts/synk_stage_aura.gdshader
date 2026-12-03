shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// SYNK stage "Aura", after the highway design guide's upper layers, on black. The player picks
// the animation (style): the arc ribbons below, sun rings, light dust, aurora or ember skyline.
//   - Arc ribbons: soft silk ribbons of amber light that flow in slow S-curves beside the
//     rails, each a fine bright line with a veil trailing off one side.
//   - Background vignette: a low amber glow in the bottom corners.
// Both sides share the shapes, mirrored, but run on their own clocks. The ribbons follow
// the music: the bass swells and brightens them, the mids send a ripple along them, and
// their bright crests catch on the beat. While a hold or slide is held they answer it: they
// swell and brighten toward the held trail with a quick shimmer running along them, and while
// a slide moves they flow the way it goes.
uniform vec2 vanish = vec2(0.5, 0.1);
uniform float aspect = 1.7778;
uniform float beat = 0.0;
uniform float energy = 0.0;
uniform float bass = 0.0;    // 0..1, the song's low end right now
uniform float mids = 0.0;    // 0..1, the song's melody range right now
uniform float brightness = 1.0;
uniform float held = 0.0;     // 0..1, a hold or slide is being held
uniform float held_x = 0.5;   // the held trail's screen x
uniform float slide = 0.0;    // 0..1, how fast the held slide is moving
uniform float flow = 0.0;     // how far the slide's motion has pushed the ribbons along
uniform float horizon = 0.0;  // 1 with the Horizon floor highway: a sunset glow where the road ends
uniform vec3 tone = vec3(0.0, 1.0, 1.0);   // SYNK mode adaptive colours
// Which animation (main.gd SYNK_BACKDROPS): 0 waves (the arc ribbons), 1 sun rings,
// 2 light dust, 3 aurora, 4 ember skyline, 5 sun rings and light dust together.
uniform int style = 0;
#include "res://scripts/synk_tone.gdshaderinc"
global uniform float synk_time;
#include "res://scripts/synk_stage_mask.gdshaderinc"

const vec3 AMBER = vec3(1.0, 0.55, 0.18);
const vec3 EMBER = vec3(0.80, 0.30, 0.08);
const vec3 WARM = vec3(1.0, 0.86, 0.62);
const int RIBBONS = 4;

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float hash2(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	// True screen position (0..1, y down), whatever the backdrop quad's size.
	vec2 at = SCREEN_UV;
	vec2 p = (at - vanish) * vec2(aspect, 1.0);
	float side = p.x < 0.0 ? 0.0 : 1.0;
	vec2 q = vec2(abs(p.x), p.y);           // x: out from the centre line, y: down the screen
	float kick = exp(-beat * 5.0);
	// Strongest on the held trail's side of the screen.
	float near = 0.45 + 0.55 * exp(-abs(at.x - held_x) * aspect * 1.4);
	float react = held * near;
	float lift = 0.60 + 0.35 * energy + 0.85 * bass + react * (0.35 + 0.3 * slide);
	// The slide's motion carries the ribbons along: q.x runs outward, so mirror it per side.
	float push = (side > 0.5 ? -1.0 : 1.0) * flow;

	vec3 col = vec3(0.0);
	// 6 Dust only: nothing on the stage but the light dust, on black: no corner glow, no
	// sunset on the horizon, no glow where the dust comes from.
	bool bare = style == 6;
	// Background vignette: amber rising from the bottom corners.
	float corner = length((at - vec2(side, 1.0)) * vec2(aspect * 0.8, 1.0));
	if (!bare) col += EMBER * exp(-corner * 2.6) * (0.20 + 0.05 * kick + 0.08 * energy + 0.10 * react);

	// Arc ribbons. Beside the classic highway they are mirrored on the two sides and lit along
	// one stretch each. With the Horizon floor they run unbroken across the whole screen, from
	// edge to edge, and pass behind the clear glass road.
	bool across = horizon > 0.5;
	float rx = across ? p.x + 2.0 : q.x;
	float rside = across ? 0.0 : side;
	if (across) push = flow;
	for (int i = 0; i < RIBBONS; i++) {
		if (style != 0) break;
		float n = float(i) * 9.1 + 2.0;
		float clock = synk_time * (0.10 + 0.06 * hash(n)) + hash(n + 1.0) * 40.0 + rside * 5.3;
		// The ribbon's path: a slow S-curve across the space beside the highway.
		float base = 0.05 + 0.24 * hash(n + 2.0) + 0.04 * sin(clock * 0.8);   // kept to the upper part of the screen
		float wave = 1.6 + 1.8 * hash(n + 3.0);
		float sway = (0.10 + 0.08 * hash(n + 4.0)) * (1.0 + 0.30 * bass + 0.15 * slide * held);
		float phase = rx * wave + clock * 2.0 + push * wave;
		float path = base + sway * sin(phase) + 0.035 * sin(rx * wave * 2.6 - clock * 3.1 + push * wave * 2.6)
			+ 0.012 * mids * sin(rx * 13.0 - synk_time * 7.0 + hash(n) * 6.28)
			+ 0.006 * react * sin(rx * 17.0 - synk_time * 9.0 + hash(n) * 6.28);   // the held shimmer
		float slope = sway * wave * cos(phase);
		float d = (q.y - path) / sqrt(1.0 + slope * slope);   // distance from the ribbon
		// It is lit along one stretch, which drifts out and back.
		float reach = 0.55 + 0.35 * sin(clock * 1.4 + hash(n + 5.0) * 6.28);
		float stretch = across ? 1.0 : exp(-pow((q.x - reach) / (0.30 + 0.15 * hash(n + 6.0)), 2.0));
		float life = pow(0.5 + 0.5 * sin(clock * 1.7 + hash(n + 7.0) * 6.28), 1.4);
		float line = exp(-pow(d / (0.0028 * (1.0 + 0.9 * bass + 0.25 * react)), 2.0));
		// The silk veil hangs off one side of the line and thins out.
		float hang = hash(n + 8.0) < 0.5 ? d : -d;
		float veil = exp(-max(hang, 0.0) / (0.05 + 0.05 * hash(n + 9.0))) * step(0.0, hang) * 0.22;
		// The crest where the ribbon turns burns brightest.
		float crest = pow(1.0 - min(1.0, abs(slope) * 4.0), 2.0);
		float glow = stretch * life * lift;
		col += mix(EMBER, AMBER, stretch) * veil * glow;
		col += AMBER * line * glow * (0.45 + 0.9 * crest);
		col += WARM * line * crest * glow * (0.35 + 0.5 * kick + 0.25 * react);
	}

	// 1 Sun rings: thin rings of light grow slowly out from the sunset behind the road's far
	// end and fade as they reach the edges. A beat kicks them brighter, and a held trail lights
	// them up on its side of the screen.
	if (style == 1 || style == 5) {
		float r = length(p * vec2(1.0, 1.5));
		for (int k = 0; k < 6; k++) {
			float age = fract(synk_time * 0.09 + float(k) / 6.0);
			float radius = 0.04 + age * 1.9;
			float width = 0.0025 + 0.010 * age;
			float ring = exp(-pow((r - radius) / width, 2.0));
			float haze = exp(-pow((r - radius) / (width * 9.0), 2.0)) * 0.18;
			float fade = smoothstep(0.0, 0.08, age) * pow(1.0 - age, 1.6);
			col += mix(AMBER, WARM, 1.0 - age) * (ring + haze) * fade * lift * (0.55 + 0.6 * kick);
		}
		col += AMBER * exp(-r / 0.22) * (0.18 + 0.10 * kick);
	}

	// 2 Light dust: tiny warm specks drift toward you out of the road's far end, as if
	// travelling down it. They brighten on the beat and with the bass.
	if (style == 2 || style == 5 || bare) {
		for (int l = 0; l < 5; l++) {
			float z = fract(synk_time * 0.10 + float(l) * 0.2);
			float scale = mix(9.0, 0.9, z);
			vec2 g = p * scale + float(l) * 17.3;
			vec2 cell = floor(g);
			vec2 f = fract(g) - 0.5;
			vec2 o = vec2(hash2(cell), hash2(cell + 3.7)) - 0.5;
			float d = length(f - o * 0.7) / scale;
			float size = 0.0015 + 0.0045 * z;
			float speck = exp(-pow(d / size, 2.0)) + exp(-pow(d / (size * 5.0), 2.0)) * 0.12;
			float shown = step(hash2(cell + 9.1), 0.45) * smoothstep(0.0, 0.25, z) * smoothstep(1.0, 0.8, z);
			col += mix(EMBER, WARM, z) * speck * shown * lift * (0.7 + 0.6 * kick);
		}
		if (!bare) col += EMBER * exp(-length(p) / 0.3) * 0.10;
	}

	// 3 Aurora: soft curtains of coral and amber light hang across the top of the screen and
	// ripple slowly. They flicker brighter on the beat, and a slide pushes their folds along.
	if (style == 3) {
		float x = at.x * aspect;
		for (int c = 0; c < 2; c++) {
			float n = float(c) * 7.7 + 1.0;
			float t = synk_time * (0.18 + 0.05 * float(c)) + n;
			float line_y = 0.22 + 0.10 * float(c) + 0.05 * sin(x * 1.3 + t * 0.7) + 0.025 * sin(x * 3.1 - t * 1.1 + flow);
			float folds = pow(0.5 + 0.5 * sin(x * (8.0 + 3.0 * float(c)) + 2.0 * sin(x * 1.7 + t) + t * 1.4 + flow * 3.0), 3.0);
			float v = line_y - at.y;   // above the curtain's foot
			float curtain = exp(-max(-v, 0.0) / 0.012) * exp(-max(v, 0.0) / (0.16 + 0.08 * folds));
			vec3 tint = mix(vec3(1.0, 0.42, 0.24), AMBER, 0.5 + 0.5 * sin(x * 0.9 + t * 0.5 + n));
			col += tint * curtain * (0.18 + 0.55 * folds) * lift * (0.75 + 0.5 * kick);
		}
	}

	// 4 Ember skyline: a dark skyline of blocks along the middle of the screen, outlined in
	// warm light against a glowing sky, its windows lighting up with the music.
	if (style == 4) {
		float x = at.x * aspect * 6.0;
		float id = floor(x);
		float base = 0.56;
		float top = base - (0.06 + 0.24 * pow(hash(id + 3.0), 1.6));
		float inside = step(top, at.y) * step(at.y, base);
		float sky_glow = exp(-max(base - at.y, 0.0) / 0.20) * step(at.y, base);
		col += mix(EMBER, AMBER, 0.4) * sky_glow * (0.35 + 0.12 * bass) * (1.0 - inside);
		col *= 1.0 - inside;
		float edge = exp(-abs(at.y - top) / 0.0025) * step(at.y, base + 0.001);
		float cut = fract(x);
		float wall = exp(-min(cut, 1.0 - cut) / 0.01) * inside;
		col += AMBER * (edge * (0.7 + 0.6 * kick) + wall * 0.25) * lift;
		vec2 w = vec2(fract(x * 4.0), fract(at.y * 55.0));
		float window = step(0.3, w.x) * step(w.x, 0.7) * step(0.3, w.y) * step(w.y, 0.75) * inside * step(top + 0.012, at.y);
		float lit = step(0.72 - 0.25 * mids, hash2(vec2(floor(x * 4.0), floor(at.y * 55.0)) + floor(synk_time * 0.7 + hash(id) * 5.0)));
		col += WARM * window * lit * 0.55;
		col += EMBER * 0.08 * step(base, at.y) * exp(-(at.y - base) / 0.2);
	}

	// Horizon floor: a sunset glow on the horizon behind the road's far end (no line across
	// the screen).
	if (horizon > 0.0 && !bare) {
		vec2 h = (at - vanish) * vec2(aspect, 1.0);
		float sun = exp(-pow(h.y / 0.10, 2.0)) * exp(-pow(h.x / 0.75, 2.0));
		float sky = exp(-pow(max(-h.y, 0.0) / 0.28, 1.5)) * exp(-pow(h.x / 1.2, 2.0)) * exp(-pow(max(h.y, 0.0) / 0.06, 2.0));   // fades out below the horizon, no hard edge
		col += horizon * (AMBER * sun * (0.55 + 0.10 * kick) + EMBER * sky * 0.18);
	}
	// Nothing is drawn under the highway.
	float mask = horizon > 0.0 ? road_mask_soft(at, 0.09) : road_mask(at);
	// Horizon floor: no shadow under the glass road; the stage shows through it.
	mask = max(mask, horizon);
	ALBEDO = synk_turn(mix(vec3(0.0), col, mask), tone) * brightness;
	ALPHA = 1.0;
}
