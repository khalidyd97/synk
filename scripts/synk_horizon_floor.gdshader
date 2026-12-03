shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// SYNK mode's "Horizon floor" highway (ssrg_stage.gd): a glossy dark floor running into a
// sunset glow, in place of the rails and the judgment bar. Drawn on the flat stage canvas
// under the notes, with the same projection and camera as the rest of the SKD stage:
//   - lane lines that fade out toward the sides and into the distance, no rails
//   - lines across the floor on every beat, passing beneath the notes toward the player
//   - the sunset's reflection: a warm glow down the middle, brightest far away
//   - a straight line of light as the judgment line
//   - a sheet of glass over the road: faint frost, two diagonal glints and bevelled edges
#include "res://scripts/ssrg_warp.gdshaderinc"
#include "res://scripts/synk_tone.gdshaderinc"
uniform float lane_step = 1.0;          // world units between lane centres (highway_3d SSRG_STEP)
uniform float travel_seconds = 1.0;     // how long a note takes from the far end to the line
uniform float beat_now = 0.0;           // the song's beat at the judgment line
uniform float beats_per_second = 2.0;
uniform float edge = 7.3;              // the road's two edge lines, in lanes from the middle: past
                                        // the outer lanes' centres (6) by more than half a lane, so
                                        // lane 1 and 13 notes sit inside the road
uniform float bow = 0.0;               // how far below the line the arc's ends dip, in world units
uniform float pulse = 0.0;              // 0..1, a kick on the beat
uniform float reveal = 1.0;             // 0..1 while the stage intro builds the highway
uniform vec3 tone = vec3(0.0, 1.0, 1.0);   // SYNK mode adaptive colours

const vec3 CORAL = vec3(1.0, 0.42, 0.24);
const vec3 GOLD = vec3(1.0, 0.72, 0.33);
const vec3 CREAM = vec3(1.0, 0.93, 0.82);
const vec3 ICE = vec3(0.78, 0.84, 1.0);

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
	// The sunset's reflection on the glossy floor: down the middle, brightest far away.
	float reflect = exp(-pow(lane / (2.2 + 3.0 * far), 2.0)) * (0.05 + 0.30 * pow(far, 2.0));
	col += CORAL * reflect;
	col += CORAL * 0.035 * exp(-pow(side / 7.0, 2.0)) * smoothstep(1.15, 0.6, q);

	// A sheet of glass between the two edges: a faint cool frost over the whole road, brighter
	// at a glancing angle far away, with two soft diagonal glints of light across it and a
	// bevelled rim just inside each edge.
	float glass = smoothstep(edge + 0.12, edge - 0.12, side) * smoothstep(0.0, 0.2, q) * smoothstep(1.25, 0.95, q);
	col += ICE * glass * (0.045 + 0.06 * far * far);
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
	col += GOLD * beat_line * 0.13 * smoothstep(0.02, 0.3, q) * step(canvas.z, 0.0);

	// The judgment line: a straight line of light (bow above 0 dips its ends toward the player).
	float arc_z = bow * pow(clamp(lane / 6.8, -1.0, 1.0), 2.0);
	float dz = canvas.z - arc_z;
	float zaa = max(fwidth(canvas.z), 0.0005);
	float reach = smoothstep(edge + 1.1, edge + 0.1, side);
	float arc_core = exp(-pow(dz / (zaa * 1.4), 2.0));
	float arc_glow = exp(-pow(dz / (zaa * 16.0), 2.0));
	col += CREAM * arc_core * 1.1 * reach;
	col += CORAL * arc_glow * (0.35 + 0.25 * pulse) * reach;
	// Beyond the line, toward the player, the floor falls away into the dark.
	col *= mix(1.0, 0.35, smoothstep(0.0, 0.6, dz) * (1.0 - arc_core));

	ALBEDO = synk_turn(col, tone) * reveal;
	ALPHA = 1.0;
}
