// Stage FX "Note focus" scenes (wild_scenes.gd NOTE_FOCUS): screen-space shapes that start from the
// hit note (n: its place on screen, 0..1 with y down; highway_3d.gd wild_note_screen). Shared by the
// road (synk_horizon_floor.gdshader, which draws the part over the road) and the stage behind it
// (synk_stage_aura.gdshader, the part beside and above the road). Positions are aspect-corrected
// (ar: the screen's width over its height), t is seconds since the hit, beats the song's beat.
// Needs wild_hash, wild_cell_hash, wild_vnoise, wild_fbm, wild_hue, wild_bloom, wild_warp, wild_lasers,
// wild_sunrise, wild_halo and wild_sparkle from the including shader.

// The scenes drawn after the song's colours (they keep their own vivid colours).
bool note_focus_vivid(int scene) {
	return scene == 33 || scene == 35 || scene == 36 || scene == 38 || scene == 40 || scene == 43 || scene == 45
		|| scene == 47 || scene == 48 || scene == 49 || scene == 50 || scene == 51 || scene == 55 || scene == 56 || scene == 57;
}

// Shockwave: one sharp ring blasting out from the note, its edge split into red, green and blue, a
// white flash where it starts and a soft glow behind its front; a fainter ring on each beat after.
vec3 note_shockwave(vec2 uv, float ar, vec2 n, float t, float beats) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	float r = length(p);
	float radius = 1.7 * (1.0 - exp(-t * 2.2));
	float w = 0.008 + 0.018 * t;
	float fade = exp(-t * 1.0);
	vec3 ring = vec3(
		exp(-pow((r - radius - w * 1.5) / w, 2.0)),
		exp(-pow((r - radius) / w, 2.0)),
		exp(-pow((r - radius + w * 1.5) / w, 2.0)));
	float behind = exp(-pow((r - radius * 0.86) / (0.05 + 0.12 * t), 2.0)) * step(r, radius) * 0.35;
	float fb = fract(beats);
	float again = exp(-pow((r - fb * 0.7) / 0.012, 2.0)) * pow(1.0 - fb, 1.5) * smoothstep(0.35, 0.6, t) * 0.7;
	float flash = exp(-r * r / 0.008) * exp(-t * 6.0) * 1.6 + exp(-r * 5.0) * exp(-t * 4.0) * 0.5;
	return ring * fade * 1.7 + vec3(1.0, 0.75, 0.95) * (behind * fade + again) + vec3(1.0) * flash;
}

// Fountain: sparks shooting up from the note in a spray, arcing out under gravity and falling back,
// each a short bright streak along its path; a new spark every few hundredths of a second.
float note_fountain(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	if (p.y > 0.12) return 0.0;
	const float PERIOD = 0.9;
	const float GRAVITY = 2.6;
	float total = 0.0;
	for (int i = 0; i < 24; i++) {
		float fi = float(i);
		float age = t - fi / 24.0 * PERIOD;
		if (age < 0.0) continue;
		float cycle = floor(age / PERIOD);
		age = mod(age, PERIOD);
		float ang = (wild_hash(fi * 7.1 + cycle * 13.0) - 0.5) * 1.1;
		float speed = 1.2 + 0.6 * wild_hash(fi * 5.3 + cycle * 3.0);
		vec2 v = vec2(sin(ang), -cos(ang)) * speed;
		vec2 at = v * age + vec2(0.0, 0.5 * GRAVITY * age * age);
		vec2 tail = at - (v + vec2(0.0, GRAVITY * age)) * 0.05;
		vec2 ba = at - tail;
		// Too far from this streak to catch any of its glow (which is gone by 0.1 out).
		vec2 mid = p - (at + tail) * 0.5;
		float reach = 0.5 * length(ba) + 0.1;
		if (dot(mid, mid) > reach * reach) continue;
		vec2 pa = p - tail;
		float k = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
		vec2 d = pa - ba * k;
		float d2 = dot(d, d);
		total += (exp(-d2 / 0.00003) * 1.6 + exp(-d2 / 0.0008) * 0.35) * (0.3 + 0.7 * k) * (1.0 - age / PERIOD);
	}
	return total + exp(-dot(p, p) / 0.004) * 0.9;
}

