shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// SYNK mode's "Vinyl" highway (ssrg_stage.gd): a real record lying on the stage. Its spindle
// is the highway's vanishing point, so the lanes are radii of the record and the notes ride
// outward across the grooves toward the judgment line.
//   - the record turns once a bar; the song's cover is its label
//   - fine grooves, smooth gaps between tracks, dust specks turning with it
//   - the rails: a lamp's reflection in the grooves, two streaks along the road's edges
//   - a hit scratches: the record jerks, a streak is cut along its groove and a glint runs round it
// Drawn on the flat stage canvas like the Horizon floor: a circle there is the record seen
// at the highway's angle. Timing, lanes and notes are untouched.
#include "res://scripts/ssrg_warp.gdshaderinc"
uniform float lane_step = 1.0;
uniform float beat_now = 0.0;
uniform float edge = 7.3;
uniform float bar_center = 0.23;
uniform float bar_half = 0.88;
uniform float pulse = 0.0;
uniform float reveal = 1.0;
uniform vec4 hits[8];
uniform sampler2D label_art : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_label = false;

const float LABEL = 0.3;      // radii in units of spindle-to-judgment-line distance
const float RECORD = 1.3;
const float SPINDLE = 9.5;    // how far up the road the spindle sits, in lane widths

varying vec3 canvas;
void vertex() { canvas = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float hash(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
float band(float d, float w) { return exp(-pow(d / max(w, 0.00001), 2.0)); }
// The record is drawn at FIT of its size, raised by LIFT world units, so the whole disc sits
// on screen: from just under the cover tile at the top to just below the judgment line.
const float FIT = 0.5;
const float LAMP = 0.3;    // the label's lamp light, either side of straight down the road (radians)
const float LIFT = 3.2;
// A point on the stage canvas (x, z) to the record's flat coordinates: lane widths across and
// toward the player, from the spindle.
vec2 record_point(vec2 c) {
	c = vec2(c.x * FIT, c.y * FIT + LIFT);
	float q = max(1.0 + c.y / ssrg_warp.z, 0.0001);
	float lane = c.x / (lane_step * ssrg_width(min(q, 1.6)));
	// The lanes run in true perspective to the vanishing point (x scales with q), so the road is
	// a real tilted plane: depth is 1/q. Note timing has its own curve, which would pull a circle
	// into a teardrop, so the record uses the plane's true depth instead.
	float ahead = (ssrg_warp.z / lane_step) * (1.0 / q - 1.0);
	return vec2(lane, SPINDLE - ahead);
}
float segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

void fragment() {
	// The record lies flat on the road, in the highway's own perspective.
	if (1.0 + (canvas.z * FIT + LIFT) / ssrg_warp.z <= 0.002) discard;
	float W = SPINDLE;
	vec2 d = record_point(canvas.xz);              // from the spindle, +y toward the player
	float line_width = lane_step * ssrg_width(1.0);
	float lane = canvas.x / line_width;            // the real lane, for the judgment line
	float r = length(d) / W;
	float ang = atan(d.x, d.y);
	float turn = beat_now / 4.0 * TAU;               // once a bar
	// A hit scratches: the record is jerked back and forth for a moment.
	for (int i = 0; i < 8; i++) turn += sin(hits[i].y * 38.0) * exp(-hits[i].y * 9.0) * hits[i].z * 0.09;
	float a = ang + turn;
	float raa = max(fwidth(r), 0.000002);
	vec3 col = vec3(0.0);
	float alpha = 0.0;

	if (r < RECORD) {
		alpha = 1.0;
		// Grooves, a touch off-centre so the rings sway as the record turns.
		float rr = r + 0.0015 * sin(a);
		float freq = 620.0;
		float g = 0.5 + 0.5 * sin(rr * freq);
		g = mix(g, 0.5, smoothstep(0.25, 0.8, raa * freq / TAU));
		// Gaps between tracks: smooth, no grooves, a little glossier.
		float gaps = 0.0;
		for (int i = 0; i < 5; i++) {
			float at = 0.44 + float(i) * 0.17 + 0.012 * hash(vec2(float(i), 3.0));
			gaps = max(gaps, smoothstep(0.009 + raa, 0.004, abs(rr - at)));
		}
		float grooved = (1.0 - gaps) * smoothstep(LABEL + 0.02, LABEL + 0.05, r) * smoothstep(RECORD - 0.015, RECORD - 0.03, r);
		col = vec3(0.016, 0.016, 0.019) + vec3(0.03, 0.03, 0.034) * g * grooved;
		// The highway's rails: the lamp's reflection in the grooves, two shining streaks lying
		// along the road's edges (where the judgment line ends) and running into the vanishing
		// point with the lanes; narrow and bright on the grooves, softer on the smooth gaps.
		float road_q = 1.0 + canvas.z / ssrg_warp.z;
		float road_lane = canvas.x / (lane_step * ssrg_width(clamp(road_q, 0.0001, 1.6)));
		float rail_d = abs(abs(road_lane) - edge);
		float rail_len = smoothstep(0.0, 0.12, road_q);
		float streak = band(rail_d, 0.32) * rail_len;
		float wide = band(rail_d, 1.5) * rail_len;
		vec3 sheen = vec3(0.9, 0.92, 1.0) * (streak * (0.16 + 0.3 * g) * grooved + wide * 0.035 + streak * gaps * 0.6);
		// A faint rainbow along the streaks, as the groove walls split the light.
		sheen += vec3(0.5 + 0.5 * sin(r * 40.0), 0.5 + 0.5 * sin(r * 40.0 + 2.1), 0.5 + 0.5 * sin(r * 40.0 + 4.2)) * streak * grooved * 0.08;
		col += sheen * 0.8 * (1.0 + 0.5 * pulse);
		// Dust specks that turn with the record.
		vec2 cell = vec2(floor(a / TAU * 400.0), floor(r * 120.0));
		float speck = step(0.996, hash(cell)) * band(fract(a / TAU * 400.0) - 0.5, 0.18) * band(fract(r * 120.0) - 0.5, 0.18);
		col += vec3(0.5) * speck * grooved;
		// Faint guides along each lane, which on this record are radii.
		float lane_here = d.x / max(lane_step * d.y / W, 0.0001);
		float guide = band(lane_here - round(lane_here), fwidth(lane_here) * 0.8 + 0.01) * step(abs(lane_here), 6.4);
		col += vec3(0.8, 0.85, 1.0) * guide * 0.035 * smoothstep(0.4, 0.9, r);
		// The label: the song's cover turning with the record, a ring pressed round it, and the
		// silver spindle.
		if (r < LABEL + 0.004) {
			vec2 local = vec2(cos(turn) * d.x - sin(turn) * d.y, sin(turn) * d.x + cos(turn) * d.y) / (W * LABEL);
			vec3 paper = vec3(0.62, 0.1, 0.1) * (0.8 + 0.2 * band(length(local) - 0.6, 0.3));
			if (has_label) paper = texture(label_art, local * 0.5 + 0.5).rgb;
			paper *= 0.8 + 0.25 * (pow(max(cos(ang - LAMP), 0.0), 30.0) + pow(max(cos(ang + LAMP), 0.0), 30.0));
			col = mix(col, paper, smoothstep(LABEL + 0.004, LABEL - 0.002, r));
			col = mix(col, vec3(0.0), band(r - LABEL * 0.94, raa * 1.5 + 0.0015) * 0.6);
		}
		col = mix(col, vec3(0.75, 0.76, 0.8) * (0.7 + 0.3 * cos(ang * 2.0)), smoothstep(0.022, 0.018, r));
		// Each hit: a glint running round its groove both ways.
		for (int i = 0; i < 8; i++) {
			vec4 h = hits[i];
			if (h.y > 0.8) continue;
			vec2 hp = record_point(vec2(h.x * line_width, bar_center));
			float hr = length(hp) / W;
			float ha = atan(hp.x, hp.y);
			float along = abs(ang - ha) * hr;
			float glint = band(r - hr, 0.004 + raa * 2.0) * band(along - h.y * 0.6, 0.03 + h.y * 0.05);
			col += vec3(1.0, 0.85, 0.6) * glint * exp(-h.y * 3.0) * h.z * 1.4;
			// The scratch: a bright streak along the groove either side of the hit, cut in at once
			// and fading as the groove carries it away.
			float scratch = band(r - hr, 0.0025 + raa * 1.5) * smoothstep(0.08 + h.y * 0.3, 0.0, along) * exp(-h.y * 5.0);
			col += vec3(1.0, 0.95, 0.85) * scratch * h.z * 2.2;
		}
	}

	// The judgment line: a fine silver line across the lanes.
	float dz = canvas.z - bar_center;
	float zaa = max(fwidth(canvas.z), 0.0005);
	float reach = smoothstep(edge + 0.25, edge - 0.05, abs(lane));
	col += vec3(0.85, 0.87, 0.95) * band(dz, zaa * 1.4 + 0.03) * reach * 0.5 * (1.0 + 0.4 * pulse);
	col += vec3(0.8, 0.8, 0.9) * band(dz, bar_half) * reach * 0.05;

	ALBEDO = col * reveal;
	ALPHA = alpha * reveal;
}
