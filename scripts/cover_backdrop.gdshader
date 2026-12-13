shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// The current song's cover on a camera-facing plane far behind the highway. It fills the
// screen width, drifts slowly and kicks softly on the beat.
uniform sampler2D cover : source_color, filter_linear;
uniform vec3 tint : source_color = vec3(1.0);
uniform float strength = 0.0;
uniform float brightness = 1.0;
uniform float screen_aspect = 1.7778;
// Width / height of the backdrop image: square album art or a wide gameplay background.
uniform float image_aspect = 1.0;
// No artwork: draw solid black.
uniform bool plain = false;
// SSRG style: the song photo at full brightness, with no haze, as the stage itself.
uniform bool photo = false;
// Album art with no wallpaper: a blurred, screen-filling copy with the sharp cover set on top.
uniform bool album_art = false;
uniform sampler2D cover_blurred : source_color, filter_linear;
uniform float beat = 0.0;
// One global clock for every highway shader (set once per frame by highway_3d.gd).
global uniform float synk_time;
#define animation_time synk_time
uniform vec3 rail_glow_left : source_color = vec3(0.4,0.7,1.0);
uniform vec3 rail_glow_right : source_color = vec3(0.8,0.4,1.0);
uniform float rail_glow_opacity : hint_range(0.0,0.3) = 0.12;
uniform float glow_beat = 0.0;
// Projected rail x at the top/bottom of the screen; follows aspect ratio and camera angle.
uniform vec2 glow_left_rail = vec2(0.45,-0.05);
uniform vec2 glow_right_rail = vec2(0.55,1.05);