// Lightning: three forked bolts crackling from the note up into the sky, struck anew several times a
// second (now and then a strike is skipped), each with a branch off its middle.
float note_bolt_off(float along, float seed) {
	return ((wild_vnoise(vec2(along * 9.0, seed)) - 0.5) * 0.16 + (wild_vnoise(vec2(along * 31.0, seed + 7.0)) - 0.5) * 0.05) * smoothstep(0.0, 0.08, along);
}
float note_bolt(vec2 p, vec2 dir, float len, float seed) {
	vec2 side = vec2(-dir.y, dir.x);
	float along = dot(p, dir);
	float shown = smoothstep(-0.02, 0.0, along) * smoothstep(len + 0.02, len - 0.02, along);
	if (shown <= 0.0) return 0.0;
	// The bolt wanders at most 0.105 off its line, and its glow is gone 0.15 past that.
	float off_line = dot(p, side);
	if (abs(off_line) > 0.26) return 0.0;
	float across = abs(off_line - note_bolt_off(along, seed));
	float taper = 1.0 - clamp(along / len, 0.0, 1.0) * 0.6;
	return (exp(-pow(across / (0.0035 * taper), 2.0)) * 1.4 + exp(-across / 0.025) * 0.35 * taper) * shown;
}
float note_lightning_flash(float t) {
	float strike = floor(t * 6.0);
	return step(0.12, wild_hash(strike * 3.3 + 1.0)) * (1.0 - fract(t * 6.0) * 0.7);
}
float note_lightning(vec2 uv, float ar, vec2 n, float t) {
	float flash = note_lightning_flash(t);
	if (flash <= 0.0) return 0.0;   // a skipped strike
	vec2 p = (uv - n) * vec2(ar, 1.0);
	float strike = floor(t * 6.0);
	float total = 0.0;
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float ang = (fi - 1.0) * 0.55 + (wild_hash(strike * 5.1 + fi) - 0.5) * 0.5;
		vec2 dir = vec2(sin(ang), -cos(ang));
		float len = 0.45 + 0.35 * wild_hash(strike * 2.7 + fi * 9.0);
		float seed = strike * 11.0 + fi * 17.0;
		total += note_bolt(p, dir, len, seed);
		// The branch: from 40% of the way up, turned outward.
		float fork_at = len * 0.4;
		vec2 fork = dir * fork_at + vec2(-dir.y, dir.x) * note_bolt_off(fork_at, seed);
		float turn = (fi - 1.0 + (wild_hash(seed) > 0.5 ? 0.6 : -0.6)) * 0.7;
		vec2 fork_dir = vec2(sin(ang + turn), -cos(ang + turn));
		total += note_bolt(p - fork, fork_dir, len * 0.35, seed + 3.0) * 0.7;
	}
	total += exp(-dot(p, p) / 0.002) * 1.2;
	return total * flash;
}

// Vortex: spiral arms of light swirling in toward the note, lying flat on the stage round it, its
// colour turning from violet to ice blue; a bright eye at the note.
vec3 note_vortex(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.7);
	float r = length(p);
	float a = atan(p.y, p.x);
	float open = max(smoothstep(0.0, 0.6, t), 0.05);
	float arms = pow(0.5 + 0.5 * cos(a * 4.0 + log(r + 0.001) * 7.0 + t * 5.0), 6.0);
	float reach = exp(-r * 2.6 / open);
	vec3 tint = mix(vec3(0.72, 0.52, 1.0), vec3(0.50, 0.88, 1.0), 0.5 + 0.5 * sin(a + t * 2.0));
	return tint * (arms * reach * smoothstep(0.0, 0.03, r) * 1.2 + exp(-r * r / 0.0015) * 0.9 + exp(-r * 5.0) * 0.25);
}

// Pillar: a column of light shooting up from the note to the top of the screen, swelling a little
// on the beat, rings of light rising along it (one per beat) and a pool of light at its foot.
vec3 note_pillar(vec2 uv, float ar, vec2 n, float t, float beats) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	float top = -min(t * 3.5, 1.2);
	float w = 0.025 + 0.02 * smoothstep(0.0, 0.4, t) + 0.006 * pow(1.0 - fract(beats), 3.0);
	float up = smoothstep(top - 0.02, top + 0.06, p.y) * smoothstep(0.02, -0.01, p.y);
	float core = exp(-pow(p.x / (w * 0.35), 2.0));
	float glow = exp(-pow(p.x / (w * 1.8), 2.0)) * 0.4;
	float shimmer = 0.85 + 0.15 * sin(p.y * 40.0 + t * 12.0);
	float rings = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = fract(beats + float(i) / 3.0);
		float ry = -k * 0.9;
		float er = length(vec2(p.x / (w * 3.0), (p.y - ry) / (w * 0.7)));
		rings += exp(-pow((er - 1.0) / 0.18, 2.0)) * (1.0 - k) * step(top, ry);
	}
	float pool = exp(-length(p * vec2(1.0, 3.0)) / 0.05) * 0.8;
	return vec3(1.0, 0.97, 0.85) * ((core * 1.3 + glow) * up * shimmer + rings * 0.7 + pool) + vec3(1.0, 0.8, 0.5) * glow * up * 0.3;
}

