shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// SYNK mode's "Horizon floor" highway (ssrg_stage.gd): a solid black road running into a
// sunset glow, in place of the rails and the judgment bar. Drawn on the flat stage canvas
// under the notes, with the same projection and camera as the rest of the SKD stage:
//   - no grid: no lane lines and no beat lines across the floor
//   - the sunset's reflection: a warm glow down the middle, brightest far away
//   - a judgment bar across the road, a touch brighter, edged in gold on the near side
//   - a solid black road with no rails
// Premultiplied: the road itself is solid black and hides the stage behind it; its lines and
// light, and anything drawn beyond its edges, are added on top.
#include "res://scripts/ssrg_warp.gdshaderinc"
#include "res://scripts/synk_tone.gdshaderinc"
uniform float lane_step = 1.0;          // world units between lane centres (highway_3d SSRG_STEP)
uniform float travel_seconds = 1.0;     // how long a note takes from the far end to the line
uniform float beat_now = 0.0;           // the song's beat at the judgment line
uniform float beats_per_second = 2.0;
uniform float edge = 7.8;              // the road's two edge lines, in lanes from the middle: just
                                        // outside the outer lanes' notes and hit marks at the chosen
                                        // Note size (ssrg_stage.gd horizon_edge)
uniform float bar_center = 0.0;        // the bar's middle, toward the player from the judged line: on
                                        // the judged line itself, where the gem marks are centred
uniform float bar_half = 0.88;         // half the judgment bar's depth on the floor, in world units: a
                                        // little taller than a note at the line
uniform float bow = 0.0;               // how far below the line the arc's ends dip, in world units
uniform float pulse = 0.0;              // 0..1, a kick on the beat
uniform float reveal = 1.0;             // 0..1 while the stage intro builds the highway
// The entrance (stage_intro.gd entrance_raw; 1 once played): the floating rails race up from the
// player to the far end with bright heads and the inner lines follow; the road builds in behind
// them; the bar's rims draw out from its middle and its panel fades in; then a gold lock-in flash
// on the rims and rails, and a wave of light runs from the bar up the road.
uniform float build = 1.0;
float ease3(float x) { x = clamp(x, 0.0, 1.0); return 1.0 - pow(1.0 - x, 3.0); }
// The road's built front (synk_stage_aura.gdshader road_front): shown where q is above it.
float build_front(float b, float start, float span) { return mix(1.3, -0.02, ease3((b - start) / span)); }
uniform float road_opacity = 1.0;       // the road's own darkness (ssrg_stage.gd SYNK_ROAD_OPACITY); its
                                        // lines, bar and rails stay as bright
