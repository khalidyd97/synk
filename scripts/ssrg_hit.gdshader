shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float frame = 0.0;
uniform float opacity = 1.0;
uniform float core_alpha = 1.0;
uniform bool recolor = false;
// SYNK mode's adaptive colours (synk_tone.gdshaderinc): its gold flash sets take the song's colours.
uniform vec3 tone = vec3(0.0, 1.0, 1.0);
#include "res://scripts/synk_tone.gdshaderinc"
// Fades the art to an oval inside its frame: frame sets whose haze fills the whole frame would
// otherwise end in a visible box. 0 leaves the art as drawn.
uniform float oval_fade = 0.0;
uniform float art_scale = 1.0;   // SYNK flash drawn at this share of the quad round the core
// SYNK mode's own impact, drawn here instead of read from art (procedural = true). In sprite
// pixels (310 x 186, centre 155.5, 90.5) on ellipses 1.75 times as wide as tall, the highway's
// perspective. frame = flash frames since the hit (33 a second, not looped):
//   core      a white-hot centre that snaps in on frame 0 and dies away fast
//   ring      a thin shockwave that races out (ease-out) and thins as it settles
//   bloom     a soft glow that swells to frame 2-3 and decays exponentially
//   streak    a short horizontal lens streak over the first few frames
//   hold      while a hold or slide is held: a calm breathing glow after the impact
//   soft      a slide's lane crossing: the bloom alone, no core, ring or streak
// Colour cools from white through the note colour to a deeper shade of it.
uniform bool procedural = false;
uniform float seed = 0.0;
uniform float hold = 0.0;
uniform float soft = 0.0;
uniform float cover = 0.0;
uniform vec2 cover_size = vec2(.1, .07);
uniform vec2 cover_center = vec2(.5, .5);
uniform vec4 cover_tint : source_color = vec4(1.0, .75, .35, 1.0);
// SYNK mode: the flash follows the highway's perspective, as if lying on the road.
#include "res://scripts/ssrg_warp.gdshaderinc"
uniform bool on_road = false;
void vertex(){
    if(on_road) VERTEX=ssrg_lie_on_road(VERTEX,MODEL_MATRIX,vec3(0.0));
}
// The hit's swirl (SYNK mode with a replica flash set): on the hit frame a solid disc the size
// and shape of the note hides it, then a swirling glow spins out of it and fades.
// swirl_t is seconds since the hit; cover_size is the note's radius, so it fits any note size.
uniform bool swirl = false;
uniform float swirl_t = 0.0;
uniform float swirl_seed = 0.0;
const float SWIRL_LIFE = .34;
const vec2 SPRITE = vec2(310.0, 186.0);
const vec2 CENTRE = vec2(155.5, 90.5);
const float ASPECT = 1.75;

float ease_out(float x){ x = clamp(x, 0.0, 1.0); return 1.0 - (1.0 - x) * (1.0 - x) * (1.0 - x); }

vec3 impact_light(vec2 p, float f){
    vec2 d = p - CENTRE;
    float e = length(vec2(d.x, d.y * ASPECT));
    float sharp = 1.0 - soft;
    // Core: full strength on frame 0, gone by about frame 6.
    float rc = 20.0 + 10.0 * ease_out(f / 2.0);
    float c = exp(-f / 2.0) * sharp;
    float core = c * (smoothstep(rc, rc * .7, e) + .5 * exp(-e / (rc * .8)));
    // Shockwave ring.
    float k = clamp(f / 8.0, 0.0, 1.0);
    // A tight burst: it stays close round the core.
    float rr = 14.0 + 52.0 * ease_out(k);
    float w = mix(2.8, 1.0, k);
    float ra = pow(1.0 - k, 1.6) * smoothstep(0.0, .5, f) * sharp;
    float ring = ra * (exp(-pow((e - rr) / w, 2.0)) + .22 * exp(-abs(e - rr) / (w * 3.0)));
    // Bloom.
    float b = f < 2.5 ? ease_out(f / 2.5) : exp(-(f - 2.5) / 3.4);
    float rb = 38.0 + 30.0 * ease_out(f / 5.0);
    float bloom = .8 * b * exp(-pow(e / rb, 2.0));
    // Lens streak.
    float s = exp(-f / 1.6) * sharp;
    float len = 70.0 + 70.0 * ease_out(f / 2.5);
    float th = 1.3;
    float streak = s * (1.0 - smoothstep(0.0, len, abs(d.x))) * (exp(-pow(d.y / th, 2.0)) + .2 * exp(-pow(d.y / (th * 5.0), 2.0)));
    // Held: a calm glow that breathes about twice a second, after the impact has played.
    float hw = hold * smoothstep(2.0, 6.0, f);
    float breath = .82 + .18 * sin(f / 33.0 * 6.2831853 * 2.2 + seed);
    // It may spread past the impact's own area, out to the edge of the hit quad.
    float held = hw * breath * (1.0 * exp(-pow(e / 88.0, 2.0)) + .45 * exp(-pow(e / 160.0, 2.0)));
    // The held dot: a huge white disc, about twice 0.2.49's, with a soft edge.
    float held_core = hw * breath * .85 * smoothstep(130.0, 62.0, e);
    // Colour: hot white early and in the brightest parts, cooling to a deeper note colour.
    float cool = smoothstep(1.5, 8.0, f);
    vec3 deep = pow(tint.rgb, vec3(1.7)) * .85;
    vec3 hue = mix(tint.rgb, deep, cool * (1.0 - hw * .6));
    float light = core + ring + bloom + streak + held;
    vec3 col = hue * light;
    col += vec3(1.0) * (core * 1.2 + ring * (1.0 - cool) * .5 + streak * .7 + held_core + max(bloom - .45, 0.0) * (1.0 - cool));
    return col;
}