// Firework: a shell climbing from the note, then bursting overhead into a ring of coloured sparks
// that spread, sag and fade with a flash; another from the note every 1.4 s while a hold lasts.
vec3 note_firework(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	const float PERIOD = 1.4;
	const float RISE = 0.42;
	float cycle = floor(t / PERIOD);
	float lt = mod(t, PERIOD);
	vec2 burst = vec2((wild_hash(cycle * 3.1) - 0.5) * 0.16 * step(0.5, cycle), -min(0.55, n.y - 0.08));
	if (lt < RISE) {
		float k = lt / RISE;
		vec2 rel = p - burst * (1.0 - pow(1.0 - k, 2.0));
		float trail = (rel.y > 0.0 && rel.y < 0.12) ? exp(-rel.y * 25.0) * exp(-pow(rel.x / 0.003, 2.0)) : 0.0;
		return vec3(1.0, 0.85, 0.6) * (exp(-dot(rel, rel) / 0.00004) * 1.5 + trail);
	}
	float age = lt - RISE;
	float spread = 0.42 * (1.0 - exp(-age * 4.0));
	float fade = exp(-age * 1.6);
	vec2 rel = p - burst - vec2(0.0, 0.05 * age * age);
	float spokes = 26.0;
	float idx = floor(atan(rel.y, rel.x) / 6.2831853 * spokes + 0.5);
	float ca = idx / spokes * 6.2831853;
	vec2 dir = vec2(cos(ca), sin(ca));
	float h = wild_hash(idx * 1.7 + cycle * 5.0);
	float sr = spread * (0.75 + 0.25 * h);
	float along = dot(rel, dir);
	float perp = length(rel - dir * along);
	float spark = exp(-dot(rel - dir * sr, rel - dir * sr) / 0.00012);
	float streak = (along < sr && along > sr - 0.13) ? exp(-pow(perp / 0.005, 2.0)) * (1.0 - (sr - along) / 0.13) : 0.0;
	vec3 tint = wild_hue(cycle * 0.37 + h * 0.15);
	float twinkle = 0.7 + 0.3 * sin(age * 30.0 + h * 50.0);
	return tint * (spark * 2.0 + streak * 1.1) * fade * twinkle + tint * exp(-dot(rel, rel) / 0.03) * exp(-age * 5.0) * 0.8;
}

// --- The second set (39 on) -------------------------------------------------------------------------
vec2 note_rot(vec2 d, float a) { return vec2(cos(a) * d.x - sin(a) * d.y, sin(a) * d.x + cos(a) * d.y); }

// Spotlight: one stage beam from above the screen landing on the note, a pool of light round it.
vec3 note_spotlight(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = vec2(uv.x * ar, uv.y);
	vec2 tgt = vec2(n.x * ar, n.y);
	vec2 src = vec2((n.x + 0.16) * ar, -0.25);
	vec2 tp = p - src; vec2 tt = tgt - src;
	float along = dot(tp, normalize(tt)) / length(tt);
	float cosang = dot(normalize(tp), normalize(tt));
	float cone = smoothstep(cos(0.09), cos(0.04), cosang) * smoothstep(1.08, 0.98, along);
	float pool = exp(-pow(length((p - tgt) * vec2(1.0, 3.2)) / 0.09, 2.0));
	return vec3(1.0, 0.96, 0.86) * (cone * (0.25 + 0.45 * along) + pool * 0.9) * smoothstep(0.0, 0.25, t);
}

// Throb: the note thumping twice per beat (lub-dub), a glow swelling with each thump and a ring going out.
vec3 note_throb(vec2 uv, float ar, vec2 n, float beats) {
	vec2 p = (uv - n) * vec2(ar, 2.2);
	float r = length(p);
	float fb = fract(beats);
	float hb = exp(-fb * 9.0) + 0.7 * step(0.2, fb) * exp(-(fb - 0.2) * 9.0);
	float glow = exp(-r * r / (0.008 + 0.05 * hb)) * (0.3 + hb);
	float ring = exp(-pow((r - (0.06 + 0.4 * fb)) / 0.02, 2.0)) * (1.0 - fb);
	return vec3(1.0, 0.38, 0.45) * (glow * 2.2 + ring * 1.6);
}