uniform vec3 tone = vec3(0.0, 1.0, 1.0);   // SYNK mode adaptive colours
// The judgment bar as artwork (ssrg_stage.gd HORIZON_BAR_ARTS), drawn untinted in place of the
// plain band. bar_art_frame is where the bar's surface lies in the image, as shares of it: x the
// row of its far edge, y the row of its near edge, z and w its left end on those rows (the right
// end mirrors it). Each row is fitted across the road, so the surface's slanted ends lie on the
// road's two edges and its far and near edges on the bar's two sides, centred on the judged line.
uniform sampler2D bar_art : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_bar_art = false;
uniform vec4 bar_art_frame = vec4(0.36602, 0.65331, 0.12155, 0.02808);   // the gold bar's
// A slab (its front edge below the surface): below the near edge the art hangs straight down at
// the near edge's width, so the edge's ends stay upright instead of widening with the road.
uniform bool bar_art_hangs = false;
// Sunk into the road: the bar stops at its front lip (no edge hangs below it) and lies in a recess,
// shaded just inside its far rim (the road's edge over it) and a little toward its two ends.
uniform bool bar_art_sunk = false;
// Flat, top-down bar art with no lighting of its own (assets/synk_mode/horizon_bar): bar_maps holds
// its rim mask (red) and height (green). The bar is then lit here like the road: its bevels by
// the sunset glow at the road's far end, the recess shaded by the rim beside it, and the road's own
// light falling on the panel, so it sits in the road instead of looking pasted on.
uniform sampler2D bar_maps : filter_linear_mipmap, repeat_disable;
uniform bool use_bar_maps = false;
// The bar's width as a share of the road's: it reaches the middle of the rails, which stand over its
// ends. The rails float above the road's edge, so at each row the bar is widened to where the rail's
// middle shows there (bar_reach in fragment()).
uniform float bar_art_width = 1.0;
// 1 while a song is played (ssrg_stage.gd): the outer rail's beat pulse runs only then.
uniform float sweep = 0.0;
// 0..1 while a hold or slide is held, eased in and out (ssrg_stage.gd): the bar pulses on the beat.
uniform float bar_hold = 0.0;
// "Go wild" (highway_3d.gd go_wild): wild 0..1 through the moment, wild_t seconds since it began.
uniform float wild = 0.0;
uniform float wild_t = 0.0;
// A vivid colour at hue h, a little short of fully saturated so it stays luminous.
vec3 wild_hue(float h) {
	vec3 c = clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return mix(vec3(1.0), c, 0.78);
}
// Which scene (wild_scenes.gd ORDER): 0 Glow, 1 Pulse, 2 Prism, 3 Ripple, 4 Gold dust, 5 Spotlights,
// 6 Shimmer, 7 Heartbeat, 8 Lane chase, 9 Comets, 10 Aurora, 11 Starfall, 12 Bloom, 13 Equalizer,
// 14 Neon grid, 15 Fireflies, 16 Sunrise, 17 Rain, 18 Hyperspace, 19 Lasers, 20 Haze, 21 Breeze,
// 22 Candlelight, 23 Moonlight, 24 Sparkle, 25 Tide, 26 Halo, 27 Petals, 28 Bubbles, 29 Afterglow, 30 Echo,
// and the Note focus ones (synk_note_fx.gdshaderinc): 31 Blossom, 32 Starburst, 33 Shockwave,
// 34 Fountain, 35 Lightning, 36 Vortex, 37 Pillar, 38 Firework, 39 Flare, 40 Laser fan, 41 Ring,
// 42 Spotlight, 43 Throb, 44 Glitter, 45 Petal burst, 46 Fizz, 47 Confetti, 48 Radar, 49 Crystal,
// 50 Flame, 51 Orbit, 52 Rocket, 53 Mandala, 54 Soundwave, 55 Hearts, 56 Rainbow, 57 Portal, 58 Shatter,
// and the Highway ones (the road itself): 59 Sway, 60 Twang, 61 Swell, 62 Lane surge, 63 Dance floor.
// Which scene: picked here while playing, or built in (wild_scenes.gd shader_with: WILD_SCENE, the one
// scene; WILD_NONE, none at all), which leaves every other scene's work out of the program.
#ifdef WILD_SCENE
const int wild_scene = WILD_SCENE;
#else
uniform int wild_scene = 2;
#endif
// Ripple: the lane its rings spread from (road lane units, 0 down the middle).
uniform float wild_origin = 0.0;
// Spotlights: where the judgment bar's middle is on screen (0..1, y down), which they aim at.
uniform vec2 bar_screen = vec2(0.5, 0.85);
// Where the road's far end is on screen (0..1): Sunrise, Hyperspace and Lasers start from it.
uniform vec2 vanish_screen = vec2(0.5, 0.05);
float wild_hash(float x) { return fract(sin(x * 127.1 + 311.7) * 43758.5453); }
// A hash of a grid cell without sin(): a cell and its neighbours always agree on their shared
// corners (sin of large values can differ between two ways of computing the same input, which
// leaves straight seams in noise built on it).
float wild_cell_hash(vec2 cell) {
	vec3 p3 = fract(vec3(cell.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
// Gold dust: three layers of specks falling and drifting down the screen, each twinkling.
float wild_dust(vec2 uv, float aspect_ratio, float t) {
	float total = 0.0;
	for (int layer = 0; layer < 3; layer++) {
		float fl = float(layer);
		float scale = 9.0 + fl * 7.0;
		vec2 p = vec2(uv.x * aspect_ratio, uv.y) * scale;
		p.y -= t * (1.4 + fl * 0.8);
		p.x += sin(p.y * 0.35 + fl * 2.0 + t * 0.8) * 0.3;
		vec2 cell = floor(p);
		vec2 f = fract(p);
		float h = wild_hash(cell.x * 7.13 + cell.y * 31.7 + fl * 101.0);
		if (h < 0.5) continue;
		vec2 spot = vec2(0.2 + 0.6 * wild_hash(h * 13.0), 0.2 + 0.6 * wild_hash(h * 29.0));
		float size = 0.05 + 0.06 * wild_hash(h * 41.0);
		float twinkle = 0.45 + 0.55 * sin(t * (5.0 + 8.0 * h) + h * 40.0);
		float d = length(f - spot);
		total += (smoothstep(size, 0.0, d) + exp(-d * d / (size * size * 9.0)) * 0.25) * twinkle * (1.0 - fl * 0.2);
	}
	return total;
}
// Spotlights: two beams from above the top corners, swinging across and crossing over the bar on
// every beat; how lit a point is (aspect-corrected screen position), and the pools where they land.
vec2 wild_spots(vec2 uv, float aspect_ratio, float beats) {
	vec2 p = vec2(uv.x * aspect_ratio, uv.y);
	float swing = sin(3.14159265 * beats);
	float beam = 0.0; float pool = 0.0;
	for (int i = 0; i < 2; i++) {
		float side = i == 0 ? -1.0 : 1.0;
		vec2 source = vec2((0.5 + side * 0.62) * aspect_ratio, -0.18);
		vec2 target = vec2((bar_screen.x - side * 0.30 * swing) * aspect_ratio, bar_screen.y);
		vec2 to_p = p - source; vec2 to_t = target - source;
		float along = dot(to_p, normalize(to_t)) / length(to_t);
		float cosang = dot(normalize(to_p), normalize(to_t));
		float cone = smoothstep(cos(0.085), cos(0.035), cosang) * smoothstep(1.25, 0.95, along);
		beam += cone * (0.55 + 0.45 * along);
		pool += exp(-pow(length((p - target) * vec2(1.0, 3.2)) / 0.16, 2.0));
	}
	return vec2(beam, pool);
}
// The newer Stage FX scenes' shapes (aspect-corrected screen positions, y down).
// Aurora: three wavy ribbons high on the screen with curtains hanging from them, green to violet.
vec3 wild_aurora(vec2 uv, float t) {
	vec3 c = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float wave = sin(uv.x * (5.0 + fi * 2.0) + t * (0.6 + fi * 0.25) + fi * 2.1) * 0.06 + sin(uv.x * 13.0 - t * 0.9 + fi) * 0.02;
		float band_y = 0.16 + fi * 0.09 + wave;
		float band = exp(-pow((uv.y - band_y) / 0.035, 2.0));
		float drape = smoothstep(band_y - 0.02, band_y + 0.01, uv.y) * exp(-(uv.y - band_y) * 4.0);
		float folds = 0.7 + 0.3 * sin(uv.x * 22.0 + sin(uv.x * 5.0 + t) * 2.0 + t * 0.8 + fi * 3.0);
		vec3 tint = mix(vec3(0.25, 1.0, 0.6), vec3(0.55, 0.45, 1.0), fi * 0.5 + 0.15 * sin(t * 0.4 + uv.x * 2.5));
		c += tint * (band * 0.55 + drape * 0.5) * folds;
	}
	return c;
}
// Starfall: shooting stars, each streaking for about half a second at its own random moments.
float wild_stars(vec2 uv, float aspect_ratio, float t) {
	vec2 p = vec2(uv.x * aspect_ratio, uv.y);
	float s = 0.0;
	for (int i = 0; i < 7; i++) {
		float fi = float(i);
		float period = 1.3 + wild_hash(fi * 3.1) * 0.9;
		float cycle = floor((t + fi * 0.37) / period);
		float local = mod(t + fi * 0.37, period) / 0.55;
		if (local > 1.0) continue;
		float right = wild_hash(fi * 2.2 + cycle) > 0.5 ? 1.0 : -1.0;
		vec2 start = vec2((0.08 + 0.84 * wild_hash(fi * 7.7 + cycle * 13.0)) * aspect_ratio, 0.03 + 0.3 * wild_hash(fi * 5.3 + cycle * 7.0));
		vec2 dir = normalize(vec2(right, 0.55));
		vec2 rel = p - (start + dir * local * 0.5);
		float along = dot(rel, -dir);
		float across = abs(dot(rel, vec2(-dir.y, dir.x)));
		float trail = (along > 0.0 && along < 0.32) ? exp(-along * 7.0) : 0.0;
		s += (exp(-pow(across / 0.004, 2.0)) * trail * 1.6 + exp(-dot(rel, rel) / 0.00018) * 1.5) * sin(local * 3.14159265);
	}
	return s;
}
// Bloom: a slowly turning eight-petal flower of light opening from a point, its heart pulsing.
float wild_bloom(vec2 uv, float aspect_ratio, vec2 centre, float t, float beats) {
	vec2 p = vec2((uv.x - centre.x) * aspect_ratio, (uv.y - centre.y) * 1.5);
	float r = length(p);
	float a = atan(p.y, p.x);
	float open = max(smoothstep(0.0, 0.9, t), 0.05);
	float petals = pow(max(0.0, cos(a * 4.0 + t * 0.5)), 2.0);
	float heart = 0.7 + 0.3 * pow(1.0 - fract(beats), 2.0);
	return (petals * exp(-r * 2.2 / open) * 1.2 + exp(-r * r / 0.004) * 0.8 + exp(-r * 4.5) * 0.35) * heart;
}
// Equalizer: two banks of segmented bars beside the road, bouncing to the bass and the melody.
vec3 wild_eq(vec2 uv, float low, float melody, float beats) {
	float left = step(uv.x, 0.28); float right = step(0.72, uv.x);
	if (left + right < 0.5) return vec3(0.0);
	float local = left > 0.5 ? uv.x / 0.28 : (uv.x - 0.72) / 0.28;
	float n = 11.0;
	float idx = floor(local * n); float f = fract(local * n);
	float gap = smoothstep(0.1, 0.18, f) * smoothstep(0.9, 0.82, f);
	float level = 0.12 + 0.42 * mix(low, melody, idx / n) + 0.25 * pow(1.0 - fract(beats), 2.0) * wild_hash(idx + floor(beats) * 7.0 + left * 31.0);
	float h = 1.0 - uv.y;
	float segs = step(0.3, fract(h * 38.0));
	vec3 colr = mix(vec3(0.4, 1.0, 0.55), vec3(1.0, 0.85, 0.3), smoothstep(0.15, 0.45, h));
	colr = mix(colr, vec3(1.0, 0.4, 0.35), smoothstep(0.45, 0.65, h));
	float cap = exp(-pow((h - level - 0.012) / 0.005, 2.0)) * gap;
	return colr * (step(h, level) * gap * segs * 0.75 + cap * 1.2);
}
// Soft value noise and a few octaves of it (Haze's fog).
float wild_vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = wild_cell_hash(i); float b = wild_cell_hash(i + vec2(1.0, 0.0));
	float c = wild_cell_hash(i + vec2(0.0, 1.0)); float d = wild_cell_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float wild_fbm(vec2 p) {
	float v = 0.0; float amp = 0.5;
	for (int i = 0; i < 4; i++) { v += amp * wild_vnoise(p); p = p * 2.03 + vec2(17.0, 9.0); amp *= 0.5; }
	return v;
}
// Haze: a fog bank drifting low across the screen.
float wild_haze(vec2 uv, float aspect_ratio, float t) {
	vec2 p = vec2(uv.x * aspect_ratio * 2.2 + t * 0.25, uv.y * 3.5 - t * 0.05);
	// The fog's slow sideways churn: its two broad octaves are all that show in the warp (scaled to
	// match four), at half the cost of a second full fbm.
	vec2 w = p * 0.7 + t * 0.1;
	float churn = (0.5 * wild_vnoise(w) + 0.25 * wild_vnoise(w * 2.03 + vec2(17.0, 9.0))) * 1.25;
	float n = wild_fbm(p + vec2(churn * 1.5, 0.0));
	return smoothstep(0.3, 0.75, n) * smoothstep(0.1, 0.75, uv.y);
}
// Rain: three layers of slanted streaks falling fast, brightest at their lower end.
float wild_rain(vec2 uv, float aspect_ratio, float t) {
	float total = 0.0;
	for (int layer = 0; layer < 3; layer++) {
		float fl = float(layer);
		vec2 p = vec2(uv.x * aspect_ratio, uv.y);
		p.x += p.y * 0.18;
		p *= vec2(26.0 + fl * 12.0, 4.0 + fl);
		p.y -= t * (9.0 + fl * 3.0);
		vec2 cell = floor(p); vec2 f = fract(p);
		float h = wild_hash(cell.x * 13.7 + cell.y * 71.3 + fl * 29.0);
		if (h < 0.55) continue;
		float x = 0.2 + 0.6 * wild_hash(h * 7.0);
		float len = 0.35 + 0.4 * wild_hash(h * 11.0);
		total += smoothstep(0.07, 0.0, abs(f.x - x)) * step(f.y, len) * (f.y / len) * (0.7 - fl * 0.15);
	}
	return total;
}
// Hyperspace: star streaks rushing outward from origin, speeding up as they go.
float wild_warp(vec2 uv, float aspect_ratio, vec2 origin, float t) {
	vec2 d = vec2((uv.x - origin.x) * aspect_ratio, uv.y - origin.y);
	float r = length(d);
	float turn = (atan(d.y, d.x) + 3.14159265) / 6.2831853 * 140.0;
	float h = wild_hash(floor(turn) * 3.7);
	float across = abs(fract(turn) - 0.5);
	float pos = fract(h * 5.0 + t * (0.5 + h) * 0.6);
	float head = pos * pos * 1.8; float len = 0.05 + pos * 0.35;
	float along = (r < head && r > head - len) ? (r - (head - len)) / len : 0.0;
	return smoothstep(0.18, 0.0, across) * along * step(0.35, h) * smoothstep(0.02, 0.1, r);
}
// Lasers: six thin beams fanning down from origin, sweeping and flickering on the half beat.
float wild_lasers(vec2 uv, float aspect_ratio, vec2 origin, float t, float beats) {
	vec2 d = vec2((uv.x - origin.x) * aspect_ratio, uv.y - origin.y);
	float r = length(d);
	float ang = atan(d.x, d.y);
	float total = 0.0;
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float aim = -1.25 + fi * 0.5 + 0.35 * sin(t * 1.6 + fi * 1.3);
		float perp = abs(sin(ang - aim)) * r;
		float beam = exp(-pow(perp / 0.0025, 2.0)) + exp(-pow(perp / 0.012, 2.0)) * 0.3;
		float flicker = 0.55 + 0.45 * step(0.5, fract(beats * 2.0 + fi * 0.25));
		total += beam * flicker * step(0.0, cos(ang - aim)) * smoothstep(0.0, 0.03, r) * exp(-r * 0.6);
	}
	return total;
}
// Sunrise: a warm sun rising at origin, rays fanning from it.
vec3 wild_sunrise(vec2 uv, float aspect_ratio, vec2 origin, float t) {
	vec2 d = vec2((uv.x - origin.x) * aspect_ratio, uv.y - origin.y);
	float r = length(d);
	float up = smoothstep(0.0, 1.4, t);
	float rays = pow(max(0.0, cos(atan(d.x, d.y) * 9.0 + 0.15 * sin(t * 0.7))), 10.0) * exp(-r * 1.3);
	float glow = exp(-r * r / 0.02) * 1.2 + exp(-r * 2.2) * 0.6;
	return mix(vec3(1.0, 0.55, 0.2), vec3(1.0, 0.85, 0.55), exp(-r * 3.0)) * (glow + rays * 0.5) * up;
}
// Fireflies: soft orbs drifting up and swaying, each glowing and dimming at its own pace.
float wild_fireflies(vec2 uv, float aspect_ratio, float t) {
	float total = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float fl = float(layer);
		float scale = 5.0 + fl * 4.0;
		vec2 p = vec2(uv.x * aspect_ratio, uv.y) * scale;
		p.y += t * (0.35 + fl * 0.2);
		p.x += sin(p.y * 0.8 + t * 0.7 + fl) * 0.35;
		vec2 cell = floor(p); vec2 f = fract(p);
		float h = wild_hash(cell.x * 9.1 + cell.y * 27.3 + fl * 57.0);
		if (h < 0.55) continue;
		vec2 spot = vec2(0.25 + 0.5 * wild_hash(h * 17.0), 0.25 + 0.5 * wild_hash(h * 23.0));
		float d2 = dot(f - spot, f - spot);
		float glow = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(t * (2.0 + 3.0 * h) + h * 30.0), 2.0);
		total += (exp(-d2 / 0.012) * 0.45 + exp(-d2 / 0.0012)) * glow;
	}
	return total;
}
// Breeze: soft bands of light drifting sideways, slightly wavy.
float wild_breeze(vec2 uv, float aspect_ratio, float t) {
	float u = uv.x * aspect_ratio * 1.1 - t * 0.22 + 0.12 * sin(uv.y * 5.0 + t * 0.6);
	return pow(0.5 + 0.5 * sin(u * 6.2832), 8.0) * (0.65 + 0.35 * sin(uv.y * 3.0 - t * 0.4));
}
// Candlelight: a soft, uneven flicker (0..1).
float wild_flicker(float t) {
	return 0.55 * wild_vnoise(vec2(t * 5.0, 1.7)) + 0.30 * wild_vnoise(vec2(t * 11.0, 4.3)) + 0.15 * wild_vnoise(vec2(t * 23.0, 8.1));
}
// Sparkle: tiny four-pointed glints, each twinkling on its own clock (most cells have none).
float wild_sparkle(vec2 uv, float aspect_ratio, float t) {
	float total = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float fl = float(layer);
		vec2 p = vec2(uv.x * aspect_ratio, uv.y) * (7.0 + fl * 5.0) + fl * 13.7;
		vec2 cell = floor(p); vec2 f = fract(p) - 0.5;
		float h = wild_cell_hash(cell + 17.0 + fl * 3.0);
		if (h < 0.62) continue;
		vec2 d = f - (vec2(wild_cell_hash(cell + 3.0), wild_cell_hash(cell + 9.0)) - 0.5) * 0.5;
		float twinkle = pow(max(0.0, sin(t * (1.6 + 2.2 * h) + h * 40.0)), 6.0);
		float core = exp(-dot(d, d) * 700.0);
		float arms = exp(-abs(d.x) * 70.0 - abs(d.y) * 10.0) + exp(-abs(d.y) * 70.0 - abs(d.x) * 10.0);
		total += (core * 1.6 + arms * 0.7) * twinkle;
	}
	return total;
}
// Halo: a soft ring of light round a point (the judgment bar), opening out and then breathing.
float wild_halo(vec2 uv, float aspect_ratio, vec2 centre, float t) {
	float r = length((uv - centre) * vec2(aspect_ratio, 2.4));
	float radius = mix(0.12, 0.42, 1.0 - exp(-t * 2.2)) + 0.03 * sin(t * 2.4);
	return exp(-pow((r - radius) / 0.025, 2.0)) * 0.55 + exp(-pow((r - radius) / 0.11, 2.0)) * 0.16;
}
// Petals: soft oval petals tumbling down and drifting sideways.
float wild_petals(vec2 uv, float aspect_ratio, float t) {
	float total = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float fl = float(layer);
		vec2 p = vec2(uv.x * aspect_ratio, uv.y) * (3.2 + fl * 2.2);
		p.y -= t * (0.55 + 0.25 * fl);
		p.x += sin(p.y * 0.9 + t * 0.6 + fl * 2.0) * 0.35;
		vec2 cell = floor(p); vec2 f = fract(p) - 0.5;
		float h = wild_cell_hash(cell + 21.0 + fl * 7.0);
		if (h < 0.62) continue;
		vec2 d = f - (vec2(wild_cell_hash(cell + 4.0), wild_cell_hash(cell + 8.0)) - 0.5) * 0.3;
		float a = t * (0.6 + h) + h * 20.0;
		d = vec2(cos(a) * d.x - sin(a) * d.y, sin(a) * d.x + cos(a) * d.y);
		float e = length(d / vec2(0.16, 0.075));
		total += (smoothstep(1.0, 0.55, e) + exp(-e * e * 0.35) * 0.12) * (0.6 + 0.4 * h);
	}
	return total;
}
// Bubbles: thin rings of light rising and swaying, a bright fleck on each.
float wild_bubbles(vec2 uv, float aspect_ratio, float t) {
	float total = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float fl = float(layer);
		vec2 p = vec2(uv.x * aspect_ratio, uv.y) * (4.5 + fl * 3.0);
		p.y += t * (0.55 + 0.3 * fl);
		p.x += sin(p.y * 1.3 + t * 0.9 + fl) * 0.12;
		vec2 cell = floor(p); vec2 f = fract(p) - 0.5;
		float h = wild_cell_hash(cell + 31.0 + fl * 5.0);
		if (h < 0.68) continue;
		vec2 d = f - (vec2(wild_cell_hash(cell + 6.0), wild_cell_hash(cell + 12.0)) - 0.5) * 0.3;
		float radius = 0.07 + 0.08 * h;
		float r = length(d);
		float ring = exp(-pow((r - radius) / 0.012, 2.0)) + smoothstep(radius, 0.0, r) * 0.10;
		float fleck = exp(-dot(d + radius * 0.45, d + radius * 0.45) / (radius * radius * 0.04));
		total += (ring * 0.7 + fleck * 0.8) * (0.6 + 0.4 * h);
	}
	return total;
}
// Moonlight: a pale moon rising a little beside the far end, with a soft halo and faint markings.
vec3 wild_moon(vec2 uv, float aspect_ratio, float t) {
	vec2 centre = vec2(0.80, 0.27 - 0.06 * smoothstep(0.0, 3.0, t));
	vec2 d = (uv - centre) * vec2(aspect_ratio, 1.0);
	float r = length(d);
	float disc = smoothstep(0.075, 0.062, r);
	float marks = 0.85 + 0.15 * wild_vnoise(d * 40.0 + 3.0);
	float halo = exp(-r / 0.12) * 0.30 + exp(-r / 0.35) * 0.10;
	return vec3(0.86, 0.91, 1.0) * (disc * marks * 0.55 + halo);
}
// The Note focus scenes (31 on): where the hit note is on screen (0..1, y down), which they start from.
uniform vec2 note_screen = vec2(0.5, 0.85);
#include "res://scripts/synk_note_fx.gdshaderinc"
const vec3 RIM_LIGHT = vec3(1.0, 0.88, 0.62);
const vec3 BAR_HOLD_LIGHT = vec3(1.0, 0.70, 0.38);