void fragment(){
    vec2 uv=UV;
    vec2 art_uv=(uv-.5)/max(art_scale,.01)+.5;
    float inside=step(0.0,art_uv.x)*step(art_uv.x,1.0)*step(0.0,art_uv.y)*step(art_uv.y,1.0);
    vec4 art=vec4(0.0);
    vec3 picture;
    if(procedural){
        // Faded in at the quad's own edges rather than cut at the impact's area.
        vec2 edge=min(uv,1.0-uv);
        picture=impact_light(art_uv*SPRITE, frame)*smoothstep(0.0,.12,min(edge.x,edge.y))*core_alpha;
        art.a=1.0;
    } else {
        art=texture(atlas,art_uv)*inside;
        art.rgb*=core_alpha*mix(1.0,1.0-smoothstep(.15,.92,length((art_uv-.5)*2.0)),oval_fade);
        float light=max(art.r,max(art.g,art.b));
        picture=recolor ? mix(tint.rgb*light,vec3(light),smoothstep(.75,1.0,light)*.6) : synk_turn(art.rgb*tint.rgb,tone);
    }
    vec3 impact=vec3(0.0);
    if(swirl && cover>0.0){
        vec2 q=(uv-cover_center)/max(cover_size,vec2(.001));
        float r=length(q);
        float a=atan(q.y,q.x);
        float k=clamp(swirl_t/SWIRL_LIFE,0.0,1.0);
        float out_k=1.0-pow(1.0-k,2.2);
        // The note is hidden: full strength over its whole outline for the first frames.
        float hide=1.0-smoothstep(.03,.11,swirl_t);
        float disc=(1.0-smoothstep(.92,1.1,r))*hide;
        // A swirling glow: one soft cloud of light whose brightness winds round in two broad,
        // blurred bands that turn as it spreads out and fades (never thin lines).
        float spin=swirl_seed+swirl_t*11.0;
        float bands=.5+.5*cos(a*2.0+log(r+.12)*2.6-spin);
        float reach=mix(.95,1.9,out_k);
        float cloud=exp(-pow(r/reach,2.0)*1.6);
        float glow=cloud*mix(.22,1.0,bands*bands)*pow(1.0-k,1.2)*1.6;
        // A soft glow under it keeps the note's spot lit while it spreads.
        float core=exp(-r*r*2.2)*(hide*.6+(1.0-k)*.9);
        float whiteness=clamp(hide+exp(-r*r*3.0)*(1.0-k),0.0,1.0);
        vec3 col=mix(cover_tint.rgb,vec3(1.0),whiteness*.85);
        impact=col*(disc*1.3+core+glow)*cover;
    } else if(cover>0.0){
        float r=length((uv-cover_center)/max(cover_size,vec2(.001)));
        float body=1.0-smoothstep(.9,1.12,r);
        float glow=exp(-max(r-1.0,0.0)*6.0)*.35;
        vec3 hot=mix(cover_tint.rgb*1.6,vec3(1.6),1.0-smoothstep(0.0,.85,r));
        impact=hot*(body+glow*(1.0-body))*cover;
    }
    ALBEDO=picture*art.a+impact;
    ALPHA=opacity;
}
