shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
#include "res://scripts/highway_clip.gdshaderinc"
uniform vec3 tint : source_color=vec3(1.0,.73,.16);
uniform float ghost_fade=1.0;
uniform float desaturate=0.0;
uniform bool joint=false;
uniform bool source_art=false;
uniform bool old_ssrg_art=false;
uniform bool joined_source=false;
uniform bool enhanced_synk=false;
// Recorder slides: SSRG-style gold ribbon with a cream core and a gentle flowing shimmer.
uniform bool ssrg_ribbon=false;
uniform float ssrg_half_width=0.0;
uniform float ssrg_line_x_scale=1.3;
uniform vec4 source_tint : source_color=vec4(1.0);
// notes-5 (imported SSRG songs): SKD RenderLongLine (0xF56164, f561d8-f561e4) returns before drawing when
// LineCutOut 0.5 > the near node's Pos01, and otherwise draws the whole segment to the far node (or the apex).
// So each node-to-node piece appears whole, at once, when its near end passes the reveal, instead of being
// trimmed row by row at the reveal depth.
uniform bool segment_reveal=false;
varying float segment_near;
// SYNK mode: holds and slides are a glass channel as wide as the note: bright rims, a clear
// inside and a fine core line (beam_profile is no longer sampled).
uniform bool synk_beam=false;
// The Glow bar note design: the beam is a super thin line, white-hot down its middle with
// `line_glow` at its edges, solid all along so it reads clearly however thin it is.
uniform bool thin_line=false;
uniform vec3 line_glow : source_color = vec3(1.0,.76,.23);
// The Pill note design: the beam is the gold pill hold drawn out long. Dark amber faceted glass
// between bright gold rims, a faint facet line inside each rim and the hold's crystal bar down
// its middle.
uniform bool pill_beam=false;
// The gem beam's least half-thickness square to the trail, as a share of its half-width. Kept modest so a
// steep ("extreme") sideways slide stays a slim ribbon instead of ballooning into a fat wedge.
const float PILL_MIN_THICKNESS=.42;
// How far above or below its gem's centre the Pill beam's square-cut end may reach, as a share
// of the beam's half-width: the gem is about half as tall as the beam is wide.
const float PILL_END_RISE=.42;
// SYNK mode slides of straight lane changes (make_ribbon): CUSTOM3 holds the bend points before
// and after each point (track x and z, relative to the trail), and every segment is drawn as one
// straight line on screen between its bend markers.
uniform bool straight_segments=false;
uniform sampler2D beam_profile : source_color, filter_linear, repeat_disable;
uniform vec3 beam_tone = vec3(0.0, 1.0, 1.0);   // SYNK mode adaptive colours
#include "res://scripts/synk_tone.gdshaderinc"
varying vec3 source_chip;
varying float source_layer;
varying float beam_lead;        // SYNK beam: 0 at the trail's two ends, 1 between its short end pieces
varying float world_z;
// SYNK mode's joined beam: the side coordinate (-1..1) times this end's half-width, and that
// half-width. Dividing them per pixel interpolates the side across each piece projectively,
// so on a piece whose ends differ in width (bends, perspective) the rims and centre stay
// parallel to its edges instead of kinking along the piece's diagonal.
varying vec2 beam_side;
#include "res://scripts/ssrg_warp.gdshaderinc"
vec2 straight_canvas(vec2 v, float base){ return vec2(ssrg_canvas_x(v.x,base+v.y),ssrg_warp_z(base+v.y)); }
// SKD does nothing to a trail when it is hit: RenderLongLine (0x1056164) draws each segment whole, from one
// note to the next, and a note keeps flying on down past the line by the same curve (p^6), so the trail slides
// through the line and off the bottom of the screen. That curve soon puts a passed note millions of units
// down: a segment is cut here, well below the screen (whose bottom is 86 canvas units under the line).
const float PASSED_LOW=5.0;
vec2 straight_trim(vec2 a, vec2 b){
    return (a.y>PASSED_LOW && b.y<PASSED_LOW)?b+(a-b)*((PASSED_LOW-b.y)/(a.y-b.y)):a;
}
// The gem designs' holds and straight-segment slides as one continuous band (make_band in highway_3d.gd):
// one quad per segment, each pixel shaded by how far it is from the slide's path on screen. Both edges
// keep the same distance from the path all along, so a bend turns in a round elbow centred under its
// connector, with no cut, step or seam where two segments meet. CUSTOM0 holds the segment's two ends and
// CUSTOM2 the ends before and after it (track x and z), equal to its own where there is none.
uniform bool band=false;
// Half the width and height of the gem a hold or slide ends on (an ellipse lying level), at the line.
// The trail ends across the gem's middle, from the point where one edge of the trail touches the gem's
// outline to the point where the other does, so the gem covers all of the end whatever the slant.
// A trail wider than the gem seen from its own direction narrows to it on the way in.
uniform vec2 end_gem=vec2(1.0);
float gem_reach(vec2 gem, vec2 normal){ return max(length(gem*normal),0.00001); }
varying flat vec4 band_ends;       // this segment's ends on screen
varying flat vec4 band_around;     // the points before and after it on screen
varying flat vec4 band_open;       // x: nothing before it, y: nothing after it, z: it starts below the
                                   // screen, w: the segment before it does