const vec3 CORAL = vec3(1.0, 0.42, 0.24);
const vec3 GOLD = vec3(1.0, 0.72, 0.33);
const vec3 CREAM = vec3(1.0, 0.93, 0.82);
const float RAIL_TUBE = 0.21;     // half the rail tube's width, in lanes (at the bar about 22 screen pixels wide)
const float RAIL_MIN_PX = 3.0;    // the tube's narrowest, far away, in screen pixels
const float RAIL_LIFT = 0.45;     // how high the tube floats over the road's edge (canvas units)
const float RAIL_SHADOW = 0.62;   // how dark the tube's shadow is on the road and the bar
const float RAIL_GAP_PX = 9.0;    // the double rail's fine inner line, this many screen pixels inside the tube
// The judgment bar's front face: a slab edge standing below its near rim, as a share of the bar's
// depth; and how far the soft contact shadow below it reaches on the road, as a share of the face.
uniform float bar_face = 0.16;
const float BAR_FACE_SHADOW = 1.2;

varying vec3 canvas;

void vertex() {
	canvas = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Back from the drawn canvas to the track: q is the perspective scale (0 at the vanishing
	// point, 1 at the judgment line), lane runs -6..6 across, ahead is seconds before the line.
	float q = 1.0 + canvas.z / ssrg_warp.z;
	if (q <= 0.002) discard;
	float width = ssrg_width(min(q, 1.6));
	float lane = (canvas.x - ssrg_bend_at(q)) / (lane_step * width);
	float p = pow(max(q, 0.0), 1.0 / ssrg_warp.y);
	float ahead = (1.0 - p) * travel_seconds;
	float side = abs(lane);
	float far = clamp(1.0 - q, 0.0, 1.0);

	vec3 col = vec3(0.0);
	// No glow of its own on the road (no sunset reflection): nothing but the road, its edge lines
	// and the judgment bar.

	// The road: solid black (ALPHA below), with no glints across it. No rails: nothing marks
	// its edges but where the black and its lane lines end.
	// The road runs all the way up to its far end, softened only right at the tip.
	float glass = smoothstep(edge + 0.12, edge - 0.12, side) * smoothstep(0.0, 0.03, q) * smoothstep(1.25, 0.95, q);
	float road_front = build_front(build, 0.12, 0.40);
	glass *= smoothstep(road_front - 0.04, road_front + 0.04, q);
	float lock = exp(-pow((build - 0.80) / 0.045, 2.0));
	float wave_t = clamp((build - 0.78) / 0.20, 0.0, 1.0);
	float wave = (build > 0.78 && build < 1.0) ? exp(-pow((q - mix(1.0, 0.0, wave_t)) / 0.05, 2.0)) * (1.0 - wave_t) : 0.0;
	col += CREAM * wave * 0.30 * glass;
	// A slight white tint over the whole road, so it reads as a pale surface instead of pure black.
	// Brightest near the player and down the middle, falling to black into the distance and
	// toward the edges, so the surface has depth instead of a flat grey.
	col += vec3(0.075) * glass * smoothstep(0.1, 1.0, q) * (1.0 - 0.6 * smoothstep(1.0, edge, side));

	// No grid: no lane lines between the lanes and no lines across on the beat, just the road.
	float aa = max(fwidth(lane), 0.0005);

	// Where each beat is on the road (the rails' sparks run with it).
	float beat = beat_now + ahead * beats_per_second;
	float bd = abs(fract(beat + 0.5) - 0.5);

	// A glow up the road toward the player: clear at the middle of the highway, building to its
	// brightest at the bottom, brighter down the middle than at the sides, the lines showing through.
	float rise = smoothstep(0.2, 1.0, q);
	float centre = 1.0 - 0.45 * smoothstep(0.0, edge, side);
	col = mix(col, CREAM * 0.26 * centre * (1.0 + 0.2 * pulse), glass * rise * rise * 0.8);

	// The judgment bar at the bottom: a clear band on the line notes are judged at, the size of
	// a note there, centred on the hit rings. No line along its far side; a thin white edge along its
	// near side; it brightens a little on the beat. Its ends stop at
	// the road's edges. (bow above 0 dips its ends toward the player.)
	float arc_z = bow * pow(clamp(lane / 6.8, -1.0, 1.0), 2.0);
	float dz = canvas.z - arc_z - bar_center;
	float zaa = max(fwidth(canvas.z), 0.0005);
	float reach = smoothstep(edge + 0.25, edge - 0.05, side);
	float inside_bar = smoothstep(-bar_half - zaa, -bar_half + zaa, dz) * smoothstep(bar_half + zaa, bar_half - zaa, dz) * reach;
	float near_edge = exp(-pow((dz - bar_half) / (zaa * 1.1), 2.0)) * reach;
	// Clear: a faint neutral white over the road, no colour of its own, with a thin white edge.
	// (The bar artwork, when used, is laid over everything below instead.)
	if (!use_bar_art) {
		col = mix(col, vec3(0.30) * centre * (1.0 + 0.2 * pulse), inside_bar * 0.45);
		col += vec3(1.0) * near_edge * 0.35;
	}

	// The rails: a raised metal tube along each edge of the road, warming from gold far away to cream
	// near the player in step with the glow. They stand over everything on the road, the judgment
	// bar's ends included (laid on top at the end), and cast a soft shadow inward onto the road and
	// the bar. Their highlight is the light: it pulses on the beat, a short bright spark runs down it
	// on every beat with the notes, and the Go wild scenes light it (rail_core).
	float rd = abs(side - edge);
	// The tube floats RAIL_LIFT above the road's edge, like a railing: a point of it at depth q shows
	// RAIL_LIFT * q higher up the canvas than the edge beneath it, so it parts from its shadow on the
	// road more toward the player than far away.
	float q_up = (canvas.z + ssrg_warp.z) / max(ssrg_warp.z - RAIL_LIFT, 0.001);
	float lane_up = (canvas.x - ssrg_bend_at(q_up)) / (lane_step * ssrg_width(min(q_up, 1.6)));
	float px_up = max(length(vec2(dFdx(lane_up), dFdy(lane_up))), 0.0005);
	// Across the tube: -1 on its inner side, 1 on its outer side. It narrows with the road into the
	// distance, but never below a few pixels.
	float tube_half = max(RAIL_TUBE, RAIL_MIN_PX * 0.5 * px_up);
	float uu = (abs(lane_up) - edge) / tube_half;
	float tube_aa = px_up / tube_half;
	float rail_core = 0.0;
	float rail_halo = 0.0;
	float tube_cov = 0.0;
	vec3 tube_body = vec3(0.0);
	float rail_shadow = 0.0;
	float inner_core = 0.0;
	// Away from the rails all of this is nil (its widest parts: the halo and shadow, under 0.45 lanes,
	// and the tube's glow, about 10 pixels): most of the floor skips working it out.
	float edge_px = max(abs(uu) - 1.0, 0.0) * tube_half / px_up;
	// Where the rails' middle shows at this row, as a share of the road's half width (over 1: the rail
	// floats above the edge, so it shows outside the road beneath it). The judgment bar reaches it.
	float bar_reach = bar_art_width * ssrg_width(min(q_up, 1.6)) / max(ssrg_width(min(q, 1.6)), 0.0001);
	if (rd < 2.6 || edge_px < 60.0) {
	// It pulses with the music (while a song plays, sweep): full on the beat, fading smoothly to a
	// dim glow by the next one, with a soft halo that fades with it.
	float beat_left = 1.0 - fract(beat_now);
	float fade_pulse = mix(1.0, 0.3 + 0.7 * pow(beat_left, 2.2), sweep);
	float outer_halo = exp(-pow(edge_px / 9.0, 2.0)) * 0.6 * pow(beat_left, 3.0) * sweep;
	// Through the entrance the tube shows only up to its racing head, the head itself a bright spark;
	// its shadow follows a little behind.
	float outer_front = build_front(build, 0.0, 0.35);
	float inner_front = build_front(build, 0.06, 0.35);
	float outer_shown = smoothstep(outer_front - 0.012, outer_front + 0.012, q_up);
	float inner_shown = smoothstep(inner_front - 0.012, inner_front + 0.012, q);
	float racing = 1.0 - smoothstep(0.30, 0.42, build);
	float head = exp(-pow((q_up - outer_front) / 0.025, 2.0)) * racing;
	// The tube's round profile, lit from above and a little from the road's middle: a dark metal body,
	// a bright highlight along its inner top, and a faint glint on its far side.
	float cov = 1.0 - smoothstep(1.0 - tube_aa, 1.0 + tube_aa, abs(uu));
	float cu = clamp(uu, -1.0, 1.0);
	vec2 tube_n = vec2(cu, sqrt(max(1.0 - cu * cu, 0.0)));
	float diffuse = max(dot(tube_n, normalize(vec2(-0.45, 1.0))), 0.0);
	float spec = exp(-pow((cu + 0.30) / 0.17, 2.0));
	float back = exp(-pow((cu - 0.86) / 0.10, 2.0));
	float fade_in = smoothstep(0.0, 0.03, q_up);
	tube_cov = cov * max(outer_shown, head) * fade_in;
	tube_body = mix(vec3(0.06), vec3(0.40), diffuse) + vec3(0.12) * back;
	rail_core = ((spec * cov * fade_pulse + outer_halo) * outer_shown + (spec * cov + exp(-pow(edge_px / 10.0, 2.0)) * 0.8) * head * 1.6) * fade_in;
	rail_halo = exp(-pow(rd / 0.45, 2.0)) * inner_shown * 0.6;
	// The double rail: a fine line of light on the road, RAIL_GAP_PX inside the tube, parallel to it.
	float inner_px = (-1.0 - uu) * tube_half / px_up - RAIL_GAP_PX;
	inner_core = exp(-pow(inner_px / 0.95, 2.0)) * 0.8 * inner_shown * fade_in;
	// Its shadow on the road beneath and just inside it, fading toward the middle.
	float inside = edge - side;
	rail_shadow = smoothstep(-tube_half, 0.0, inside) * exp(-max(inside, 0.0) / (tube_half * 1.6)) * RAIL_SHADOW * inner_shown;
	}
	// The rails run at full strength all the way up the road too.
	float rail_len = smoothstep(0.0, 0.03, q) * smoothstep(1.25, 0.95, q);
	float spark = exp(-pow(bd / 0.06, 2.0)) * smoothstep(0.15, 0.6, q);
	vec3 rail_col = mix(GOLD, CREAM, rise);
	vec3 rail_light = rail_col * rail_len * (rail_core * (0.35 + 0.55 * rise + 0.6 * spark) + rail_halo * (0.05 + 0.10 * rise + 0.12 * spark) * (1.0 + 0.5 * pulse));
	rail_light *= 1.0 + 1.6 * lock;
	// The fine inner line's light, laid over the tube's shadow at the end so the shadow never dims it.
	vec3 inner_light = rail_col * rail_len * inner_core * (0.35 + 0.55 * rise + 0.6 * spark) * (1.0 + 1.6 * lock);
	// Go wild (wild_scene): the road's part of each scene. Light added to col takes the song's
	// colours with the road (post: light added after them, none at present).
	float wild_beat = pow(1.0 - fract(beat_now), 3.0);          // on every beat
	float wild_eighth = pow(1.0 - fract(beat_now * 2.0), 3.0);  // on every half beat
	float run = 1.0 - fract(beat_now) * 1.15;
	float wave_up = exp(-pow((q - run) / 0.045, 2.0)) * (1.0 - fract(beat_now));   // a wave up the road per beat
	float cell = mod(floor(lane / 2.0 + 0.5) + floor(beat_now), 2.0);              // a lane checkerboard
	float far_fade = smoothstep(0.1, 0.9, q);
	vec3 post = vec3(0.0);
	// Only on the road: off it this floor is see-through (its alpha below is the road's, glass), and
	// the stage behind draws the scene there (synk_stage_aura.gdshader).
#ifndef WILD_NONE
	if (wild > 0.0 && glass > 0.0) {
		if (wild_scene == 0) {
			// Glow: the rails and the glow on the road breathe brighter, a soft wave per beat.
			rail_light += wild * rail_light * (1.2 + 1.0 * wild_beat);
			col += wild * CREAM * wave_up * 0.35 * glass;
			col += wild * CREAM * 0.10 * (0.5 + 0.5 * wild_beat) * rise * glass;
			col += wild * CREAM * exp(-wild_t * 6.0) * 0.2 * glass;
		} else if (wild_scene == 1) {
			// Pulse: the rails strobe on the beat in their own colour, the lanes flash in a checkerboard.
			rail_light += wild * rail_light * (0.4 + 2.4 * wild_beat);
			col += wild * GOLD * wave_up * 0.45 * glass;
			col += wild * GOLD * cell * exp(-fract(beat_now) * 3.5) * far_fade * 0.30 * glass;
			col += wild * CREAM * exp(-wild_t * 7.0) * 0.3 * glass;
		} else if (wild_scene == 2) {
			// Prism: colours running up the rails (the two sides apart), rainbow waves and checkerboard.
			vec3 chase = wild_hue(q * 1.4 - wild_t * 0.9 + (lane < 0.0 ? 0.5 : 0.0));
			rail_light += wild * chase * rail_len * (rail_core * (1.0 + 2.6 * wild_beat) + rail_halo * (0.35 + 0.9 * wild_beat));
			col += wild * wild_hue(wild_t * 0.4 + q * 0.6) * wave_up * 0.75 * glass;
			col += wild * wild_hue(wild_t * 0.4 + 0.33) * cell * exp(-fract(beat_now) * 3.5) * far_fade * 0.30 * glass;
			col += wild * CREAM * exp(-wild_t * 7.0) * 0.4 * glass;
		} else if (wild_scene == 3) {
			// Ripple: rings of light spreading over the road from the hit note's lane, one per beat
			// (the first from the hit itself), fainter as they spread; the rails light where they touch.
			float dist = length(vec2(lane - wild_origin, (1.0 - q) * 13.0));
			float r = fract(beat_now) * 15.0;
			float ring_beat = (exp(-pow((dist - r) / 0.65, 2.0)) + exp(-pow((dist - r * 0.62) / 0.5, 2.0)) * 0.45) * pow(1.0 - fract(beat_now), 1.1);
			float ring_hit = exp(-pow((dist - wild_t * 15.0 * beats_per_second) / 0.65, 2.0)) * exp(-wild_t * 1.0);
			float ring = (ring_beat + ring_hit) / (1.0 + dist * 0.05);
			col += wild * mix(GOLD, CREAM, 0.3) * ring * 1.4 * glass;
			col += wild * CREAM * exp(-dist * 0.6) * exp(-wild_t * 2.0) * 0.3 * glass;
			rail_light += wild * rail_light * ring * 3.0;
		} else if (wild_scene == 4) {
			// Gold dust: a shower of gold specks falling over the road (and the backdrop, in the aura),
			// glints running along the rails.
			vec2 view = VIEWPORT_SIZE;
			float dust = wild_dust(SCREEN_UV, view.x / max(view.y, 1.0), wild_t);
			col += wild * mix(GOLD, CREAM, 0.35) * dust * 0.9 * smoothstep(0.0, 0.4, wild_t);
			float glint = step(0.7, wild_hash(floor(q * 50.0) + floor(wild_t * 12.0) * 7.0 + (lane < 0.0 ? 3.0 : 0.0)));
			rail_light += wild * rail_light * (0.4 + 1.2 * glint);
			col += wild * CREAM * exp(-wild_t * 5.0) * 0.2 * glass;
		} else if (wild_scene == 5) {
			// Spotlights: two stage beams swinging across, crossing over the bar on the beat; the road
			// dims a little around their pools of light.
			vec2 view = VIEWPORT_SIZE;
			vec2 spot = wild_spots(SCREEN_UV, view.x / max(view.y, 1.0), beat_now);
			col *= 1.0 - wild * 0.3;
			col += wild * CREAM * (spot.x * 0.28 + spot.y * 0.55) * glass;
			rail_light += wild * rail_light * spot.x * 1.5;
		} else if (wild_scene == 6) {
			// Shimmer: a glossy sheen sweeping diagonally across the road on each beat.
			float u = lane / max(edge, 0.001) + (1.0 - q) * 1.2;
			float sheen = exp(-pow((u - (fract(beat_now) * 3.6 - 1.4)) / 0.13, 2.0)) * (1.0 - fract(beat_now) * 0.5);
			col += wild * CREAM * sheen * 0.75 * glass;
			rail_light += wild * rail_light * (0.3 + sheen * 3.0);
		} else if (wild_scene == 7) {
			// Heartbeat: two thumps per beat (lub-dub), a warm glow rising up the road with them.
			float fb = fract(beat_now);
			float hb = exp(-fb * 9.0) + 0.7 * step(0.2, fb) * exp(-(fb - 0.2) * 9.0);
			col += wild * CORAL * hb * 0.6 * glass * (0.45 + 0.55 * rise);
			rail_light += wild * rail_light * hb * 2.2;
		} else if (wild_scene == 8) {
			// Lane chase: a column of light racing across the lanes on each beat, a fading trail behind.
			float fb = fract(beat_now);
			float d = lane - (-edge + fb * edge * 2.0);
			float column = exp(-pow(d / 0.9, 2.0)) + (d < 0.0 ? exp(d * 0.6) * 0.5 : 0.0);
			col += wild * GOLD * column * 0.75 * smoothstep(0.05, 0.6, q) * glass * (1.0 - fb * 0.3);
			rail_light += wild * rail_light * wild_beat * 0.8;
		} else if (wild_scene == 9) {
			// Comets: a bright head with a tail racing down each rail on every beat, and a fainter one
			// down the middle of the road half a beat later.
			float head_q = fract(beat_now) * 1.15 - 0.05;
			float comet = (q < head_q ? exp(-(head_q - q) / 0.12) : exp(-pow((q - head_q) / 0.012, 2.0))) * smoothstep(0.0, 0.05, q);
			rail_light += wild * CREAM * rail_len * (rail_core * comet * 4.0 + rail_halo * comet * 1.2);
			float mid_q = fract(beat_now + 0.5) * 1.15 - 0.05;
			float mid = q < mid_q ? exp(-(mid_q - q) / 0.10) : exp(-pow((q - mid_q) / 0.012, 2.0));
			col += wild * CREAM * mid * exp(-pow(lane / 0.35, 2.0)) * 0.6 * glass;
		} else if (wild_scene == 10) {
			// Aurora: the curtains in the sky, faintly mirrored in the road.
			col += wild * wild_aurora(SCREEN_UV, wild_t) * 0.12 * glass;
		} else if (wild_scene == 11) {
			// Starfall: the shooting stars are in the sky; the rails catch a faint shine.
			rail_light += wild * rail_light * 0.4;
		} else if (wild_scene == 12) {
			// Bloom: the flower of light opening from the middle of the judgment bar.
			vec2 view = VIEWPORT_SIZE;
			col += wild * mix(GOLD, CREAM, 0.4) * wild_bloom(SCREEN_UV, view.x / max(view.y, 1.0), bar_screen, wild_t, beat_now) * 1.4 * glass;
		} else if (wild_scene == 13) {
			// Equalizer: the bars are beside the road; the rails pump with the beat.
			rail_light += wild * rail_light * wild_beat * 1.2;
		} else if (wild_scene == 14) {
			// Neon grid: glowing cyan lane lines and magenta beat lines over a darker road, the beat
			// lines flashing on the beat (after the song's colours: they stay synthwave).
			float lane_w = abs(fract(lane + 0.5) - 0.5);
			float lane_line = 1.0 - smoothstep(0.0, max(fwidth(lane) * 1.5, 0.02), lane_w);
			float beat_line = 1.0 - smoothstep(0.0, max(fwidth(beat) * 1.5, 0.01), bd);
			col *= 1.0 - wild * 0.3;
			post += wild * (vec3(0.2, 0.9, 1.0) * lane_line * 0.5 + vec3(1.0, 0.3, 0.85) * beat_line * (0.45 + 0.55 * wild_beat)) * glass * smoothstep(0.02, 0.15, q) * step(side, edge);
		} else if (wild_scene == 15) {
			// Fireflies: soft orbs drifting up over the road.
			vec2 view = VIEWPORT_SIZE;
			col += wild * mix(GOLD, CREAM, 0.5) * wild_fireflies(SCREEN_UV, view.x / max(view.y, 1.0), wild_t) * 0.9;
		} else {
			vec2 view = VIEWPORT_SIZE;
			float ar = view.x / max(view.y, 1.0);
			if (wild_scene == 16) {
				// Sunrise: the sun's glow over the far end, its light flooding down the road toward you.
				float risen = smoothstep(0.0, 1.6, wild_t);
				col += wild * wild_sunrise(SCREEN_UV, ar, vanish_screen, wild_t) * 0.35 * glass;
				col += wild * GOLD * 0.32 * glass * smoothstep(risen * 1.1, risen * 1.1 - 0.35, q);
				rail_light += wild * rail_light * 0.8 * risen;
			} else if (wild_scene == 17) {
				// Rain: a darker road, rain falling over it and splash rings rippling on it.
				col *= 1.0 - wild * 0.25;
				col += wild * vec3(0.75, 0.85, 1.0) * wild_rain(SCREEN_UV, ar, wild_t) * 0.5;
				vec2 drop = vec2(lane * 0.9, q * 14.0);
				float h = wild_hash(floor(drop.x) * 5.3 + floor(drop.y) * 17.9);
				// Each splash somewhere in its cell, at its own moment; only some cells have one.
				vec2 f = fract(drop) - 0.5 - (vec2(wild_hash(h * 3.1), wild_hash(h * 7.7)) - 0.5) * 0.5;
				float phase = fract(wild_t * 1.1 + h * 3.0);
				float splash = exp(-pow((length(f * vec2(1.0, 1.6)) - phase * 0.35) / 0.035, 2.0)) * (1.0 - phase) * step(0.72, h);
				col += wild * CREAM * splash * 0.45 * glass * far_fade;
			} else if (wild_scene == 18) {
				// Hyperspace: streaks rushing out from the far end, dashes racing down the lanes.
				col += wild * CREAM * wild_warp(SCREEN_UV, ar, vanish_screen, wild_t) * 0.9;
				float lane_line = 1.0 - smoothstep(0.0, 0.08, abs(fract(lane + 0.5) - 0.5));
				float dash = step(0.6, fract(q * 5.0 - wild_t * 3.0 + wild_hash(floor(lane + 0.5)) * 7.0));
				col += wild * CREAM * lane_line * dash * 0.35 * glass * smoothstep(0.05, 0.5, q);
			} else if (wild_scene == 19) {
				// Lasers: thin beams fanning from the far end across the road, in the song's colours.
				col += wild * mix(GOLD, CREAM, 0.3) * wild_lasers(SCREEN_UV, ar, vanish_screen, wild_t, beat_now);
			} else if (wild_scene == 20) {
				// Haze: a glowing fog drifting low across the road.
				col += wild * mix(GOLD, CREAM, 0.5) * wild_haze(SCREEN_UV, ar, wild_t) * 0.6 * glass;
			} else if (wild_scene == 21) {
				// Breeze: soft bands of light drifting sideways over the road.
				col += wild * CREAM * wild_breeze(SCREEN_UV, ar, wild_t) * 0.22 * glass;
				rail_light += wild * rail_light * 0.25;
			} else if (wild_scene == 22) {
				// Candlelight: the road warms and flickers softly, the rails with it.
				float flame = wild_flicker(wild_t);
				col *= 1.0 + wild * 0.25 * flame;
				col += wild * vec3(1.0, 0.68, 0.38) * (0.05 + 0.10 * flame) * (0.4 + 0.6 * rise) * glass;
				rail_light += wild * rail_light * 0.6 * flame;
			} else if (wild_scene == 23) {
				// Moonlight: a cooler road with the moon's silver path shimmering down its middle.
				float path_w = 0.35 + 1.6 * q;
				float shimmer = 0.65 + 0.35 * sin(q * 55.0 - wild_t * 2.0) * sin(q * 17.0 + wild_t * 0.7);
				float moon_path = exp(-pow(lane / path_w, 2.0)) * shimmer * smoothstep(0.0, 0.25, q);
				col *= 1.0 - wild * 0.12;
				post += wild * vec3(0.80, 0.87, 1.0) * moon_path * 0.16 * glass;
				rail_light += wild * vec3(0.80, 0.87, 1.0) * rail_len * rail_core * 0.25;
			} else if (wild_scene == 24) {
				// Sparkle: tiny glints twinkling over the road.
				col += wild * CREAM * wild_sparkle(SCREEN_UV, ar, wild_t) * 0.9 * glass;
			} else if (wild_scene == 25) {
				// Tide: a slow wash of light rolling up the road and back, a soft crest at its edge.
				float reach = 1.0 - 0.85 * (0.5 - 0.5 * cos(wild_t * 1.4));
				float crest = exp(-pow((q - reach) / 0.05, 2.0));
				float wash = smoothstep(reach - 0.02, reach + 0.25, q);
				col += wild * mix(GOLD, CREAM, 0.6) * (crest * 0.30 + wash * 0.07) * glass;
				rail_light += wild * rail_light * crest * 1.5;
			} else if (wild_scene == 26) {
				// Halo: a soft ring of light breathing round the judgment bar.
				col += wild * CREAM * wild_halo(SCREEN_UV, ar, bar_screen, wild_t) * glass;
			} else if (wild_scene == 27) {
				// Petals: soft pink petals drifting down over the road (after the song's colours).
				post += wild * vec3(1.0, 0.70, 0.80) * wild_petals(SCREEN_UV, ar, wild_t) * 0.32;
			} else if (wild_scene == 28) {
				// Bubbles: rings of light rising over the road.
				col += wild * mix(GOLD, CREAM, 0.7) * wild_bubbles(SCREEN_UV, ar, wild_t) * 0.55;
			} else if (wild_scene == 29) {
				// Afterglow: a faint rose warmth on the far part of the road.
				post += wild * vec3(1.0, 0.50, 0.68) * 0.07 * glass * (1.0 - smoothstep(0.0, 0.8, q));
			} else if (wild_scene == 30) {
				// Echo: the hit note's lane glows, and soft pulses run up it from the bar, each fainter.
				float lane_glow = exp(-pow((lane - wild_origin) / 0.7, 2.0));
				float every = 1.1;
				float pulse_q = 1.0 - fract(wild_t / every) * 1.05;
				float fading = pow(0.6, floor(wild_t / every));
				float echo = exp(-pow((q - pulse_q) / 0.06, 2.0)) * fading;
				col += wild * CREAM * lane_glow * (echo * 0.55 + 0.10 * smoothstep(0.1, 1.0, q)) * glass;
			} else if (wild_scene >= 59) {
				// Highway: the road itself moves (highway_3d.gd wild_bend / wild_spread) or is repainted,
				// starting from the hit note's lane (wild_origin).
				float near_note = exp(-pow((lane - wild_origin) / 2.5, 2.0));
				if (wild_scene == 59 || wild_scene == 60) {
					// Sway, Twang: the rails and the road catch the light where the road swings furthest.
					float swing = abs(ssrg_bend_at(q)) / max(abs(ssrg_bend.x), 0.001);
					rail_light += wild * rail_light * swing * (wild_scene == 59 ? 2.0 : 2.6);
					col += wild * CREAM * swing * (0.10 + 0.12 * near_note) * glass * smoothstep(0.05, 0.4, q);
				} else if (wild_scene == 61) {
					// Swell: the rails flare as the road widens on the beat, a glow running up from the note.
					rail_light += wild * rail_light * wild_beat * 1.8;
					col += wild * CREAM * wave_up * (0.2 + 0.5 * near_note) * glass;
				} else if (wild_scene == 62) {
					// Lane surge: the note's lane lights first, then the lanes beside it one by one going
					// out, a surge racing up each to the far end (again on every beat while a hold lasts).
					float since_hit = wild_t < 1.0 / beats_per_second ? wild_t : fract(beat_now) / beats_per_second;
					float since = since_hit - floor(abs(lane - wild_origin) + 0.5) * 0.06;
					float in_lane = exp(-pow((fract(lane + 0.5) - 0.5) / 0.3, 2.0));
					float column = since > 0.0 ? exp(-since * 2.5) : 0.0;
					float surge = since > 0.0 ? exp(-pow((q - (1.0 - since * 2.2)) / 0.06, 2.0)) : 0.0;
					col += wild * mix(GOLD, CREAM, 0.4) * (column * 0.35 + surge * 0.9) * in_lane * glass * step(side, edge) * smoothstep(0.02, 0.2, q);
					rail_light += wild * rail_light * exp(-max(since_hit, 0.0) * 3.0) * 1.2;
				} else {
					// Dance floor: the road turns to tiles (a lane wide, half a beat long, running down with
					// the notes), each its own colour, lighting up in a diamond wave from the note's tile
					// and pulsing on the beat.
					float tile_lane = floor(lane + 0.5);
					float row = floor(beat * 2.0) - floor(beat_now * 2.0);
					float dist = abs(tile_lane - floor(wild_origin + 0.5)) + max(row, 0.0);
					float lit = step(dist, wild_t * 14.0);
					float fl = fract(lane + 0.5); float fr = fract(beat * 2.0);
					float tile = smoothstep(0.04, 0.12, fl) * smoothstep(0.96, 0.88, fl) * smoothstep(0.07, 0.18, fr) * smoothstep(0.93, 0.82, fr);
					float pick = wild_hash(tile_lane * 7.0 + floor(beat * 2.0) * 13.0);
					float glowing = 0.15 + 0.85 * step(0.45, pick) * (0.4 + 0.6 * wild_beat);
					col *= 1.0 - wild * 0.25;
					post += wild * wild_hue(pick * 3.0) * tile * lit * glowing * 0.42 * glass * step(side, edge) * smoothstep(0.03, 0.25, q);
				}
			} else if (wild_scene >= 31) {
				// Note focus: the part over the road of a scene starting from the hit note (the rest is
				// in the aura). The vivid ones keep their own colours (post).
				col *= 1.0 - wild * note_focus_dim(wild_scene);
				vec3 fx = wild * note_focus(wild_scene, SCREEN_UV, ar, note_screen, vanish_screen, wild_t, beat_now) * glass;
				if (note_focus_vivid(wild_scene)) post += fx; else col += fx;
				if (wild_scene == 33) rail_light += wild * rail_light * exp(-wild_t * 2.5) * 2.0;
				else if (wild_scene == 35) rail_light += wild * rail_light * note_lightning_flash(wild_t) * 1.2;
				else rail_light += wild * rail_light * 0.3;
			}
		}
	}
#endif
	col += rail_light;

	vec3 rgb = synk_turn(col, tone) + post;
	// See-through: the stage and the song's background show through the road (road_opacity);
	// its light (the bar, the edge lines, the glow toward the player) keeps its full strength.
	float road = glass * mix(0.8, 1.0, max(inside_bar, rise)) * road_opacity;
	float light = clamp(max(col.r, max(col.g, col.b)) * 2.5 - 0.25, 0.0, 1.0);
	float a = max(road, light * glass);
	// The judgment bar's front face: the bar is a slab, its edge standing below the near rim (its
	// ends upright, at the near rim's width), brightest just under the rim and darkening toward its foot,
	// with a soft contact shadow on the road below it. It builds in with the bar's panel. Drawn before
	// the bar's art, so it runs up under the rim with no gap.
	if (use_bar_art && bar_face > 0.0) {
		float tb = (dz + bar_half) / (2.0 * bar_half);
		float f = (tb - 1.0) / bar_face;   // 0 at the near rim, 1 at the face's foot
		if (f > -0.2 && f < 1.1 + BAR_FACE_SHADOW) {
			// Its ends run under the rails, as the bar's do.
			float across = smoothstep(bar_reach + 0.004, bar_reach - 0.004, abs(lane / edge));
			float faa = zaa / (2.0 * bar_half * bar_face);
			float built = smoothstep(0.50, 0.74, build);
			float on_face = smoothstep(-0.12 - faa, -0.12 + faa, f) * smoothstep(1.0 + faa, 1.0 - faa, f) * across * built;
			float lip = exp(-pow(max(f, 0.0) / 0.15, 2.0));
			vec3 face_light = synk_turn(RIM_LIGHT, tone);
			vec3 face_c = face_light * (mix(0.42, 0.09, pow(clamp(f, 0.0, 1.0), 0.8)) + lip * 0.30);
			// While a hold or slide is held its lip pulses with the bar.
			face_c += synk_turn(BAR_HOLD_LIGHT, tone) * lip * bar_hold * (0.35 + 0.65 * pow(1.0 - fract(beat_now), 2.0)) * 0.8;
			rgb = face_c * on_face + rgb * (1.0 - on_face);
			a = on_face + a * (1.0 - on_face);
			float sh = (1.0 - smoothstep(1.0, 1.0 + BAR_FACE_SHADOW, f)) * smoothstep(1.0 - faa, 1.0 + faa, f) * across * built * 0.6;
			rgb *= 1.0 - sh;
			a = sh + a * (1.0 - sh);
		}
	}
	if (use_bar_art) {
		// t: 0 on the bar's far side, 1 on its near side (past either end it carries on, for the
		// corner glows). s: -1 and 1 on the road's two edges at this row.
		float t = (dz + bar_half) / (2.0 * bar_half);
		float v = mix(bar_art_frame.x, bar_art_frame.y, t);
		float left = mix(bar_art_frame.z, bar_art_frame.w, t);
		float s = lane / edge;
		if (bar_art_hangs && t > 1.0) {
			// Across, measured against the road at the bar's near edge, not this row.
			float qf = 1.0 + (bar_center + bar_half) / ssrg_warp.z;
			float wf = ssrg_width(min(qf, 1.6));
			s = (canvas.x - ssrg_bend_at(qf)) / (lane_step * wf) / edge;
			left = bar_art_frame.w;
		}
		// The bar stops a little inside the road's edges, so the rails run over its ends.
		vec2 uv = vec2(0.5 + s / bar_reach * (0.5 - left), v);
		// Off the art (most of the road) the bar adds nothing: everything below is multiplied by its
		// alpha, 0 there. So only the bar's own pixels run it: it samples its maps nine times. The
		// samples take the derivatives from here, outside the branch, as the whole road had them.
		vec2 uv_dx = dFdx(uv);
		vec2 uv_dy = dFdy(uv);
		if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
		vec4 art = textureGrad(bar_art, uv, uv_dx, uv_dy);
		// Its gold takes the song's colours like the road and rails (as painted with no cover palette).
		art.rgb = synk_turn(art.rgb, tone);
		vec3 rim_light = synk_turn(RIM_LIGHT, tone);
		vec3 hold_light = synk_turn(BAR_HOLD_LIGHT, tone);
		// The bar's surface between its rims (its far rim and front lip are the art's own).
		float face = step(0.0, t) * step(t, 1.0);
		float rim = 0.0;
		if (use_bar_maps) {
			vec2 ts = 1.0 / vec2(textureSize(bar_maps, 0));
			vec4 mp = textureGrad(bar_maps, uv, uv_dx, uv_dy);
			rim = mp.r;
			float h = mp.g;
			// The bevels: a normal from the height, lit from the far end of the road and above.
			float hl = textureGrad(bar_maps, uv - vec2(ts.x * 2.0, 0.0), uv_dx, uv_dy).g;
			float hr = textureGrad(bar_maps, uv + vec2(ts.x * 2.0, 0.0), uv_dx, uv_dy).g;
			float hf = textureGrad(bar_maps, uv - vec2(0.0, ts.y * 1.5), uv_dx, uv_dy).g;
			float hn = textureGrad(bar_maps, uv + vec2(0.0, ts.y * 1.5), uv_dx, uv_dy).g;
			vec3 n = normalize(vec3((hl - hr) * 5.0, (hf - hn) * 5.0, 1.0));
			vec3 sun = normalize(vec3(0.0, -0.55, 0.85));
			float shade = clamp(dot(n, sun) / sun.z, 0.35, 1.7);
			// The recess: the rim beside the panel shades it, most from the far side.
			float far_rim = max(textureGrad(bar_maps, uv - vec2(0.0, ts.y * 7.0), uv_dx, uv_dy).g, textureGrad(bar_maps, uv - vec2(0.0, ts.y * 14.0), uv_dx, uv_dy).g);
			float side_rim = max(textureGrad(bar_maps, uv - vec2(ts.x * 14.0, 0.0), uv_dx, uv_dy).g, textureGrad(bar_maps, uv + vec2(ts.x * 14.0, 0.0), uv_dx, uv_dy).g);
			float hollow = smoothstep(0.03, 0.30, far_rim - h) * 0.55 + smoothstep(0.03, 0.30, side_rim - h) * 0.25;
			art.rgb *= shade * (1.0 - hollow * (1.0 - rim));
			// The road's own light falls on the panel, so the bar brightens and fades with the road.
			art.rgb += rgb * 0.55 * (1.0 - rim);
		} else if (bar_art_sunk) {
			// Nothing below the front lip: the recess's near edge is flush with the road.
			art *= 1.0 - smoothstep(1.0, 1.015, t);
			// The road's edge shades the recess just inside the far rim, and a little at its ends.
			float back = smoothstep(0.02, 0.05, t) * (1.0 - smoothstep(0.05, 0.30, t));
			float ends = smoothstep(0.86, 0.99, abs(s));
			art.rgb *= 1.0 - face * clamp(back * 0.62 + ends * 0.30, 0.0, 0.75);
		}
		// While a hold or slide is held the bar pulses on the beat: its rim (its mask, else the art's
		// bright metal) brightens and a warm light washes over its panel, fading through each beat.
		float art_lum = dot(art.rgb, vec3(0.299, 0.587, 0.114));
		float metal = use_bar_maps ? rim : smoothstep(0.30, 0.65, art_lum);
		float throb = bar_hold * (0.35 + 0.65 * pow(1.0 - fract(beat_now), 2.0));
		art.rgb += (rim_light * metal * 1.2 + hold_light * (1.0 - metal) * face * 0.22) * throb * art.a;
		// The entrance: the rims draw out from the bar's middle to both ends (a bright head leading),
		// the panel fades in behind them, then the lock-in flash and the wave of light.
		float drawn = ease3((build - 0.45) / 0.25);
		float across_bar = abs(s) / bar_reach;
		float rim_shown = smoothstep(drawn + 0.012, drawn - 0.012, across_bar);
		float panel_shown = smoothstep(0.50, 0.74, build);
		float rim_head = exp(-pow((across_bar - drawn) / 0.02, 2.0)) * smoothstep(0.43, 0.47, build) * (1.0 - smoothstep(0.66, 0.74, build)) * metal;
		art.rgb += rim_light * (rim_head * 1.8 + metal * lock * 1.8) * art.a + hold_light * wave * 0.35 * face * art.a;
		art.a *= mix(panel_shown, max(rim_shown * step(0.45, build), rim_head), metal);
		// Go wild: the bar's rims flare with the scene.
#ifndef WILD_NONE
		if (wild > 0.0) {
			vec3 bar_flare;
			if (wild_scene == 0) bar_flare = rim_light * metal * (0.3 + 0.6 * wild_beat);
			else if (wild_scene == 1) bar_flare = rim_light * metal * (0.4 + 1.8 * wild_beat) + hold_light * (1.0 - metal) * face * 0.3 * wild_beat;
			else if (wild_scene == 2) bar_flare = wild_hue(wild_t * 0.9) * (metal * (0.6 + 2.2 * wild_beat) + (1.0 - metal) * face * 0.35 * wild_beat);
			else if (wild_scene == 3) bar_flare = rim_light * metal * (0.3 + 0.9 * wild_beat);
			else if (wild_scene == 4) bar_flare = rim_light * metal * (0.4 + 1.4 * exp(-wild_t * 3.0));
			else if (wild_scene == 33 || wild_scene == 35 || wild_scene == 38 || wild_scene == 58) bar_flare = rim_light * metal * (0.4 + 1.6 * exp(-wild_t * 3.0));
			else if (wild_scene >= 21) bar_flare = rim_light * metal * (0.15 + 0.30 * wild_beat);   // the subtle ones: a gentle shine
			else bar_flare = rim_light * metal * (0.3 + 1.0 * wild_beat);
			art.rgb += wild * bar_flare * art.a;
		}
#endif
		// Over the road (premultiplied).
		rgb = art.rgb * art.a + rgb * (1.0 - art.a);
		a = art.a + a * (1.0 - art.a);
		// The rails stay on top: their light, which the bar covered, laid back over it.
		rgb += synk_turn(rail_light, tone) * art.a;
		}
	}
	// The rails' shadow, then the rails themselves, laid over the road and the bar.
	rgb *= 1.0 - rail_shadow;
	a = rail_shadow + a * (1.0 - rail_shadow);
	vec3 inner_rgb = synk_turn(inner_light, tone);
	rgb += inner_rgb;
	a += (1.0 - a) * clamp(max(inner_rgb.r, max(inner_rgb.g, inner_rgb.b)) * 2.5, 0.0, 1.0);
	vec3 tube_rgb = synk_turn(tube_body * mix(vec3(1.0), rail_col, 0.35) * (0.55 + 0.45 * rise) + rail_light, tone);
	rgb = tube_rgb * tube_cov + rgb * (1.0 - tube_cov);
	a = tube_cov + a * (1.0 - tube_cov);
	ALBEDO = rgb * reveal;
	ALPHA = a * reveal;
}
