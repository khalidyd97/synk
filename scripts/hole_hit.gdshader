shader_type spatial;
// Premultiplied: it adds its light like the other styles, and its hole really is black.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled;
#include "res://scripts/hit_pieces.gdshaderinc"
// Black Hole: the note tears the road open. A black sphere snaps into being with a white-hot
// rim, a ring of light spinning round it, sparks spiralling in; then it swallows itself and a
// shock runs out over the road. While a finger holds, it stays, its ring turning.
// Pieces: 0 the strip, 1 the hole, 2+ the sparks. look: hole = size, light; spark = light.
const float REACH = 1.25;       // half the hole's square, in impact sizes
const float BALL = .33;         // the black sphere
const float RING_TILT = .27;    // how flat its ring lies

// Shut quickly once the finger leaves, so a slide does not trail a row of holes.
float kept(){ return pow(state.y,5.0); }
float hole_size(){
    float t = state.x;
    float born = 1.0-pow(1.0-clamp(t/.20,0.0,1.0),3.0)*cos(clamp(t/.20,0.0,1.0)*4.0);
    // A lane a slide only crosses shuts sooner still.
    float gone = state.w > .99 ? 1.0-pow(smoothstep(.45,.98,t),1.6) : 1.0-smoothstep(.16,.42,t);
    return mix(born*gone, max(born,step(.2,t))*(1.0+.025*sin(state.z*9.0)), kept())*mix(.74,1.0,state.w);
}

void vertex(){
    piece = VERTEX.y; local = VERTEX.xz; look = vec4(0.0); strip_width = 1.0;
    float t = state.x, held = state.y, power = state.w;
    if(piece < .5){ VERTEX = on_road(local, MODEL_MATRIX); strip_width = road_width(local, MODEL_MATRIX); local.x *= strip_width; }
    else if(piece < 1.5){
        look = vec4(max(hole_size(),.0001), 0.0, 0.0, 0.0);
        vec2 at = local*REACH;
        VERTEX = standing(vec2(at.x+throw_way.x*.9*t*t,0.0), at.y+.16+.3*max(0.0,throw_way.y)*t*t, MODEL_MATRIX);
    }else{
        // Sparks: falling in along the ring, faster the closer they get.
        float id = piece-2.0;
        float r1 = hash(id+5.0), r2 = hash(id+17.0), r3 = hash(id+29.0);
        float s = mix(clamp(t*(1.0+.5*r1),0.0,1.0), fract(state.z*(1.0+.5*r1)+r3), held*step(.6,t));
        float shown = step(id,floor(10.0*particles*power+.01)-.5)*sin(3.1415927*s)*max(1.0-step(1.0,t),held);
        float far = mix(1.15+.25*r2, BALL*.9, s*s);
        float turn = TURN*r3+4.5*s*s+2.0*s;
        vec2 spot = vec2(cos(turn),sin(turn)*(RING_TILT+.12*(r2-.5)))*far;
        vec2 flight = normalize(vec2(-sin(turn),cos(turn)*RING_TILT));
        vec2 corner = local*vec2(.055+.10*s,.013)*step(.001,shown);
        spot += corner.x*flight+corner.y*vec2(-flight.y,flight.x);
        look = vec4(shown,r2,0.0,0.0);
        VERTEX = standing(vec2(spot.x,0.0), spot.y+.16, MODEL_MATRIX);
    }
}

void fragment(){
    float t = state.x, held = state.y, power = state.w;
    vec3 hue = tint.rgb, light = vec3(0.0);
    float cover = 0.0;
    if(piece < .5){
        float r = length(road_point());
        // The shock leaves as the hole closes; a held one pulls faint rings inward.
        float s = smoothstep(.30,1.0,t);
        light = strike(r,hue)*.8;
        light += mix(hue,vec3(1.0),.35)*exp(-pow((r-.30-.95*s)/(.05+.02*s),2.0))*sin(3.1415927*sqrt(s))*(1.0-s)*1.5*power*(1.0-held);
        for(int i=0;i<2;i++){
            float in_by = fract(state.z*1.3+float(i)*.5);
            light += hue*exp(-pow((r-1.2+.85*in_by)/.035,2.0))*sin(3.1415927*in_by)*.38*held;
        }
        light += hue*exp(-r*r*2.4)*(.40*(1.0-t)*power+.16*held);
        // The road darkens round it.
        cover = .55*exp(-r*r*3.2)*max(held,sin(3.1415927*clamp(t,0.0,1.0)))*power;
        float edge = 1.0-smoothstep(1.12,1.32,r);
        light *= edge; cover *= edge;
    }else if(piece < 1.5){
        float size = look.x;
        vec2 p = local*REACH/size;
        float r = length(p);
        float strength = max(power*(1.0-smoothstep(.78,1.0,t)),kept());
        strength *= smoothstep(.02,.2,size);   // nothing yet on the touch frame: only its flash
        float soft = fwidth(r)*1.2;
        float ball = 1.0-smoothstep(BALL-soft,BALL+soft,r);
        // The ring: an ellipse of streaks turning faster near the middle, brighter where it comes toward us.
        vec2 q = vec2(p.x,p.y/RING_TILT);
        float d = length(q);
        float turn = atan(q.y,q.x);
        float spin = turn-state.z*7.0/(.35+d*d)-t*3.0;
        float streaks = .55+.25*sin(spin*3.0+d*21.0+seed)+.20*sin(spin*7.0-d*34.0+seed*2.0);
        float band = smoothstep(.44,.56,d)*(1.0-smoothstep(.70,1.12,d));
        float beaming = 1.0-.45*p.x/max(d,.3);
        float ring = band*streaks*beaming;
        // Behind the sphere on its far side, in front on its near side.
        float behind = step(0.0,p.y)*ball;
        ring *= 1.0-behind;
        vec3 heat = mix(hue,vec3(1.0),clamp(1.25-d*1.05,0.0,.85));
        light = heat*ring*1.7;
        // Light bent over the top and under it, and the thin white rim.
        float rim = exp(-pow((r-BALL*1.06)/.018,2.0));
        float halo = exp(-max(0.0,r-BALL)*8.5)*(1.0-ball);
        float arch = exp(-pow((r-BALL*1.32)/.045,2.0))*(.35+.65*smoothstep(-.2,.35,p.y));
        light += mix(hue,vec3(1.0),.72)*rim*1.35+mix(hue,vec3(1.0),.35)*arch*.75+hue*halo*.55;
        // A glint where the ring crosses the rim.
        vec2 g = p-vec2(-BALL*1.03,.03);
        light += vec3(1.0)*exp(-abs(g.y)*46.0-abs(g.x)*6.5)*.85*(1.0-ball);
        light *= strength;
        cover = ball*(1.0-clamp(ring*1.2,0.0,.9))*min(1.0,strength*2.6);
        float edge = 1.0-smoothstep(.86,1.0,max(abs(local.x),abs(local.y)));
        light *= edge;
    }else{
        float r2 = dot(local,local);
        light = (mix(hue,vec3(1.0),.65)*exp(-r2*3.0)*1.3)*(1.0-smoothstep(.7,1.0,r2))*look.x;
    }
    ALBEDO = light*opacity;
    ALPHA = cover*opacity;
}