uniform sampler2D ssrg_fever_0 : source_color, filter_linear, repeat_disable;
uniform sampler2D ssrg_fever_1 : source_color, filter_linear, repeat_disable;
uniform sampler2D ssrg_fever_2 : source_color, filter_linear, repeat_disable;
uniform sampler2D ssrg_fever_3 : source_color, filter_linear, repeat_disable;
uniform vec4 ssrg_fever_weights=vec4(0.0);
uniform float ssrg_fever_dark=0.0;
// SKD GaugeSiren (imported SSRG songs at low life): the red fever_bg layer's alpha, 0 when off.
uniform float ssrg_siren=0.0;
uniform int concept_style=0;
// hud-15 (imported SSRG songs): SKD's song background is a static UITexture, so no breathing zoom.
uniform bool static_photo=false;
// hud-5 (imported SSRG songs): each fever layer takes its own fever_N_bg.anim alpha (ssrg_fever_pulse)
// and the linear FeverFx fade weights, composited layer over layer like SKD's separate sprites.
uniform bool skd_fever_clips=false;
uniform vec4 ssrg_fever_pulse=vec4(1.0);
void fragment() {
	float zoom = static_photo ? 1.0 : 1.06 + 0.03 * sin(animation_time * 0.11);
	// Cover the screen without stretching; square art sits slightly high, as before.
	vec2 fit = image_aspect > screen_aspect ? vec2(screen_aspect / image_aspect, 1.0) : vec2(1.0, image_aspect / screen_aspect);
	float center_y = fit.y < 0.999 ? 0.42 : 0.5;
	vec2 uv = vec2((UV.x - 0.5) * fit.x / zoom + 0.5, (UV.y - center_y) * fit.y / zoom + 0.5);
	// One consistent blurred gameplay backdrop in every highway mode.
	vec3 picture = texture(cover_blurred, uv).rgb;
	if (album_art) {
		// Square cover sized to the screen height (or width on portrait), feathered into the blur.
		float side = min(0.84, 0.9 * screen_aspect);
		vec2 local = vec2((UV.x - 0.5) * screen_aspect, UV.y - 0.47) / (side * zoom / 1.06) + 0.5;
		float radius = 0.07;
		vec2 q = abs(local - 0.5) - vec2(0.5 - radius);
		float box = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
		float mask = 1.0 - smoothstep(-0.09, 0.0, box);
		float shadow = 1.0 - smoothstep(0.0, 0.12, box);
		vec3 blurred = texture(cover_blurred, uv).rgb * 0.6 * (1.0 - 0.45 * shadow * (1.0 - mask));
		picture = mix(blurred, texture(cover, clamp(local, 0.0, 1.0)).rgb, mask);
	}
	vec3 art = picture * tint;
	float lum = dot(art, vec3(0.3, 0.55, 0.15));
	// Evenly dimmed: no edge fade or glow band, the cover kept behind the notes but readable.
	art = mix(art, vec3(lum), 0.22) * ((album_art ? 0.5 : 0.3) + 0.06 * beat);
	// Reference: a broad ceiling of colored haze that falls down the outer sides.
	// Its soft beat swell never flashes; the lane surface remains dark and readable.
	float left_x = mix(glow_left_rail.x,glow_left_rail.y,UV.y);
	float right_x = mix(glow_right_rail.x,glow_right_rail.y,UV.y);
	float inside_track = smoothstep(left_x-0.025,left_x+0.025,UV.x)
		* (1.0-smoothstep(right_x-0.025,right_x+0.025,UV.x));
	float top = exp(-pow(UV.y/0.48,1.6));
	float outer = pow(abs(UV.x-0.5)*2.0,1.5);
	float side = outer*(1.0-smoothstep(0.05,1.0,UV.y))*0.38;
	float edge_halo = exp(-pow((UV.x-left_x)/0.075,2.0))
		+ exp(-pow((UV.x-right_x)/0.075,2.0));
	float haze = (top+side+edge_halo*0.16*(1.0-UV.y))*mix(1.0,0.12,inside_track);
	vec3 wash_color = mix(rail_glow_left,rail_glow_right,smoothstep(0.15,0.85,UV.x));
	vec3 wash = wash_color*haze*rail_glow_opacity*(1.25+glow_beat*0.45);
	if (photo) { art = texture(cover_blurred, uv).rgb; wash = vec3(0.0); }
	vec3 base=plain ? vec3(0.0) : photo ? art * brightness : (art+wash) * brightness;
	if(photo){
		// Source quarter texture is opaque at its outer corner (0,0),
		// transparent toward (1,1). Mirror edges inward, leaving the photo clear.
		vec2 quadrant=vec2(1.0)-abs(UV-vec2(0.5))*2.0;
		vec4 a=texture(ssrg_fever_0,quadrant);
		vec4 b=texture(ssrg_fever_1,quadrant);
		vec4 c=texture(ssrg_fever_2,quadrant);
		vec4 d=texture(ssrg_fever_3,quadrant);
		vec4 fade=smoothstep(vec4(0.0),vec4(1.0),ssrg_fever_weights);
		float alpha=dot(vec4(a.a,b.a,c.a,d.a),fade);
		vec3 color=(a.rgb*a.a*fade.x+b.rgb*b.a*fade.y+c.rgb*c.a*fade.z+d.rgb*d.a*fade.w)/max(alpha,0.00001);
		// The existing cosine beat clock freezes on pause. Keep a soft glow
		// between beats; state weights supply the one-second entrance fade.
		float rave_pulse=mix(0.65,1.0,clamp(glow_beat,0.0,1.0));
		vec3 under=base*(1.0-clamp(ssrg_fever_dark,0.0,1.0));
		// GaugeSiren sits with the darkening (fever_bg z 900), under the fever colour layers (z 0).
		under=mix(under,vec3(1.0,0.0,0.0),clamp(ssrg_siren,0.0,1.0));
		base=mix(under,color,clamp(alpha*rave_pulse,0.0,1.0));
		if(skd_fever_clips){
			vec4 layer_alpha=clamp(vec4(a.a,b.a,c.a,d.a)*ssrg_fever_weights*ssrg_fever_pulse,0.0,1.0);
			base=mix(under,a.rgb,layer_alpha.x);
			base=mix(base,b.rgb,layer_alpha.y);
			base=mix(base,c.rgb,layer_alpha.z);
			base=mix(base,d.rgb,layer_alpha.w);
		}
	}
	// Concept skins keep a black stage, except for the layered album art.
	if(concept_style>0 && !album_art){
		base=vec3(0.0);
	}
	ALBEDO=base;
	ALPHA = strength;
}