// Glitter: glints twinkling round the note, in a patch that spreads wider.
float note_glitter(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.6);
	float spread = 0.18 + 0.55 * smoothstep(0.0, 1.0, t);
	float area = smoothstep(spread, spread * 0.4, length(p));
	float centre = exp(-dot(p, p) / 0.006) * 0.8;
	if (area <= 0.0) return centre;   // outside the patch: no glints to work out
	return (wild_sparkle(uv, ar, t * 1.6) + wild_sparkle(uv * 1.7 + 0.31, ar, t * 2.1 + 3.0)) * area * 3.5 + centre;
}

// Petal burst: soft petals bursting out of the note, slowing, then drifting down and turning.
float note_petals(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	float total = 0.0;
	for (int i = 0; i < 16; i++) {
		float fi = float(i);
		float cycle = floor(t / 2.0);
		float age = mod(t, 2.0);
		float h = wild_hash(fi * 4.3 + cycle * 9.0);
		float ang = (fi / 16.0 - 0.5) * 2.8 + (h - 0.5) * 0.3;
		vec2 v = vec2(sin(ang), -cos(ang)) * (0.45 + 0.35 * wild_hash(fi * 2.9 + cycle));
		vec2 at = v * (1.0 - exp(-age * 2.5)) + vec2(0.03 * sin(age * 3.0 + h * 9.0), 0.06 * age * age);
		if (dot(p - at, p - at) > 0.0049) continue;   // more than 0.07 away: none of this petal
		vec2 d = note_rot(p - at, age * (1.5 + h * 2.0) + h * 6.0);
		float e = length(d / vec2(0.022, 0.011));
		total += (smoothstep(1.0, 0.55, e) + exp(-e * e * 0.3) * 0.15) * (1.0 - age / 2.0) * smoothstep(0.0, 0.05, age);
	}
	return total;
}

// Fizz: bubbles fizzing up from the note, swaying as they rise, a fleck of light on each.
float note_fizz(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	if (p.y > 0.05) return 0.0;
	float total = 0.0;
	for (int i = 0; i < 18; i++) {
		float fi = float(i);
		float age = t - fi / 18.0 * 1.6;
		if (age < 0.0) continue;
		float cycle = floor(age / 1.6);
		age = mod(age, 1.6);
		float h = wild_hash(fi * 6.1 + cycle * 3.7);
		vec2 at = vec2((h - 0.5) * 0.08 + 0.025 * sin(age * 5.0 + h * 20.0) + (h - 0.5) * age * 0.12, -age * (0.25 + 0.25 * wild_hash(h * 9.0)));
		float radius = 0.008 + 0.014 * wild_hash(h * 13.0) + 0.004 * age;
		vec2 d = p - at;
		if (dot(d, d) > (radius + 0.015) * (radius + 0.015)) continue;   // clear of this bubble
		float r = length(d);
		float ring = exp(-pow((r - radius) / 0.0025, 2.0)) + smoothstep(radius, 0.0, r) * 0.12;
		float fleck = exp(-dot(d + radius * 0.45, d + radius * 0.45) / (radius * radius * 0.05));
		total += (ring * 1.2 + fleck * 1.2) * (1.0 - age / 1.6);
	}
	return total;
}

// Confetti: coloured paper bursting from the note, fluttering (flipping) and falling.
vec3 note_confetti(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	vec3 c = vec3(0.0);
	float cycle = floor(t / 2.2);
	float age = mod(t, 2.2);
	for (int i = 0; i < 28; i++) {
		float fi = float(i);
		float h = wild_hash(fi * 3.3 + cycle * 7.0);
		float ang = (h - 0.5) * 2.0;
		vec2 v = vec2(sin(ang), -cos(ang)) * (0.9 + 0.7 * wild_hash(fi * 8.1 + cycle));
		vec2 at = v * (1.0 - exp(-age * 2.2)) / 2.2 + vec2(0.04 * sin(age * 5.0 + h * 20.0), 0.22 * age * age);
		if (dot(p - at, p - at) > 0.0009) continue;   // a piece is at most 0.02 across
		vec2 d = note_rot(p - at, age * (4.0 + h * 6.0) + h * 10.0);
		float flip = abs(cos(age * (8.0 + h * 6.0) + h * 7.0));
		float box = max(abs(d.x) / 0.018, abs(d.y) / (0.010 * flip + 0.0015));
		c += wild_hue(h * 3.0) * smoothstep(1.0, 0.8, box) * (0.9 + 0.9 * flip) * smoothstep(2.2, 1.6, age);
	}
	return c;
}

