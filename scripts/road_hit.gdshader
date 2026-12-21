shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
#include "res://scripts/ssrg_warp.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform float opacity = 1.0;
uniform float particles = 1.0;
uniform bool recolor = true;
uniform bool lumen = false;
uniform float seed = 0.0;
// x = unprojected lane centre, y = lane pitch, z = impact size, w = track units per canvas unit
uniform vec4 lane = vec4(0.0, 1.0, 1.0, 1.0);
// Ground clock loops on a hold. Air clock always advances. Crossings leave only a ripple.
uniform vec3 clocks = vec3(0.0);
// The crystal shards: how far out they fly sideways (in lanes, either way, at side = .5 this
// is half of it) and how wide each one is against its length.
const float SHARD_SPREAD = 4.0;
const float SHARD_WIDTH = .05;
varying vec2 local;
varying float layer;
varying float energy;
varying vec3 crystal_point;
varying vec2 strip_projection;

// A quick opening and a longer tail. The flash stays tied to the impact.
float bloom_radius(float t){
    return .23+.69*smoothstep(0.0,.27,t)+.09*smoothstep(.33,.76,t);
}

float bloom_heat(float t){
    return smoothstep(.01,.19,t)*(1.0-smoothstep(.24,.66,t));
}

void vertex(){
    layer = VERTEX.y;
    local = VERTEX.xz;
    float hit_scale = MODEL_MATRIX[0].x;
    float size_unit = lane.z * hit_scale;
    float across = local.x * size_unit;
    float rise = local.y * size_unit;
    float lift = 0.0;
    energy = 1.0;
    crystal_point = vec3(0.0);
    strip_projection = vec2(0.0,1.0);
    if(layer > 11.5){
        float t = clocks.x;
        float heat = bloom_heat(t);
        float q = ssrg_scale(-size_unit*(.04+.23*heat)*lane.w);
        energy = (.25+.75*heat)*(1.0-smoothstep(.28,.83,t))*(1.0-clocks.z);
        float radius = size_unit*bloom_radius(t)*q*step(.001,energy);
        float height = sqrt(max(0.0,1.0-dot(local,local)));
        VERTEX = (vec3(lane.x*ssrg_width(q)+ssrg_bend_at(q)-MODEL_MATRIX[3].x,
                       size_unit*.08,
                       ssrg_warp.z*(q-1.0)) + radius*vec3(local.x,height*.43,local.y*.64))/hit_scale;
    }else{
        if(layer > 1.5){
            float id = layer - 2.0;
            vec3 rnd = fract((id + seed) * vec3(.618034,.428571,.754878));
            float t = clamp(clocks.y * (1.0 + .32*rnd.z), 0.0, 1.0);
            float flight = t * (2.0-t);
            energy = particles * (1.0-clocks.z) * (1.0-t) * smoothstep(0.0,.065,t);
            float size = min(size_unit,lane.y) * (.6+.4*rnd.y) * (1.0-.65*t) * step(.001,energy);
            float side = rnd.x-.5;
            float drift = (.07+flight*(.39+1.16*rnd.z))*size_unit;
            if(layer < 5.5){
                // The ridge sits above the four tips. Rotate the shard as it rises and tumbles.
                float angle = 1.45*side + (rnd.y-.5)*3.4*t;
                float fold = 1.0-abs(local.x)-abs(local.y);
                float bank = sin((rnd.y + t*.85)*6.2831853);
                // Slim slivers: long along their flight, narrow across.
                vec2 shape = local * vec2(SHARD_WIDTH,.30) * mix(.7,1.3,rnd.z);
                vec2 spin = vec2(cos(angle),sin(angle));
                vec2 rotated = vec2(dot(shape,vec2(spin.x,-spin.y)),dot(shape,spin.yx));
                crystal_point = vec3(rotated.x,.13*fold + .16*shape.x*bank,rotated.y);
                float arc = flight*(1.0-.75*t)*(.46+.38*rnd.y)*size_unit;
                // Thrown wide, out over the neighbouring lanes.
                across = side*(.22+SHARD_SPREAD*flight)*lane.y+rotated.x*size;
                lift = arc + crystal_point.y*size;
                // Project the visible component of this lift along the lane through the same warp.
                rise = drift + .9*arc + rotated.y*size;
            }else{
                across = side * (.22+.75*SHARD_SPREAD*flight) * lane.y + local.x*.045*size;
                lift = flight*(1.0-.8*t)*.6*size_unit;
                rise = drift + .9*lift + local.y*size*(mod(id,3.0)<.5?.078:.21);
            }
        }else if(layer > .5){
            lift = max(0.0,rise)*.24;
        }
        // Same linear track -> p -> q as the highway. The first two rows sample the
        // one-sided tangent at q=1, then each row follows the actual curve. Subtract
        // the parent translation (including bend) once, since these are local vertices.
        float z = -rise * lane.w;
        float q = ssrg_scale(z);
        float width = ssrg_width(q);
        strip_projection = vec2(local.x*width,width);
        VERTEX = vec3((lane.x+across)*width+ssrg_bend_at(q)-MODEL_MATRIX[3].x,
                      lift, ssrg_warp.z*(q-1.0))/hit_scale;
    }
}

