shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
// SYNK mode's hit sparks, drawn live so they glide every frame instead of stepping through
// eleven saved pictures. The same kites and motes on the same paths as the sparks of
// tools/make_synk_mode_art.py hit(): thrown out and mostly upward, rising as they slow,
// tumbling and fading. Drawn on the flash's tall spark quad (310 x 372 sprite pixels, the
// flash's centre in its lower half).
uniform float t = 0.0;          // 0 at the hit, 1 when the sparks are gone
uniform float seed = 0.0;       // each hit throws its sparks its own way
uniform vec4 tint : source_color = vec4(1.0);
uniform bool recolor = false;
uniform float opacity = 1.0;
const int COUNT = 16;
const vec3 CORAL = vec3(1.0, .4196, .2392);

float hash(float n){ return fract(sin(n) * 43758.5453); }

void fragment(){
    vec2 p = UV * vec2(310.0, 372.0);
    float cx = 155.0, cy = 278.0, half_w = 150.0, squash = .52;
    float light = 0.0;
    if(t > 0.0 && t < 1.0){
        float ease = 1.0 - pow(1.0 - t, 2.2);
        float alive = min(1.0, t * 8.0) * pow(1.0 - t, .6);
        for(int k = 0; k < COUNT; k++){
            float b = seed * 13.0 + float(k) * 5.17;
            float angle = hash(b + 1.0) * 6.2831853;
            float speed = .45 + .70 * hash(b + 2.0);
            float sz = 3.0 + 3.5 * hash(b + 3.0);
            float spin = -4.0 + 8.0 * hash(b + 4.0);
            float lift = .2 + .8 * hash(b + 5.0);
            bool kite = hash(b + 6.0) < .55;
            float d = (.10 + speed * .78 * ease) * half_w * .8;
            vec2 s = vec2(cx + cos(angle) * d * .7, cy + sin(angle) * d * squash * .5 - (.45 + .55 * lift) * ease * 80.0);
            vec2 q = p - s;
            float dist = length(q);
            if(dist > 40.0) continue;
            if(kite){
                // Pointing along its flight: mostly up, leaning out to its side.
                float rot = atan(-1.0, cos(angle) * .45) + spin * t * .25;
                float lx = q.x * cos(rot) + q.y * sin(rot);
                float ly = -q.x * sin(rot) + q.y * cos(rot);
                float scale = sz * (1.0 - .45 * t);
                float shape = 1.0 - (abs(lx) / (scale * (lx > 0.0 ? 1.7 : .7)) + abs(ly) / (scale * .45));
                light += clamp(shape * 3.0, 0.0, 1.0) * alive * 1.2;
                light += exp(-dist / (scale * 1.1)) * alive * .30;
            } else {
                light += exp(-pow(dist / (sz * .38), 2.0)) * alive * 1.3;
                light += exp(-dist / (sz * .9)) * alive * .25;
            }
        }
    }
    // Fade out before the quad's edges.
    vec2 e = abs(p - vec2(155.0, 186.0)) / vec2(155.0, 186.0);
    light *= smoothstep(1.0, .7, max(e.x, e.y));
    float base = 1.0 - exp(-clamp(light, 0.0, 4.0) * .9);
    vec3 art = CORAL * base + (vec3(1.0) - CORAL) * clamp((base - .72) / .28, 0.0, 1.0) * base;
    // As ssrg_hit.gdshader does with the saved art: brightness kept, the chosen hue applied.
    float bright = max(art.r, max(art.g, art.b));
    ALBEDO = recolor ? mix(tint.rgb * bright, vec3(bright), smoothstep(.75, 1.0, bright) * .6) : art * tint.rgb;
    ALPHA = opacity;
}
