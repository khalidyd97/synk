// What SYNK's own hit styles share (ssrg_highway.gd HIT_LOOKS): splash_hit, lotus_hit, hole_hit and
// equalizer_hit. Each hit is one mesh in one draw; VERTEX.y is the piece, XZ its own coordinates.
// Piece 0 is always the strip lying on the road. The camera looks straight down on the canvas,
// so height is drawn up the screen (-Z).
#include "res://scripts/ssrg_warp.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0);
uniform float opacity = 1.0;
uniform float particles = 1.0;
uniform float seed = 0.0;
// As road_hit.gdshader: x lane centre, y lane pitch, z impact size, w track units per canvas unit.
uniform vec4 lane = vec4(0.0, 1.0, 1.0, 1.0);
// x how far through the hit (0 touch, 1 gone), y how held it is, z seconds since the touch,
// w its strength (1 a note, less where a slide only crosses the lane).
uniform vec4 state = vec4(0.0, 0.0, 0.0, 1.0);
// Where a flick throws it: across, up.
uniform vec2 throw_way = vec2(0.0);
const float TILT = .5;          // how flat a circle lies on the road, as the notes are drawn
const float TURN = 6.2831853;

varying vec2 local;
varying float piece;
varying float strip_width;
varying vec4 look;              // each style's own per-piece values

float hash(float n){ return fract(sin(n*12.9898+seed*7.137)*43758.5453); }
vec3 rainbow(float at){ return .5+.5*cos(TURN*(vec3(0.0,.33,.67)+at)); }

// The strip: its corners follow the road. A varying can only be set in vertex() itself, so each
// style sets strip_width from road_width() and widens "local" by it.
float road_width(vec2 at, mat4 model){ return ssrg_width(ssrg_scale(-at.y*lane.z*model[0].x*lane.w)); }
vec3 on_road(vec2 at, mat4 model){
    float scale = model[0].x;
    float unit = lane.z*scale;
    float q = ssrg_scale(-at.y*unit*lane.w);
    float width = ssrg_width(q);
    return vec3((lane.x+at.x*unit)*width+ssrg_bend_at(q)-model[3].x, 0.0, ssrg_warp.z*(q-1.0))/scale;
}
// Where this pixel of the strip is, in impact sizes, as a circle on the road.
vec2 road_point(){ return vec2(local.x/max(.001,strip_width), local.y/TILT); }
// Anything standing on the road: "at" is its foot (across, up the road), and it keeps its shape.
vec3 standing(vec2 at, float height, mat4 model){
    float scale = model[0].x;
    float unit = lane.z*scale;
    float q = 1.0-at.y*unit/ssrg_warp.z;
    return vec3(lane.x*ssrg_width(q)+at.x*unit+ssrg_bend_at(q)-model[3].x,
        height*unit*.2, ssrg_warp.z*(q-1.0)-height*unit)/scale;
}
// The flash of the touch frame: full strength at once, gone in the first third.
vec3 strike(float r, vec3 hue){
    float t = state.x;
    return (hue*1.1+vec3(.9))*exp(-r*r/(.11+.35*t))*pow(max(0.0,1.0-t*2.6),1.5)*state.w;
}