// Radar: a sweep turning round the note on the stage, a fading wedge behind it, range rings, and
// blips lighting up as the sweep passes them.
vec3 note_radar(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 2.0);
	float r = length(p);
	float a = atan(p.y, p.x);
	float range = 0.38 * smoothstep(0.0, 0.4, t);
	float turning = t * 4.0;
	float behind = fract((turning - a) / 6.2831853);
	float inside = smoothstep(range + 0.004, range - 0.004, r);
	float wedge = exp(-behind * 7.0) * inside * smoothstep(0.0, 0.02, r);
	float rings = 0.0;
	for (int k = 1; k <= 3; k++) rings += exp(-pow((r - range * float(k) / 3.0) / 0.003, 2.0));
	float blips = 0.0;
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float ba = wild_hash(fi * 3.7) * 6.2831853 - 3.14159265;
		vec2 at = vec2(cos(ba), sin(ba)) * range * (0.25 + 0.7 * wild_hash(fi * 8.3));
		blips += exp(-dot(p - at, p - at) / 0.00025) * exp(-fract((turning - ba) / 6.2831853) * 4.0);
	}
	return vec3(0.35, 1.0, 0.55) * (wedge * 0.55 + rings * 0.35 + blips * 1.5 + exp(-r * r / 0.0008));
}

// Crystal: ice shards growing out of the note, each lit brighter on one face, glinting along its edge.
vec3 note_crystal(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	float total = 0.0;
	for (int i = 0; i < 9; i++) {
		float fi = float(i);
		float h = wild_hash(fi * 5.7 + 2.0);
		float ang = (fi / 8.0 - 0.5) * 2.6 + (h - 0.5) * 0.25;
		vec2 dir = vec2(sin(ang), -cos(ang));
		float len = (0.10 + 0.22 * h) * smoothstep(0.0, 0.35, t - fi * 0.02);
		float along = dot(p, dir);
		float perp = dot(p, vec2(-dir.y, dir.x));
		if (along < -0.01 || along > len + 0.01 || abs(perp) > 0.045) continue;   // off this shard
		float half_w = 0.026 * (0.6 + 0.4 * h) * clamp(1.0 - along / max(len, 0.001), 0.0, 1.0);
		float inside = step(0.0, along) * smoothstep(half_w + 0.002, half_w - 0.002, abs(perp));
		float face = perp > 0.0 ? 1.0 : 0.5;
		float rimline = exp(-pow((abs(perp) - half_w) / 0.0025, 2.0)) * step(0.0, along) * step(along, len);
		float glint = exp(-pow((along - fract(t * 0.8 + h) * len) / 0.01, 2.0));
		total += inside * face * (0.35 + 0.5 * glint) + rimline * 0.8;
	}
	return vec3(0.68, 0.93, 1.0) * total + vec3(0.8, 0.95, 1.0) * exp(-dot(p, p) / 0.002) * 0.7;
}

// Flame: a flame rising from the note, licking and flickering, white-hot at its root.
vec3 note_flame(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	float up = -p.y;
	if (up < -0.06 || up > 0.5 || abs(p.x) > 0.2) return vec3(0.0);
	float tall = 0.42 * smoothstep(0.0, 0.3, t) * (0.85 + 0.15 * sin(t * 7.0));
	float k = clamp(up / max(tall, 0.001), 0.0, 1.0);
	float turb = wild_fbm(vec2(p.x * 9.0, up * 6.0 - t * 5.0));
	float x = p.x + (turb - 0.5) * 0.09 * k;
	float w = 0.085 * (1.0 - k) * (0.6 + 0.4 * turb) + 0.003;
	float body = smoothstep(w, w * 0.3, abs(x)) * smoothstep(tall, tall * 0.55, up + (turb - 0.5) * 0.08) * smoothstep(-0.03, 0.0, up);
	float core = smoothstep(w * 0.5, 0.0, abs(x)) * (1.0 - k) * step(0.0, up);
	return mix(vec3(1.0, 0.75, 0.35), vec3(1.0, 0.28, 0.05), k) * body * 1.3 + vec3(1.0, 0.95, 0.8) * core * 0.8 + vec3(1.0, 0.5, 0.15) * exp(-dot(p, p) / 0.006) * 0.4;
}

