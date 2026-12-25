shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
#include "res://scripts/hit_pieces.gdshaderinc"
// Prism Splash: the note drops into the judgment line as if it were liquid light. The touch
// frame is the brightest one; then a glass crown leaps up round the note, its fingertips
// throw off beads of light, and ripples that split into prism colours run out over the road.
// While a finger holds, the crown settles into a low swirling rim that keeps giving off ripples.
// Pieces: 0 the strip (core and ripples), 1 the crown (turn 0..1, height 0..1), 2+ the beads.
const float FINGERS = 9.0;      // points on the crown; one bead leaves each, and three more
const float SPLIT = .034;       // how far apart a ripple's colours run

// look: crown = turn, finger, height; bead = life, stretch, glint, shown.

float finger_height(float turn, float swirl){
    float along = turn*FINGERS+swirl;
    float id = mod(floor(along+.5), FINGERS);
    float tip = .5+.5*cos(6.2831853*along);
    return .42+.58*tip*tip*(.32+.72*hash(id+3.0));
}
float crown_rise(float t){ return sin(3.1415927*pow(t,.52)); }
float crown_radius(float t){ return .43+.30*(1.0-(1.0-t)*(1.0-t)); }

void vertex(){
    piece = VERTEX.y; local = VERTEX.xz; look = vec4(0.0); strip_width = 1.0;
    float t = state.x, held = state.y, power = state.w;
    if(piece < .5){ VERTEX = on_road(local, MODEL_MATRIX); strip_width = road_width(local, MODEL_MATRIX); local.x *= strip_width; }else{
    vec2 at = local;            // across, up the road, in impact sizes
    float height = 0.0;         // up the screen
    if(piece > 1.5){
        float id = piece-2.0;
        float r1 = hash(id+11.0), r2 = hash(id+23.0), r3 = hash(id+37.0);
        float start = .05+.10*r1;
        float s = clamp((t-start)/(.95-start), 0.0, 1.0);
        float alive = step(.0001,s)*step(s,.999)*step(id,floor(12.0*particles*power+.01)-.5);
        float angle = 6.2831853*((id+.2+.6*r2)/FINGERS);
        vec2 way = vec2(cos(angle), sin(angle)*TILT);
        float out_speed = .28+.62*r3;
        float up_speed = 1.15+.75*r2;
        way += throw_way*vec2(.75,0.0);
        at = way*.50+way*out_speed*s;
        height = .20+(up_speed+.7*throw_way.y)*s-1.55*s*s;
        // Stretched along its flight at first, round by the time it falls.
        vec2 flight = normalize(vec2(way.x*out_speed, way.y*out_speed+up_speed-3.1*s)+vec2(.0001));
        float stretch = 1.0+1.5*(1.0-s)*(1.0-s);
        float size = (.030+.038*r1)*(1.0-.45*s)*alive;
        vec2 corner = vec2(local.x, local.y*stretch)*size;
        at.x += corner.x*flight.y+corner.y*flight.x;
        height += -corner.x*flight.x+corner.y*flight.y;
        look = vec4(1.0-s*s, stretch, r2, alive);
        // Held: once the splash has fallen, small bubbles keep rising off the rim.
        if(t >= 1.0){
            s = fract(state.z*(1.1+.7*r1)+r3);
            float fizz = held*step(id,floor(7.0*particles+.01)-.5);
            angle += state.z*.8;
            at = vec2(cos(angle),sin(angle)*TILT)*(.50-.10*s)+vec2(.05*sin(state.z*6.0+id*2.0)*s,0.0);
            height = .10+.85*s;
            float round_size = (.020+.026*r2)*(1.0-.5*s)*step(.01,fizz);
            at.x += local.x*round_size; height += local.y*round_size;
            look = vec4(sin(3.1415927*pow(s,.6))*fizz, 1.0, r2, 1.0);
        }
    }else{
        float turn = local.x, v = local.y;
        float angle = 6.2831853*turn;
        // The splash itself, and the low rim that turns under a held finger.
        float swirl = state.z*1.9*held+hash(1.0);
        float leap = crown_rise(t)*(.62+.45*max(0.0,throw_way.y))*(.88+.26*hash(2.0))*power;
        float rim = .15+.035*sin(state.z*13.0+angle*2.0);
        float tall = max(leap, rim*held);
        float finger = finger_height(turn, swirl);
        float radius = mix(crown_radius(t), .50, held*smoothstep(.35,1.0,t));
        radius *= 1.0+.30*pow(v,1.6)*(leap/.62*.8+.2);
        at = vec2(cos(angle), sin(angle)*TILT)*radius;
        height = tall*finger*v;
        at.x += throw_way.x*height*.75;
        look = vec4(turn, finger, tall, 0.0);
    }
    VERTEX = standing(at, height, MODEL_MATRIX);
    }
}

