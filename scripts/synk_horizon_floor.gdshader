shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

// SYNK mode's "Horizon floor" highway (ssrg_stage.gd): a solid black road running into a
// sunset glow, in place of the rails and the judgment bar. Drawn on the flat stage canvas
// under the notes, with the same projection and camera as the rest of the SKD stage:
//   - lane lines that fade out toward the sides and into the distance, no rails
//   - lines across the floor on every beat, passing beneath the notes toward the player
//   - the sunset's reflection: a warm glow down the middle, brightest far away
//   - a judgment bar across the road, a touch brighter, edged in gold on the near side
//   - a solid black road with no rails, lit only by two faint diagonal glints
// Premultiplied: the road itself is solid black and hides the stage behind it; its lines and
// light, and anything drawn beyond its edges, are added on top.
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

	// The road: solid black (ALPHA below), lit only by two faint diagonal glints. No rails:
	// nothing marks its edges but where the black and its lane lines end.
	float glass = smoothstep(edge + 0.12, edge - 0.12, side) * smoothstep(0.0, 0.2, q) * smoothstep(1.25, 0.95, q);
	float slant = lane * 0.16 + p * 2.6;
	float glint = exp(-pow((slant - 1.35) / 0.22, 2.0)) * 0.05 + exp(-pow((slant - 1.75) / 0.05, 2.0)) * 0.04;
	col += vec3(1.0) * glass * glint * smoothstep(0.2, 0.55, q);
	// A slight white tint over the whole road, so it reads as a pale surface instead of pure black.
	// Brightest near the player and down the middle, falling to black into the distance and
	// toward the edges, so the surface has depth instead of a flat grey.
	col += vec3(0.075) * glass * smoothstep(0.1, 1.0, q) * (1.0 - 0.6 * smoothstep(1.0, edge, side));

	// Lane lines between the thirteen lanes, fading out toward the sides and into the distance.
	float edge_fade = exp(-pow(side / 5.4, 2.0));
	float boundary = abs(fract(lane) - 0.5);
	float aa = max(fwidth(lane), 0.0005);
	float lane_line = exp(-pow(boundary / (aa * 1.1), 2.0)) * step(side, 6.0);
	col += GOLD * lane_line * 0.20 * edge_fade * smoothstep(0.0, 0.25, q) * smoothstep(1.2, 0.9, q);

	// A line across the floor on every beat, travelling toward the player with the notes.
	float beat = beat_now + ahead * beats_per_second;
	float bd = abs(fract(beat + 0.5) - 0.5);
	float baa = max(fwidth(beat), 0.0005);
	float beat_line = exp(-pow(bd / (baa * 1.2), 2.0)) * exp(-pow(side / (edge + 0.3), 6.0));
	col += GOLD * beat_line * 0.13 * smoothstep(0.02, 0.3, q) * step(canvas.z - bar_center, -bar_half);

	// The judgment bar: a band of clear glass, a touch brighter than the road, centred on the line
	// notes are judged at. No white line along its far side; a thin gold edge along its
	// near side, and a soft coral glow through its middle that kicks on the beat. Its ends stop
	// at the road's edges. (bow above 0 dips its ends toward the player.)
	float arc_z = bow * pow(clamp(lane / 6.8, -1.0, 1.0), 2.0);
	float dz = canvas.z - arc_z - bar_center;
	float zaa = max(fwidth(canvas.z), 0.0005);
	float reach = smoothstep(edge + 0.25, edge - 0.05, side);
	float inside_bar = smoothstep(-bar_half - zaa, -bar_half + zaa, dz) * smoothstep(bar_half + zaa, bar_half - zaa, dz) * reach;
	float near_edge = exp(-pow((dz - bar_half) / (zaa * 1.1), 2.0)) * reach;
	float middle = exp(-pow(dz / (bar_half * 0.55), 2.0)) * reach;
	float halo = exp(-pow(dz / (bar_half * 3.0), 2.0)) * reach;
	// Filled: a solid warm band over the road, the floor's lines hidden beneath it.
	// Frosted rather than flat: dim at its far side, brightening toward the player, a little
	// brighter down the middle, the lines just visible through it.
	float toward = clamp((dz + bar_half) / (2.0 * bar_half), 0.0, 1.0);
	float centre = 1.0 - 0.45 * smoothstep(0.0, edge, side);
	// No dark band at its far side: the road carries on into the bar and the fill fades in over it.
	vec3 fill = CREAM * 0.24 * centre * (1.0 + 0.3 * pulse);
	col = mix(col, fill, inside_bar * 0.85 * smoothstep(0.0, 1.0, toward));
	col += CORAL * middle * (0.08 + 0.18 * pulse);
	col += GOLD * near_edge * 0.55;
	// Beyond the bar, toward the player, the floor falls away into the dark.
	col *= mix(1.0, 0.35, smoothstep(bar_half, bar_half + 0.6, dz) * (1.0 - near_edge));

	ALBEDO = synk_turn(col, tone) * reveal;
	// A little see-through: the stage behind shows faintly through the road; the bar stays opaque.
	ALPHA = glass * mix(0.8, 1.0, inside_bar) * reveal;
}
