shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// SYNK mode's "Horizon floor" highway (ssrg_stage.gd): a glossy dark floor running into a
// sunset glow, in place of the rails and the judgment bar. Drawn on the flat stage canvas
// under the notes, with the same projection and camera as the rest of the SKD stage:
//   - lane lines that fade out toward the sides and into the distance, no rails
//   - lines across the floor on every beat, passing beneath the notes toward the player
//   - the sunset's reflection: a warm glow down the middle, brightest far away
//   - a frosted glass judgment bar across the road, edged in light
//   - a sheet of frosted glass over the road: mottled frost, two diagonal glints, bevelled edges
#include "res://scripts/ssrg_warp.gdshaderinc"
#include "res://scripts/synk_tone.gdshaderinc"
uniform float lane_step = 1.0;          // world units between lane centres (highway_3d SSRG_STEP)
uniform float travel_seconds = 1.0;     // how long a note takes from the far end to the line
uniform float beat_now = 0.0;           // the song's beat at the judgment line
uniform float beats_per_second = 2.0;
uniform float edge = 7.3;              // the road's two edge lines, in lanes from the middle: past
                                        // the outer lanes' centres (6) by more than half a lane, so
                                        // lane 1 and 13 notes sit inside the road
uniform float bar_center = 0.23;       // the bar's middle, toward the player from the judged line: the
                                        // centre of the lane's hit ring as it is drawn on the floor
uniform float bar_half = 0.88;         // half the judgment bar's depth on the floor, in world units: a
                                        // little taller than a note at the line
uniform float bow = 0.0;               // how far below the line the arc's ends dip, in world units
uniform float pulse = 0.0;              // 0..1, a kick on the beat
uniform float reveal = 1.0;             // 0..1 while the stage intro builds the highway
uniform vec3 tone = vec3(0.0, 1.0, 1.0);   // SYNK mode adaptive colours

const vec3 CORAL = vec3(1.0, 0.42, 0.24);
const vec3 GOLD = vec3(1.0, 0.72, 0.33);
const vec3 CREAM = vec3(1.0, 0.93, 0.82);
const vec3 ICE = vec3(0.78, 0.84, 1.0);

varying vec3 canvas;