// Orbit: three orbs circling the note on tilted rings, each trailing a fading tail.
vec3 note_orbit(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	vec3 c = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		vec2 radii = vec2(0.17 + 0.08 * fi, 0.05 + 0.02 * fi) * smoothstep(0.0, 0.35, t);
		float tilt = (fi - 1.0) * 0.35;
		float spin = t * (3.0 - 0.5 * fi) + fi * 2.1;
		vec2 u = note_rot(p, -tilt) / max(radii, vec2(0.001));
		float pa = atan(u.y, u.x);
		float dev = abs(length(u) - 1.0) * radii.y;
		float behind = fract((spin - pa) / 6.2831853);
		float trail = exp(-behind * 3.5) * exp(-pow(dev / 0.006, 2.0));
		vec2 orb = note_rot(vec2(cos(spin), sin(spin)) * radii, tilt);
		float head = exp(-dot(p - orb, p - orb) / 0.0006);
		c += wild_hue(0.55 + fi * 0.12) * (trail * 1.4 + head * 2.2);
	}
	return c + vec3(0.8, 0.9, 1.0) * exp(-dot(p, p) / 0.002) * 0.5;
}

// Rocket: a bright streak shooting from the note up the road to its far end (v), a trail behind it,
// a flash where it lands; another each 0.9 s while a hold lasts.
vec3 note_rocket(vec2 uv, float ar, vec2 n, vec2 v, float t) {
	vec2 p = vec2(uv.x * ar, uv.y);
	vec2 a = vec2(n.x * ar, n.y); vec2 b = vec2(v.x * ar, v.y);
	float k = fract(t / 0.9);
	float head = 1.0 - pow(1.0 - k, 2.2);
	vec2 at = mix(a, b, head);
	vec2 tail = mix(a, b, max(head - 0.5, 0.0));
	vec2 pa = p - tail; vec2 ba = at - tail;
	float s = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
	float d = length(pa - ba * s);
	float w = mix(0.022, 0.006, head);
	float trail = exp(-pow(d / w, 2.0)) * s * s;
	float glow = exp(-dot(p - at, p - at) / (w * w * 6.0));
	float land = exp(-dot(p - b, p - b) / 0.003) * smoothstep(0.8, 1.0, k);
	return vec3(1.0, 0.88, 0.6) * (trail * 1.8 + glow * 2.0 + land * 1.6) * step(0.02, t);
}

// Mandala: rings of polygon lines (6, 8 and 12 sided) turning round the note in turn, lying on the
// stage, with a rose of petals between them.
vec3 note_mandala(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 2.0);
	float r = length(p);
	float a = atan(p.y, p.x);
	float open = smoothstep(0.0, 0.8, t);
	float lines = 0.0;
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float sides = fi == 0.0 ? 6.0 : (fi == 1.0 ? 8.0 : 12.0);
		float radius = (0.10 + 0.11 * fi) * open;
		float turn = t * (fi == 1.0 ? -0.6 : 0.4) + fi;
		float seg = 6.2831853 / sides;
		float poly = radius * cos(3.14159265 / sides) / cos(mod(a + turn, seg) - seg * 0.5);
		lines += (exp(-pow((r - poly) / 0.006, 2.0)) * 1.6 + exp(-pow((r - poly) / 0.03, 2.0)) * 0.25) * (1.0 - fi * 0.2);
	}
	float rose = pow(max(0.0, cos(a * 8.0 - t * 0.8)), 8.0) * exp(-pow((r - 0.16 * open) / 0.07, 2.0)) * 0.9;
	return vec3(1.0, 0.85, 0.55) * (lines + rose + exp(-r * r / 0.001) * 0.8);
}

