shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// SYNK stage "Aura", after the highway design guide's upper layers, on black. The player picks
// the animation (style): the arc ribbons below, sun rings, light dust, aurora or ember skyline.
//   - Arc ribbons: soft silk ribbons of amber light that flow in slow S-curves beside the
//     rails, each a fine bright line with a veil trailing off one side.
//   - Background vignette: a low gray haze in the bottom corners.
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
// The Horizon road's entrance (0..1, 1 once played): the road builds from the player up to its far
// end, so the dark under it is drawn only where it has built (as synk_horizon_floor.gdshader).
uniform float road_build = 1.0;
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

float road_front(float b) {
	float x = clamp((b - 0.12) / 0.40, 0.0, 1.0);
	return mix(1.3, -0.02, 1.0 - pow(1.0 - x, 3.0));
}
uniform vec3 tone = vec3(0.0, 1.0, 1.0);   // SYNK mode adaptive colours
// The song's gameplay background (or its blurred album art) under the stage, blended in: dimmed
// and faded toward the road and the screen's edges so the notes stay clear, a touch less
// saturated, with the stage's light (ribbons, dust, glows) added on top. Off: plain black.
uniform bool photo_on = false;
uniform sampler2D photo : source_color, filter_linear_mipmap, repeat_disable;
uniform float photo_aspect = 1.7778;
const float PHOTO_LEVEL = 0.3;      // its brightness behind the stage
const float PHOTO_SATURATION = 0.8;
const float PHOTO_UNDER_ROAD = 0.35; // its strength under the see-through road
vec3 backdrop_photo(vec2 at) {
	// Fill the screen without stretching, cropping whatever sticks out.
	vec2 fit = photo_aspect > aspect ? vec2(aspect / photo_aspect, 1.0) : vec2(1.0, photo_aspect / aspect);
	vec3 c = texture(photo, (at - 0.5) * fit + 0.5).rgb;
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(grey), c, PHOTO_SATURATION);
	// Darker toward the screen's edges, its top (the score and life) and its bottom (the judgment
	// line and the hands).
	vec2 v = (at - vec2(0.5, 0.42)) * vec2(aspect / 1.7778, 1.0);
	float vignette = smoothstep(0.95, 0.25, length(v));
	float floor_fade = mix(1.0, 0.55, smoothstep(0.55, 1.0, at.y)) * mix(0.6, 1.0, smoothstep(0.0, 0.3, at.y));
	return c * PHOTO_LEVEL * mix(0.45, 1.0, vignette) * floor_fade;
}
// Which animation (main.gd SYNK_BACKDROPS): 0 waves (the arc ribbons), 1 sun rings,
// 2 light dust, 3 aurora, 4 ember skyline, 5 sun rings and light dust together.
uniform int style = 0;
// 7..11: the stage pieces behind the highway (see below). hit is 1 on each successful hit and
// fades out; hit_x is where on screen it landed.
uniform float beats_total = 0.0;   // beats since the chart's start (beat is its fraction)
float beat_count(float offset) { return beats_total + offset * 0.37; }
uniform float hit = 0.0;
uniform float hit_x = 0.5;
#include "res://scripts/synk_tone.gdshaderinc"
global uniform float synk_time;
#include "res://scripts/synk_stage_mask.gdshaderinc"

const vec3 AMBER = vec3(1.0, 0.55, 0.18);
const vec3 EMBER = vec3(0.80, 0.30, 0.08);
// The horizon and corner haze: a neutral gray (not turned to the song's colours).
const vec3 HAZE = vec3(0.15, 0.15, 0.16);
const vec3 WARM = vec3(1.0, 0.86, 0.62);
const int RIBBONS = 4;

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float hash2(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }

// --- The stage pieces behind the highway (styles 7..11) ---------------------------------------
// Each is placed in the open stage beside the highway (the vanishing point sits under the album
// cover, so they are centred lower and drawn large): p is the screen from the piece's centre,
// aspect-correct, y down, scaled to the piece.
//   7 Event Horizon     a black hole sits where the road ends: a tilted accretion disc of plasma
//                       whirls round it, lensed into an arc over the top; the bass swells the
//                       disc and every hit sends a flare racing round it
//   8 Cathedral         vast shafts of light fan up from behind the horizon like a cathedral's
//                       windows, sweeping slowly; each beat lights a new shaft and the combo
//                       opens more of them
//   9 Orbital           giant planetary rings cross the sky at different tilts, dust streaming
//                       round them; a hit launches a comet round its ring
//   10 Neon Ridges      a mirrored range of wireframe mountains on the horizon whose peaks rise
//                       and fall with the bass and the melody, under a field of stars
//   11 Cymatic Bloom    a vast mandala of standing waves (Chladni figures) blooms behind the
//                       horizon, its pattern changing on every beat; hits ripple its petals

