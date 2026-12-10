uniform sampler2D artwork : source_color, filter_linear_mipmap, repeat_disable;
uniform float hue_shift = 0.0;
uniform float saturation_scale = 1.0;
uniform float value_scale = 1.0;
uniform float opacity = 1.0;
uniform float ghost_fade = 1.0;
uniform float desaturate = 0.0;
uniform vec4 source_tint : source_color = vec4(1.0);
uniform float clip_z = 1000.0;
// SSRG Playables: falling notes play a 6-frame glow loop like a sprite sequence (white-hot
// centre and halo down to the plain colour, then again), and stay hot over the last
// `glow_distance` units before the judgement line.
uniform bool approach_glow = false;
uniform float glow_distance = 7.0;
// Colour of the note's glass centre when it is not glowing (blue taps, gold holds).
uniform vec3 core_tint : source_color = vec3(0.32, 0.78, 1.0);
const float GLOW_FRAMES = 6.0;
const float GLOW_LOOPS_PER_SECOND = 2.2;
global uniform float synk_time;
varying float world_z;
varying float centre_z;
#include "res://scripts/ssrg_warp.gdshaderinc"
// world_z and centre_z stay linear track positions for clipping, fading and the glow.
void vertex(){ world_z=(MODEL_MATRIX*vec4(VERTEX,1.0)).z; centre_z=MODEL_MATRIX[3].z; VERTEX=ssrg_warp_rigid(VERTEX,MODEL_MATRIX); }
// Rotate hue only: value, saturation, white highlights and source alpha survive intact.
vec3 rgb_to_hsv(vec3 c){
    vec4 k=vec4(0.0,-1.0/3.0,2.0/3.0,-1.0);
    vec4 p=mix(vec4(c.bg,k.wz),vec4(c.gb,k.xy),step(c.b,c.g));
    vec4 q=mix(vec4(p.xyw,c.r),vec4(c.r,p.yzx),step(p.x,c.r));
    float d=q.x-min(q.w,q.y);
    return vec3(abs(q.z+(q.w-q.y)/(6.0*d+0.0000001)),d/(q.x+0.0000001),q.x);
}
vec3 hsv_to_rgb(vec3 c){
    vec3 p=abs(fract(c.xxx+vec3(0.0,2.0/3.0,1.0/3.0))*6.0-3.0);
    return c.z*mix(vec3(1.0),clamp(p-1.0,0.0,1.0),c.y);
}
// Player setting: how bright notes and their trails are (Settings > Visuals > Notes).
global uniform float synk_note_brightness;
uniform bool note_brightness_applies = true;
// Animated flick frames: the chevron above this UV row is never dimmed by the note
// brightness setting (it keeps full white like the old flick arrow); the puck below is.
uniform float full_bright_above_uv = -1.0;
// SYNK mode: notes start a little muted in the distance and grow richer, brighter and
// haloed as they come, reaching full glow at the judgment line. 0 turns it off;
// `approach_span` is how far out (track units) the build-up begins.
uniform float approach_vibrance = 0.0;
uniform float approach_span = 36.0;
// Note thickness (Settings > Visuals > Notes, SYNK mode): the quad is made taller by
// `wall` times the art's height and the note's silhouette is swept down into that space
// as a side wall, so the disc reads as a solid puck. Rows above `wall_from_uv` cast no
// wall (the flick's chevrons).
uniform float wall = 0.0;
uniform float wall_from_uv = 0.0;
#include "res://scripts/synk_note_shape.gdshaderinc"
const int WALL_STEPS = 8;
// SYNK mode note design: 0 the painted art; 1 Bar, 2 Lens, 3 Brackets, 4 Shard, 5 Glow disc, drawn here
// instead of the art (synk_note_designs), white-hot with a halo of `bar_glow` round them. (A
// flick gets its arrows drawn here too: synk_bar_arrows.)
uniform int note_design = 0;
uniform vec3 bar_glow : source_color = vec3(1.0, 0.54, 0.16);
#include "res://scripts/synk_note_designs.gdshaderinc"
vec4 synk_glow_bar(vec2 flat_uv, float coming, float close){
    vec2 p=(flat_uv-shape_box.xy)/shape_box.zw;
    // In units of the box's height: the note is SYNK_SHAPE_ASPECT times as wide as tall.
    vec2 a=vec2(abs(p.x)*SYNK_SHAPE_ASPECT,abs(p.y));
    float half_w=0.8*SYNK_SHAPE_ASPECT;
    float d=synk_design_sd(note_design,a,half_w,1.0,close);
    float aa=max(fwidth(d),0.002);
    float body=smoothstep(aa,-aa,d);
    // White-hot through the middle, the glow colour showing at its rim.
    float depth=clamp(-d/synk_design_depth(note_design,1.0),0.0,1.0);
    vec3 face=mix(min(bar_glow*1.3+0.2,vec3(1.0)),vec3(1.0,0.98,0.94),smoothstep(0.05,0.55,depth));
    if(note_design==4){
        // Shard: lit facets, the upper ones catching the light, a bright ridge along its length
        // and down its middle, and a hot rim; gold far away, cream near the line.
        float facet=p.y<0.0?(p.x<0.0?1.0:0.86):(p.x<0.0?0.66:0.54);
        vec3 base=mix(min(bar_glow*1.25+0.1,vec3(1.0)),vec3(1.0,0.95,0.86),0.35+0.5*coming);
        float ridge=exp(-pow(p.y/0.035,2.0))*0.55+exp(-pow(a.x/0.05,2.0))*0.3;
        float rim=exp(-pow(d/0.035,2.0))*0.5;
        face=min(base*facet+vec3(ridge+rim),vec3(1.0));
    }
    if(note_design==6){
        // Record: a little vinyl single lying on the road. Black grooves, a label in the note's
        // own colour, a spindle hole, two lamp streaks that stay put while it spins, and a
        // cream rim that brightens as it nears the line.
        vec2 e=vec2(p.x*SYNK_SHAPE_ASPECT,p.y)/vec2(half_w,SYNK_DISC_HALF_H);
        float rr=length(e);
        float ang=atan(e.x,e.y);
        float spin=ang+synk_time*7.0;
        float raa=max(fwidth(rr),0.002);
        float grooves=0.5+0.5*sin(rr*70.0);
        grooves=mix(grooves,0.5,smoothstep(0.3,0.9,raa*70.0/6.28));
        vec3 vinyl=vec3(0.03,0.03,0.035)+vec3(0.07)*grooves;
        float streak=pow(abs(cos(ang-0.7)),40.0)+pow(abs(cos(ang+0.7)),40.0);
        vinyl+=vec3(0.75,0.78,0.85)*streak*(0.25+0.35*grooves)*smoothstep(0.4,0.6,rr);
        // The label: the note's colour, with a pressed ring and a mark that shows it turning.
        float label=smoothstep(0.43+raa,0.43-raa,rr);
        vec3 paper=min(bar_glow*1.15+0.08,vec3(1.0))*(0.85+0.15*cos(spin*1.0));
        paper=mix(paper,vec3(1.0,0.97,0.9),exp(-pow((rr-0.3)/0.025,2.0))*0.6);
        paper=mix(paper,paper*0.45,smoothstep(0.92,0.98,cos(spin))*smoothstep(0.1,0.18,rr));
        face=mix(vinyl,paper,label);
        face=mix(face,vec3(0.0),smoothstep(0.075+raa,0.075-raa,rr));
        face+=vec3(1.0,0.95,0.85)*exp(-pow((rr-0.97)/0.035,2.0))*(0.35+0.65*coming);
    }
    if(note_design==5){
        // Glow disc: a fine ring of the glow colour just inside its rim, like the painted disc's.
        float ring=exp(-pow((d+0.1)/0.03,2.0));
        face=mix(face,min(bar_glow*1.2+0.05,vec3(1.0)),ring*0.75);
    }
    // The halo follows the design's own outline: a tight bright glow and a wider soft one,
    // both gone before the edges of the note's quad, so it never shows a box.
    float out_d=max(d,0.0);
    float halo=(0.6*exp(-pow(out_d/(0.12+0.04*coming),2.0))+0.28*exp(-pow(out_d/(0.26+0.06*coming),2.0)))*(0.6+0.4*coming);
    if(note_design==6) halo*=0.55;
    if(note_design==3){
        // Brackets: the frame fills with a warm light as it closes on the line.
        float inside=smoothstep(0.01,-0.01,max(a.x-half_w+SYNK_BRACKET_STROKE,a.y-SYNK_BRACKET_HALF_H));
        halo=max(halo,inside*close*close*0.5);
    }
    halo*=smoothstep(1.03,0.9,abs(p.x))*smoothstep(1.17,1.0,abs(p.y));
    float alpha=max(body,halo*(1.0-body));
    vec3 color=mix(bar_glow*1.1,face,body/max(alpha,0.001));
    return vec4(color,alpha);
}
// The Bar design's flick arrows: two chevrons above the bar, drawn as smooth round-ended
// strokes (crisp at any size, unlike the painted frames), white-hot with the flick's glow
// round them, bobbing upward together. In the square flick frame, in units of half the bar's
// width, measured up from the bar's centre.
float chevron_dist(vec2 q, float apex, float span){
    // Distance to one chevron: two strokes from its apex down to each tip.
    vec2 a=vec2(0.0,apex); vec2 b=vec2(span,apex-0.62*span);
    vec2 pa=vec2(abs(q.x),q.y)-a; vec2 ba=b-a;
    float h=clamp(dot(pa,ba)/dot(ba,ba),0.0,1.0);
    return length(pa-ba*h);
}
vec4 synk_bar_arrows(vec2 flat_uv, float coming){
    vec2 q=vec2(flat_uv.x-shape_box.x,shape_box.y-flat_uv.y)/shape_box.z;
    float bob=0.05*sin(synk_time*10.0);
    float core=0.0; float glow=0.0;
    for(int i=0;i<2;i++){
        float apex=0.66+0.3*float(i)+bob;
        float span=0.56-0.04*float(i);
        float d=chevron_dist(q,apex,span);
        float aa=max(fwidth(d),0.002);
        float w=0.05;
        float body=smoothstep(w+aa,w-aa,d);
        core=max(core,body);
        glow=max(glow,(0.55*exp(-pow(d/0.09,2.0))+0.25*exp(-pow(d/0.2,2.0)))*(0.6+0.4*coming)*(1.0-0.2*float(i)));
    }
    float alpha=max(core,glow*(1.0-core));
    vec3 hot=mix(min(bar_glow*1.3+0.2,vec3(1.0)),vec3(1.0,0.98,0.95),0.85);
    vec3 color=mix(bar_glow*1.1,hot,core/max(alpha,0.001));
    return vec4(color,alpha);
}
void fragment(){
    if((ssrg_warp.x>0.5?centre_z:world_z)>clip_z) discard;
    vec2 uv=vec2(UV.x,UV.y*(1.0+wall));
    // The art is read through the note shape; the plain UV keeps the mip level steady across its corners.
    vec2 flat_uv=uv;
    uv=synk_shape_uv(uv);
    vec4 art=flat_uv.y>1.0?vec4(0.0):textureGrad(artwork,uv,dFdx(flat_uv),dFdy(flat_uv));
    vec3 hsv=rgb_to_hsv(art.rgb);
    hsv.x=fract(hsv.x+hue_shift);
    hsv.y=clamp(hsv.y*saturation_scale,0.0,1.0);
    hsv.z*=value_scale;
    vec3 color=hsv_to_rgb(hsv);
    float gray=dot(color,vec3(0.299,0.587,0.114));
    float alpha=art.a;
    if(approach_glow){
        // Stepped frame 0..5 (0 = hottest), offset by position so notes do not pulse in unison.
        float frame=floor(fract(synk_time*GLOW_LOOPS_PER_SECOND+centre_z*0.031)*GLOW_FRAMES);
        float loop_heat=1.0-frame/(GLOW_FRAMES-1.0);
        float near=pow(clamp(1.0+centre_z/glow_distance,0.0,1.0),1.4);
        // Extract check: the source draws notes as plain alpha/cutout sprites (UIBatchSprite);
        // the glow lives in the frame art and a separate effects layer, not a per-note white burn.
        // So keep this synthetic glow as a gentle tint and let the authored art read through.
        float heat=max(loop_heat*0.30,near*0.40);
        float bright=dot(art.rgb,vec3(0.3,0.55,0.15));
        // Cool: the white centre takes the note's colour; hot: it burns back to white.
        float centre_mask=smoothstep(0.55,0.95,bright);
        color=mix(color,core_tint*(0.55+0.45*bright),centre_mask*(1.0-heat)*0.8);
        color=mix(color,vec3(1.0),heat*centre_mask*0.45);
        // Halo: the blurred note shape (a low mip) around the edge, white-tinted.
        float halo=textureLod(artwork,uv,4.0).a;
        float rim=heat*halo*(1.0-art.a)*0.30;
        color=mix(color,vec3(1.0),rim/max(0.001,alpha+rim));
        alpha=max(alpha,rim);
    }
    float burn=1.0;
    if(approach_vibrance>0.0){
        float coming=pow(clamp(1.0+centre_z/approach_span,0.0,1.0),1.6)*approach_vibrance;
        vec3 rich=rgb_to_hsv(color);
        rich.y=clamp(rich.y*(0.9+0.5*coming),0.0,1.0);
        rich.z=rich.z*(0.82+0.5*coming);
        color=hsv_to_rgb(rich);
        // The glassy middle of the disc fills with the note's own light.
        vec4 soft=textureLod(artwork,uv,3.0);
        float fill=coming*soft.a*(1.0-alpha)*0.55;
        // Halo: the blurred note shape spilling past its edge.
        vec4 wide=textureLod(artwork,uv,5.0);
        float halo=coming*wide.a*(1.0-art.a)*0.5;
        float glow=clamp(fill+halo,0.0,1.0);
        color=mix(color,soft.rgb*1.25,glow/max(0.001,alpha+glow));
        alpha=max(alpha,glow);
        // Near the line the note is never dimmed by the brightness setting.
        burn=coming;
    }
    if(note_design>=1){
        float coming=pow(clamp(1.0+centre_z/approach_span,0.0,1.0),1.6);
        // Brackets close over the last stretch before the line.
        float close=pow(clamp(1.0+centre_z/30.0,0.0,1.0),1.5);
        vec4 bar=synk_glow_bar(flat_uv,coming,close);
        // A flick's arrows are drawn too, in place of its painted chevrons.
        if(shape_keep_above>0.5){
            vec4 up=synk_bar_arrows(flat_uv,coming);
            float a=bar.a+up.a*(1.0-bar.a);
            bar=vec4((bar.rgb*bar.a+up.rgb*up.a*(1.0-bar.a))/max(a,0.001),a);
        }
        color=bar.rgb; alpha=bar.a; gray=dot(color,vec3(0.299,0.587,0.114));
        burn=1.0;
    }
    if(wall>0.0){
        // Deepest layer first, so nearer layers of the wall cover it; the top face goes on last.
        vec3 side=vec3(0.0); float side_alpha=0.0;
        for(int i=WALL_STEPS;i>=1;i--){
            float k=float(i)/float(WALL_STEPS);
            vec2 at=vec2(flat_uv.x,flat_uv.y-wall*k);
            if(at.y<wall_from_uv || at.y>1.0) continue;
            vec4 layer=textureLod(artwork,synk_shape_uv(at),1.0);
            float solid=smoothstep(0.55,0.85,layer.a);
            // Darker toward the bottom, with a lit lower lip.
            vec3 shade=i==WALL_STEPS?layer.rgb*0.9+0.08:layer.rgb*(0.55-0.33*k);
            side=mix(side,shade,solid); side_alpha=max(side_alpha,solid*0.92);
        }
        vec3 lit=rgb_to_hsv(side); lit.x=fract(lit.x+hue_shift); side=hsv_to_rgb(lit);
        color=mix(side,color,alpha/max(0.001,alpha+side_alpha*(1.0-alpha)));
        alpha=alpha+side_alpha*(1.0-alpha);
        gray=dot(color,vec3(0.299,0.587,0.114));
    }
    ALBEDO=mix(color,vec3(gray*0.52),desaturate)*source_tint.rgb;
    ALPHA=alpha*opacity*ghost_fade*source_tint.a*smoothstep(-60.0,-55.0,world_z)*ssrg_reveal(centre_z);
	if(note_brightness_applies){
		float keep=full_bright_above_uv>0.0?1.0-smoothstep(full_bright_above_uv-0.03,full_bright_above_uv,flat_uv.y):0.0;
		ALBEDO*=mix(synk_note_brightness,max(synk_note_brightness,1.0),max(keep,burn*step(0.001,approach_vibrance)));
	}
}
