shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform bool inner_at_high_uv=false;
uniform float entrance : hint_range(0.0,1.0) = 1.0;
uniform vec4 accent : source_color = vec4(1.0,.26,.34,1.0);
uniform float motion_time = 0.0;
float band(float p, float a, float b){ return smoothstep(a-.012,a+.012,p)*(1.0-smoothstep(b-.012,b+.012,p)); }
void fragment(){
    // p: 0 at the road-side edge, 1 at the outer edge. The profile is read off the 2014 screenshot:
    // a grey lip, wide white and pale-grey bands, the coloured line's slot (drawn by the glow strip)
    // with a lilac wash round it, a white band, and a grey outer lip.
    float u=inner_at_high_uv?UV.y:1.0-UV.y;
    float p=1.0-u;
    float outside=smoothstep(0.0,.02,p)*(1.0-smoothstep(.98,1.0,p));
    vec3 col=vec3(.58,.57,.60);                                  // the lips
    col=mix(col,vec3(.98,.97,.99),band(p,.04,.96));             // white body
    col=mix(col,vec3(.86,.85,.88),band(p,.15,.25));             // pale grey band
    col=mix(col,vec3(.95,.93,.97),band(p,.42,.58));             // lilac-white before the line
    col=mix(col,vec3(.99,1.0,.98),band(p,.71,.86));             // bright white after the line
    col=mix(col,vec3(.80,.79,.82),band(p,.88,.95));             // grey band near the outer lip
    // The rave colour washes faintly over the white, strongest round the line.
    col=mix(col,col*mix(vec3(1.0),accent.rgb*.5+.5,.22),exp(-pow((p-.65)/.12,2.0)));
    // The coloured line: always the same share of the rail (p .615 to .685), so it narrows with the
    // rail in perspective exactly as in the 2014 screenshot. A brighter packet travels along it.
    float line=smoothstep(.600,.618,p)*(1.0-smoothstep(.682,.700,p));
    float center=.5+.45*sin(motion_time*1.5);
    float packet=exp(-pow((UV.x-center)*38.0,2.0));
    col=mix(col,mix(accent.rgb,vec3(1.0),.10+.35*packet)*(1.0+.5*packet),line);
    float wipe=smoothstep(UV.x-.08,UV.x,entrance);
    float edge=exp(-pow((UV.x-entrance)*20.0,2.0))*(1.0-smoothstep(.88,1.0,entrance));
    ALBEDO=col*(1.0+edge*1.2);
    EMISSION=col*edge*.55+accent.rgb*line*(.4+1.2*packet);
    // Far away (UV.x near 0, the top) the rail fades into the distance, as in the 2014 screenshot.
    float distance_fade=mix(.6,1.0,smoothstep(0.0,.4,UV.x));
    ALPHA=outside*wipe*smoothstep(0.0,.14,entrance)*distance_fade;
}
