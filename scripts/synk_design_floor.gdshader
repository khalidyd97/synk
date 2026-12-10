shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// SYNK mode's floor highways (ssrg_stage.gd), drawn like the Horizon floor in place of the
// rails and the judgment bar, on the flat stage canvas under the notes. One shader, five looks:
//   1 Tuning Fork      strings run to the horizon over a brass bridge; a hit plucks its string
//   2 Runway at Night  asphalt, edge lights, centre dashes, threshold piano keys, green lights
//   3 Vinyl Groove     a record turning on the beat, its label at the horizon, a tonearm line
//   4 Glass Stairs     a column of glass steps per lane, one step a beat; a hit cracks its step
//   5 Light Table      backlit drafting paper, a ruler at the line; a hit stamps a red seal
// Timing, lanes and notes are untouched: only the floor beneath them changes.
#include "res://scripts/ssrg_warp.gdshaderinc"
#include "res://scripts/synk_tone.gdshaderinc"
uniform int design = 1;
uniform float lane_step = 1.0;
uniform float travel_seconds = 1.0;
uniform float beat_now = 0.0;
uniform float beats_per_second = 2.0;
uniform float lane_count = 13.0;
uniform float edge = 7.3;
uniform float bar_center = 0.23;
uniform float bar_half = 0.88;
uniform float pulse = 0.0;
uniform float reveal = 1.0;
uniform vec3 tone = vec3(0.0, 1.0, 1.0);
// The latest hits: x lane (-6..6), y seconds since the hit (large = none), z strength.
uniform vec4 hits[8];

const vec3 GOLD = vec3(1.0, 0.72, 0.33);
const vec3 CREAM = vec3(1.0, 0.93, 0.82);

varying vec3 canvas;

