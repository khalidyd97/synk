shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float frame = 0.0;
uniform float opacity = 1.0;
uniform float core_alpha = 1.0;
uniform bool recolor = false;
uniform float art_scale = 1.0;   // SYNK flash drawn at this share of the quad round the core
// SYNK mode draws SSRG's Effect_A flash itself instead of reading the art: the same light,
// frame by frame (frame runs on continuously at 33 frames a second, 0..11), recoloured the
// same way. Its numbers were measured from Effect_A_01..11 (310 x 186 sprite pixels):
//   BODY      the bloom's brightness out from its centre, on ellipses 1.75 times as wide as
//             tall, every 6 pixels across, for each frame (row 11 = gone)
//   STREAK    the thin horizontal lens streak through the centre, out to just past EDGE
//   RING      the wide outer ring that shows on the bloom's left and right as it settles
//   specks    small glints thrown out of the flash that drift and fade
uniform bool procedural = false;
uniform float seed = 0.0;
uniform float cover = 0.0;
uniform vec2 cover_size = vec2(.1, .07);
uniform vec2 cover_center = vec2(.5, .5);
uniform vec4 cover_tint : source_color = vec4(1.0, .75, .35, 1.0);
const float BODY[312] = {1.00, 1.00, 1.00, 0.82, 0.54, 0.40, 0.53, 0.24, 0.09, 0.06, 0.05, 0.04, 0.04, 0.03, 0.02, 0.02, 0.02, 0.01, 0.01, 0.01, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 0.98, 0.91, 0.75, 0.52, 0.35, 0.27, 0.23, 0.18, 0.14, 0.10, 0.07, 0.05, 0.04, 0.02, 0.01, 0.01, 0.00, 0.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 0.98, 0.89, 0.74, 0.56, 0.42, 0.29, 0.16, 0.07, 0.04, 0.02, 0.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 0.97, 0.81, 0.70, 0.60, 0.50, 0.41, 0.29, 0.19, 0.12, 0.07, 0.04, 0.02, 0.01, 0.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 0.92, 0.81, 0.60, 0.44, 0.35, 0.27, 0.21, 0.15, 0.10, 0.07, 0.04, 0.02, 0.02, 0.01, 0.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 0.99, 0.78, 0.56, 0.40, 0.32, 0.26, 0.20, 0.15, 0.11, 0.07, 0.05, 0.03, 0.02, 0.02, 0.01, 0.00, 1.00, 1.00, 1.00, 1.00, 0.98, 0.94, 0.94, 0.99, 1.00, 1.00, 0.87, 0.66, 0.51, 0.39, 0.30, 0.24, 0.18, 0.14, 0.10, 0.07, 0.05, 0.03, 0.02, 0.02, 0.01, 0.00, 1.00, 1.00, 1.00, 0.98, 0.97, 0.90, 0.88, 0.89, 0.86, 0.83, 0.70, 0.51, 0.40, 0.35, 0.29, 0.24, 0.19, 0.15, 0.11, 0.08, 0.05, 0.04, 0.02, 0.02, 0.01, 0.00, 1.00, 0.99, 0.98, 0.98, 0.96, 0.90, 0.84, 0.79, 0.70, 0.60, 0.50, 0.42, 0.36, 0.30, 0.24, 0.20, 0.15, 0.12, 0.09, 0.07, 0.05, 0.03, 0.02, 0.02, 0.01, 0.00, 0.61, 0.60, 0.59, 0.57, 0.51, 0.46, 0.39, 0.32, 0.26, 0.21, 0.16, 0.12, 0.09, 0.06, 0.04, 0.03, 0.02, 0.01, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.20, 0.20, 0.19, 0.16, 0.12, 0.09, 0.06, 0.04, 0.03, 0.02, 0.01, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00};
const float EDGE[12] = {33.00, 75.00, 117.00, 99.00, 87.00, 81.00, 81.00, 75.00, 63.00, 33.00, 3.00, 0.00};
const float STREAK[12] = {0.45, 0.12, 0.25, 0.22, 0.35, 0.50, 0.37, 0.17, 0.00, 0.00, 0.00, 0.00};
const float STREAK_W[12] = {2.00, 1.50, 2.00, 2.00, 2.50, 3.00, 3.00, 3.00, 2.00, 2.00, 2.00, 2.00};
const float RING[12] = {0.00, 0.00, 0.00, 0.00, 0.20, 0.45, 0.40, 0.25, 0.05, 0.00, 0.00, 0.00};
const float RING_R[12] = {0.00, 0.00, 0.00, 0.00, 95.00, 100.00, 105.00, 110.00, 112.00, 112.00, 112.00, 112.00};
const vec2 SPRITE = vec2(310.0, 186.0);
const vec2 CENTRE = vec2(155.5, 90.5);
const float ASPECT = 1.75;
const int SPECKS = 14;