// One ripple: a thin line of light whose red, green and blue run a little apart.
vec3 ripple(float r, float radius, float width, float apart){
    vec3 d = (vec3(r)-radius-vec3(-apart,0.0,apart))/width;
    return exp(-d*d);
}

void fragment(){
    float t = state.x, held = state.y, power = state.w;
    // Pale versions of the hit colour and its neighbours, for glass.
    vec3 hue = tint.rgb;
    vec3 light = vec3(0.0);
    if(piece < .5){
        vec2 p = road_point();
        float r = length(p);
        float turn = atan(p.y,p.x);
        float left = 1.0-t;
        light += strike(r,hue);
        light += hue*exp(-r*r*3.4)*(.80*left*left*power+.26*held);
        // Ripples: not quite round, like a real surface.
        float wobble = 1.0+.016*sin(turn*2.0+seed)+.010*sin(turn*3.0-seed*1.7+t*4.0);
        for(int i=0;i<3;i++){
            float fi = float(i);
            float s = clamp((t-.15*fi)/(1.0-.15*fi),0.0,1.0);
            float open = 1.0-(1.0-s)*(1.0-s);
            float strength = step(.0001,s+(1.0-min(fi,1.0)))*pow(1.0-s,1.25)*(1.0-.27*fi)*power;
            vec3 line = ripple(r,(.36+(.88-.16*fi)*open)*wobble,.040-.014*s,SPLIT*(.35+s));
            light += line*mix(hue,vec3(1.0),.34)*strength*1.15;
            // Held: they keep coming, softer.
            float flow = fract(state.z*1.7+fi/3.0);
            line = ripple(r,(.46+.62*flow)*wobble,.030,SPLIT*(.5+flow));
            light += line*mix(hue,vec3(1.0),.25)*held*sin(3.1415927*sqrt(flow))*(1.0-flow)*.85;
        }
        light *= 1.0-smoothstep(1.12,1.32,r);
    }else if(piece < 1.5){
        float v = local.y;
        float side = abs(cos(6.2831853*look.x));
        float alive = max(power*(1.0-smoothstep(.55,1.0,t)), held*.80);
        // Glass: clear in the middle, bright at its lip and where it turns away at the sides.
        float lip = exp(-(1.0-v)*9.0);
        float edge = side*side*side*.55;
        float streak = .5+.5*cos(6.2831853*look.x*27.0+seed);
        float body = .17+.24*(1.0-v)+.15*streak*v;
        // Mostly the hit colour; the prism shows as a sheen near the lip.
        vec3 prism = .5+.5*cos(6.2831853*(vec3(0.0,.33,.67)+look.x*2.0+v*.45+seed*.1));
        vec3 glass = hue*1.25+prism*.26*v*v;
        light = (glass*(body+edge*(1.0-.5*v))+mix(glass,vec3(1.0),.5)*lip*(.35+.85*look.y))*alive;
    }else{
        // A bead: a bright edge, a clear middle, one highlight.
        float r = length(local);
        float rim = smoothstep(.45,.86,r)*(1.0-smoothstep(.86,1.0,r));
        float inside = 1.0-smoothstep(.8,1.0,r);
        float spot = exp(-dot(local-vec2(-.25,.3),local-vec2(-.25,.3))*9.0);
        vec3 prism = .5+.5*cos(6.2831853*(vec3(0.0,.33,.67)+look.z));
        light = (mix(hue*1.2,prism,.22)*(rim*1.1+inside*.55)+vec3(1.15)*spot*inside)*look.x*look.w;
    }
    ALBEDO = light;
    ALPHA = opacity;
}