// The calm backgrounds (styles 20 to 36, main.gd SYNK_BACKDROPS): quiet light that moves slowly and
// answers the music only a little. Warm by default; the song's colours turn them (synk_turn).
float calm_noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = wild_cell_hash(i); float b = wild_cell_hash(i + vec2(1.0, 0.0));
	float c = wild_cell_hash(i + vec2(0.0, 1.0)); float d = wild_cell_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float calm_fbm(vec2 p) {
	float v = 0.0; float amp = 0.5;
	for (int i = 0; i < 4; i++) { v += amp * calm_noise(p); p = p * 2.02 + vec2(11.0, 7.0); amp *= 0.5; }
	return v;
}
vec3 calm_piece(int which, vec2 at, float kick) {
	float t = synk_time;
	vec2 p = vec2(at.x * aspect, at.y);
	vec3 col = vec3(0.0);
	if (which == 20) {
		// Mist: soft fog drifting slowly, two layers at different speeds.
		float m = calm_fbm(p * 1.6 + vec2(t * 0.03, t * 0.008));
		float m2 = calm_fbm(p * 2.8 - vec2(t * 0.05, 0.0) + 5.0);
		col += vec3(0.95, 0.62, 0.36) * (smoothstep(0.38, 0.8, m) * 0.26 + smoothstep(0.45, 0.85, m2) * 0.14) * (0.85 + 0.2 * bass);
	} else if (which == 21) {
		// Starfield: sparse stars twinkling, drifting slowly sideways, a faint haze behind them.
		for (int layer = 0; layer < 2; layer++) {
			float fl = float(layer);
			vec2 s = p * (40.0 + fl * 30.0) + vec2(t * (0.4 + fl * 0.5), 0.0);
			vec2 cell = floor(s); vec2 f = fract(s) - 0.5;
			float h = hash2(cell + fl * 31.0);
			if (h > 0.92) {
				vec2 off = (vec2(hash2(cell + 3.0), hash2(cell + 9.0)) - 0.5) * 0.6;
				float tw = 0.5 + 0.5 * sin(t * (1.0 + 3.0 * hash2(cell + 5.0)) + h * 40.0);
				col += vec3(0.95, 0.92, 1.0) * exp(-dot(f - off, f - off) * 90.0) * (0.35 + 0.65 * tw) * (0.9 - fl * 0.35);
			}
		}
		col += vec3(0.45, 0.4, 0.7) * smoothstep(0.55, 0.85, calm_fbm(p * 1.2 + t * 0.01)) * 0.1;
	} else if (which == 22) {
		// Embers: a few warm sparks rising slowly from below and fading as they climb.
		vec2 s = p * 9.0 + vec2(0.0, t * 0.5);
		s.x += sin(s.y * 0.7 + t * 0.4) * 0.3;
		vec2 cell = floor(s); vec2 f = fract(s);
		float h = hash2(cell);
		if (h > 0.7) {
			vec2 spot = vec2(0.3 + 0.4 * hash2(cell + 2.0), 0.3 + 0.4 * hash2(cell + 4.0));
			float d2 = dot(f - spot, f - spot);
			float flick = 0.6 + 0.4 * sin(t * (3.0 + 4.0 * h) + h * 20.0);
			col += vec3(1.0, 0.55, 0.2) * (exp(-d2 * 900.0) + exp(-d2 * 120.0) * 0.25) * flick * smoothstep(0.0, 0.9, at.y);
		}
		col += vec3(0.6, 0.22, 0.06) * smoothstep(0.55, 1.0, at.y) * 0.12;
	} else if (which == 23) {
		// Silk: soft ribbons of light flowing slowly across the stage, each with a sheen along its fold,
		// a little brighter on the beat.
		for (int i = 0; i < 4; i++) {
			float fi = float(i);
			float y = 0.22 + fi * 0.19 + 0.07 * sin(p.x * (1.1 + fi * 0.3) + t * (0.15 + fi * 0.04) + fi * 1.7) + 0.03 * sin(p.x * 3.1 - t * 0.2 + fi);
			float width = 0.05 + 0.025 * sin(p.x * 1.5 + t * 0.1 + fi * 2.0);
			float band = exp(-pow((at.y - y) / width, 2.0));
			float sheen = 0.55 + 0.45 * sin(p.x * 2.2 - t * 0.3 + fi * 2.4);
			col += mix(vec3(1.0, 0.72, 0.45), vec3(1.0, 0.88, 0.7), sheen) * band * sheen * 0.13 * (0.9 + 0.15 * kick);
		}
	} else if (which == 24) {
		// Bokeh: big soft out-of-focus lights drifting slowly, pulsing faintly on the beat.
		for (int i = 0; i < 12; i++) {
			float fi = float(i);
			vec2 c = vec2(fract(hash(fi) + t * (0.004 + 0.006 * hash(fi + 7.0))) * aspect, 0.1 + 0.85 * hash(fi + 3.0) + 0.03 * sin(t * 0.3 + fi));
			float r = 0.05 + 0.08 * hash(fi + 11.0);
			float d = length(p - c);
			float disc = smoothstep(r, r * 0.85, d);
			float rim = exp(-pow((d - r * 0.92) / (r * 0.08), 2.0));
			vec3 tint = mix(vec3(1.0, 0.7, 0.4), vec3(1.0, 0.9, 0.7), hash(fi + 5.0));
			col += tint * (disc * 0.07 + rim * 0.06) * (0.85 + 0.25 * kick);
		}
	} else if (which == 25) {
		// Dusk: a calm sky from deep violet above to warm amber at the horizon, faint rays from it.
		vec2 h = (at - vanish) * vec2(aspect, 1.0);
		vec3 sky = mix(vec3(0.95, 0.5, 0.25), vec3(0.18, 0.1, 0.32), smoothstep(-0.05, 0.75, at.y - vanish.y));
		col += sky * 0.17;
		float rays = pow(max(0.0, cos(atan(h.x, h.y + 0.001) * 7.0 + 0.2 * sin(t * 0.1))), 14.0) * exp(-length(h) * 1.6);
		col += vec3(1.0, 0.75, 0.45) * (rays * 0.05 + exp(-length(h) * 3.0) * 0.12) * (0.9 + 0.2 * bass);
	} else if (which == 26) {
		// Contours: faint topographic lines flowing slowly, like a map of the music.
		float f = calm_fbm(p * 1.4 + vec2(t * 0.02, t * 0.01));
		float v = f * 14.0;
		float lines = 1.0 - smoothstep(0.0, max(fwidth(v) * 1.3, 0.02), 0.5 - abs(fract(v) - 0.5));
		col += vec3(1.0, 0.78, 0.5) * lines * 0.16 * (0.85 + 0.2 * bass);
	} else if (which == 27) {
		// Nebula: a soft two-tone cloud swirling very slowly.
		vec2 q = p * 1.3 + vec2(t * 0.015, -t * 0.01);
		float warp = calm_fbm(q * 0.8 + t * 0.02);
		float n = calm_fbm(q + warp * 1.4);
		vec3 tint = mix(vec3(0.85, 0.35, 0.55), vec3(0.95, 0.65, 0.35), smoothstep(0.3, 0.7, warp));
		col += tint * smoothstep(0.32, 0.8, n) * 0.45 * (0.9 + 0.15 * bass);
	} else if (which == 28) {
		// Waves: thin lines of sound flowing sideways, rising a little with the music.
		for (int i = 0; i < 5; i++) {
			float fi = float(i);
			float y = 0.2 + fi * 0.15 + (0.02 + 0.03 * mids) * sin(p.x * (4.0 + fi) - t * (0.6 + fi * 0.15) + fi * 1.3);
			col += vec3(1.0, 0.8, 0.55) * exp(-pow((at.y - y) / 0.004, 2.0)) * (0.16 - fi * 0.015);
		}
	} else if (which == 29) {
		// Grid: a faint perspective grid floor fading into the distance, scrolling slowly toward you.
		float below = at.y - vanish.y;
		if (below > 0.02) {
			float depth = 0.25 / below;
			vec2 g = vec2((at.x - vanish.x) * aspect * depth * 5.0, depth * 2.5 + t * 0.6);
			vec2 w = abs(fract(g) - 0.5);
			// Lines about two pixels wide however far away; they fade before they crowd at the horizon.
			vec2 fw = fwidth(g) * 2.0;
			float line = max(smoothstep(0.5 - fw.x, 0.5, w.x), smoothstep(0.5 - fw.y, 0.5, w.y));
			float crowd = 1.0 - smoothstep(0.08, 0.3, max(fw.x, fw.y));
			col += vec3(1.0, 0.7, 0.45) * line * crowd * 0.3 * smoothstep(0.03, 0.35, below);
		}
	} else if (which == 30) {
		// Rings: faint rings expanding slowly from the road's far end.
		vec2 h = (at - vanish) * vec2(aspect, 1.0);
		float r = length(h);
		float wave = fract(r * 3.0 - t * 0.15);
		col += vec3(1.0, 0.78, 0.5) * exp(-pow((wave - 0.5) / 0.03, 2.0)) * exp(-r * 1.2) * 0.2 * (0.9 + 0.2 * kick);
	} else if (which == 31) {
		// Petals: a few soft petals drifting down, swaying and turning.
		vec2 s = p * 4.0 + vec2(sin(t * 0.3) * 0.5, -t * 0.35);
		vec2 cell = floor(s); vec2 f = fract(s) - 0.5;
		float h = wild_cell_hash(cell);
		if (h > 0.62) {
			float turn = t * (0.5 + h) + h * 20.0;
			vec2 r = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * (f - (vec2(wild_cell_hash(cell + 3.0), wild_cell_hash(cell + 7.0)) - 0.5) * 0.4);
			float petal = smoothstep(1.0, 0.55, length(r * vec2(5.0, 9.0)));
			col += mix(vec3(1.0, 0.6, 0.7), vec3(1.0, 0.85, 0.75), h) * petal * 0.3;
		}
	} else if (which == 32) {
		// Lanterns: warm lanterns floating slowly upward, flickering softly.
		vec2 s = p * 4.0 + vec2(0.0, t * 0.12);
		s.x += sin(s.y * 0.6 + t * 0.2) * 0.25;
		vec2 cell = floor(s); vec2 f = fract(s) - 0.5;
		float h = wild_cell_hash(cell + 11.0);
		if (h > 0.55) {
			// Kept near the cell's middle, with a glow that is gone before the cell's edge (no boxes).
			vec2 off = (vec2(wild_cell_hash(cell + 2.0), wild_cell_hash(cell + 5.0)) - 0.5) * 0.3;
			vec2 d = (f - off) * vec2(1.0, 0.8);
			float body = smoothstep(0.13, 0.1, max(abs(d.x), abs(d.y) * 0.8));
			float glow = exp(-dot(d, d) * 45.0);
			float flicker = 0.8 + 0.2 * sin(t * (2.0 + 3.0 * h) + h * 30.0);
			col += vec3(1.0, 0.6, 0.25) * (body * 0.35 + glow * 0.18) * flicker * smoothstep(0.05, 0.5, at.y);
		}
	} else if (which == 33) {
		// Caustics: gentle ripples of light, as if through water.
		// A web of bright threads that wobbles slowly (two warped grids of light, overlaid).
		float c = 0.0;
		for (int i = 0; i < 2; i++) {
			float fi = float(i);
			vec2 q = p * (3.5 + fi * 1.5);
			q += vec2(sin(q.y * 1.7 + t * 0.4 + fi * 2.0), cos(q.x * 1.5 - t * 0.35 + fi)) * 0.5;
			q += vec2(sin(q.y * 0.9 - t * 0.2), cos(q.x * 0.8 + t * 0.25)) * 0.4;
			c += 1.0 / (1.0 + 40.0 * abs(sin(q.x * 3.14159) * sin(q.y * 3.14159)));
		}
		col += vec3(0.95, 0.82, 0.62) * c * 0.11 * (0.9 + 0.15 * bass);
	} else if (which == 34) {
		// Snow: light snowfall in two layers, drifting.
		for (int layer = 0; layer < 2; layer++) {
			float fl = float(layer);
			vec2 s = p * (8.0 + fl * 6.0) + vec2(sin(t * 0.4 + fl) * 0.6, -t * (0.6 + fl * 0.4));
			vec2 cell = floor(s); vec2 f = fract(s) - 0.5;
			float h = wild_cell_hash(cell + fl * 19.0);
			if (h > 0.72) {
				vec2 off = (vec2(wild_cell_hash(cell + 4.0), wild_cell_hash(cell + 8.0)) - 0.5) * 0.6;
				float d2 = dot(f - off, f - off);
				col += vec3(0.95, 0.95, 1.0) * (exp(-d2 * 300.0) * 0.5 + exp(-d2 * 60.0) * 0.08) * (1.0 - fl * 0.35);
			}
		}
	} else if (which == 35) {
		// Curtains: soft vertical folds of light swaying slowly, like a theatre curtain lit from above.
		float fold = sin(p.x * 9.0 + sin(at.y * 2.0 + t * 0.3) * 0.8 + sin(p.x * 2.0 + t * 0.15) * 2.0);
		float light = pow(0.5 + 0.5 * fold, 3.0) * smoothstep(1.0, 0.0, at.y) * smoothstep(0.0, 0.15, at.y);
		col += vec3(1.0, 0.7, 0.5) * light * 0.16 * (0.9 + 0.15 * kick);
	} else if (which == 36) {
		// Constellation: faint stars, each joined to a neighbour by a thin line, twinkling.
		vec2 s = p * 5.0;
		vec2 cell = floor(s);
		float stars = 0.0; float lines = 0.0;
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 c = cell + vec2(float(i), float(j));
				vec2 star = c + 0.2 + 0.6 * vec2(wild_cell_hash(c), wild_cell_hash(c + 9.0));
				float tw = 0.5 + 0.5 * sin(t * (0.8 + wild_cell_hash(c + 3.0) * 2.0) + wild_cell_hash(c) * 30.0);
				stars += exp(-dot(s - star, s - star) * 140.0) * (0.5 + 0.5 * tw);
				// A line to the next star along, for some of them.
				if (wild_cell_hash(c + 21.0) > 0.55) {
					vec2 nc = c + vec2(1.0, wild_cell_hash(c + 5.0) > 0.5 ? 1.0 : 0.0);
					vec2 other = nc + 0.2 + 0.6 * vec2(wild_cell_hash(nc), wild_cell_hash(nc + 9.0));
					vec2 ab = other - star; vec2 ap = s - star;
					float k = clamp(dot(ap, ab) / dot(ab, ab), 0.0, 1.0);
					lines += exp(-pow(length(ap - ab * k) / 0.012, 2.0)) * 0.35;
				}
			}
		}
		col += vec3(0.95, 0.88, 0.75) * (stars * 0.6 + lines * 0.2);
	}
	return col;
}
vec3 stage_piece(int which, vec2 at, float kick, float lift) {
	vec3 col = vec3(0.0);
	vec2 centre = which == 8 ? vec2(0.5, 1.08) : (which == 10 ? vec2(0.5, 0.56) : vec2(0.5, 0.42));
	float zoom = which == 10 ? 1.0 : (which == 8 ? 0.6 : 0.55);
	vec2 p = (at - centre) * vec2(aspect, 1.0) * zoom;
	float t = synk_time;
	float r = length(p);
	float a = atan(p.y, p.x);
	if (which == 7) {
		// The disc, seen tilted: an ellipse round the hole.
		vec2 d = vec2(p.x, p.y * 3.2);
		float dr = length(d);
		float ang = atan(d.y, d.x);
		float swirl = 0.5 + 0.5 * sin(ang * 3.0 - t * 2.2 + log(dr + 0.05) * 6.0);
		float disc = exp(-pow((dr - (0.34 + 0.05 * bass)) / (0.11 + 0.03 * bass), 2.0));
		float front = smoothstep(-0.02, 0.04, p.y);   // the near half passes in front of the hole
		vec3 plasma = mix(vec3(1.0, 0.45, 0.15), vec3(1.0, 0.85, 0.6), swirl);
		col += plasma * disc * (0.35 + 0.65 * swirl) * (0.7 + 0.3 * front) * (0.6 + 0.4 * lift);
		// Light bent over the top of the hole: a thin arc.
		float lens = exp(-pow((r - 0.19) / 0.012, 2.0)) * smoothstep(0.05, -0.12, p.y);
		col += vec3(1.0, 0.7, 0.4) * lens * (0.8 + 0.6 * kick);
		// The hole: pure black inside its shadow, with a bright photon ring.
		col *= smoothstep(0.13, 0.16, r);
		col += vec3(1.0, 0.9, 0.75) * exp(-pow((r - 0.155) / 0.006, 2.0)) * (0.9 + 0.5 * kick);
		// A flare racing round the disc after each hit.
		float fa = mod(ang - (1.0 - hit) * 9.0 - hit_x * 6.0, 6.2831853);
		col += vec3(1.0, 0.95, 0.85) * disc * exp(-pow(min(fa, 6.2831853 - fa) / 0.25, 2.0)) * hit * 2.5;
		col += vec3(0.6, 0.25, 0.08) * exp(-r * 3.0) * 0.25;
	} else if (which == 8) {
		if (p.y < 0.05) {
			float fan = a + 1.5707963;   // 0 straight up
			float shafts = 0.0;
			for (int i = 0; i < 9; i++) {
				float fi = float(i);
				if (fi > 3.0 + energy * 6.0) break;
				float centre = (hash(fi + 3.0) - 0.5) * 2.4 + 0.25 * sin(t * (0.12 + 0.05 * hash(fi)) + fi);
				float w = 0.03 + 0.05 * hash(fi + 9.0);
				float lit = 0.4 + 0.6 * exp(-fract(beat_count(fi)) * 3.0);
				shafts += exp(-pow((fan - centre) / w, 2.0)) * lit * (0.6 + 0.4 * hash(fi + 1.0));
			}
			float rise = smoothstep(0.05, -0.02, p.y) * exp(-r * 1.3);
			col += mix(vec3(1.0, 0.6, 0.25), vec3(1.0, 0.92, 0.75), shafts * 0.5) * shafts * rise * (0.55 + 0.45 * lift);
			// Dust drifting in the shafts.
			float dust = step(0.985, hash2(floor(at * vec2(260.0, 160.0)) + floor(t * 2.0)));
			col += vec3(1.0, 0.9, 0.7) * dust * shafts * rise * 2.0;
		}
		col += vec3(1.0, 0.55, 0.2) * exp(-pow(p.y / 0.035, 2.0)) * exp(-abs(p.x) * 1.2) * (0.35 + 0.3 * kick + 0.5 * hit);
	} else if (which == 9) {
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float tilt = -0.35 + fi * 0.32;
			float c = cos(tilt), s = sin(tilt);
			vec2 rp = vec2(c * p.x + s * p.y, -s * p.x + c * p.y);
			vec2 e = vec2(rp.x, rp.y * (3.0 + fi * 1.4));
			float er = length(e);
			float radius = 0.55 + fi * 0.28;
			float ring = exp(-pow((er - radius) / (0.010 + 0.004 * fi), 2.0));
			float ang = atan(e.y, e.x);
			float stream = 0.5 + 0.5 * sin(ang * (40.0 + fi * 13.0) - t * (1.5 + fi));
			col += mix(vec3(1.0, 0.6, 0.3), vec3(0.75, 0.8, 1.0), fi / 2.0) * ring * (0.25 + 0.5 * stream) * (0.6 + 0.4 * lift);
			// A comet round this ring after a hit.
			float ca = mod(ang - (1.0 - hit) * 7.0 - fi * 2.0, 6.2831853);
			col += vec3(1.0, 0.95, 0.85) * ring * exp(-ca * 2.5) * hit * 3.0;
		}
		// The planet they circle, low on the horizon.
		float planet = smoothstep(0.215, 0.205, length(p - vec2(0.0, 0.03)));
		col *= 1.0 - planet;
		col += vec3(0.9, 0.45, 0.2) * planet * smoothstep(0.25, -0.2, p.y - p.x * 0.6) * 0.25;
		col += vec3(1.0, 0.7, 0.4) * exp(-pow((length(p - vec2(0.0, 0.03)) - 0.21) / 0.008, 2.0)) * 0.6;
	} else if (which == 10) {
		// Stars.
		vec2 cell = floor(at * vec2(aspect * 90.0, 90.0));
		float star = step(0.992, hash2(cell)) * (0.5 + 0.5 * sin(t * 3.0 + hash2(cell + 7.0) * 30.0));
		col += vec3(0.9, 0.85, 1.0) * star * smoothstep(0.0, -0.1, p.y) * 0.8;
		// Ridges: a few layers of peaks along the horizon, mirrored across the middle.
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float x = abs(p.x) * (5.0 + fi * 3.0) + fi * 11.0;
			float peaks = abs(fract(x) - 0.5) * 2.0;
			float hgt = (0.12 + 0.16 * hash(floor(x) + fi * 31.0)) * (1.0 - peaks) * (0.6 + 0.9 * (fi == 0.0 ? bass : mids) + 0.25 * kick);
			float ridge = -hgt * (1.0 - fi * 0.25) * smoothstep(0.0, 0.25, abs(p.x));
			float line = exp(-pow((p.y - ridge) / 0.003, 2.0));
			float fill = step(ridge, p.y) * step(p.y, 0.0);
			vec3 neon = mix(vec3(1.0, 0.3, 0.6), vec3(1.0, 0.65, 0.2), fi / 2.0);
			col *= 1.0 - fill * 0.85;
			col += neon * line * (0.9 - fi * 0.2) * (0.7 + 0.5 * hit);
			// Wireframe: lines down the slopes.
			float rib = exp(-pow(fract(x * 2.0) - 0.5, 2.0) / 0.0008) * fill;
			col += neon * rib * 0.25;
		}
		col += vec3(1.0, 0.4, 0.5) * exp(-pow(p.y / 0.02, 2.0)) * (0.4 + 0.3 * kick);
	} else if (which == 11) {
		float k = floor(beat_count(0.0));
		float m = 3.0 + mod(k, 4.0), n = 5.0 + mod(k * 3.0, 5.0);
		float blend = smoothstep(0.0, 0.35, fract(beat_count(0.0)));
		vec2 u = p * 2.4;
		float ch = cos(m * 3.14159 * u.x) * cos(n * 3.14159 * u.y) - cos(n * 3.14159 * u.x) * cos(m * 3.14159 * u.y);
		float ring_r = r * (14.0 + 3.0 * mod(k, 3.0)) - t * 2.0;
		float petals = cos(a * (6.0 + 2.0 * mod(k, 3.0)) + sin(ring_r) * 0.6 - hit * 4.0);
		float field = mix(abs(petals * cos(ring_r)), abs(ch), blend * 0.5);
		float lines = exp(-field * field / 0.004);
		float fade = smoothstep(0.85, 0.15, r) * smoothstep(0.02, 0.08, r);
		col += mix(vec3(1.0, 0.5, 0.2), vec3(1.0, 0.85, 0.6), smoothstep(0.6, 0.1, r)) * lines * fade * (0.45 + 0.4 * lift + 0.6 * hit);
		col += vec3(1.0, 0.7, 0.4) * exp(-r * 6.0) * (0.25 + 0.4 * kick);
	}
	return col;
}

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
	// The gray haze (added after the song's colours, so it stays neutral): along the horizon and
	// rising from the bottom corners.
	vec3 haze = vec3(0.0);
	// Background vignette: a gray haze rising from the bottom corners.
	float corner = length((at - vec2(side, 1.0)) * vec2(aspect * 0.8, 1.0));
	if (!bare) haze += HAZE * exp(-corner * 2.6) * (0.55 + 0.10 * kick + 0.15 * energy + 0.20 * react);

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
		if (!bare) haze += HAZE * exp(-length(p) / 0.3) * 0.25;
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

	if (style >= 7 && style < 20) col += stage_piece(style, at, kick, lift);
	if (style >= 20) col += calm_piece(style, at, kick);

	// The horizon haze, on both road designs: a gray haze the same height all the way across the
	// screen. Above the road's far end it covers the background completely (a misty sky, a little
	// darker toward the top edge); below, it fades softly down into the background, which rises out
	// of it (no line, however bright the background is) a little lifted near the horizon.
	if (!bare) {
		float below = max(at.y - vanish.y, 0.0);
		float sky = 1.0 - smoothstep(vanish.y - 0.012, vanish.y + 0.012, at.y);
		float band = exp(-pow(below / 0.13, 1.4));   // rounded at its peak: no bright line
		col *= (1.0 - sky) * smoothstep(0.0, 0.07, below) * (1.0 + band * 0.6);
		float level = mix(band, mix(0.65, 1.0, smoothstep(0.0, vanish.y, at.y)), sky);
		haze += HAZE * level * (0.95 + 0.08 * kick);
	}
	// Nothing is drawn under the highway. On the Horizon floor its edge melts in just inside the
	// road (no rails there), without darkening the stage beside it.
	float mask = horizon > 0.0 ? road_mask_inner(at, 0.03) : road_mask(at);
	float unbuilt = horizon > 0.0 ? 1.0 - smoothstep(road_front(road_build) - 0.04, road_front(road_build) + 0.04, road_t(at)) : 0.0;
	mask = max(mask, unbuilt);
	// Go wild (wild_scene): the sky's part of each scene, on every style (bare too). (post: light
	// added after the song's colours, none at present.) Not under the road, where the mask hides it
	// (the road draws its own part there): that is a good part of the screen not worked out twice.
	vec3 post = vec3(0.0);
