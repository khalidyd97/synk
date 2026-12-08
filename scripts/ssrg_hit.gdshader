shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float frame = 0.0;
uniform float opacity = 1.0;
// 0 hides the picture: a slide-crossing SYNK flash whose bloom has played back to nothing.
uniform float core_alpha = 1.0;
// Hit effects page colour: the art keeps its light and shape, with the chosen hue.
uniform bool recolor = false;
// How large the flash art is drawn in its quad (1 fills it). SYNK mode draws its flare smaller
// round the bright impact core, which keeps the note's own size.
uniform float art_scale = 1.0;
// SYNK mode's impact core: a bright flash the shape and size of the note that was hit, lit at
// full strength on the hit frame and gone as the bloom takes over, so the note never just
// blinks out. cover_size is the note's half-extent in UV, cover_center where it sits.
uniform float cover = 0.0;
uniform vec2 cover_size = vec2(.1, .07);
uniform vec2 cover_center = vec2(.5, .5);
uniform vec4 cover_tint : source_color = vec4(1.0, .75, .35, 1.0);
void fragment(){
    vec2 uv=UV;
    vec2 art_uv=(uv-.5)/max(art_scale,.01)+.5;
    vec4 art=texture(atlas,art_uv);
    art*=step(0.0,art_uv.x)*step(art_uv.x,1.0)*step(0.0,art_uv.y)*step(art_uv.y,1.0);
    art.rgb*=core_alpha;
    float light=max(art.r,max(art.g,art.b));
    vec3 picture=recolor ? mix(tint.rgb*light,vec3(light),smoothstep(.75,1.0,light)*.6) : art.rgb*tint.rgb;
    vec3 impact=vec3(0.0);
    if(cover>0.0){
        // Distance in note radii: 1.0 is the note's outline.
        float r=length((uv-cover_center)/max(cover_size,vec2(.001)));
        // Solid out to the outline, a short soft rim past it, and a little glow beyond.
        float body=1.0-smoothstep(.9,1.12,r);
        float glow=exp(-max(r-1.0,0.0)*6.0)*.35;
        // White hot in the middle, the note's colour toward the rim.
        vec3 hot=mix(cover_tint.rgb*1.6,vec3(1.6),1.0-smoothstep(0.0,.85,r));
        impact=hot*(body+glow*(1.0-body))*cover;
    }
    ALBEDO=picture*art.a+impact;
    ALPHA=opacity;
}
