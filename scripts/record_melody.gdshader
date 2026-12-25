shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
// Recorder melody guide: the tune as a line across the lanes, with a short bar where each of its
// notes starts. While recording it comes down the road to the judgment line, like the notes already
// in the chart, so a finger can follow it. In Correct mode it lies beside the recorded notes and
// runs up with them (flow_up).
uniform sampler2D plan : filter_nearest, repeat_disable;   // a frame per texel: lane, certainty, seconds to the nearest start, linked to the next
uniform float frame_count = 0.0;
uniform float frame_time = 0.046;
uniform float first_time = 0.046;
uniform float now = 0.0;
uniform float speed = 10.0;
uniform float first_lane_x = -6.0;
uniform float lane_step = 1.0;
uniform bool flow_up = false;
uniform vec4 tint : source_color = vec4(0.36, 0.93, 0.76, 1.0);
varying vec3 drawn;   // where the pixel is on the drawn canvas
#include "res://scripts/ssrg_warp.gdshaderinc"
void vertex() {
	VERTEX = ssrg_warp_canvas(VERTEX, MODEL_MATRIX);
	drawn = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
// The road position (x, z) under a drawn pixel. Worked back per pixel: between two rows of the
// mesh the road's perspective is only roughly right, which gives a thin line jagged edges.
vec2 road_at(vec3 p) {
	if (ssrg_warp.x < 0.5) return p.xz;
	float q = max(1.0 + p.z / ssrg_warp.z, 0.00001);
	float progress = ssrg_even > 0.0 ? (q - ssrg_even) / (1.0 - ssrg_even) : pow(q, 1.0 / ssrg_warp.y);
	return vec2((p.x - ssrg_bend_at(q)) / ssrg_width(q), (progress - 1.0) * ssrg_warp.w);
}
vec4 frame_at(float index) {
	int i = int(clamp(index, 0.0, frame_count - 1.0));
	int row = textureSize(plan, 0).x;
	return texelFetch(plan, ivec2(i % row, i / row), 0);
}
void fragment() {
	vec2 world = road_at(drawn);
	float t = flow_up ? now + world.y / speed : now - world.y / speed;
	float lane = (world.x - first_lane_x) / lane_step;
	float across = fwidth(lane);
	float along = fwidth(t);
	float place = (t - first_time) / frame_time;
	float alpha = 0.0;
	float white = 0.0;
	if (frame_count > 1.0 && place > -0.5 && place < frame_count - 0.5) {
		// The nearest start, and the first frame of the note it begins.
		vec4 near = frame_at(round(place));
		float start_place = clamp(round(place), 0.0, frame_count - 1.0) + near.b / frame_time;
		float opening = ceil(start_place - 0.01);   // a start exactly on a frame opens that frame, as in melody_guide.gd
		// The line: from this frame to the next when they belong to one note, flat otherwise. It
		// changes note exactly at the start, not at the frame after it.
		float base = floor(place);
		float here = round(place);
		if (place >= start_place) { base = max(base, opening); here = max(here, opening); }
		else { base = min(base, opening - 1.0); here = min(here, opening - 1.0); }
		vec4 a = frame_at(base);
		vec4 b = frame_at(base + 1.0);
		vec4 own = frame_at(here);
		float part = clamp(place - base, 0.0, 1.0);
		bool joined = a.a > 0.5;
		float centre = joined ? mix(a.r, b.r, part) : own.r;
		float sure = joined ? mix(a.g, b.g, part) : own.g;
		// Kept equally thick where it runs steeply across the lanes.
		float slope = joined ? (b.r - a.r) * lane_step / (frame_time * speed) : 0.0;
		float off = abs(lane - centre) / sqrt(1.0 + slope * slope);
		alpha = (1.0 - smoothstep(0.15, 0.15 + across * 1.5, off)) * sure;
		alpha = max(alpha, exp(-off * off * 7.0) * 0.26 * sure);
		// A start: a thin bar across the line at the exact moment, however far away it is.
		if (abs(near.b) < 1.0) {
			float start = first_time + start_place * frame_time;
			vec4 note = frame_at(opening + 1.0);
			float bar = 1.0 - smoothstep(along * 1.6, along * 2.8, abs(t - start));
			bar *= 1.0 - smoothstep(0.62, 0.62 + across * 1.5, abs(lane - note.r));
			bar *= step(0.01, note.g);
			white = bar;
			alpha = max(alpha, bar * (0.45 + 0.55 * note.g));
		}
	}
	float far = ssrg_warp.x > 0.5 ? ssrg_reveal(world.y) : smoothstep(-60.0, -45.0, world.y);
	ALBEDO = mix(tint.rgb, vec3(1.0), white * 0.75);
	ALPHA = alpha * far * 0.92;
}
