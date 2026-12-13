shader_type spatial;
// SKD objects/track sprites on the alpha-blended ingame_1_object material ('Unlit/Transparent Colored'):
// track_l_glow / track_r_glow and side_l / side_r ('card beam'), coloured by SetCardTierColor (hud-3).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform sampler2D artwork : source_color, filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
void fragment(){
    vec4 art=texture(artwork,UV);
    ALBEDO=art.rgb*tint.rgb;
    ALPHA=art.a*tint.a;
}
