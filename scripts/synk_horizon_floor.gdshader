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
uniform float bar_center = 0.23;       // the bar's middle, toward the player from the judged line: the
                                        // centre of the lane's hit ring as it is drawn on the floor
uniform float bar_half = 0.88;         // half the judgment bar's depth on the floor, in world units: a
                                        // little taller than a note at the line
uniform float bow = 0.0;               // how far below the line the arc's ends dip, in world units
uniform float pulse = 0.0;              // 0..1, a kick on the beat
uniform float reveal = 1.0;             // 0..1 while the stage intro builds the highway
uniform float road_opacity = 1.0;       // the road's own darkness (ssrg_stage.gd SYNK_ROAD_OPACITY); its
                                        // lines, bar and rails stay as bright
uniform vec3 tone = vec3(0.0, 1.0, 1.0);   // SYNK mode adaptive colours

const vec3 CORAL = vec3(1.0, 0.42, 0.24);
const vec3 GOLD = vec3(1.0, 0.72, 0.33);
const vec3 CREAM = vec3(1.0, 0.93, 0.82);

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
	// The sunset's reflection on the floor: a faint warm glow down the middle, far away.
	float reflect = exp(-pow(lane / (2.2 + 3.0 * far), 2.0)) * (0.02 + 0.12 * pow(far, 2.0));
	col += CORAL * reflect;

	// The road: solid black (ALPHA below), with no glints across it. No rails: nothing marks
	// its edges but where the black and its lane lines end.
	float glass = smoothstep(edge + 0.12, edge - 0.12, side) * smoothstep(0.0, 0.2, q) * smoothstep(1.25, 0.95, q);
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
	col = mix(col, vec3(0.30) * centre * (1.0 + 0.2 * pulse), inside_bar * 0.45);
	col += vec3(1.0) * near_edge * 0.35;

	// The rails: a fine line of light along each edge of the road, warming from gold far away to
	// cream near the player in step with the glow, with a soft halo spilling off the road. A short
	// bright spark runs down each rail on every beat, with the notes.
	float rd = abs(side - edge);
	float rail_core = exp(-pow(rd / (aa * 1.3), 2.0));
	float rail_halo = exp(-pow(rd / 0.45, 2.0));
	float rail_len = smoothstep(0.02, 0.35, q) * smoothstep(1.25, 0.95, q);
	float spark = exp(-pow(bd / 0.06, 2.0)) * smoothstep(0.15, 0.6, q);
	vec3 rail_col = mix(GOLD, CREAM, rise);
	col += rail_col * rail_len * (rail_core * (0.35 + 0.55 * rise + 0.6 * spark) + rail_halo * (0.05 + 0.10 * rise + 0.12 * spark) * (1.0 + 0.5 * pulse));

	ALBEDO = synk_turn(col, tone) * reveal;
	// See-through: the stage and the song's background show through the road (road_opacity);
	// its light (the bar, the edge lines, the glow toward the player) keeps its full strength.
	float road = glass * mix(0.8, 1.0, max(inside_bar, rise)) * road_opacity;
	float light = clamp(max(col.r, max(col.g, col.b)) * 2.5 - 0.25, 0.0, 1.0);
	ALPHA = max(road, light * glass) * reveal;
}