// Soundwave: a waveform rippling out sideways from the note along the bar, swelling on the beat.
vec3 note_soundwave(vec2 uv, float ar, vec2 n, float t, float beats) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	float reach = t * 2.5;
	float spread = abs(p.x);
	float env = exp(-spread * 2.2) * smoothstep(reach, reach - 0.1, spread);
	float amp = 0.045 * (0.35 + 0.65 * pow(1.0 - fract(beats), 2.0));
	float y = amp * env * sin(spread * 55.0 - t * 14.0);
	float y2 = amp * 0.5 * env * sin(spread * 90.0 - t * 20.0 + 1.0);
	float line = exp(-pow((p.y - y) / 0.003, 2.0)) + exp(-pow((p.y - y) / 0.02, 2.0)) * 0.25;
	float line2 = exp(-pow((p.y - y2) / 0.002, 2.0)) * 0.4;
	return vec3(0.5, 0.92, 1.0) * (line + line2) * smoothstep(reach + 0.02, reach - 0.05, spread);
}

// Hearts: hearts floating up from the note, swaying and growing as they rise.
float note_heart_d(vec2 q) {
	q.x = abs(q.x);
	if (q.y + q.x > 1.0) return length(q - vec2(0.25, 0.75)) - 0.35355;
	vec2 m = q - 0.5 * max(q.x + q.y, 0.0);
	return sqrt(min(dot(q - vec2(0.0, 1.0), q - vec2(0.0, 1.0)), dot(m, m))) * sign(q.x - q.y);
}
float note_hearts(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	if (p.y > 0.06) return 0.0;
	float total = 0.0;
	for (int i = 0; i < 10; i++) {
		float fi = float(i);
		float age = t - fi * 0.22;
		if (age < 0.0) continue;
		float cycle = floor(age / 2.2);
		age = mod(age, 2.2);
		float h = wild_hash(fi * 3.9 + cycle * 5.0);
		vec2 at = vec2((h - 0.5) * 0.12 + 0.04 * sin(age * 3.0 + h * 12.0), -age * (0.18 + 0.12 * h));
		float size = (0.035 + 0.025 * h) * (0.6 + 0.4 * smoothstep(0.0, 1.0, age));
		if (dot(p - at, p - at) > 4.0 * size * size) continue;   // clear of this heart and its glow
		vec2 q = (p - at) / size; q.y = -q.y; q.y += 0.5;
		float d = note_heart_d(q);
		total += (smoothstep(0.06, -0.06, d) * 1.3 + exp(-pow(d / 0.12, 2.0)) * 0.6) * (1.0 - age / 2.2);
	}
	return total;
}

// Rainbow: a fan of rainbow light rising from the note, opening wider and swaying a little.
vec3 note_rainbow(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	float r = length(p);
	float ang = atan(p.x, -p.y) - 0.15 * sin(t * 1.3);
	float half_fan = 0.55 * smoothstep(0.0, 0.5, t) + 0.02;
	float across = ang / half_fan;
	float inside = smoothstep(1.0, 0.85, abs(across));
	vec3 band = clamp(abs(fract((across * 0.5 + 0.5) * 0.85 + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return band * inside * exp(-r * 1.6) * smoothstep(0.0, 0.03, r) * 0.9 + vec3(1.0) * exp(-r * r / 0.0015) * 0.9;
}

// Portal: a glowing ring opening flat on the stage at the note, a swirl of light inside it and
// sparks running round its rim.
vec3 note_portal(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 2.2);
	float r = length(p);
	float radius = 0.21 * (1.0 - exp(-t * 4.0)) + 0.01 * sin(t * 3.0);
	float rim = exp(-pow((r - radius) / 0.006, 2.0)) * 1.4 + exp(-pow((r - radius) / 0.03, 2.0)) * 0.35;
	// The swirl is only inside the ring.
	float swirl = 0.0;
	if (r < radius) swirl = wild_fbm(note_rot(p, t * 1.8 + r * 14.0) * 14.0 + t * 0.5) * smoothstep(radius, radius * 0.6, r);
	float sparks = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398 + t * 2.5;
		vec2 at = vec2(cos(a), sin(a)) * radius;
		sparks += exp(-dot(p - at, p - at) / 0.0002);
	}
	return mix(vec3(0.3, 0.95, 0.85), vec3(0.65, 0.4, 1.0), 0.5 + 0.5 * sin(t * 2.0 + r * 20.0)) * (rim * 1.3 + swirl * 1.1 + sparks * 1.3);
}

// Shatter: the screen cracking like glass from the note, the cracks racing outward with a bright
// front and glowing faintly behind it, a white flash at the start.
vec3 note_shatter(vec2 uv, float ar, vec2 n, float t) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	float r = length(p);
	float front = 1.3 * (1.0 - exp(-t * 3.0));
	vec3 flash = vec3(1.0) * exp(-r * r / 0.01) * exp(-t * 6.0) * 1.4;
	if (r >= front) return flash;   // the cracks have not reached here yet
	// Cells smaller near the note: the glass breaks finest where it was struck.
	vec2 g = p * (5.0 + 10.0 * exp(-r * 4.0));
	vec2 cell = floor(g); vec2 f = fract(g);
	float f1 = 8.0; float f2 = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 o = vec2(float(x), float(y));
		vec2 at = o + vec2(wild_cell_hash(cell + o), wild_cell_hash(cell + o + 13.0));
		float d = length(at - f);
		if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
	}
	float crack = smoothstep(0.06, 0.0, f2 - f1);
	float spokes = pow(max(0.0, cos(atan(p.y, p.x) * 7.0 + sin(r * 18.0) * 0.4)), 60.0);
	float reached = smoothstep(front, front - 0.03, r);
	float front_glow = exp(-pow((r - front) / 0.05, 2.0));
	float lines = (crack + spokes * 0.8) * reached * (0.35 + 1.2 * front_glow) * exp(-r * 0.8);
	return vec3(0.9, 0.95, 1.0) * lines + flash;
}

