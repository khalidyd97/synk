shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform float progress : hint_range(0.0,1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D artwork : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tone = vec3(0.0, 1.0, 1.0);   // SYNK mode adaptive colours
#include "res://scripts/synk_tone.gdshaderinc"
#include "res://scripts/synk_note_shape.gdshaderinc"
// The Glow bar note design: the marker is a capsule outline the size of the bar notes, so a
// note lands exactly in it, in place of the round art.
uniform int note_design = 0;
// The lane marker's outline is 102.8 x 43.5 px of its art; the bar note is as wide and its
// capsule 0.24 of the note's 49.5 px half-height tall, 0.8 of its width long.
const float MARK_ASPECT = 102.8 / 43.5;
const float BAR_HALF_H = 0.264 * 49.5 / 43.5;   // matches the bar notes (half_h in reference_note_body)
const float BAR_HALF_W = 0.8 * MARK_ASPECT;
vec4 glow_bar_mark(vec2 uv){
    vec2 p=(uv-shape_box.xy)/shape_box.zw;
    vec2 a=vec2(abs(p.x)*MARK_ASPECT,abs(p.y));
    float d=length(vec2(max(a.x-(BAR_HALF_W-BAR_HALF_H),0.0),a.y))-BAR_HALF_H;
    float aa=max(fwidth(d),0.002);
    // Faint, like the round markers: a fine pale rim, barely any glow, almost no fill.
    float rim=exp(-pow(abs(d)/max(0.025,aa*1.1),2.0))*0.6;
    float glow=exp(-pow(max(d,0.0)/0.12,2.0))*0.1;
    float fill=smoothstep(aa,-aa,d)*0.05;
    float alpha=clamp(rim+glow*(1.0-rim)+fill,0.0,1.0);
    // Uncoloured: gray, lifting to white along the rim.
    vec3 col=mix(vec3(0.72),vec3(0.95),rim/0.6);
    return vec4(col,alpha);
}
void fragment(){
    vec4 art=note_design==1?glow_bar_mark(UV):textureGrad(artwork,synk_shape_uv(UV),dFdx(UV),dFdy(UV));
    // The bar marks stay white/gray: no adaptive colour and no tint.
    ALBEDO=note_design==1?art.rgb:synk_turn(art.rgb,tone)*tint.rgb;
    ALPHA=art.a*progress*tint.a;
}
