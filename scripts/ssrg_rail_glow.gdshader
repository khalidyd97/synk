shader_type spatial;
// The SBTS skin's rail side light (assets/ssrg/sbts/glow_l/r.png, tools/make_sbts_art.py): added on top of
// whatever is behind the rail, as SBTS draws Main_side_light (side_l_eff / side_r_eff) additively, so it lights
// up the song's picture in its colour. Laid exactly over the rail quad (ssrg_stage.gd) and moved with it.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform sampler2D artwork : source_color, filter_linear_mipmap, repeat_disable;
uniform float intensity = 1.0;   // the beat pulse (update_sbts_glow)
uniform float rail_entrance : hint_range(0.0,1.0) = 1.0;
uniform float rail_side = 1.0;
#include "res://scripts/ssrg_warp.gdshaderinc"
const float STAGE_QUAD_WIDTH = 720.0*9.75/512.0;
varying float canvas_q;
void vertex(){
    canvas_q=1.0+(MODEL_MATRIX*vec4(VERTEX,1.0)).z/ssrg_warp.z;
    VERTEX.x+=rail_side*(1.0-rail_entrance)*.72;
}
void fragment(){
    vec2 uv=UV;
    if(ssrg_bend.x!=0.0) uv.x+=rail_side*(ssrg_bend_at(canvas_q)-ssrg_bend_at(1.0))/STAGE_QUAD_WIDTH;
    vec4 art=texture(artwork,uv);
    if(uv.x<0.0) art.a=0.0;
    float wipe=1.0-smoothstep(rail_entrance,rail_entrance+.075,UV.y);
    ALBEDO=art.rgb;
    ALPHA=art.a*intensity*wipe*smoothstep(0.0,.16,rail_entrance);
}
