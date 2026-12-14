shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform sampler2D artwork : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 accent : source_color = vec4(1.0,.26,.34,1.0);
uniform float motion_time=0.0;
uniform float entrance : hint_range(0.0,1.0) = 1.0;
// The strip is this many times wider than the line: the rest is the line's soft glow.
uniform float halo = 4.0;
void fragment(){
    // Across the strip in line half-widths: |x| < 1 is the line itself.
    float x=(UV.y-.5)*2.0*halo;
    float core=1.0-smoothstep(.75,1.15,abs(x));
    // The 2014 rail's bloom: the rave colour washes over the white rail and spills past it.
    float glow=exp(-pow(x/(halo*.30),2.0));
    float center=.5+.45*sin(motion_time*1.5);
    float packet=exp(-pow((UV.x-center)*38.0,2.0));
    vec3 line=mix(accent.rgb,vec3(1.0),.10+.35*packet);
    ALBEDO=mix(accent.rgb,line,core)*(1.0+.5*packet*core);
    EMISSION=accent.rgb*(core*(.4+1.2*packet)+glow*.25);
    float wipe=smoothstep(UV.x-.08,UV.x,entrance);
    // The line stays bright to the far end (2014 screenshot); only its glow fades with distance.
    float distance_fade=mix(.35,1.0,smoothstep(0.0,.5,UV.x));
    // The line itself is drawn by the rail (ssrg_old_rail.gdshader): this strip adds only its glow.
    ALPHA=glow*.18*distance_fade*wipe*smoothstep(0.0,.14,entrance);
}
