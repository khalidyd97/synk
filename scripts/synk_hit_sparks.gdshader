shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
// SYNK mode's hit sparks, drawn live so they glide every frame instead of stepping through
// eleven saved pictures. The same kites and motes on the same paths as the sparks of
// tools/make_synk_mode_art.py hit(): thrown out and mostly upward, rising as they slow,
// tumbling and fading.
// Each spark is one instance of a small quad in a MultiMesh (INSTANCE_ID picks the spark), so
// only the pixels round a spark are drawn: a slide sets off a flash at every lane it crosses,
// and one large quad per flash looping over every spark for every pixel lagged on phones.
// Positions are in sprite pixels of the flash's tall spark area (310 x 372, the flash's
// centre in its lower half), mapped onto quad_size in the node's own units.
uniform float t = 0.0;          // 0 at the hit, 1 when the sparks are gone
uniform float seed = 0.0;       // each hit throws its sparks its own way
uniform vec2 quad_size = vec2(310.0, 372.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform bool recolor = false;
uniform float opacity = 1.0;
uniform float spread = 1.0;     // how wide they may fly sideways (SYNK keeps them in the note's lane)
uniform float count = 8.0;      // only the first this many sparks fly (a held note throws a few)
// SYNK mode: they rise along the highway's perspective (ssrg_hit.gdshader on_road), leaning
// toward the vanishing point round the flash's centre, a quarter of quad_size below this node.
#include "res://scripts/ssrg_warp.gdshaderinc"
uniform bool on_road = false;
const vec3 CORAL = vec3(1.0, .4196, .2392);

varying vec2 offset;            // this pixel from the spark's centre, in sprite pixels (y down)
varying vec2 centre;            // the spark's centre in sprite pixels
varying vec4 info;              // kite (1) or mote (0), its turn, its size, how alive it is

float hash(float n){ return fract(sin(n) * 43758.5453); }

void vertex(){
    float b = seed * 13.0 + float(INSTANCE_ID) * 5.17;
    float angle = hash(b + 1.0) * 6.2831853;
    float speed = .45 + .70 * hash(b + 2.0);
    float sz = 3.0 + 3.5 * hash(b + 3.0);
    float spin = -4.0 + 8.0 * hash(b + 4.0);
    float lift = .2 + .8 * hash(b + 5.0);
    float kite = hash(b + 6.0) < .55 ? 1.0 : 0.0;
    float tt = clamp(t, 0.0, 1.0);
    float ease = 1.0 - pow(1.0 - tt, 2.2);
    float alive = (t > 0.0 && t < 1.0 && float(INSTANCE_ID) < count) ? min(1.0, tt * 8.0) * pow(1.0 - tt, .6) : 0.0;
    // Motes drift out slower than the shards and rise more.
    if(kite < .5){ speed *= .55; lift = .6 + .4 * lift; }
    float d = (.10 + speed * .78 * ease) * 150.0 * .8;
    centre = vec2(155.0 + cos(angle) * d * .7 * spread, 278.0 + sin(angle) * d * .52 * .5 - (.45 + .55 * lift) * ease * 80.0);
    float scale = kite > .5 ? sz * (1.0 - .55 * tt) : sz * (1.0 - .3 * tt);
    // Motes twinkle gently as they fade.
    if(kite < .5) alive *= .75 + .25 * sin(tt * 26.0 + hash(b + 7.0) * 6.2831853);
    float rot = atan(-1.0, cos(angle) * .45 * spread) + spin * tt * .25;
    info = vec4(kite, rot, scale, alive);
    // Big enough for the spark's glow to fade out inside it.
    float reach = (kite > .5 ? 5.0 : 4.5) * scale;
    offset = vec2(VERTEX.x, -VERTEX.y) * 2.0 * reach * step(.001, alive);
    vec2 pixel = centre + offset;
    VERTEX = vec3((pixel.x / 310.0 - .5) * quad_size.x, (.5 - pixel.y / 372.0) * quad_size.y, 0.0);
    if(on_road) VERTEX = ssrg_lie_on_road(VERTEX, MODEL_MATRIX, vec3(0.0, -quad_size.y * .25, 0.0));
}

void fragment(){
    float kite = info.x, rot = info.y, scale = info.z, alive = info.w;
    float dist = length(offset);
    float light;
    if(kite > .5){
        // Pointing along its flight: mostly up, leaning out to its side.
        float lx = offset.x * cos(rot) + offset.y * sin(rot);
        float ly = -offset.x * sin(rot) + offset.y * cos(rot);
        // Slim shards: about half as wide as they were.
        float shape = 1.0 - (abs(lx) / (scale * (lx > 0.0 ? 1.7 : .7)) + abs(ly) / (scale * .24));
        light = clamp(shape * 3.0, 0.0, 1.0) * alive * 1.2 + exp(-dist / (scale * 1.1)) * alive * .30;
    } else {
        light = exp(-pow(dist / (scale * .38), 2.0)) * alive * 1.3 + exp(-dist / (scale * .9)) * alive * .25;
    }
    // Fade out toward the edges of the spark area, as the saved frames did.
    vec2 e = abs(centre + offset - vec2(155.0, 186.0)) / vec2(155.0, 186.0);
    light *= smoothstep(1.0, .7, max(e.x, e.y));
    float base = 1.0 - exp(-clamp(light, 0.0, 4.0) * .9);
    vec3 art = CORAL * base + (vec3(1.0) - CORAL) * clamp((base - .72) / .28, 0.0, 1.0) * base;
    // As ssrg_hit.gdshader does with the saved art: brightness kept, the chosen hue applied.
    float bright = max(art.r, max(art.g, art.b));
    ALBEDO = recolor ? mix(tint.rgb * bright, vec3(bright), smoothstep(.75, 1.0, bright) * .6) : art * tint.rgb;
    ALPHA = opacity;
}
