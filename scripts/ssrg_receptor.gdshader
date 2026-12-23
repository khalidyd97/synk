shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform float progress : hint_range(0.0,1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D artwork : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tone = vec3(0.0, 1.0, 1.0);   // SYNK mode adaptive colours
#include "res://scripts/synk_tone.gdshaderinc"
#include "res://scripts/ssrg_warp.gdshaderinc"
// SYNK mode: the marker lies on the road in its perspective (narrower toward the vanishing
// point, leaning with an outer lane's slant), like the floor under it, not upright to the camera.
uniform bool on_road = false;
// How much of the lane's lean the painted mark takes: the same as its notes (main.gd synk_note_lean).
uniform float road_lean = 1.0;
#include "res://scripts/synk_note_shape.gdshaderinc"
// The shader-drawn note designs (Bar, Lens, Brackets, Shard): the marker is a faint outline of
// the note's own design at its size, so a note lands exactly in it, in place of the round art.
uniform int note_design = 0;
#include "res://scripts/synk_note_designs.gdshaderinc"
// The lane marker's outline is 102.8 x 43.5 px of its art; the notes are as wide, their designs
// sized against the note's 49.5 px half-height, 0.8 of its width long.
const float MARK_ASPECT = 102.8 / 43.5;
const float MARK_K = 49.5 / 43.5;
const float MARK_HALF_W = 0.8 * MARK_ASPECT;
vec4 glow_bar_mark(vec2 uv){
    vec2 p=(uv-shape_box.xy)/shape_box.zw;
    vec2 a=vec2(abs(p.x)*MARK_ASPECT,abs(p.y));
    float d=synk_design_sd(note_design,a,MARK_HALF_W,MARK_K,1.0);
    float aa=max(fwidth(d),0.002);
    // Brackets: the rim runs along the strokes' middle, not round both sides of them.
    float line=note_design==3?d+SYNK_BRACKET_STROKE:d;
    // Faint, like the round markers: a fine pale rim, barely any glow, almost no fill.
    float rim=exp(-pow(abs(line)/max(0.025,aa*1.1),2.0))*0.6;
    float glow=exp(-pow(max(d,0.0)/0.12,2.0))*0.1;
    float fill=smoothstep(aa,-aa,d)*0.05;
    float alpha=clamp(rim+glow*(1.0-rim)+fill,0.0,1.0);
    // Uncoloured: gray, lifting to white along the rim.
    vec3 col=mix(vec3(0.72),vec3(0.95),rim/0.6);
    return vec4(col,alpha);
}
// The gem designs' marks (Pill, Circle), drawn rather than sampled: the exact outline of the gem's
// body, centred on the note's anchor (row 58 of the 212x116 frame, the judged line) and facing the
// camera like the gem, so a note lands exactly in its mark and covers it completely at the hit.
// (They used to sit 9 frame px lower, at the SSRG guide art's row 67, so a mark peeked out under
// every gem.) Pill: a stadium round x 4.5-207.5, y 27-89 (assets/synk_mode/pill/tap1.png).
uniform bool pill_mark = false;
// Circle: the note's oval, OVAL_RADII round the same centre (assets/synk_mode/circle/tap1.png).
uniform bool oval_mark = false;
const vec2 OVAL_CENTRE = vec2(106.0, 58.0);
const vec2 PILL_CENTRE = vec2(106.0, 58.0);
const float PILL_HALF_W = 101.5;
const float PILL_R = 31.0;
// How the gem marks are drawn: 0 the old frosted outline; 1 Slot, a fine warm-gold outline with
// nothing inside; 2 Pool, a soft pool of warm light where the gem lands; 3 Ends, only the two
// rounded ends, like brackets.
uniform int mark_style = 1;
// How tall the gem marks are against the gem, squashed about the judged line so they lie flat on
// the bar like a ring seen at a low angle (the gem, standing, covers them completely when it lands).
uniform float mark_flat = 0.55;
const vec3 MARK_GOLD = vec3(1.0, 0.80, 0.46);
const vec3 MARK_CREAM = vec3(1.0, 0.95, 0.84);
const vec2 OVAL_RADII = vec2(92.5, 51.25);  // Circle's note body, frame px (assets/synk_mode/circle/tap1.png)
varying vec3 laid_world;                 // this point in the world, lying on the road
const float FRAME_PX = 9.75 / 512.0;      // model units per frame pixel (the quad is 212x116 px)
const float PILL_OPACITY = 0.5;
varying vec2 frame_px;                    // this point on the frame, after lying on the road
vec3 frame_to_model(vec2 px){ return vec3((px.x-106.0)*FRAME_PX,(58.0-px.y)*FRAME_PX,0.0); }
vec2 model_to_frame(vec3 v){ return vec2(v.x/FRAME_PX+106.0,58.0-v.y/FRAME_PX); }
// Where a point lying on the road was on the flat frame: lying on the road narrows each row about
// the road's middle by its own width (ssrg_lie_on_road), so undo that for this point's row.
vec2 flat_frame_px(mat4 model){
    vec3 p=laid_world;
    if(on_road&&ssrg_warp.x>=0.5&&ssrg_warp.z>0.0){
        float qc=max(1.0+model[3].z/ssrg_warp.z,.05);
        float qp=max(1.0+p.z/ssrg_warp.z,.05);
        p.x=(p.x-ssrg_bend_at(qp))*ssrg_width(qc)/max(ssrg_width(qp),.001)+ssrg_bend_at(qc);
    }
    return model_to_frame((inverse(model)*vec4(p,1.0)).xyz);
}
// Distance to an oval's outline, in px (exact on it, close nearby).
float oval_sd(vec2 p, vec2 r){
    float k0=length(p/r); float k1=length(p/(r*r));
    return k0*(k0-1.0)/max(k1,1e-4);
}
// Signed distance to the Pill's stadium, in frame px (negative inside).
float stadium_sd(vec2 p){
    vec2 q=abs(p-PILL_CENTRE)-vec2(PILL_HALF_W-PILL_R,0.0);
    return length(max(q,0.0))+min(max(q.x,q.y),0.0)-PILL_R;
}
vec4 pill_mark_art(vec2 flat_px){
    vec2 centre=oval_mark?OVAL_CENTRE:PILL_CENTRE;
    flat_px.y=centre.y+(flat_px.y-centre.y)/max(mark_flat,0.05);
    float d=oval_mark?oval_sd(flat_px-OVAL_CENTRE,OVAL_RADII):stadium_sd(flat_px);
    float half_h=oval_mark?OVAL_RADII.y:PILL_R;
    float half_w=oval_mark?OVAL_RADII.x:PILL_HALF_W;
    float depth=clamp(-d/half_h,0.0,1.0);           // 0 on the outline, 1 at the middle
    float along=abs(flat_px.x-centre.x)/half_w;     // 0 at the middle, 1 at the ends
    if(mark_style==1){
        // Slot: a fine warm-gold outline, a breath of glow either side of it, nothing inside.
        float rim=exp(-pow(d/0.9,2.0));
        float halo=d>0.0?exp(-pow(d/3.0,2.0))*0.22:exp(-pow(d/2.5,2.0))*0.10;
        return vec4(mix(MARK_GOLD,MARK_CREAM,rim),clamp(rim*0.85+halo,0.0,1.0)*0.55);
    }
    if(mark_style==2){
        // Pool: warm light pooled where the gem lands, brightest in the middle, a hair of rim.
        float inside=smoothstep(1.0,-1.0,d);
        float pool=inside*(0.2+0.8*smoothstep(0.0,1.0,depth));
        float rim=exp(-pow(d/0.9,2.0))*0.22;
        return vec4(mix(MARK_GOLD,MARK_CREAM,depth),clamp(pool*0.30+rim,0.0,1.0));
    }
    if(mark_style==3){
        // Ends: only the two rounded ends of the outline, like brackets round the landing spot.
        float rim=exp(-pow(d/1.0,2.0));
        float ends=smoothstep(0.62,0.80,along);
        float halo=d>0.0?exp(-pow(d/3.0,2.0))*0.25:0.0;
        return vec4(mix(MARK_GOLD,MARK_CREAM,rim),clamp((rim*0.9+halo)*ends,0.0,1.0)*0.7);
    }
    // 0: the old frosted outline (a bright rim, an inner line, a glow and a frosted fill).
    float light=1.0+0.45*clamp((centre.y-flat_px.y)/half_h,-1.0,1.0);
    float rim=exp(-pow(d/1.3,2.0));
    float inner=exp(-pow((d+4.5)/0.8,2.0))*0.75;
    float glow=d>0.0?exp(-pow(d/3.5,2.0))*0.6:0.0;
    float fill=d<0.0?0.24+0.14*exp(d/6.0):0.0;
    float alpha=clamp((rim+inner)*light+glow+fill,0.0,1.0)*PILL_OPACITY;
    return vec4(mix(vec3(0.90,0.96,1.0),vec3(1.0),clamp(rim*light,0.0,1.0)),alpha);
}
void vertex(){
    if(on_road) VERTEX=mix(VERTEX,ssrg_lie_on_road(VERTEX,MODEL_MATRIX,vec3(0.0)),road_lean);
    frame_px=model_to_frame(VERTEX);
    laid_world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
    vec4 art=(pill_mark||oval_mark)?pill_mark_art(flat_frame_px(MODEL_MATRIX)):note_design>=1?glow_bar_mark(UV):textureGrad(artwork,synk_shape_uv(UV),dFdx(UV),dFdy(UV));
    // The bar marks stay white/gray: no adaptive colour and no tint.
    ALBEDO=note_design>=1?art.rgb:synk_turn(art.rgb,tone)*tint.rgb;
    ALPHA=art.a*progress*tint.a;
}
