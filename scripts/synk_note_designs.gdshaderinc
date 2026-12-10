// SYNK mode note designs drawn by shader in place of the disc art (Settings > Visuals > Notes):
// 1 Bar, 2 Lens, 3 Brackets, 4 Shard, 5 Glow disc, 6 Record (the Glow disc's outline). Shared by the notes (reference_note_body) and their hit
// marks (ssrg_receptor), so a note lands exactly in its mark.
//
// synk_design_sd: signed distance to a design's outline, negative inside. `a` is the folded
// position (abs x, abs y) from the note's centre in units of its half-height; `half_w` is half
// its length across the lane; `k` scales the heights (the marks' art is a little shorter than
// the notes'); `close` (0..1) is how far a Brackets note has closed, 1 at the judgment line.
const float SYNK_BAR_HALF_H = 0.264;
const float SYNK_LENS_HALF_H = 0.34;       // the lens at its widest, in the middle
const float SYNK_BRACKET_HALF_H = 0.34;
const float SYNK_BRACKET_STROKE = 0.075;   // half the brackets' stroke
const float SYNK_SHARD_HALF_H = 0.48;
// The glow disc: a true circle lying on the road, as wide as the bar. The note is drawn
// SYNK_SHAPE_ASPECT (2.08) times as wide as tall, the same squash the painted disc has, so a
// height of 0.8 against the bar's 0.8 x 2.08 half-width makes it exactly round on the road.
const float SYNK_DISC_HALF_H = 0.8;
float synk_segment(vec2 p, vec2 a, vec2 b){
    vec2 pa=p-a; vec2 ba=b-a;
    return length(pa-ba*clamp(dot(pa,ba)/dot(ba,ba),0.0,1.0));
}
// How thick a design's lit body is, for its white-hot middle.
float synk_design_depth(int design, float k){
    if(design==2) return SYNK_LENS_HALF_H*k;
    if(design==3) return SYNK_BRACKET_STROKE;
    if(design==4) return SYNK_SHARD_HALF_H*k;
    if(design==5||design==6) return SYNK_DISC_HALF_H*k;
    return SYNK_BAR_HALF_H*k;
}
float synk_design_sd(int design, vec2 a, float half_w, float k, float close){
    if(design==2){
        // Lens: two circular arcs meeting in sharp points at the lane's ends.
        float t=SYNK_LENS_HALF_H*k; float b=half_w;
        float r=(b*b/t+t)*0.5; float d=(b*b/t-t)*0.5;
        return ((a.x-b)*d>a.y*b)?length(a-vec2(b,0.0)):length(a+vec2(0.0,d))-r;
    }
    if(design==3){
        // Brackets: [ ] at the lane's ends, their arms reaching in as the note comes until they
        // meet in a closed frame at the line.
        float h=SYNK_BRACKET_HALF_H*k; float x=half_w-SYNK_BRACKET_STROKE;
        float arm=mix(0.2*half_w,x,close);
        float d=min(synk_segment(a,vec2(x,0.0),vec2(x,h)),synk_segment(a,vec2(x,h),vec2(x-arm,h)));
        return d-SYNK_BRACKET_STROKE;
    }
    if(design==4){
        // Shard: a long flat diamond.
        vec2 b=vec2(half_w,SYNK_SHARD_HALF_H*k);
        vec2 q=b-2.0*a;
        float h=clamp((q.x*b.x-q.y*b.y)/dot(b,b),-1.0,1.0);
        float d=length(a-0.5*b*vec2(1.0-h,1.0+h));
        return d*sign(a.x*b.y+a.y*b.x-b.x*b.y);
    }
    if(design==5||design==6){
        // Glow disc (and Record): a circle on the road, seen in perspective (a close approximation of the
        // distance to that ellipse).
        vec2 r=vec2(half_w,SYNK_DISC_HALF_H*k);
        float k0=length(a/r); float k1=length(a/(r*r));
        // It breaks down at the very middle: blend there into a plain scaled distance.
        return mix((k0-1.0)*min(r.x,r.y),k0*(k0-1.0)/max(k1,0.0001),smoothstep(0.2,0.5,k0));
    }
    // Bar: a capsule.
    float hh=SYNK_BAR_HALF_H*k;
    return length(vec2(max(a.x-(half_w-hh),0.0),a.y))-hh;
}
