shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// SYNK mode's "Vinyl" highway (ssrg_stage.gd): a real record lying on the stage. Its spindle
// is the highway's vanishing point, so the lanes are radii of the record and the notes ride
// outward across the grooves toward the judgment line.
//   - the record turns once a bar; the song's cover is its label
//   - a satin black surface with fine grooves, tracks of slightly different gloss and glossy
//     gaps between them, a warm pool of lamplight in front, a few dust motes in the light
//   - the rails: the lamp's reflection in the grooves, satin lines along the road's edges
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
// The wooden player (assets/vinyl_mode): the walnut plinth, the platter's strobe rim, the
// controls on the deck, a spare label for songs without a cover, and the brass judgment bar.
uniform sampler2D wood_art : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rim_art : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D controls_art : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D blank_label : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D brass_art : source_color, filter_linear_mipmap, repeat_disable;

const float LABEL = 0.3;      // radii in units of spindle-to-judgment-line distance
const float RECORD = 1.3;
const float PLATTER = 1.335;   // the platter's strobe rim, round the record
const float SPINDLE = 9.5;    // how far up the road the spindle sits, in lane widths

varying vec3 canvas;
void vertex() { canvas = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float hash(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
float band(float d, float w) { return exp(-pow(d / max(w, 0.00001), 2.0)); }
// The record is drawn at FIT of its size, raised by LIFT world units, so the whole disc sits
// on screen: from just under the cover tile at the top to just below the judgment line.
const float FIT = 1.0;
const float LAMP = 0.3;    // the label's lamp light, either side of straight down the road (radians)
const float LIFT = 4.85;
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
// The controls on the deck: where each sits in controls.png (u0, v0, u1, v1), where on the stage
// canvas (x, z), and how wide it is in lane widths (its height follows the art).
const vec4 START_ART = vec4(0.0347, 0.074, 0.3057, 0.4974);
const vec4 SPEED_ART = vec4(0.3682, 0.181, 0.6353, 0.3912);
const vec4 SLIDER_ART = vec4(0.7466, 0.0278, 0.9067, 0.5333);
const vec4 KNOB_ART = vec4(0.0532, 0.5905, 0.2837, 0.9487);
const vec4 POWER_ART = vec4(0.4048, 0.6425, 0.564, 0.8872);
const vec4 REST_ART = vec4(0.7021, 0.5839, 0.9307, 0.9458);
const float ATLAS_ASPECT = 2048.0 / 1365.0;
// One control on the deck, at a canvas position (x, z) and a width in world units: drawn facing
// the camera, a little squashed to suggest the deck's tilt (laid fully flat, the deck's wide
// perspective at the screen's edges skews them). Returns its colour and coverage, and a soft
// shadow under it.
vec4 deck_control(vec2 c, vec2 at, float width, vec4 art, out float shadow) {
	float aspect = (art.z - art.x) / (art.w - art.y) * ATLAS_ASPECT;
	vec2 size = vec2(width, width / aspect * 0.82);
	vec2 local = (c - at) / size;
	vec2 sh = (c - at - vec2(0.06, 0.1) * width) / size;
	shadow = (1.0 - smoothstep(0.3, 0.6, length(sh))) * 0.55;
	if (abs(local.x) > 0.5 || abs(local.y) > 0.5) return vec4(0.0);
	return texture(controls_art, mix(art.xy, art.zw, local + 0.5));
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
		float rl = length(d);                          // lane widths from the spindle
		float rla = max(fwidth(rl), 0.00001);
		// Where this point is on the real road: the rails and the lamp's pool follow the lanes.
		float road_q = 1.0 + canvas.z / ssrg_warp.z;
		float road_lane = canvas.x / (lane_step * ssrg_width(clamp(road_q, 0.0001, 1.6)));
		float depth = smoothstep(0.02, 0.75, road_q);   // dim into the distance
		// Tracks: smooth gaps between them, each track pressed a little differently, so the
		// surface shows broad bands of slightly different gloss, as a real record does.
		float track_at = (rl - W * LABEL) / 3.4;
		float track = floor(track_at);
		float in_track = fract(track_at);
		float gloss = 0.75 + 0.5 * hash(vec2(track, 7.0));
		float gap = band(min(in_track, 1.0 - in_track) * 3.4, 0.05 + rla * 1.5);
		// Grooves: a fine pitch, filtered so they shimmer where they can be seen and blend into
		// a smooth satin where they can't, with no banding.
		float pitch = 0.11;
		float wob = rl + 0.02 * sin(a);
		float g = 0.5 + 0.5 * sin(wob / pitch * TAU) * exp(-pow(rla / pitch * 1.6, 2.0));
		float grooved = (1.0 - gap) * smoothstep(LABEL + 0.02, LABEL + 0.05, r);
		vec3 black = vec3(0.012, 0.012, 0.015);
		col = black + vec3(0.016, 0.016, 0.02) * g * grooved * gloss;
		// The rails: the lamp's reflection lying along the road's two edges, where the judgment
		// line ends, running with the lanes into the distance: a crisp satin line, a soft glow
		// round it and a wide faint haze; the grooves make it shimmer and each track's gloss
		// shifts it a little, with a slow thin-film tint along its length.
		float rail_d = abs(abs(road_lane) - edge);
		float rail_len = smoothstep(0.0, 0.15, road_q);
		float core = band(rail_d, 0.2);
		float soft = band(rail_d, 0.75);
		float haze = band(rail_d, 2.6);
		float shimmer = 0.92 + 0.16 * g * grooved;
		vec3 film = 0.5 + 0.5 * cos(TAU * (vec3(0.0, 0.33, 0.67) + road_q * 0.6 + 0.1));
		vec3 silver = mix(vec3(0.9, 0.88, 0.86), film, 0.06);
		float lit = (core * 0.55 + soft * 0.16 + haze * 0.035) * shimmer * gloss * rail_len;
		col += silver * lit * depth * (1.0 + 0.35 * pulse);
		// The gaps between tracks catch the light as fine glossy lines where it falls on them.
		float light = soft * 0.8 + haze * 0.3;
		float pool = band(road_lane, 5.5) * smoothstep(0.55, 1.15, road_q);
		col += vec3(0.9, 0.92, 1.0) * gap * (light * 0.35 + pool * 0.05) * depth * rail_len;
		// A warm pool of lamplight on the record in front of the player.
		col += vec3(1.0, 0.78, 0.5) * pool * 0.035 * (0.8 + 0.4 * g) * (1.0 + 0.3 * pulse);
		// A few dust motes, seen only where the light catches them.
		vec2 cell = vec2(floor(a / TAU * 900.0), floor(rl * 3.0));
		float speck = step(0.997, hash(cell)) * band(fract(a / TAU * 900.0) - 0.5, 0.2) * band(fract(rl * 3.0) - 0.5, 0.2);
		col += vec3(0.8) * speck * (light + pool) * 0.5;
		// The label: the song's cover turning with the record, a ring pressed round it, and the
		// silver spindle.
		if (r < LABEL + 0.004) {
			vec2 local = vec2(cos(turn) * d.x - sin(turn) * d.y, sin(turn) * d.x + cos(turn) * d.y) / (W * LABEL);
			vec3 paper = vec3(0.62, 0.1, 0.1) * (0.8 + 0.2 * band(length(local) - 0.6, 0.3));
			paper = has_label ? texture(label_art, local * 0.5 + 0.5).rgb : texture(blank_label, local * 0.5 + 0.5).rgb;
			paper *= 0.8 + 0.25 * (pow(max(cos(ang - LAMP), 0.0), 30.0) + pow(max(cos(ang + LAMP), 0.0), 30.0));
			col = mix(col, paper, smoothstep(LABEL + 0.004, LABEL - 0.002, r));
			col = mix(col, vec3(0.0), band(r - LABEL * 0.94, raa * 1.5 + 0.0015) * 0.6);
		}
		col = mix(col, vec3(0.75, 0.76, 0.8) * (0.7 + 0.3 * cos(ang * 2.0)), smoothstep(0.022, 0.018, r));
		// Each hit scratches its groove: a fine champagne streak cut either side of the hit at
		// once, and a glint running away round the groove, both fading as the record turns on.
		for (int i = 0; i < 8; i++) {
			vec4 h = hits[i];
			if (h.y > 0.8) continue;
			vec2 hp = record_point(vec2(h.x * line_width, bar_center));
			float hrl = length(hp);
			float ha = atan(hp.x, hp.y);
			float along = abs(ang - ha) * hrl;          // lane widths round the groove
			float on_groove = band(rl - hrl, 0.05 + rla * 1.5);
			float glint = on_groove * band(along - h.y * 9.0, 0.5 + h.y * 1.5);
			col += vec3(1.0, 0.86, 0.62) * glint * exp(-h.y * 3.5) * h.z * 0.9;
			float scratch = on_groove * smoothstep(1.4 + h.y * 4.0, 0.0, along) * exp(-h.y * 5.0);
			col += vec3(1.0, 0.94, 0.82) * scratch * h.z * 1.3;
		}
	}

	else if (r < PLATTER) {
		// The platter's brushed rim with its strobe dots, turning with the record.
		alpha = 1.0;
		float t = (r - RECORD) / (PLATTER - RECORD);
		vec3 rim = texture(rim_art, vec2(a / TAU * 48.0, t)).rgb;
		col = rim * 0.75 * (0.85 + 0.15 * pulse);
	} else {
		// The walnut plinth, lit warm, in the platter's shadow next to it, with the controls.
		alpha = 1.0;
		vec2 wuv = d / 18.0;
		vec2 mirrored = abs(fract(wuv * 0.5) * 2.0 - 1.0);
		vec3 wood = textureGrad(wood_art, mirrored, dFdx(wuv), dFdy(wuv)).rgb;
		float shade = mix(0.35, 1.0, smoothstep(PLATTER, PLATTER + 0.06, r));
		col = wood * 0.9 * shade;
		float sh1, sh2, sh3, sh4, sh5, sh6;
		vec2 c = canvas.xz;
		vec4 start_b = deck_control(c, vec2(-9.5, 0.95), 1.45, START_ART, sh1);
		vec4 power_b = deck_control(c, vec2(-10.15, -0.5), 0.5, POWER_ART, sh2);
		vec4 speed_b = deck_control(c, vec2(-10.0, -1.6), 0.95, SPEED_ART, sh3);
		vec4 knob_b = deck_control(c, vec2(9.5, 0.95), 1.3, KNOB_ART, sh4);
		vec4 rest_b = deck_control(c, vec2(10.15, -0.6), 0.8, REST_ART, sh5);
		vec4 slider_b = deck_control(c, vec2(10.25, -2.6), 0.42, SLIDER_ART, sh6);
		col *= 1.0 - max(max(max(sh1, sh2), max(sh3, sh4)), max(sh5, sh6));
		col = mix(col, start_b.rgb, start_b.a);
		col = mix(col, speed_b.rgb, speed_b.a);
		col = mix(col, knob_b.rgb, knob_b.a);
		col = mix(col, rest_b.rgb, rest_b.a);
		col = mix(col, slider_b.rgb, slider_b.a);
		col = mix(col, power_b.rgb * (0.8 + 0.5 * pulse), power_b.a);
	}

	// The judgment line: a brushed brass bar between the rails, catching the lamp on the beat.
	float dz = canvas.z - bar_center;
	float reach = smoothstep(edge + 0.6, edge + 0.3, abs(lane));
	float bar_reach = edge + 1.15;   // the brass art has rounded ends inside its image
	float bar_h = 0.16;
	if (abs(dz) < bar_h && abs(lane) < bar_reach) {
		vec4 brass = texture(brass_art, vec2((lane + bar_reach) / (2.0 * bar_reach), dz / (2.0 * bar_h) + 0.5));
		col = mix(col, brass.rgb * (1.0 + 0.35 * pulse), brass.a);
		alpha = max(alpha, brass.a);
	}
	col += vec3(1.0, 0.82, 0.55) * band(dz, bar_half * 0.8) * reach * 0.04;

	ALBEDO = col * reveal;
	ALPHA = alpha * reveal;
}