#ifndef WILD_NONE
	if (wild > 0.0 && mask > 0.0) {
		vec2 hv = (at - vanish) * vec2(aspect, 1.0);
		float ang = atan(hv.x, -hv.y);
		float fall = exp(-length(hv) * 1.1) * smoothstep(0.0, 0.06, -hv.y + 0.05);
		float pump = pow(1.0 - beat, 3.0);
		if (wild_scene == 0) {
			// Glow: the stage breathes brighter on the beat, a warm haze rising from the road's far end.
			col *= 1.0 + wild * 0.45 * pump;
			col += wild * vec3(1.0, 0.85, 0.6) * exp(-length(hv) * 1.6) * 0.3 * (0.5 + 0.5 * pump);
		} else if (wild_scene == 1) {
			// Pulse: two slow beams crossing in the song's colour, the stage pumping on the beat.
			float swing = sin(wild_t * 0.9) * 0.6;
			float rays = pow(max(0.0, cos((ang - swing) * 3.0)), 30.0) + pow(max(0.0, cos((ang + swing) * 3.0)), 30.0);
			col += wild * vec3(1.0, 0.75, 0.4) * rays * fall * 0.6;
			col *= 1.0 + wild * 0.5 * pump;
			col += wild * vec3(1.0, 0.9, 0.75) * exp(-wild_t * 7.0) * 0.15;
		} else if (wild_scene == 2) {
			// Prism: rainbow searchlights sweeping from the road's far end.
			float swing = sin(wild_t * 2.2) * 0.9;
			float rays = pow(max(0.0, cos((ang - swing) * 4.0)), 28.0) + pow(max(0.0, cos((ang + swing) * 4.0)), 28.0);
			col += wild * wild_hue(wild_t * 0.5 + ang * 0.15) * rays * fall * 0.85;
			col *= 1.0 + wild * 0.7 * pump;
			col += wild * vec3(1.0, 0.9, 0.75) * exp(-wild_t * 7.0) * 0.25;
		} else if (wild_scene == 3) {
			// Ripple: the stage breathes gently with the rings.
			col *= 1.0 + wild * 0.3 * pump;
		} else if (wild_scene == 4) {
			// Gold dust: the same shower falling over the backdrop.
			col += wild * vec3(1.0, 0.8, 0.45) * wild_dust(at, aspect, wild_t) * 0.9 * smoothstep(0.0, 0.4, wild_t);
			col *= 1.0 + wild * 0.2 * pump;
		} else if (wild_scene == 5) {
			// Spotlights: the beams through the air above the stage, which dims a little around them.
			vec2 spot = wild_spots(at, aspect, beats_total);
			col *= 1.0 - wild * 0.25;
			col += wild * vec3(1.0, 0.95, 0.85) * spot.x * 0.45;
		} else if (wild_scene == 7) {
			// Heartbeat: the stage thumps with it, a warm glow at the edges of the screen.
			float fb = fract(beat);
			float hb = exp(-fb * 9.0) + 0.7 * step(0.2, fb) * exp(-(fb - 0.2) * 9.0);
			float edges = smoothstep(0.3, 0.9, length((at - vec2(0.5, 0.6)) * vec2(aspect * 0.6, 1.0)));
			col *= 1.0 + wild * 0.8 * hb;
			col += wild * vec3(1.0, 0.35, 0.3) * hb * 0.45 * edges;
		} else if (wild_scene == 10) {
			// Aurora: northern-lights curtains waving across the backdrop.
			col += wild * wild_aurora(at, wild_t) * 0.8;
		} else if (wild_scene == 11) {
			// Starfall: shooting stars streaking across the sky (after the song's colours: they stay white).
			post += wild * vec3(0.85, 0.9, 1.0) * wild_stars(at, aspect, wild_t);
		} else if (wild_scene == 12) {
			// Bloom: the same flower of light, spilling into the air above the bar.
			col += wild * vec3(1.0, 0.8, 0.55) * wild_bloom(at, aspect, bar_screen, wild_t, beats_total) * 1.1;
		} else if (wild_scene == 13) {
			// Equalizer: bars beside the road bouncing to the bass and the melody.
			post += wild * wild_eq(at, bass, mids, beats_total);
		} else if (wild_scene == 14) {
			// Neon grid: a darker stage with a magenta glow rising from the bottom and cyan at the top.
			col *= 1.0 - wild * 0.3;
			post += wild * (vec3(1.0, 0.3, 0.75) * exp(-pow((1.0 - at.y) / 0.22, 2.0)) * 0.3 + vec3(0.2, 0.8, 1.0) * exp(-pow(at.y / 0.2, 2.0)) * 0.15);
		} else if (wild_scene == 15) {
			// Fireflies: the same orbs drifting up over the backdrop.
			col += wild * vec3(1.0, 0.95, 0.55) * wild_fireflies(at, aspect, wild_t) * 0.9;
		} else if (wild_scene == 16) {
			// Sunrise: a warm sun rising at the road's far end, its rays fanning over the sky.
			col += wild * wild_sunrise(at, aspect, vanish, wild_t) * 0.9;
		} else if (wild_scene == 17) {
			// Rain: a darker stage with rain streaking down over it.
			col *= 1.0 - wild * 0.3;
			col += wild * vec3(0.75, 0.85, 1.0) * wild_rain(at, aspect, wild_t) * 0.6;
		} else if (wild_scene == 18) {
			// Hyperspace: star streaks rushing out from the road's far end.
			col += wild * vec3(0.9, 0.95, 1.0) * wild_warp(at, aspect, vanish, wild_t) * 1.1;
		} else if (wild_scene == 19) {
			// Lasers: the beams fanning from the road's far end over the stage.
			col += wild * vec3(1.0, 0.75, 0.45) * wild_lasers(at, aspect, vanish, wild_t, beats_total);
		} else if (wild_scene == 20) {
			// Haze: the fog drifting low across the stage.
			col += wild * vec3(1.0, 0.85, 0.65) * wild_haze(at, aspect, wild_t) * 0.9;
		} else if (wild_scene == 21) {
			// Breeze: soft bands of light drifting sideways across the sky.
			col += wild * vec3(0.92, 1.0, 0.97) * wild_breeze(at, aspect, wild_t) * 0.16;
		} else if (wild_scene == 22) {
			// Candlelight: the stage warms and flickers, a warm glow from below.
			float flame = wild_flicker(wild_t);
			col *= 1.0 + wild * 0.30 * flame;
			col += wild * vec3(1.0, 0.62, 0.30) * (0.03 + 0.07 * flame) * smoothstep(0.25, 1.0, at.y);
		} else if (wild_scene == 23) {
			// Moonlight: a cooler stage and a pale moon rising beside the far end (after the song's colours).
			col *= 1.0 - wild * 0.18;
			post += wild * wild_moon(at, aspect, wild_t);
		} else if (wild_scene == 24) {
			// Sparkle: glints twinkling here and there (after the song's colours: they stay white).
			post += wild * vec3(1.0, 0.97, 0.88) * wild_sparkle(at, aspect, wild_t) * 0.8;
		} else if (wild_scene == 25) {
			// Tide: the stage brightens and dims gently with the wash on the road.
			col *= 1.0 + wild * 0.18 * (0.5 - 0.5 * cos(wild_t * 1.4));
		} else if (wild_scene == 26) {
			// Halo: the ring's part beside the road.
			col += wild * vec3(1.0, 0.95, 0.85) * wild_halo(at, aspect, bar_screen, wild_t) * 0.8;
		} else if (wild_scene == 27) {
			// Petals: soft pink petals drifting down (after the song's colours).
			post += wild * vec3(1.0, 0.70, 0.80) * wild_petals(at, aspect, wild_t) * 0.32;
		} else if (wild_scene == 28) {
			// Bubbles: rings of light rising beside the road.
			col += wild * vec3(0.95, 1.0, 1.0) * wild_bubbles(at, aspect, wild_t) * 0.5;
		} else if (wild_scene == 29) {
			// Afterglow: the sky blushes rose near the horizon and violet lower down (after the song's colours).
			float blush = smoothstep(0.0, 1.2, wild_t);
			post += wild * blush * (vec3(1.0, 0.45, 0.62) * exp(-max(at.y - vanish.y, 0.0) / 0.30) * 0.20 + vec3(0.55, 0.35, 0.95) * smoothstep(0.35, 1.0, at.y) * 0.10);
		} else if (wild_scene == 30) {
			// Echo: the stage breathes very faintly with each echo.
			col *= 1.0 + wild * 0.10 * pow(0.6, floor(wild_t / 1.1)) * (1.0 - fract(wild_t / 1.1));
		} else if (wild_scene >= 31) {
			// Note focus: the part beside and above the road of a scene starting from the hit note.
			// Lightning lights the whole stage with each strike; Shockwave with its blast.
			if (wild_scene == 35) col *= 1.0 + wild * 0.6 * note_lightning_flash(wild_t);
			else if (wild_scene == 33) col *= 1.0 + wild * 0.5 * exp(-wild_t * 4.0);
			col *= 1.0 - wild * note_focus_dim(wild_scene);
			vec3 fx = wild * note_focus(wild_scene, at, aspect, note_screen, vanish, wild_t, beats_total);
			if (note_focus_vivid(wild_scene)) post += fx; else col += fx;
		} else {
			// Shimmer, Lane chase and Comets: the stage brightens a little on the beat.
			col *= 1.0 + wild * 0.25 * pump;
		}
	}
#endif
	// No dust, glow or light under the road on either highway (the Horizon floor's glass too).
	vec3 stage = synk_turn(mix(vec3(0.0), col, mask), tone) + (post + haze) * mask;
	if (photo_on) {
		// The picture runs under the see-through road too (ssrg_stage.gd SYNK_ROAD_OPACITY), a
		// little dimmer there so the notes stay clear, and the stage's light is added over it.
		float clear = max(horizon > 0.0 ? road_mask_inner(at, 0.03) : road_mask_soft(at, 0.12), unbuilt);
		stage += backdrop_photo(at) * mix(PHOTO_UNDER_ROAD, 1.0, clear);
	}
	ALBEDO = stage * brightness;
	ALPHA = 1.0;
}