float at(int f, float k){
    float i = clamp(k, 0.0, 25.0);
    int i0 = int(floor(i));
    int i1 = min(i0 + 1, 25);
    return mix(BODY[f * 26 + i0], BODY[f * 26 + i1], fract(i));
}
float hash(float n){ return fract(sin(n) * 43758.5453); }

float flash_light(vec2 p, float fr){
    fr = clamp(fr, 0.0, 11.0);
    int f0 = int(floor(fr));
    int f1 = min(f0 + 1, 11);
    float t = fr - float(f0);
    vec2 d = p - CENTRE;
    float r = length(vec2(d.x, d.y * ASPECT));
    float k = r / 6.0 - .5;
    float light = mix(at(f0, k), at(f1, k), t);
    // The streak.
    float e = mix(EDGE[f0], EDGE[f1], t);
    float ax = abs(d.x);
    float dy = p.y - 91.0;
    float sw = mix(STREAK_W[f0], STREAK_W[f1], t);
    light += mix(STREAK[f0], STREAK[f1], t) * exp(-(dy * dy) / (sw * sw)) * (1.0 - clamp((ax - e * .85) / (e * .45 + .001), 0.0, 1.0));
    // The outer ring, on the sides only.
    float r2 = length(vec2(d.x, d.y * 2.4));
    float side = pow(ax / max(r2, 1.0), 4.0);
    float rr = (r2 - mix(RING_R[f0], RING_R[f1], t)) / 7.0;
    light += mix(RING[f0], RING[f1], t) * exp(-rr * rr) * side;
    // Specks.
    float glints = 0.0;
    for(int i = 0; i < SPECKS; i++){
        float fi = float(i) + seed * 3.1;
        float born = hash(fi * 5.7 + 3.0) * 3.0;
        float life = 5.0 + 5.0 * hash(fi * 9.1 + 4.0);
        float u = (fr - born) / life;
        if(u < 0.0 || u > 1.0) continue;
        float a = hash(fi * 7.1 + 1.0) * 6.2831853;
        float sp = .6 + .8 * hash(fi * 3.3 + 2.0);
        float dist = 25.0 + sp * 95.0 * (1.0 - (1.0 - u) * (1.0 - u));
        vec2 c = CENTRE + vec2(cos(a) * dist, sin(a) * dist / ASPECT * 1.1 - 20.0 * u);
        vec2 dir = normalize(vec2(cos(a), sin(a) / ASPECT));
        vec2 o = p - c;
        float along = dot(o, dir);
        float across = dot(o, vec2(-dir.y, dir.x));
        float sz = 1.0 + 1.5 * hash(fi * 2.9 + 5.0);
        float g = exp(-pow(along / (sz * 1.8), 2.0) - pow(across / (sz * .6), 2.0));
        glints = max(glints, g * pow(1.0 - u, .7) * (.7 + .3 * hash(fi + 9.0)));
    }
    light += glints * min(1.0, fr * 2.0);
    return clamp(light, 0.0, 1.0);
}

void fragment(){
    vec2 uv=UV;
    vec2 art_uv=(uv-.5)/max(art_scale,.01)+.5;
    float inside=step(0.0,art_uv.x)*step(art_uv.x,1.0)*step(0.0,art_uv.y)*step(art_uv.y,1.0);
    vec4 art;
    if(procedural){
        art=vec4(vec3(flash_light(art_uv*SPRITE, frame)),1.0);
    } else {
        art=texture(atlas,art_uv);
    }
    art*=inside;
    art.rgb*=core_alpha;
    float light=max(art.r,max(art.g,art.b));
    vec3 picture=recolor ? mix(tint.rgb*light,vec3(light),smoothstep(.75,1.0,light)*.6) : art.rgb*tint.rgb;
    vec3 impact=vec3(0.0);
    if(cover>0.0){
        float r=length((uv-cover_center)/max(cover_size,vec2(.001)));
        float body=1.0-smoothstep(.9,1.12,r);
        float glow=exp(-max(r-1.0,0.0)*6.0)*.35;
        vec3 hot=mix(cover_tint.rgb*1.6,vec3(1.6),1.0-smoothstep(0.0,.85,r));
        impact=hot*(body+glow*(1.0-body))*cover;
    }
    ALBEDO=picture*art.a+impact;
    ALPHA=opacity;
}
