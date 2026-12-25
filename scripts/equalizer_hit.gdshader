shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
#include "res://scripts/hit_pieces.gdshaderinc"
// Equalizer: the note lands on a round spectrum analyser. A ring of bars built from little
// lights kicks up and falls back, each at its own level, its peak light hanging a moment
// longer. While a finger holds, the bars keep dancing.
// Pieces: 0 the strip, 1-24 the bars (across -1..1, up 0..1), 25+ loose pixels.
// look: bar = level, peak, turn, light; pixel = light.
const float BARS = 24.0;
const float FULL = .92;         // the tallest bar, in impact sizes
const float STEPS = 11.0;       // lights in the tallest bar

float level_of(float id, float beat){
    // The ends of the sound: low notes tall, high ones quick and short, mirrored round the ring.
    float band = abs(fract(id/BARS+.25)*2.0-1.0);
    float lift = .52+.48*cos(band*3.1415927);
    float a = floor(beat), f = fract(beat);
    float from = hash(id*1.7+mod(a,64.0)*9.1), to = hash(id*1.7+mod(a+1.0,64.0)*9.1);
    return mix(from,to,smoothstep(0.0,1.0,f))*.62+.38*lift;
}

void vertex(){
    piece = VERTEX.y; local = VERTEX.xz; look = vec4(0.0); strip_width = 1.0;
    float t = state.x, held = state.y, power = state.w;
    if(piece < .5){ VERTEX = on_road(local, MODEL_MATRIX); strip_width = road_width(local, MODEL_MATRIX); local.x *= strip_width; }
    else if(piece < 24.5){
        float id = piece-1.0;
        float turn = TURN*(id+.5)/BARS;
        vec2 way = vec2(cos(turn),sin(turn));
        float level = level_of(id, state.z*9.0);
        // Up in two frames, then falling back with one small bounce.
        float kick = smoothstep(0.0,.10,t)*(1.0-smoothstep(.12,.95,t)+.16*sin(clamp((t-.45)/.4,0.0,1.0)*3.1415927));
        float dance = held*smoothstep(.2,.6,t)*(.30+.38*level);
        float tall = max(kick*(.34+.66*level)*power*(1.0+.55*max(0.0,dot(throw_way,vec2(way.x,.55)))), dance);
        float peak = max((.34+.66*level_of(id,0.0))*power*smoothstep(0.0,.10,t)*(1.0-pow(clamp((t-.25)/.75,0.0,1.0),2.0)), dance+.07);
        tall = min(tall,1.25); peak = clamp(peak,tall,1.3);
        float radius = .50+.10*(1.0-(1.0-t)*(1.0-t));
        // The quad covers the bar and its peak light.
        float height = (peak+1.0/STEPS)*FULL*local.y;
        look = vec4(tall, peak, turn, max(power*(1.0-smoothstep(.62,1.0,t)),held*.9));
        vec2 at = vec2(way.x,way.y*TILT)*radius;
        // Narrower as the ring turns away at its sides, as real bars would be.
        at.x += local.x*.049*(.62+.38*abs(way.y));
        at.x += throw_way.x*height*.45;
        VERTEX = standing(at, height, MODEL_MATRIX);
        local.y = (peak+1.0/STEPS)*local.y;
    }else{
        float id = piece-25.0;
        float r1 = hash(id+71.0), r2 = hash(id+83.0), r3 = hash(id+97.0);
        float s = mix(clamp((t-.06-.12*r1)/.8,0.0,1.0), fract(state.z*(.9+.6*r1)+r3), held*step(1.0,t));
        float shown = step(id,floor(10.0*particles*power+.01)-.5)*step(.0001,s)*step(s,.999)*max(1.0-step(1.0,t),held);
        float turn = TURN*(floor(r2*BARS)+.5)/BARS;
        vec2 at = vec2(cos(turn),sin(turn)*TILT)*(.55+.32*s*r3)+throw_way*vec2(.6*s,0.0);
        // Steps, not a glide: they climb light by light.
        float height = .35+floor((.95+.6*r1)*(1.0-(1.0-s)*(1.0-s))*STEPS)/STEPS*.9;
        look = vec4((1.0-s)*shown,r1,0.0,0.0);
        at.x += local.x*.030*step(.001,shown); height += local.y*.030*step(.001,shown);
        VERTEX = standing(at, height, MODEL_MATRIX);
    }
}

void fragment(){
    float t = state.x, held = state.y, power = state.w;
    vec3 hue = tint.rgb, light = vec3(0.0);
    if(piece < .5){
        vec2 p = road_point();
        float r = length(p), left = 1.0-t;
        light = strike(r,hue);
        light += hue*exp(-r*r*3.0)*(.45*left*left*power+.24*held*(.8+.2*sin(state.z*28.0)));
        // Rings of dashes, one lit after the other, like a level meter laid flat.
        float dash = atan(p.y,p.x)/TURN*BARS;
        float gap = smoothstep(.10,.18,abs(fract(dash)-.5)*-1.0+.5);
        for(int i=0;i<4;i++){
            float fi = float(i);
            float at = .72+.145*fi;
            float line = 1.0-smoothstep(.030,.042,abs(r-at));
            float lit = max(0.0,1.0-abs(t*5.2-.7-fi)*.62)*power;
            lit = max(lit,held*.75*pow(max(0.0,1.0-abs(fract(state.z*2.2)*5.5-fi-.5)*.7),1.0));
            light += mix(hue,vec3(1.0),.22)*line*gap*lit*(1.0-.16*fi);
        }
        light *= 1.0-smoothstep(1.18,1.32,r);
    }else if(piece < 24.5){
        float v = local.y, cell = v*STEPS;
        float id = floor(cell);
        float on = step(id+.5,look.x*STEPS);
        float top = 1.0-step(.5,abs(id-floor(look.y*STEPS)));
        // One light: a rounded block with a gap round it.
        vec2 b = vec2(abs(local.x),abs(fract(cell)-.5)*2.0);
        float block = (1.0-smoothstep(.70,.95,b.x))*(1.0-smoothstep(.58,.82,b.y));
        float core = exp(-b.x*b.x*2.5-b.y*b.y*2.0);
        // The hit colour, deep low down and pale at the top.
        vec3 colour = mix(hue*mix(vec3(1.0),hue,.6)*1.1,mix(hue*1.2,vec3(1.0),.45),smoothstep(.05,.95,v));
        light = colour*block*(on*(.55+.65*core))+vec3(1.0)*block*core*on*.22;
        light += mix(hue,vec3(1.0),.6)*block*top*1.25;
        // The back of the ring a little dimmer than the front.
        light *= look.w*(.88-.20*sin(look.z));
    }else{
        float square = (1.0-smoothstep(.62,.8,max(abs(local.x),abs(local.y))));
        light = mix(hue,vec3(1.0),.45)*square*look.x*1.2;
    }
    ALBEDO = light;
    ALPHA = opacity;
}
