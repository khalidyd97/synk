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
// The Pill design's mark, drawn rather than sampled, so it stays properly rounded when it lies on
// the road: the straight middle follows the road's taper and the lane's slant, and its ends are
// round arcs, not the art's half circles sheared into points. Same outline as the Pill notes'
// (x 6-205, 66 px tall, centred at y 67 of the 212x116 frame) and the same look as the guide
// art (tools/make_synk_pill_notes.py draw_guide): a fine bright rim, a fainter line inside it,
// a soft glow out and a frosted fill, lit more along the top.
uniform bool pill_mark = false;
// Circle's mark: the same look drawn as the Circle note's own oval, the exact size of its body
// (OVAL_RADII around the guide centre, which lines up with the note's centre), facing the camera
// like the note so a note lands exactly in it.
uniform bool oval_mark = false;
const vec2 OVAL_CENTRE = vec2(106.0, 67.0);
const vec2 OVAL_RADII = vec2(92.5, 51.25);  // Circle's note body, frame px (assets/synk_mode/circle/tap1.png)
varying vec3 laid_world;                 // this point in the world, lying on the road
const float FRAME_PX = 9.75 / 512.0;      // model units per frame pixel (the quad is 212x116 px)
const float PILL_ROUND = 28.0;            // the ends' radius, px (the outline is 33 px half-tall)
const float PILL_OPACITY = 0.5;
varying vec2 frame_px;                    // this point on the frame, after lying on the road
varying vec4 corner_a;                    // the rounded shape's inner quad: top-left, top-right
varying vec4 corner_b;                    // bottom-right, bottom-left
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
vec2 lay(vec2 px, mat4 model){
    vec3 v=frame_to_model(px);
    if(on_road) v=ssrg_lie_on_road(v,model,vec3(0.0));
    return model_to_frame(v);
}
// Signed distance to a convex quad (corners in order).
float quad_sd(vec2 p, vec2 a, vec2 b, vec2 c, vec2 d){
    vec2 v[4]=vec2[4](a,b,c,d);
    float dist=dot(p-a,p-a); float sgn=1.0;
    for(int i=0;i<4;i++){
        vec2 e=v[(i+1)%4]-v[i]; vec2 w=p-v[i];
        vec2 q=w-e*clamp(dot(w,e)/dot(e,e),0.0,1.0);
        dist=min(dist,dot(q,q));
        bvec3 c3=bvec3(p.y>=v[i].y,p.y<v[(i+1)%4].y,e.x*w.y>e.y*w.x);
        if(all(c3)||all(not(c3))) sgn*=-1.0;
    }
    return sgn*sqrt(dist);
}
// Distance to an oval's outline, in px (exact on it, close nearby).
float oval_sd(vec2 p, vec2 r){
    float k0=length(p/r); float k1=length(p/(r*r));
    return k0*(k0-1.0)/max(k1,1e-4);
}
vec4 pill_mark_art(vec2 flat_px){
    float d=oval_mark?oval_sd(flat_px-OVAL_CENTRE,OVAL_RADII):quad_sd(frame_px,corner_a.xy,corner_a.zw,corner_b.xy,corner_b.zw)-PILL_ROUND;
    float half_h=oval_mark?OVAL_RADII.y:33.0;
    float top=clamp(((oval_mark?OVAL_CENTRE.y-flat_px.y:67.0-frame_px.y))/half_h,-1.0,1.0);
    float light=1.0+0.45*top;
    float rim=exp(-pow(d/1.3,2.0));
    float inner=exp(-pow((d+4.5)/0.8,2.0))*0.75;
    float glow=d>0.0?exp(-pow(d/3.5,2.0))*0.6:0.0;
    float fill=d<0.0?0.24+0.14*exp(d/6.0):0.0;
    // Half as opaque as the guide art: the mark stays a light outline under the notes.
    float alpha=clamp((rim+inner)*light+glow+fill,0.0,1.0)*PILL_OPACITY;
    float white=clamp(rim*light,0.0,1.0);
    return vec4(mix(vec3(0.90,0.96,1.0),vec3(1.0),white),alpha);
}
void vertex(){
    if(pill_mark){
        // The inner quad of the rounded shape, each corner laid on the road on its own.
        corner_a=vec4(lay(vec2(6.0+PILL_ROUND,34.0+PILL_ROUND),MODEL_MATRIX),lay(vec2(205.0-PILL_ROUND,34.0+PILL_ROUND),MODEL_MATRIX));
        corner_b=vec4(lay(vec2(205.0-PILL_ROUND,100.0-PILL_ROUND),MODEL_MATRIX),lay(vec2(6.0+PILL_ROUND,100.0-PILL_ROUND),MODEL_MATRIX));
    }
    if(on_road) VERTEX=ssrg_lie_on_road(VERTEX,MODEL_MATRIX,vec3(0.0));
    frame_px=model_to_frame(VERTEX);
    laid_world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment(){
    vec4 art=(pill_mark||oval_mark)?pill_mark_art(oval_mark?flat_frame_px(MODEL_MATRIX):vec2(0.0)):note_design>=1?glow_bar_mark(UV):textureGrad(artwork,synk_shape_uv(UV),dFdx(UV),dFdy(UV));
    // The bar marks stay white/gray: no adaptive colour and no tint.
    ALBEDO=note_design>=1?art.rgb:synk_turn(art.rgb,tone)*tint.rgb;
    ALPHA=art.a*progress*tint.a;
}
