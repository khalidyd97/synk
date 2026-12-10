shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform float progress : hint_range(0.0,1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D artwork : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tone = vec3(0.0, 1.0, 1.0);   // SYNK mode adaptive colours
#include "res://scripts/synk_tone.gdshaderinc"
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
    if(note_design==6){
        // Record: a fine champagne ring with the label's edge pressed inside it.
        float inner=exp(-pow((d+0.46*SYNK_DISC_HALF_H*MARK_K)/max(0.02,aa),2.0))*0.25;
        col=vec3(1.0,0.88,0.66);
        alpha=clamp(rim*0.85+inner+glow*0.6,0.0,1.0);
    }
    return vec4(col,alpha);
}
void fragment(){
    vec4 art=note_design>=1?glow_bar_mark(UV):textureGrad(artwork,synk_shape_uv(UV),dFdx(UV),dFdy(UV));
    // The bar marks stay white/gray: no adaptive colour and no tint.
    ALBEDO=note_design>=1?art.rgb:synk_turn(art.rgb,tone)*tint.rgb;
    ALPHA=art.a*progress*tint.a;
}
