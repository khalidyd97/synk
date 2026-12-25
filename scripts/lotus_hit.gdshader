shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
#include "res://scripts/hit_pieces.gdshaderinc"
// Lotus Bloom: the note bursts open as a flower of light. Petals unfold from a bud, spring a
// little too far, then let go and drift off with the last of the light. While a finger holds,
// the flower stays open, turning slowly and breathing.
// Pieces: 0 the strip, 1-9 outer petals, 10-16 inner petals (across -1..1, along 0..1), 17+ motes.
// look: petal = along, inner, light, turn; mote = light.

void vertex(){
    piece = VERTEX.y; local = VERTEX.xz; look = vec4(0.0); strip_width = 1.0;
    float t = state.x, held = state.y, power = state.w;
    float size = mix(.72,1.0,power);
    if(piece < .5){ VERTEX = on_road(local, MODEL_MATRIX); strip_width = road_width(local, MODEL_MATRIX); local.x *= strip_width; }
    else if(piece < 16.5){
        float inner = step(9.5,piece);
        float id = piece-1.0-9.0*inner;
        float count = mix(9.0,7.0,inner);
        float vary = hash(id+inner*20.0+3.0);
        float turn = TURN*((id+.5*inner+.10*(vary-.5))/count+hash(1.0))+state.z*(.8-1.5*inner)*held;
        // Unfolding: 0 a bud, 1 open, a little past it at first.
        float u = clamp(t/.30,0.0,1.0);
        float open = 1.0-pow(1.0-u,3.0)*cos(u*4.4);
        open = mix(open, .97+.06*sin(state.z*5.0+id*.7), held*smoothstep(.36,.6,t));
        // Let go: the petals leave the middle and fade.
        float leave = smoothstep(.45,1.0,t)*(1.0-held);
        float s = local.y;
        float grow = (.42+.58*smoothstep(0.0,.2,t))*size;
        float length_of = mix(.86,.60,inner)*(.92+.16*vary)*grow;
        float rise = mix(1.50, mix(.42,.95,inner), open);
        // Curled: steep at the foot, flat or drooping at the tip.
        float bend = mix(.15,1.0,open);
        float a0 = rise+bend*.35, a1 = rise+bend*.35-bend*s;
        float foot = .07+.42*leave;
        float out_by = foot+length_of*s*.5*(cos(a0)+cos(a1));
        float height = length_of*s*.5*(sin(a0)+sin(a1))+.22*leave*(.5+vary);
        float wide = mix(.205,.165,inner)*grow*pow(sin(3.1415927*pow(clamp(s,0.0,1.0),.80)),.85)*local.x;
        vec2 way = vec2(cos(turn),sin(turn));
        vec2 at = way*out_by+vec2(-way.y,way.x)*wide;
        at.y *= TILT;
        at.x += throw_way.x*(height*.75+leave*.9);
        height += (.35*max(0.0,throw_way.y))*(height+leave);
        look = vec4(s, inner, max(power*(1.0-smoothstep(.5,1.0,t)),held*.85), vary);
        VERTEX = standing(at, height, MODEL_MATRIX);
    }else{
        // Motes: thrown gently up, then round and round over a held flower.
        float id = piece-17.0;
        float r1 = hash(id+41.0), r2 = hash(id+53.0), r3 = hash(id+67.0);
        float s = mix(clamp((t-.08*r1)/.9,0.0,1.0), fract(state.z*(.7+.5*r1)+r3), held*step(1.0,t));
        float turn = TURN*r2+s*2.2;
        float shown = step(id,floor(10.0*particles*power+.01)-.5)*step(.0001,s);
        vec2 at = vec2(cos(turn),sin(turn)*TILT)*(.12+.50*r3)*(.4+.6*s)+throw_way*vec2(.6*s,0.0);
        float height = .12+(.75+.65*r1)*(1.0-(1.0-s)*(1.0-s));
        float dot_size = (.030+.030*r2)*shown;
        look = vec4(sin(3.1415927*pow(s,.6))*max(1.0-step(1.0,t),held)*shown,r2,0.0,0.0);
        at.x += local.x*dot_size; height += local.y*dot_size;
        VERTEX = standing(at, height, MODEL_MATRIX);
    }
}

void fragment(){
    float t = state.x, held = state.y, power = state.w;
    vec3 hue = tint.rgb, light;
    if(piece < .5){
        float r = length(road_point());
        float left = 1.0-t;
        light = strike(r,hue);
        light += hue*exp(-r*r*2.6)*(.62*left*left*power+.30*held*(1.0+.2*sin(state.z*5.0)));
        // One soft wave, like scent.
        float wave = .25+.95*(1.0-left*left);
        light += mix(hue,vec3(1.0),.25)*exp(-pow((r-wave)/(.05+.09*t),2.0))*left*left*.55*power;
        light *= 1.0-smoothstep(1.12,1.32,r);
    }else if(piece < 16.5){
        float s = look.x, side = abs(local.x);
        // Its neighbours on the colour wheel: deeper at the foot, pale at the tip.
        vec3 deep = hue*hue*1.15;
        vec3 petal = mix(deep,mix(hue,vec3(1.0),.45),smoothstep(.15,1.0,s));
        petal += rainbow(look.w*.3+s*.35)*.10*s;
        float edge = smoothstep(.74,.97,side);
        float vein = exp(-side*side*120.0)*(1.0-s);
        float ribs = .5+.5*cos(side*16.0-s*7.0);
        float body = .30+.10*ribs*(1.0-s)+.38*s*s+.14*look.y;
        light = petal*body+mix(petal,vec3(1.0),.55)*(edge*.62+vein*.45);
        light *= look.z;
    }else{
        float r = length(local);
        light = (mix(hue,vec3(1.0),.6)*exp(-r*r*14.0)*1.6+hue*exp(-r*r*3.5)*.5)*(1.0-smoothstep(.8,1.0,r))*look.x;
    }
    ALBEDO = light;
    ALPHA = opacity;
}
