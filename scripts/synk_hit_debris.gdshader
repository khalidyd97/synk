shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
// SYNK mode's hit debris, drawn live so every speck moves smoothly each frame instead of
// stepping through a few saved pictures. The same shapes and paths as the debris in
// tools/make_synk_mode_art.py hit(): short streaks and motes thrown out round the disc from
// the peak on, drifting slightly up as they fade. Drawn on the flash's tall spark quad
// (310 x 372 sprite pixels, the flash's centre in its lower half).
uniform float t = 0.0;          // 0 at the hit, 1 when the debris is gone (frame 11 of the flash)
uniform float seed = 0.0;       // each hit scatters its own way
uniform vec4 tint : source_color = vec4(1.0);
uniform bool recolor = false;
uniform float opacity = 1.0;
const int COUNT = 14;
const vec3 CORAL = vec3(1.0, .4196, .2392);

float hash(float n){ return fract(sin(n) * 43758.5453); }

void fragment(){
    vec2 p = UV * vec2(310.0, 372.0);
    vec2 c = vec2(155.0, 278.0);
    float half_w = 150.0, squash = .58;
    float light = 0.0;
    float u = (t - .15) / .85;
    if(u > 0.0 && u < 1.0){
        float ease = 1.0 - (1.0 - u) * (1.0 - u);
        float alive = min(1.0, u * 5.0) * pow(1.0 - u, .7);
        for(int k = 0; k < COUNT; k++){
            float b = seed * 17.0 + float(k) * 7.31;
            float angle = hash(b + 1.0) * 6.2831853;
            float r0 = .35 + .25 * hash(b + 2.0);
            float r1 = .75 + .40 * hash(b + 3.0);
            float rise = 4.0 + 22.0 * hash(b + 4.0);
            float len = 3.0 + 4.0 * hash(b + 5.0);
            bool mote = hash(b + 6.0) < .7;
            float d = (r0 + (r1 - r0) * ease) * half_w;
            vec2 s = c + vec2(cos(angle) * d, sin(angle) * d * squash - rise * ease);
            vec2 q = p - s;
            if(mote){
                float dist = length(q);
                light += exp(-pow(dist / 1.3, 2.0)) * alive * 1.6;
                light += exp(-dist / 3.0) * alive * .25;
            } else {
                // A short streak along its flight, outward from the disc.
                float rot = atan(sin(angle) * squash, cos(angle));
                float lx = q.x * cos(rot) + q.y * sin(rot);
                float ly = -q.x * sin(rot) + q.y * cos(rot);
                light += exp(-pow(lx / len, 2.0) - pow(ly / .8, 2.0)) * alive * 1.5;
                light += exp(-length(vec2(lx / 1.6, ly)) / 3.0) * alive * .15;
            }
        }
    }
    // Fade out before the quad's edges.
    vec2 e = abs(p - vec2(155.0, 186.0)) / vec2(155.0, 186.0);
    light *= smoothstep(1.0, .7, max(e.x, e.y));
    float base = 1.0 - exp(-clamp(light, 0.0, 8.0) * 1.1);
    vec3 art = CORAL * base + (vec3(1.0) - CORAL) * clamp((light - 1.2) / 1.6, 0.0, 1.0) * base;
    ALBEDO = recolor ? mix(tint.rgb * base, vec3(base), smoothstep(.75, 1.0, base) * .6) : art * tint.rgb;
    ALPHA = opacity;
}