// How far above or below its note's centre the band's square end may reach, as a share of its half-width:
// PILL_END_RISE under the low pills; the round notes that lie on the road are taller and cover most of it.
uniform float end_rise=.42;
float band_width(float z){ return ssrg_half_width*max(1.0+z/ssrg_warp.z,0.0001); }
float band_distance(vec2 p, vec2 a, vec2 b, float least, float most){
    vec2 ab=b-a; float l=max(dot(ab,ab),0.0000001);
    return length(p-a-ab*clamp(dot(p-a,ab)/l,least,most));
}
void vertex(){
    segment_near=1.0;
    source_chip=CUSTOM1.yzw;
    source_layer=CUSTOM1.x;
    beam_lead=CUSTOM1.w;
    beam_side=vec2(UV.x*2.0-1.0,1.0);
    // world_z stays the linear track position, so the far fade is unchanged.
    world_z=(MODEL_MATRIX*vec4(VERTEX,1.0)).z;
    // Ribbons carry their centreline depth in UV2 (make_ribbon in highway_3d.gd).
    if(band && ssrg_warp.x>0.5){
        float base=MODEL_MATRIX[3].z;
        vec2 a=CUSTOM0.xy; vec2 b=CUSTOM0.zw;
        segment_near=ssrg_progress(base+a.y);
        vec2 before=straight_canvas(CUSTOM2.xy,base); vec2 near=straight_canvas(a,base);
        vec2 to=straight_canvas(b,base);
        bool passed=near.y>PASSED_LOW;
        vec2 from=straight_trim(near,to);
        band_ends=vec4(from,to);
        band_around=vec4(straight_trim(before,near),straight_canvas(CUSTOM2.zw,base));
        band_open=vec4(float(distance(CUSTOM2.xy,a)<0.00001),float(distance(CUSTOM2.zw,b)<0.00001),float(passed),
            float(before.y>PASSED_LOW && !passed));
        world_z=base+mix(a.y,b.y,UV2.x);
        vec2 dir=distance(from,to)>0.00001?normalize(to-from):vec2(0.0,-1.0);
        vec2 at=UV2.x<0.5?from:to;
        // Room for the elbow past each end, and for the level cuts on the line and through its notes.
        float room=band_width(at.y)*1.3;
        if(UV2.x<0.5?(passed || band_open.x>0.5):band_open.y>0.5) room*=1.0+min(6.0,abs(dir.x)/max(abs(dir.y),0.05));
        at+=dir*(UV2.x<0.5?-room:room);
        vec2 point=at+vec2(-dir.y,dir.x)*UV2.y*band_width(max(at.y,UV2.x<0.5?from.y:to.y))*1.4;
        // A segment wholly below the screen is gone.
        if(to.y>=PASSED_LOW) point=to;
        vec3 target=vec3(point.x,(MODEL_MATRIX*vec4(VERTEX,1.0)).y,point.y);
        VERTEX=inverse(mat3(MODEL_MATRIX))*(target-MODEL_MATRIX[3].xyz);
    }else if(!joint && joined_source && ssrg_warp.x>0.5){
        // The two adjacent segments use this anchor's same projected miter.
        // Width is perpendicular to the projected path, including at bends.
        // Points far past the line stay just below the screen (PASSED_LOW).
        float section=min(MODEL_MATRIX[3].z+UV2.x,ssrg_warp.w*0.1);
        bool at_start=abs(UV2.x-CUSTOM0.y)<0.00001;
        float center_x=at_start?CUSTOM0.x:CUSTOM0.z;
        vec2 center=vec2(ssrg_canvas_x(center_x,section),ssrg_warp_z(section));
        vec2 previous=vec2(ssrg_canvas_x(CUSTOM2.x,MODEL_MATRIX[3].z+CUSTOM2.y),ssrg_warp_z(MODEL_MATRIX[3].z+CUSTOM2.y));
        vec2 following=vec2(ssrg_canvas_x(CUSTOM2.z,MODEL_MATRIX[3].z+CUSTOM2.w),ssrg_warp_z(MODEL_MATRIX[3].z+CUSTOM2.w));
        if(straight_segments){
            float base=MODEL_MATRIX[3].z;
            vec2 here=vec2(center_x,UV2.x);
            vec2 bp=CUSTOM3.xy; vec2 bn=CUSTOM3.zw;
            float span=bn.y-bp.y;
            float t=abs(span)>0.00001?(here.y-bp.y)/span:0.0;
            bool on_line=t>-0.0001 && t<1.0001 && abs(mix(bp.x,bn.x,clamp(t,0.0,1.0))-here.x)<0.002;
            // A corner already below the screen: only its outgoing segment still shows.
            if(!on_line && ssrg_warp_z(base+here.y)>PASSED_LOW){ bp=here; on_line=true; }
            if(on_line){
                vec2 to=straight_canvas(bn,base);
                vec2 from=straight_trim(straight_canvas(bp,base),to);
                float zc=ssrg_warp_z(section);
                float dz=to.y-from.y;
                center=vec2(abs(dz)>0.00001?mix(from.x,to.x,(zc-from.y)/dz):from.x,zc);
                previous=from; following=to;
            }else{
                previous=straight_trim(straight_canvas(bp,base),straight_canvas(here,base));
                following=straight_canvas(bn,base);
            }
        }
        vec2 incoming=center-previous;
        vec2 outgoing=following-center;
        if(length(incoming)<0.00001) incoming=outgoing;
        if(length(outgoing)<0.00001) outgoing=incoming;
        vec2 first=length(incoming)>0.00001?normalize(vec2(-incoming.y,incoming.x)):vec2(1.0,0.0);
        vec2 second=length(outgoing)>0.00001?normalize(vec2(-outgoing.y,outgoing.x)):first;
        // The recorder lays a take out the other way along the track (its points run away from the
        // line, not toward the far end), which turns these normals to the trail's other side. The
        // Pill beam blends them with a level cut that always runs +x, so turned they cancel and the
        // ribbon folds over itself (a bow-tie at sharp turns, wedges at its ends): keep them on the
        // same side as in play.
        bool recorder_take=CUSTOM2.w-CUSTOM2.y>0.00001;
        if(recorder_take){ first=-first; second=-second; }
        vec2 sum=first+second;
        vec2 miter=length(sum)>0.00001?normalize(sum):second;
        float width=ssrg_half_width*ssrg_scale(section)+CUSTOM1.x;
        vec2 point=center+miter*(width*min(4.0,1.0/max(0.1,dot(miter,second))))*UV2.y;
        // The trail's start, under its note: cut level with the judgment line through the note's
        // centre, the trail's own width, instead of square to the trail, so on a slanted slide no
        // corner pokes out from under the note ring. make_ribbon adds a short first piece, so
        // the trail is back to its full width before it leaves the ring.
        // Its far end, under the end marker, is cut the same way.
        bool trail_start=abs(CUSTOM2.y-UV2.x)<0.00001 && abs(CUSTOM2.x-center_x)<0.00001;
        bool trail_end=abs(CUSTOM2.w-UV2.x)<0.00001 && abs(CUSTOM2.z-center_x)<0.00001;
        vec2 cut_normal=trail_end?first:second;
        // Non-pill beams cut their ends level (horizontal) through the note centre. The Pill gem
        // beam instead keeps its ends square to the trail (the perpendicular miter already in
        // `point`): a level cut on a slanted slide pokes a flat corner out past the end gem.
        // The recorder's markers are round, not long gems: its takes cut both ends level too, so
        // no square-cut corner sticks out past the marker on a slanted trail.
        // The gem designs' far end is cut to fit under its gem (end_gem).
        if(synk_beam && (!pill_beam || (recorder_take && !trail_end)) && (trail_start || trail_end) && abs(cut_normal.x)>0.00001)
            point=center+vec2(UV2.y*width*sign(cut_normal.x),0.0);
        // ... but square to a strongly slanted trail, that end reaches above and below its gem
        // and its two corners show. Shorten the cut there so it stays within the gem's height;
        // the beam is back to its full width by the end of its first piece.
        else if(pill_beam && trail_end){
            vec2 gem=end_gem*ssrg_scale(section); float reach_gem=gem_reach(gem,cut_normal);
            point=center+gem*gem*cut_normal/reach_gem*min(1.0,width/reach_gem)*UV2.y;
        }else if(pill_beam && trail_start){
            float rise=abs(cut_normal.y)*width;
            if(rise>PILL_END_RISE*width) point=center+cut_normal*(width*PILL_END_RISE*width/rise)*UV2.y;
        }
        // The Pill beam is level across everywhere, its own width at every point: it meets its
        // note, each connector and its end note edge to edge, a clean parallelogram on a slant.
        // But level across, a sideways slide would be a sliver: its thickness square to the trail
        // never drops below PILL_MIN_THICKNESS of its width, away from its two level-cut ends.
        if(pill_beam && !trail_start && !trail_end){
            vec2 level=vec2(width,0.0);
            float side=dot(level,miter);
            // COLOR.r (make_ribbon): 0 under a note or connector, where it stays level and their
            // width, rising to 1 a note's width away.
            float thin=(PILL_MIN_THICKNESS*width-abs(side))*COLOR.r;
            if(thin>0.0) level+=miter*(side<0.0?-1.0:1.0)*thin;
            vec2 level_point=center+level*UV2.y;
            // Level-across meets notes edge to edge where the slide runs straight down, but it steps
            // and notches at connectors on steep/sideways stretches. Blend toward the perpendicular
            // mitered ribbon (already in `point`) as the segment turns sideways, so steep and zigzag
            // slides flow smoothly through their connectors. levelness = |miter.x|: 1 straight down, 0 sideways.
            // COLOR.g (make_ribbon): 1 at the round far end, where the ribbon must be square to the trail.
            float levelness=abs(miter.x)*(1.0-COLOR.g);
            point=mix(point,level_point,levelness);
        }
        float reach=max(length(point-center),0.00001);
        beam_side=vec2(sign(UV2.y)*reach,reach);
        vec3 target=vec3(point.x,(MODEL_MATRIX*vec4(VERTEX,1.0)).y,point.y);
        VERTEX=inverse(mat3(MODEL_MATRIX))*(target-MODEL_MATRIX[3].xyz);
    }else if(!joint && ssrg_warp.x>0.5 && length(CUSTOM0)>0.0){
        segment_near=ssrg_progress(MODEL_MATRIX[3].z+max(CUSTOM0.y,CUSTOM0.w));
        // Original RenderLongLine measures its normal AFTER projecting endpoints.
        vec2 a=vec2(ssrg_canvas_x(CUSTOM0.x,MODEL_MATRIX[3].z+CUSTOM0.y),ssrg_warp_z(MODEL_MATRIX[3].z+CUSTOM0.y));
        vec2 b=vec2(ssrg_canvas_x(CUSTOM0.z,MODEL_MATRIX[3].z+CUSTOM0.w),ssrg_warp_z(MODEL_MATRIX[3].z+CUSTOM0.w));
        vec2 far_end=b; b=straight_trim(b,a); a=straight_trim(a,far_end);
        vec2 delta=b-a;
        vec2 normal=length(delta)>0.00001?normalize(vec2(-delta.y,delta.x)):vec2(1.0,0.0);
        bool at_start=abs(UV2.x-CUSTOM0.y)<0.00001;
        vec2 at=at_start?a:b;
        float scale=max(1.0+at.y/ssrg_warp.z,0.0);
        float perspective_width=enhanced_synk?mix(.72,1.0,clamp(scale,0.0,1.0)):1.0;
        vec2 point=at+normal*vec2(ssrg_line_x_scale,1.0)*UV2.y*ssrg_half_width*scale*perspective_width;
        // UV2.y carries the side (sign) and SKD's per-node width taper (size); chip offsets use the side only.
        point.x+=sign(UV2.y)*CUSTOM1.x;
        vec3 target=vec3(point.x,(MODEL_MATRIX*vec4(VERTEX,1.0)).y,point.y);
        VERTEX=inverse(mat3(MODEL_MATRIX))*(target-MODEL_MATRIX[3].xyz);
    }else{
        VERTEX=joint?ssrg_warp_rigid(VERTEX,MODEL_MATRIX):ssrg_warp_section(VERTEX,UV2.x,MODEL_MATRIX);
    }
    rail_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
// Player setting: how bright notes and their trails are (Settings > Visuals > Notes).
global uniform float synk_note_brightness;
uniform bool note_brightness_applies = true;
void fragment(){
    if(outside_rails(INV_VIEW_MATRIX[3].xyz)) discard;
    if(ssrg_warp.x>0.5){
        if(segment_reveal && !joint){ if(segment_near<ssrg_reveal_from) discard; }
        else if(rail_position.z<ssrg_reveal_z()) discard;
    }
    vec3 color=source_art?source_chip:tint*.87;
    float opacity=source_art?.2:.8;
    if(ssrg_ribbon && !joint){
        float across=abs(UV.x*2.0-1.0);
        float core=pow(max(0.0,1.0-across),2.2);
        // Calm and steady: a matte band in the hold's soft gold with a slightly lighter core,
        // no moving shimmer, so long notes don't pull the eye while recording.
        color=mix(vec3(.902,.769,.486),vec3(.957,.945,.918),core*.25);
        opacity=.5+core*.15;
    }
    if(old_ssrg_art && source_art && !joint){
        color=mix(tint,vec3(1.0,.86,.78),.12);
        opacity=.58;
    }
    if(enhanced_synk && source_art && !joint){
        float core=pow(max(0.0,1.0-abs(UV.x*2.0-1.0)),2.4);
        if(source_layer>0.05){
            color=tint*1.25;
            opacity=.16*pow(max(0.0,1.0-abs(UV.x*2.0-1.0)),1.6);
        }else{
            color=mix(color,vec3(1.0,.98,.78),core*.72);
            opacity+=core*.10;
        }
    }
    if(synk_beam && source_art && !joint){
        // One face only: the source's three stacked layers would triple the beam.
        if(source_layer>0.0001) discard;
        float beam_aa;
        // A glass channel: two thin bright rims, a solid coral inside and a fine light down its
        // middle.
        float across=clamp(abs(beam_side.x/beam_side.y),0.0,1.0);
        if(band && ssrg_warp.x>0.5){
            vec2 p=rail_position.xz; vec2 a=band_ends.xy; vec2 b=band_ends.zw;
            float width=band_width(p.y);
            bool starts=band_open.x>0.5 && band_open.z<0.5; bool ends=band_open.y>0.5;
            float own=band_distance(p,a,b,starts || band_open.z>0.5?-1000.0:0.0,ends?1000.0:1.0);
            vec2 dir=distance(a,b)>0.00001?normalize(b-a):vec2(0.0,-1.0);
            // How far this pixel is before the cut under the end gem, along the trail (end_gem).
            vec2 gem=end_gem*band_width(b.y)/ssrg_half_width; vec2 normal=vec2(-dir.y,dir.x);
            vec2 across_gem=gem*gem*normal;
            float cut_side=across_gem.x*dir.y-across_gem.y*dir.x;
            float before_end=(across_gem.x*(b.y-p.y)-across_gem.y*(b.x-p.x))/(abs(cut_side)>0.0000001?cut_side:0.0000001);
            if(ends && before_end<0.0) discard;
            // At its note the band is cut level through the centre, so it meets it
            // edge to edge. A strongly slanted one would reach out past them on that line: there the cut
            // turns square to the band, a little inside the note, and a band taller than its low note
            // (end_rise) is narrowed for a short way.
            float steep=smoothstep(0.35,0.62,abs(dir.y));
            vec2 cut=normalize(mix(dir,vec2(0.0,-1.0),steep));
            float inset=width*0.45*(1.0-steep)*smoothstep(0.5,1.0,end_rise);
            float slim=mix(min(1.0,end_rise/max(abs(dir.x),0.0001)),1.0,steep);
            float room=1.0;
            if(starts) room=min(room,mix(slim,1.0,smoothstep(0.0,width*1.4,dot(p-a,dir))));
            if(ends) room=min(room,mix(min(1.0,gem_reach(gem,normal)/band_width(b.y)),1.0,smoothstep(0.0,max(min(width*1.4,distance(a,b)),0.0001),before_end)));
            across=own/(width*room);
            beam_aa=fwidth(own/width);
            // Each pixel belongs to the segment nearest to it, so two never overlap at a bend. Round the
            // outside of an elbow both are equally near (the bend itself): the later one takes it.
            float tie=width*0.002;
            if((starts && dot(p-a,cut)<inset)) discard;
            if(band_open.x<0.5 && band_open.z<0.5 && band_distance(p,band_around.xy,a,band_open.w>0.5?-1000.0:0.0,1.0)<own-tie) discard;
            if(!ends && band_distance(p,b,band_around.zw,0.0,1.0)<=own+tie) discard;
            if(across>=1.0) discard;
        }else beam_aa=fwidth(across);
        float aa=max(beam_aa,.002);
        // The stage draws without MSAA: the outer edge fades out over about a pixel and a quarter
        // on screen, so it lands smooth instead of as a pixel staircase.
        float edge_aa=clamp((1.0-across)/(aa*1.25),0.0,1.0);
        float rim=exp(-pow((across-.90)/max(.045,aa*1.5),2.0));
        float rim_glow=exp(-pow((across-.88)/.16,2.0))*.35;
        float core=exp(-pow(across/max(.05,aa*1.5),2.0));
        vec3 gold=synk_turn(vec3(1.0,.74,.34),beam_tone);
        vec3 coral=synk_turn(vec3(1.0,.45,.24),beam_tone);
        float inside=1.0-smoothstep(.86,.96,across);
        vec3 light=coral*.55*inside+gold*(rim*1.1+rim_glow)+vec3(1.0,.95,.88)*core*.45;
        color=light/max(max(light.r,max(light.g,light.b)),1.0);
        // Solid across its whole width, not see-through: only the edge just outside the rims fades.
        opacity=max(inside*.95,clamp(max(max(light.r,light.g),light.b),0.0,1.0)*.95);
        if(pill_beam){
            // Clean gold glass, as bright as the pill holds: a luminous gold body, lighter toward
            // its middle, one crisp bright rim each side with a soft glow. No facets or inner bar.
            // Bright, close to the gem holds' own yellow, nearly opaque, with a crisp bright rim
            // along each edge so its shape reads on any road or background.
            vec3 gold=synk_turn(vec3(1.0,.78,.22),beam_tone);
            vec3 cream=synk_turn(vec3(1.0,.94,.68),beam_tone);
            float centre=pow(max(0.0,1.0-across),1.6);
            vec3 body=mix(gold*.86,cream,centre*.55);
            float rim2=exp(-pow((across-.92)/max(.04,aa*1.5),2.0));
            float halo=exp(-pow((across-.92)/.10,2.0))*.4;
            vec3 light=body*inside+vec3(1.0,.97,.86)*(rim2*1.8+halo);
            color=light/max(max(light.r,max(light.g,light.b)),1.0);
            opacity=max(inside*.94,clamp(rim2+halo,0.0,1.0));
        }
        if(thin_line){
            float hot=1.0-smoothstep(.15,.85,across);
            color=mix(min(line_glow*1.2+.1,vec3(1.0)),vec3(1.0,.98,.93),hot*.85);
            opacity=1.0-smoothstep(1.0-aa*2.0,1.0,across);
        }
        opacity*=edge_aa;
        // Its far end sits under the round end marker (make_ribbon in highway_3d.gd).
        // It rises out of its note ring and sinks under its end marker: faded over the short
        // piece at each end.
        // The Pill beam runs solid right up to its note and end note (level-cut through their
        // centres, so nothing pokes out), with no fade that would leave a gap.
        if(!pill_beam) opacity*=smoothstep(0.0,1.0,beam_lead);
    }
    // SKD's l1/l2/l3 chips are fully opaque, uniform 6x6 texels. Their source
    // alpha is supplied by the batch color (.2 per overlapping quad), without
    // an invented soft edge or cream centre. Non-source ribbons keep the
    // shader feather used by SYNK's own trail styles.
    if(!joint && !source_art){
        float edge=min(UV.x,1.0-UV.x);
        float feather=max(fwidth(UV.x),.001);
        opacity*=smoothstep(0.0,feather,edge);
    }
    if(joint){
        float radius=length(UV-.5)*2.0;
        if(radius>1.0) discard;
        float center=1.0-smoothstep(.14,.64,radius);
        float rim=exp(-pow((radius-.80)*22.0,2.0));
        color=mix(tint,vec3(.98),center*.9)+tint*rim*.15;
        opacity=1.0-smoothstep(.94,1.0,radius);
    }
    float gray=dot(color,vec3(.299,.587,.114));
    ALBEDO=mix(color,vec3(gray*.6),desaturate)*source_tint.rgb;
    float missed_alpha=source_tint.a;
    // SKD greys a missed trail's three stacked layers at .25 each. SYNK mode's trail is one face: as solid as
    // those three together, with its own smooth edge.
    if(synk_beam && !joint) missed_alpha=(1.0-pow(1.0-missed_alpha,3.0))*opacity;
    ALPHA=(ssrg_warp.x>0.5 && source_tint.a<1.0?missed_alpha:opacity)*ghost_fade*(ssrg_warp.x>0.5?1.0:smoothstep(-60.0,-55.0,world_z));
	if(note_brightness_applies) ALBEDO*=synk_note_brightness;
}