void vertex() {
	canvas = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 v) {
	vec2 i = floor(v); vec2 f = fract(v); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float band(float d, float w) { return exp(-pow(d / max(w, 0.00001), 2.0)); }

void fragment() {
	float q = 1.0 + canvas.z / ssrg_warp.z;
	if (q <= 0.002) discard;
	float width = ssrg_width(min(q, 1.6));
	float lane = (canvas.x - ssrg_bend_at(q)) / (lane_step * width);
	float p = pow(max(q, 0.0), 1.0 / ssrg_warp.y);
	float ahead = (1.0 - p) * travel_seconds;
	float side = abs(lane);
	float far = clamp(1.0 - q, 0.0, 1.0);
	float rise = smoothstep(0.2, 1.0, q);
	float aa = max(fwidth(lane), 0.0005);
	float beat = beat_now + ahead * beats_per_second;
	float baa = max(fwidth(beat), 0.0005);
	float bd = abs(fract(beat + 0.5) - 0.5);
	float road = smoothstep(edge + 0.12, edge - 0.12, side) * smoothstep(0.0, 0.2, q) * smoothstep(1.25, 0.95, q);
	float rd = abs(side - edge);
	// The judgment line on the floor, as in the Horizon floor.
	float dz = canvas.z - bar_center;
	float zaa = max(fwidth(canvas.z), 0.0005);
	float reach = smoothstep(edge + 0.25, edge - 0.05, side);
	float in_bar = smoothstep(-bar_half - zaa, -bar_half + zaa, dz) * smoothstep(bar_half + zaa, bar_half - zaa, dz) * reach;
	float spacing = 12.0 / max(lane_count - 1.0, 1.0);
	float slot = clamp(floor((lane + 6.0) / spacing + 0.5), 0.0, lane_count - 1.0);
	float slot_x = -6.0 + slot * spacing;
	float fade_far = smoothstep(0.02, 0.3, q);

	vec3 col = vec3(0.0);
	float alpha = road;

	if (design == 1) {
		// TUNING FORK: an ebony board with a faint grain, silver frets on the beat, strings at
		// the lane centres running to the horizon, a brass bridge they rest on at the line.
		float grain = noise(vec2(lane * 7.0 + sin(p * 9.0 + lane) * 0.4, p * 40.0));
		col = vec3(0.045, 0.03, 0.022) * (0.75 + 0.5 * grain) * (0.5 + 0.7 * rise);
		float fret = band(bd, baa * 1.3 + 0.004) * fade_far;
		float bar_line = band(abs(fract(beat / 4.0 + 0.5) - 0.5) * 4.0, baa * 2.0 + 0.006) * fade_far;
		col += vec3(0.55, 0.55, 0.6) * (fret * 0.18 + bar_line * 0.22) * (1.0 + 0.6 * pulse);
		// Mother-of-pearl inlays between the middle strings every four beats.
		float inlay_beat = abs(fract(beat / 4.0) - 0.5) * 4.0;
		float inlay = smoothstep(0.42, 0.3, length(vec2((lane - floor(lane) - 0.5) * 2.2, (inlay_beat) * 1.0))) * step(side, 1.5) * fade_far;
		col += vec3(0.5, 0.55, 0.6) * inlay * 0.10;
		// Each string vibrates after a hit on its lane: a standing wave pinned at the far end and
		// the bridge, and a bright ripple running back up it.
		float shake = 0.0; float glow = 0.0;
		for (int i = 0; i < 8; i++) {
			vec4 h = hits[i];
			if (abs(h.x - slot_x) > spacing * 0.5 || h.y > 2.0) continue;
			float env = exp(-h.y * 3.2) * h.z;
			shake += sin(h.y * 70.0) * env * 0.32 * sin(3.14159 * clamp(p, 0.0, 1.0));
			glow += env + band(p - (1.0 - h.y * 2.2), 0.05) * exp(-h.y * 2.0) * h.z * 1.5;
		}
		float sd = abs(lane - slot_x - shake);
		float gauge = 1.0 + 0.9 * (1.0 - slot / max(lane_count - 1.0, 1.0));
		float core = band(sd, aa * 0.9 * gauge + 0.012 * gauge);
		float halo = band(sd, 0.16);
		float strung = smoothstep(0.0, 0.25, q) * (1.0 - smoothstep(bar_half * 0.2, bar_half * 0.2 + zaa * 2.0, dz));
		vec3 wire = mix(vec3(0.75, 0.72, 0.68), vec3(0.95, 0.78, 0.5), 1.0 - slot / max(lane_count - 1.0, 1.0));
		col += wire * core * strung * (0.35 + 0.5 * rise + 1.2 * glow);
		col += GOLD * halo * strung * glow * 0.35;
		// The brass bridge: a narrow bar across the line, lit along its top edge, with a dark
		// saddle notch under every string.
		float bridge_half = bar_half * 0.32;
		float in_bridge = smoothstep(-bridge_half - zaa, -bridge_half + zaa, dz) * smoothstep(bridge_half + zaa, bridge_half - zaa, dz) * reach;
		float sheen = 0.6 + 0.4 * band(dz + bridge_half * 0.4, bridge_half * 0.5);
		vec3 brass = mix(vec3(0.42, 0.27, 0.1), vec3(0.95, 0.72, 0.36), sheen) * (1.0 + 0.3 * pulse);
		brass *= 1.0 - 0.55 * band(lane - slot_x, 0.07);
		col = mix(col, brass, in_bridge);
		col += GOLD * band(dz - bridge_half, zaa * 1.2) * reach * 0.6;
		alpha = max(alpha, in_bridge);
	} else if (design == 2) {
		// RUNWAY AT NIGHT: grained asphalt with tyre marks near the threshold, white edge lights
		// one every half beat, centre-line dashes, touchdown bars every eight beats, piano-key
		// stripes on the line and a row of green threshold lights just before it.
		float grit = hash(floor(vec2(lane * 30.0, p * 260.0)));
		col = vec3(0.055, 0.058, 0.064) * (0.8 + 0.4 * mix(grit, 0.5, far)) * (0.55 + 0.6 * rise);
		float tyre = noise(vec2(lane * 3.0, p * 6.0)) * band(side - 1.6, 0.9) * smoothstep(0.6, 0.95, p);
		col *= 1.0 - 0.35 * tyre;
		float dash_on = step(0.45, fract(beat * 0.5));
		col += vec3(0.85) * band(lane, aa + 0.06) * dash_on * fade_far * 0.32;
		float tz = step(fract(beat / 8.0), 0.12) * smoothstep(1.4, 1.5, side) * smoothstep(3.6, 3.5, side);
		col += vec3(0.8) * tz * fade_far * 0.16;
		float bd2 = abs(fract(beat * 2.0 + 0.5) - 0.5);
		float lamp = band(rd, 0.09 + aa) * band(bd2, 0.07 + baa * 2.0);
		float lamp_halo = band(rd, 0.5) * band(bd2, 0.16);
		vec3 lamp_col = mix(vec3(1.0, 0.25, 0.15), vec3(1.0, 0.95, 0.85), smoothstep(0.15, 0.5, q));
		col += lamp_col * (lamp * 1.6 + lamp_halo * 0.25 * (1.0 + pulse)) * smoothstep(0.02, 0.15, q) * smoothstep(1.3, 1.0, q);
		// Piano keys: white stripes along the road inside the threshold band.
		float key = smoothstep(0.35, 0.37, abs(fract(lane * 0.9) - 0.5));
		vec3 keys = mix(col, vec3(0.78), key * 0.55 * (1.0 + 0.2 * pulse));
		col = mix(col, keys, in_bar);
		col += vec3(0.9) * (band(dz - bar_half, zaa * 1.3) + band(dz + bar_half, zaa * 1.3)) * reach * 0.5;
		// Green threshold lights, a row nearer the player than the line.
		float row_z = abs(dz - bar_half - 0.55);
		float green = band(row_z, 0.07) * band(abs(fract(lane * 1.5) - 0.5), 0.09) * reach;
		col += vec3(0.25, 1.0, 0.45) * (green * 1.4 + band(row_z, 0.35) * 0.05);
	} else if (design == 3) {
		// VINYL GROOVE: a record seen from its rim, the spindle at the horizon. Fine grooves,
		// a sheen that turns with the beat, a dark run-out band every four bars, the label up
		// the road, and a silver tonearm line at the judgment line with its headshell on the right.
		vec2 v = vec2(lane / 6.0 * 0.62, p);
		vec2 c = vec2(-0.9, 0.78);
		float r = length(v - c);
		float ang = atan(v.x, v.y - c.y);
		float spin = beat_now * 0.785398;
		float raa = max(fwidth(r), 0.00002);
		float groove = 0.5 + 0.5 * sin(r * 170.0);
		groove = mix(groove, 0.5, smoothstep(0.2, 0.7, raa * 170.0 / 6.28));
		col = vec3(0.05, 0.05, 0.058) * (0.55 + 0.9 * groove) * (0.5 + 0.7 * rise);
		float sheen = pow(abs(cos(ang * 3.0 + spin)), 10.0);
		col += vec3(0.75, 0.78, 0.9) * sheen * (0.5 + 0.5 * groove) * (0.06 + 0.16 * rise) * (1.0 + 0.6 * pulse);
		float runout = band(abs(fract(r * 4.0 + 0.5) - 0.5), 0.025 + raa * 4.0);
		col *= 1.0 - 0.75 * runout;
		col += vec3(0.5, 0.52, 0.6) * band(abs(fract(r * 4.0 + 0.5) - 0.5) - 0.03, 0.006 + raa * 4.0) * 0.12;
		float label = 0.0;
		vec3 paper = mix(vec3(0.55, 0.12, 0.12), vec3(0.85, 0.35, 0.18), 0.5 + 0.5 * sin(ang * 3.0 - spin));
		paper *= 0.55 + 0.35 * smoothstep(0.2, 0.1, r);
		col = mix(col, paper * 0.75, label);
		col += CREAM * band(r - 0.12, 0.004 + raa) * label * 0.3;
		col = mix(col, vec3(0.0), smoothstep(0.02, 0.015, r));
		alpha = max(road, label * smoothstep(0.0, 0.05, q) * reach);
		// Ripples spread round the groove from each hit, along the rings.
		for (int i = 0; i < 8; i++) {
			vec4 h = hits[i];
			if (h.y > 1.2) continue;
			vec2 hv = vec2(h.x / 6.0 * 0.62, 1.0);
			float hr = length(hv - c);
			float along = abs(atan(v.x, v.y - c.y) - atan(hv.x, hv.y - c.y)) * hr;
			float ring = band(r - hr, 0.006 + raa * 2.0) * band(along - h.y * 0.5, 0.05 + h.y * 0.1);
			col += GOLD * ring * exp(-h.y * 2.5) * h.z * 1.2;
		}
		// The tonearm: a silver line across the record at the judgment line, its headshell
		// and counterweight drawn off the right edge.
		float arm = band(dz, zaa * 1.6 + 0.05);
		col += vec3(0.85, 0.87, 0.92) * arm * reach * 0.55;
		col += vec3(0.9, 0.85, 0.75) * band(dz, bar_half) * reach * 0.06 * (1.0 + pulse);
		col += GOLD * band(rd, 0.05 + aa) * smoothstep(0.05, 0.4, q) * smoothstep(1.3, 1.0, q) * 0.35;
	} else if (design == 4) {
		// GLASS STAIRS: each lane a column of glass, one step a beat coming toward you, each
		// step lit along its front edge and darker toward its riser. A hit shatters the step
		// at the line in its lane; a frosted glass ledge marks the line.
		float local = (lane - slot_x) / spacing;
		float gap = smoothstep(0.43, 0.48, abs(local));
		float t = fract(beat);
		vec3 tint = vec3(0.32, 0.5, 0.95);
		float face = mix(0.34, 0.035, sqrt(t)) * (0.45 + 0.7 * rise);
		col = tint * face;
		col *= 1.0 - 0.7 * smoothstep(0.82, 0.99, t) * fade_far;
		col += vec3(0.8, 0.92, 1.0) * band(t, baa * 1.5 + 0.006) * fade_far * (0.9 + 0.5 * pulse);
		float cell = hash(vec2(floor(beat), slot));
		col += vec3(0.8, 0.9, 1.0) * pow(cell, 12.0) * band(t - 0.3, 0.12) * fade_far * (0.3 + 0.8 * pulse);
		col *= 1.0 - gap * 0.85;
		col += tint * band(abs(local) - 0.46, 0.02) * 0.15 * fade_far;
		// Cracks: Voronoi edges around the hit point, flashing white and fading.
		for (int i = 0; i < 8; i++) {
			vec4 h = hits[i];
			if (abs(h.x - slot_x) > spacing * 0.5 || h.y > 0.9) continue;
			vec2 uv = vec2(lane - h.x, dz * 1.2) * 3.0;
			vec2 g = floor(uv); vec2 f = fract(uv);
			float d1 = 8.0; float d2 = 8.0;
			for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
				vec2 o = vec2(float(x), float(y));
				vec2 pnt = o + vec2(hash(g + o), hash(g + o + 17.0)) - f;
				float d = dot(pnt, pnt);
				if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
			}
			float crack = band(sqrt(d2) - sqrt(d1), 0.06);
			float zone = band(length(vec2(lane - h.x, dz)), 0.55 + h.y * 0.8);
			float env = exp(-h.y * 4.5) * h.z;
			col += vec3(0.85, 0.95, 1.0) * crack * zone * env * 1.6 + tint * zone * env * 0.25;
		}
		float frost = in_bar * (0.55 + 0.45 * band(dz + bar_half * 0.5, bar_half * 0.6));
		col = mix(col, vec3(0.5, 0.62, 0.85) * (0.55 + 0.25 * pulse), frost * 0.55);
		col += vec3(0.85, 0.95, 1.0) * band(dz - bar_half, zaa * 1.2) * reach * 0.7;
		col += vec3(0.7, 0.85, 1.0) * band(rd, 0.04 + aa) * fade_far * 0.3;
	} else {
		// LIGHT TABLE: drafting paper lit from beneath, brightest in the middle, with pale blue
		// lane and beat rules; a wooden ruler on the line with ink ticks. A hit stamps a red
		// seal on the ruler in its lane that slowly fades.
		float fibre = noise(vec2(lane * 18.0, p * 160.0)) * 0.5 + noise(vec2(lane * 60.0, p * 500.0)) * 0.5;
		float lamp = 1.0 - 0.55 * smoothstep(0.0, edge, side);
		vec3 paper = vec3(0.30, 0.285, 0.255) * (0.9 + 0.12 * mix(fibre, 0.5, far)) * lamp * (0.4 + 0.75 * rise);
		col = paper;
		vec3 rule = vec3(0.35, 0.55, 0.85);
		float lane_rule = band(abs(lane - slot_x) - spacing * 0.5, aa * 0.8 + 0.006) * step(side, 6.0 + spacing * 0.5);
		float minor = band(bd, baa * 0.9 + 0.002);
		float major = band(abs(fract(beat / 4.0 + 0.5) - 0.5) * 4.0, baa * 1.8 + 0.004);
		col = mix(col, rule * 0.6, (lane_rule * 0.35 + minor * 0.25 + major * 0.45) * fade_far);
		col = mix(col, vec3(0.45, 0.2, 0.15), band(rd, aa + 0.025) * 0.6 * fade_far);
		// The ruler.
		vec3 wood = vec3(0.62, 0.5, 0.32) * (0.85 + 0.15 * noise(vec2(lane * 2.0, dz * 30.0)));
		col = mix(col, wood * (0.95 + 0.1 * pulse), in_bar * 0.92);
		float tick_len = (abs(fract(lane * 4.0 + 0.5) - 0.5) < 0.03) ? (abs(fract(lane + 0.5) - 0.5) < 0.04 ? 0.6 : 0.3) : 0.0;
		float tick = step(dz, bar_half) * step(bar_half - tick_len * bar_half, dz) * step(0.01, tick_len);
		col = mix(col, vec3(0.08, 0.06, 0.05), tick * in_bar);
		col = mix(col, vec3(0.1, 0.08, 0.06), band(dz + bar_half, zaa * 1.2) * reach * 0.8);
		for (int i = 0; i < 8; i++) {
			vec4 h = hits[i];
			if (h.y > 1.6) continue;
			float rr = length(vec2((lane - h.x) * 0.9, dz * 1.1));
			float wobble = noise(vec2(atan(lane - h.x, dz) * 4.0, h.x)) * 0.06;
			float ring = smoothstep(0.44 + wobble, 0.40 + wobble, rr) * smoothstep(0.29, 0.33, rr);
			float dot_ = smoothstep(0.14, 0.11, rr);
			float ink = (ring + dot_) * min(1.0, h.y * 30.0 + 0.2) * (1.0 - smoothstep(0.6, 1.6, h.y)) * h.z;
			col = mix(col, vec3(0.75, 0.12, 0.08), clamp(ink, 0.0, 1.0) * 0.85);
		}
	}

	// Every look: a soft light where a lane was just hit, at the line.
	for (int i = 0; i < 8; i++) {
		vec4 h = hits[i];
		if (h.y > 0.4 || design == 5) continue;
		col += CREAM * band(lane - h.x, spacing * 0.4) * band(dz, bar_half * 1.5) * exp(-h.y * 9.0) * h.z * 0.25 * road;
	}

	col *= smoothstep(edge + 0.45, edge + 0.1, side) * smoothstep(0.0, 0.03, q) * smoothstep(1.5, 1.15, q);
	ALBEDO = synk_turn(col, design == 5 || design == 1 ? vec3(0.0, 1.0, 1.0) : tone) * reveal;
	ALPHA = clamp(alpha, 0.0, 1.0) * reveal;
}
