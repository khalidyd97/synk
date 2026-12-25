shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

#include "res://scripts/highway_clip.gdshaderinc"
#include "res://scripts/ssrg_warp.gdshaderinc"

// A column of light running up the highway from wherever a finger is touching.
uniform vec3 tint : source_color = vec3(0.22, 0.73, 1.0);
uniform float intensity = 1.0;
uniform float release_alpha = 1.0;
uniform float ssrg_beam_reach=9.90234375;
uniform sampler2D ssrg_beam_art : filter_linear, repeat_disable;
// The SBTS skin's beams (press line_1-5) carry their own colours and stars: drawn as they are.
uniform bool art_color = false;
// SYNK mode's beam: the lit lane. A clean column of light as wide as a note, on the lane itself, with
// fine bright edges running to the vanishing point, brightest on the judgment bar under the finger. A
// pulse of light runs up it on the touch, and it closes in as it fades when the finger lifts.
uniform bool synk_glow = false;
uniform float press_age = 10.0;       // seconds since the finger touched this lane
uniform float bar_half = 1.08;        // half the judgment bar's depth: the light stops at its near rim
// The column's half-width on the judgment line, in world units (set from highway_3d.gd).
uniform float beam_half_width = 2.4;
// The two outermost lanes: the light runs on to the rail beside them, so no dark strip is left.
// rail_side is -1 or 1 there (0 on every other lane), rail_reach where the rail's inner side is on
// the judgment line (world units from the middle), rail_lift how high the rail floats over the road.
uniform float rail_side = 0.0;
uniform float rail_reach = 9.0;
uniform float rail_lift = 0.0;
varying float beam_centre;
// Where the rail's inner side shows on the canvas at depth z: a straight line.
float rail_at(float z){ return rail_reach*max(z+ssrg_beam_reach,0.0)/max(ssrg_beam_reach-rail_lift,0.001); }

varying float world_z;

void vertex() {
	rail_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	world_z = rail_position.z;
	beam_centre = MODEL_MATRIX[3].x;
	if(ssrg_warp.x>0.5){
		float section=max(0.0,1.0+world_z/ssrg_beam_reach);
		rail_position.x*=section;
		// The quad's outer side lies along the rail (a touch past it, for the edge's own softness).
		if(synk_glow && VERTEX.x*rail_side>0.0) rail_position.x=rail_side*(rail_at(world_z)+0.15);
		VERTEX=inverse(mat3(MODEL_MATRIX))*(rail_position-MODEL_MATRIX[3].xyz);
	}
}

void fragment() {
	if(ssrg_warp.x<0.5 && outside_rails(INV_VIEW_MATRIX[3].xyz)) discard;
	// A flat, sharp-edged column that fades toward the far end of the highway.
	float reach = ssrg_warp.x>0.5?texture(ssrg_beam_art,UV).a:smoothstep(-58.0,-6.0,world_z);
	ALBEDO = tint;
	// Strong coloured lane light, matching the supplied SMTOWN gameplay.
	// Keep alpha blending so the light remains coloured beneath bright notes.
	ALPHA = 0.62 * reach * intensity * release_alpha;
	if(art_color){
		vec4 art=texture(ssrg_beam_art,UV);
		ALBEDO = art.rgb*tint;
		ALPHA = art.a * intensity * release_alpha;
	}
	if(synk_glow){
		// Worked out from this point's real place on the road, not the quad's UV: the quad
		// is two triangles squeezed into perspective, and UV would break along their seam.
		float z=rail_position.z;
		float q=max(0.001,1.0+z/ssrg_beam_reach);                    // 1 on the line, 0 at the vanishing point
		float closing=0.72+0.28*release_alpha;
		float across=rail_position.x/q-beam_centre;
		// The light stays centred on the lane; only its outer half stretches to the rail.
		float half_width=across*rail_side>0.0?max(rail_at(z)/q-abs(beam_centre),0.05):beam_half_width;
		float a=across/(half_width*closing);   // -1 and 1 on the column's edges
		float px=max(length(vec2(dFdx(a),dFdy(a))),0.0001);
		float side=abs(a);
		float inside=smoothstep(1.0+px,1.0-px,side);
		// Along the road: full on the bar, thinning up the road; it ends softly at the bar's near rim.
		float near=1.0-smoothstep(bar_half*0.80,bar_half,z);
		float up=clamp(q,0.0,1.0);
		float tip=smoothstep(0.03,0.22,up);
		float on_bar=smoothstep(bar_half*1.9,bar_half*0.5,abs(z));
		// The touch: a band of light leaving the bar and racing up the lane.
		float run=press_age/0.26;
		float front=pow(1.0-clamp(run,0.0,1.0),2.0);
		float pulse=run<1.0?exp(-pow((up-front)/0.07,2.0))*(1.0-run*run):0.0;
		float flash=exp(-press_age/0.07);
		// Fine lit edges, colour gathering just inside them, and a glow rising off the bar that is
		// brightest under the finger and stays its own colour instead of greying out.
		float line=exp(-pow((side-1.0)/(px*1.2),2.0));
		float rim=exp(-max(1.0-side,0.0)/0.20)*inside;
		float bell=exp(-pow(a/0.62,2.0))*inside;
		float spot=exp(-pow(a/0.50,2.0)-pow(z/(bar_half*0.62),2.0));
		float light=inside*0.05*pow(up,1.5)+bell*(0.20*pow(up,3.2)+0.16*on_bar)+rim*(0.30*pow(up,1.8)+0.10*on_bar)+line*0.90*pow(up,0.9)+spot*0.42;
		float white=line*0.70+spot*0.55;
		light+=pulse*(bell*0.55+rim*0.35+line*0.6)+flash*spot*0.45;
		white=clamp(white+pulse*0.6+flash*0.5,0.0,1.0);
		ALBEDO=mix(tint,vec3(1.0),0.06+0.84*white);
		ALPHA=clamp(light,0.0,1.0)*near*tip*intensity*release_alpha;
	}
}
