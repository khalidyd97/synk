shader_type spatial;
// SKD objects/track/bottom_eff (TargetBarAnimObj = BottomBarEff): the 'Main_black BG3' band on the
// additive ingame_3_eff_one material ('Unlit/Transparent SrcAlpha One'), coloured by SetCardTierColor
// with the tier effect colour and blinked by TargetBarAlpha while a long note is held.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform sampler2D artwork : source_color, filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(.5377358,.5377358,.5377358,1.0);
void fragment(){
    vec4 art=texture(artwork,UV);
    ALBEDO=art.rgb*tint.rgb;
    ALPHA=art.a*tint.a;
}