// Smooth value noise for the frosted glass, 0..1.
float frost_hash(vec2 at) { return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453); }
float frost_noise(vec2 at) {
	vec2 cell = floor(at);
	vec2 f = fract(at);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(frost_hash(cell), frost_hash(cell + vec2(1.0, 0.0)), f.x),
		mix(frost_hash(cell + vec2(0.0, 1.0)), frost_hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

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
	// The sunset's reflection on the glossy floor: down the middle, brightest far away.
	float reflect = exp(-pow(lane / (2.2 + 3.0 * far), 2.0)) * (0.05 + 0.30 * pow(far, 2.0));
	col += CORAL * reflect;
	col += CORAL * 0.035 * exp(-pow(side / 7.0, 2.0)) * smoothstep(1.15, 0.6, q);

	// A sheet of frosted glass between the two edges: a cool frost over the whole road, brighter
	// at a glancing angle far away and thicker toward the edges, mottled with soft clouds and
	// a fine grain, with two soft diagonal glints of light across it and a bevelled rim just
	// inside each edge. The mottling is fixed to the road, so it doesn't crawl.
	float glass = smoothstep(edge + 0.12, edge - 0.12, side) * smoothstep(0.0, 0.2, q) * smoothstep(1.25, 0.95, q);
	vec2 frost_at = vec2(lane * 1.6, p * 26.0);
	float cloud = frost_noise(frost_at * 0.35) * 0.65 + frost_noise(frost_at * 0.9 + 7.3) * 0.35;
	float grain = frost_noise(frost_at * 6.0 + 3.1);
	float frost = 0.085 + 0.08 * far * far + 0.06 * smoothstep(edge - 2.6, edge - 0.2, side);
	col += ICE * glass * frost * (0.7 + 0.6 * cloud + 0.25 * (grain - 0.5));
	float slant = lane * 0.16 + p * 2.6;
	float glint = exp(-pow((slant - 1.35) / 0.22, 2.0)) * 0.07 + exp(-pow((slant - 1.75) / 0.05, 2.0)) * 0.05;
	col += CREAM * glass * glint * smoothstep(0.2, 0.55, q);
	float bevel = exp(-pow((side - (edge - 0.22)) / 0.10, 2.0));
	col += ICE * bevel * glass * 0.10;

	// Lane lines between the thirteen lanes, fading out toward the sides and into the distance.
	float edge_fade = exp(-pow(side / 5.4, 2.0));
	float boundary = abs(fract(lane) - 0.5);
	float aa = max(fwidth(lane), 0.0005);
	float lane_line = exp(-pow(boundary / (aa * 1.1), 2.0)) * step(side, 6.0);
	col += GOLD * lane_line * 0.20 * edge_fade * smoothstep(0.0, 0.25, q) * smoothstep(1.2, 0.9, q);
	// The two outermost lines are a little brighter, so the play area still reads.
	float outer = exp(-pow((side - edge) / (aa * 1.4), 2.0));
	col += GOLD * outer * 0.24 * smoothstep(0.0, 0.3, q) * smoothstep(1.2, 0.9, q);

	// A line across the floor on every beat, travelling toward the player with the notes.
	float beat = beat_now + ahead * beats_per_second;
	float bd = abs(fract(beat + 0.5) - 0.5);
	float baa = max(fwidth(beat), 0.0005);
	float beat_line = exp(-pow(bd / (baa * 1.2), 2.0)) * exp(-pow(side / (edge + 0.3), 6.0));
	col += GOLD * beat_line * 0.13 * smoothstep(0.02, 0.3, q) * step(canvas.z - bar_center, -bar_half);

	// The judgment bar: a band of brighter frosted glass across the road, centred on the line
	// notes are judged at. A bright cream edge along its far side, a thinner gold edge along its
	// near side, and a soft coral glow through its middle that kicks on the beat. Its ends stop
	// at the road's edges. (bow above 0 dips its ends toward the player.)
	float arc_z = bow * pow(clamp(lane / 6.8, -1.0, 1.0), 2.0);
	float dz = canvas.z - arc_z - bar_center;
	float zaa = max(fwidth(canvas.z), 0.0005);
	float reach = smoothstep(edge + 0.25, edge - 0.05, side);
	float inside_bar = smoothstep(-bar_half - zaa, -bar_half + zaa, dz) * smoothstep(bar_half + zaa, bar_half - zaa, dz) * reach;
	float far_edge = exp(-pow((dz + bar_half) / (zaa * 1.4), 2.0)) * reach;
	float near_edge = exp(-pow((dz - bar_half) / (zaa * 1.1), 2.0)) * reach;
	float middle = exp(-pow(dz / (bar_half * 0.55), 2.0)) * reach;
	float halo = exp(-pow(dz / (bar_half * 3.0), 2.0)) * reach;
	float bar_frost = frost_noise(vec2(lane * 2.2, dz * 9.0) + 11.0);
	col *= mix(1.0, 0.45, inside_bar);   // the floor's lines show only faintly through the bar
	col += ICE * inside_bar * (0.12 + 0.05 * bar_frost);
	col += CORAL * inside_bar * (0.10 + 0.12 * pulse);
	col += CORAL * middle * (0.22 + 0.25 * pulse);
	col += CORAL * halo * 0.08;
	col += CREAM * far_edge * 1.0;
	col += GOLD * near_edge * 0.55;
	// Beyond the bar, toward the player, the floor falls away into the dark.
	col *= mix(1.0, 0.35, smoothstep(bar_half, bar_half + 0.6, dz) * (1.0 - near_edge));

	ALBEDO = synk_turn(col, tone) * reveal;
	ALPHA = 1.0;
}