void fragment(){
    float t = clocks.x;
    float fade = 1.0-smoothstep(.30,1.0,t);
    vec3 hue = recolor ? tint.rgb : vec3(.24,.84,1.0);
    vec3 light;
    if(layer < .5){
        // Recover the across-road coordinate between warped rows. Linear UVs
        // alone pull the bright centre toward the wide side of each triangle.
        vec2 p = vec2(strip_projection.x/max(.001,strip_projection.y),local.y*1.94);
        float r = length(p);
        float heat = bloom_heat(t);
        float radius = bloom_radius(t);
        float rim_offset = r-radius;
        float wake_offset = r-radius*(lumen?.70:.77);
        float ring = exp2(-104.0*rim_offset*rim_offset)*(1.0-smoothstep(.56,.94,t));
        float wake = exp2(-174.0*wake_offset*wake_offset)*smoothstep(.17,.46,t);
        float pool = exp2(-3.7*r*r/(radius*radius+.045));
        float core_size = .135+.37*heat;
        float core = exp2(-2.4*r*r/(core_size*core_size));
        float glint = exp2(-64.0*abs(p.y)-4.8*abs(p.x))*.40*heat;
        float edge = 1.0-smoothstep(1.02,1.20,r);
        light = hue*(pool*(.60+1.18*heat)+ring*.63+wake*.48+glint);
        light += vec3(core*(.50+1.55*heat)+glint*.68);
        light *= fade*edge*mix(1.0,.50*(1.0-t),clocks.z);
    }else if(layer < 1.5){
        float u = abs(strip_projection.x/max(.001,strip_projection.y));
        float v = local.y/2.1;
        float front = .38+.62*smoothstep(0.0,.24,clocks.y);
        float tail = max(0.0,1.0-v/front);
        tail *= tail;
        float streak = exp2(-12.0*u*u) * (1.0-smoothstep(.31,.5,u));
        float shaft = exp2(-u*(lumen?14.0:22.0));
        float punch = .30+.60*bloom_heat(t);
        light = (hue*(streak*.61+shaft*.57)+vec3(.29*shaft))*tail*fade*punch*(1.0-clocks.z);
    }else if(layer > 11.5){
        // Light falls away through the edge of the lens, merging it into the ground bloom.
        float r2 = dot(local,local);
        float coverage = 1.0-smoothstep(.48,1.0,r2);
        float back_light = exp2(-9.0*abs(r2-.74))*(.58-.42*local.y);
        float interior = exp2(-3.2*r2);
        light = (hue*(.77*interior+.90*back_light) + vec3(.24*interior))*energy*coverage;
    }else if(layer < 5.5){
        vec3 normal = normalize(cross(dFdx(crystal_point),dFdy(crystal_point)));
        float specular = pow(max(0.0,dot(normal,vec3(-.37,.68,.63))),2.0);
        float face_light = .36+.64*abs(dot(normal,vec3(.61,.73,-.31)));
        float edge_light = 1.0-smoothstep(.0,.17,1.0-abs(local.x)-abs(local.y));
        light = (hue*face_light*(.85+.65*edge_light)+vec3(.15+1.38*specular))*energy;
    }else{
        vec2 a = abs(local);
        float facet = 1.0-smoothstep(.18,.58,a.x+a.y*.58);
        light = ((hue+vec3(1.12))*facet+ .64*hue*exp2(-5.0*dot(a,a)))*energy;
    }
    ALBEDO = light;
    ALPHA = opacity;
}