// How much the stage dims while a scene runs (the Spotlight's dark stage round its beam).
float note_focus_dim(int scene) { return scene == 42 ? 0.35 : (scene == 58 ? 0.15 : 0.0); }

// Any Note focus scene by its number (wild_scenes.gd ORDER): its light at this point of the screen.
// v: where the road's far end is on screen (Rocket's goal).
vec3 note_focus(int scene, vec2 uv, float ar, vec2 n, vec2 v, float t, float beats) {
	vec2 p = (uv - n) * vec2(ar, 1.0);
	if (scene == 31) return vec3(1.0, 0.78, 0.88) * wild_bloom(uv, ar, n, t, beats) * 1.3;
	if (scene == 32) return vec3(0.92, 0.95, 1.0) * (wild_warp(uv, ar, n, t) * 1.3 + exp(-dot(p, p) / 0.003) * (0.5 + 0.7 * exp(-t * 5.0)));
	if (scene == 33) return note_shockwave(uv, ar, n, t, beats);
	if (scene == 34) return vec3(1.0, 0.82, 0.45) * note_fountain(uv, ar, n, t);
	if (scene == 35) return vec3(0.70, 0.82, 1.0) * note_lightning(uv, ar, n, t);
	if (scene == 36) return note_vortex(uv, ar, n, t);
	if (scene == 37) return note_pillar(uv, ar, n, t, beats);
	if (scene == 38) return note_firework(uv, ar, n, t);
	if (scene == 39) return wild_sunrise(uv, ar, n, t * 2.0) * 1.1;
	if (scene == 40) return vec3(0.35, 1.0, 0.5) * wild_lasers(vec2(uv.x, 2.0 * n.y - uv.y), ar, n, t, beats) * 1.2;
	if (scene == 41) return vec3(1.0, 0.95, 0.85) * wild_halo(uv, ar, n, t * 1.6) * 1.6;
	if (scene == 42) return note_spotlight(uv, ar, n, t);
	if (scene == 43) return note_throb(uv, ar, n, beats);
	if (scene == 44) return vec3(1.0, 0.97, 0.86) * note_glitter(uv, ar, n, t);
	if (scene == 45) return vec3(1.0, 0.70, 0.82) * note_petals(uv, ar, n, t);
	if (scene == 46) return vec3(0.8, 0.95, 1.0) * note_fizz(uv, ar, n, t);
	if (scene == 47) return note_confetti(uv, ar, n, t);
	if (scene == 48) return note_radar(uv, ar, n, t);
	if (scene == 49) return note_crystal(uv, ar, n, t);
	if (scene == 50) return note_flame(uv, ar, n, t);
	if (scene == 51) return note_orbit(uv, ar, n, t);
	if (scene == 52) return note_rocket(uv, ar, n, v, t);
	if (scene == 53) return note_mandala(uv, ar, n, t);
	if (scene == 54) return note_soundwave(uv, ar, n, t, beats);
	if (scene == 55) return vec3(1.0, 0.42, 0.62) * note_hearts(uv, ar, n, t);
	if (scene == 56) return note_rainbow(uv, ar, n, t);
	if (scene == 57) return note_portal(uv, ar, n, t);
	if (scene == 58) return note_shatter(uv, ar, n, t);
	return vec3(0.0);
}
