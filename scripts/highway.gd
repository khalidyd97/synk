extends Control

var game: Control
var world: Node3D
var viewport: SubViewport
var screen: TextureRect
var guide_art: Control
const PINK = Color("ed42ff")
const BLUE = Color("38baff")
const PURPLE = Color("a36aff")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport = SubViewport.new(); viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X if OS.has_feature("mobile") else Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	add_child(viewport)
	world = Node3D.new(); world.set_script(load("res://scripts/highway_3d.gd")); world.game = game
	viewport.add_child(world)
	screen = TextureRect.new(); screen.texture = viewport.get_texture()
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var shader = Shader.new()
	shader.code = """shader_type canvas_item;
	uniform bool ssrg_canvas=false;
	void fragment() {
		vec4 base = texture(TEXTURE,UV);
		vec3 scene_color=base.rgb;
		if(!ssrg_canvas){
		vec3 bloom = vec3(0.0);
		for (int x=-1;x<=1;x++) {
			for (int y=-1;y<=1;y++) {
				if (x==0 && y==0) { continue; }
				vec3 sample_color = texture(TEXTURE,UV+vec2(float(x),float(y))*TEXTURE_PIXEL_SIZE*4.0).rgb;
				bloom += max(sample_color-vec3(0.45),vec3(0.0)) * (x==0 || y==0 ? 0.65 : 0.3);
			}
		}
		// Notes enter through a soft shadow at the distant end of the rail.
		float entry_fade = 1.0 - smoothstep(0.015, 0.22, UV.y);
		float rail_mask = 1.0 - smoothstep(0.23, 0.40, abs(UV.x - 0.5));
		scene_color = (base.rgb + bloom * 0.24) * (1.0 - entry_fade * rail_mask * 0.82);
		}
		COLOR = vec4(scene_color,1.0);
	}"""
	var post = ShaderMaterial.new(); post.shader = shader; screen.material = post
	add_child(screen)
	resized.connect(resize_viewport); resize_viewport()
	var overlay = Control.new(); overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(overlay)
	overlay.draw.connect(draw_overlay.bind(overlay))
	set_meta("overlay",overlay)
	build_asset_guide()

func build_asset_guide() -> void:
	guide_art = Control.new(); guide_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(guide_art); guide_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader = Shader.new()
	shader.code = """shader_type canvas_item;
	uniform bool ssrg_canvas=false;
	uniform bool recolor = false;
	uniform vec3 tint : source_color = vec3(1.0);
	void fragment() {
		vec4 art = texture(TEXTURE,UV);
		float peak = max(art.r,max(art.g,art.b));
		float white = min(art.r,min(art.g,art.b)) / max(peak,0.001);
		vec3 color = recolor ? mix(tint,vec3(1.0),white*white)*peak : art.rgb;
		COLOR = vec4(color,art.a*smoothstep(0.025,0.13,peak));
	}"""
	var filenames = ["Tap_Note_Blue","Hold_Note_Pink","Slide_Note_Pink","Flick_Up_Pink"]
	for i in 4:
		var texture = load("res://assets/neon/"+filenames[i]+".png") as Texture2D
		var cropped = AtlasTexture.new(); cropped.atlas = texture
		cropped.region = Rect2(0,0,texture.get_width(),texture.get_height()*([1.0,.91,.95,.96][i]))
		var art = TextureRect.new(); art.texture = cropped; art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		guide_art.add_child(art); art.anchor_left=.065+i*.24; art.anchor_right=.245+i*.24; art.anchor_top=.40; art.anchor_bottom=.70
		var mat = ShaderMaterial.new(); mat.shader = shader
		mat.set_shader_parameter("recolor",i>0)
		mat.set_shader_parameter("tint",Color("ffd447") if i==3 else PURPLE)
		art.material = mat
		if i==3:
			art.texture=load("res://assets/brand/flick_guide.svg")
			art.material=null

func resize_viewport() -> void:
	if viewport: viewport.size = Vector2i(maxi(1,roundi(size.x)),maxi(1,roundi(size.y)))
	if world and world.camera:world.apply_camera()

func sync_projection_style() -> void:
	if not screen: return
	var ssrg=world.uses_projected_highway()
	if screen.has_meta("ssrg_canvas") and screen.get_meta("ssrg_canvas")==ssrg: return
	screen.set_meta("ssrg_canvas",ssrg)
	screen.material.set_shader_parameter("ssrg_canvas",ssrg)
	# Both SYNK and SSRG sprites already include glow. The legacy bloom samples
	# the bright judgment band into note faces and changes their silhouettes.
	viewport.msaa_3d=Viewport.MSAA_DISABLED if ssrg else (Viewport.MSAA_2X if OS.has_feature("mobile") else Viewport.MSAA_4X)

func _process(_delta: float) -> void:
	sync_projection_style()
	if viewport:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if game.mode in ["menu","guide","library","editor"] and not game.highway_preview else SubViewport.UPDATE_ALWAYS
	if screen: screen.visible = game.mode not in ["guide","menu","library"]
	if guide_art: guide_art.visible = game.mode == "guide"
	if has_meta("overlay"): get_meta("overlay").queue_redraw()
	queue_redraw()

func depth(time: float) -> float: return (time-game.song_time)/game.note_travel_seconds()
func project(lane: float, d: float) -> Vector2:
	if world.uses_projected_highway():
		var raw=-d*world.visible_length()
		var q=world.ssrg_approach(raw)
		return world.camera.unproject_position(Vector3(world.note_x(lane)*world.width_at(q)+world.bend_at(q),.035,world.ssrg_warped_z(raw)))
	return world.camera.unproject_position(Vector3(world.lane_x(lane),.035,-d*world.visible_length()))

func touch_world_position(p: Vector2) -> Vector3:
	var point=p*Vector2(viewport.size)
	var hit=Plane(Vector3.UP,.035).intersects_ray(world.camera.project_ray_origin(point),world.camera.project_ray_normal(point))
	# Native miss shake moves the drawn objects, not calibrated channel rectangles.
	if hit!=null and game.uses_ssrg_gameplay():hit.x+=world.ssrg_shake_x
	# Swinging road (Stage FX Sway and Twang): the lanes have moved with the road, so
	# measure the finger from the road where the finger is. The bend is 0 at the line itself, so a
	# touch above the line has to use the bend at its own depth (q = 1 at the line, warped z).
	var q=clampf(1.0+hit.z/world.SSRG_STAGE_DISTANCE,0.0,1.6) if hit!=null else 1.0
	if hit!=null and world.uses_projected_highway(): hit.x-=world.bend_at(q)
	# Horizon floor: the lanes spread wider toward the player, so measure across the road.
	if hit!=null and world.road_spread>0.0: hit.x/=world.width_at(q)
	return hit if hit!=null else Vector3(0,.035,0)

func input_position(p: Vector2) -> Vector2:
	# The whole projected pad is interactive, including its near/far corners.
	# Resolve its actual ground position instead of measuring against the small
	# decorative marker or projecting every row onto the bar's center line.
	var touch_x=p.x
	var screen_point=p*Vector2(viewport.size)
	var origin = world.camera.project_ray_origin(screen_point)
	var direction = world.camera.project_ray_normal(screen_point)
	var hit=Plane(Vector3.UP,.035).intersects_ray(origin,direction)
	var pad_far=world.ssrg_warped_z(-world.JUDGMENT_DEPTH*.5)
	var pad_near=world.ssrg_warped_z(world.JUDGMENT_DEPTH*.5)
	var on_pad=hit!=null and hit.z>=pad_far-.001 and hit.z<=pad_near+.001
	if on_pad:
		# Preserve the existing normalized input contract for capture and judging.
		p.y=clampf(p.y,.6001,.9199)
	else:
		# Keep the generous approach area and stable vertical-flick coordinates.
		screen_point=Vector2(p.x*viewport.size.x,project(world.CENTER_LANE,0).y)
		origin=world.camera.project_ray_origin(screen_point)
		direction=world.camera.project_ray_normal(screen_point)
		hit=Plane(Vector3.UP,0).intersects_ray(origin,direction)
	if hit!=null and game.uses_ssrg_gameplay():hit.x+=world.ssrg_shake_x
	if hit!=null: hit.x-=world.bend_at(1.0)
	if hit!=null and world.road_spread>0.0: hit.x/=world.width_at(clampf(1.0+hit.z/world.SSRG_STAGE_DISTANCE,0.0,1.6))
	# SYNK's band now follows the road taper. Resolve its cross-section back
	# to the centerline so a lane keeps the same hit area across the full band.
	if on_pad and world.uses_projected_highway() and not game.uses_skd_stage():
		hit.x/=maxf(.001,1.0+hit.z/world.SSRG_STAGE_DISTANCE)
	# Recording: a thumb on the rail or just outside it plays the edge lane. The rail stands two
	# lanes past the edge lane's centre, so the reach goes one lane beyond the rail. Only a touch
	# at the very sides of the screen, where a palm rests, falls outside the lanes.
	var record_edges = game.mode == "record" and game.uses_skd_stage()
	if hit != null:
		var lane_value = world.world_lane(hit.x)
		if record_edges:
			lane_value = (hit.x/world.SSRG_STEP+6.0)*SynkChart.MAX_LANE/12.0
			var beside = maxf(-lane_value, lane_value-SynkChart.MAX_LANE)
			if beside <= RECORD_EDGE_SLACK or (touch_x >= RECORD_PALM_SIDE and touch_x <= 1.0-RECORD_PALM_SIDE):
				lane_value = clampf(lane_value, 0.0, float(SynkChart.MAX_LANE))
		p.x = .07 + (lane_value+.5)/SynkChart.LANES*.86
	if on_pad and not record_edges and absf(hit.x)<=world.PAD_HALF_WIDTH+.001:
		p.x=clampf(p.x,.070001,.929999)
	return p
const RECORD_EDGE_SLACK = 3.2
const RECORD_PALM_SIDE = .02   # share of the screen's width at each side

func glow(a: Vector2, b: Vector2, width: float, color: Color) -> void:
	for layer in [8,6,4,3,2]: draw_line(a,b,Color(color,color.a*.025),width*layer,true)
	draw_line(a,b,color,width,true); draw_line(a,b,Color(Color("f8eaff"),color.a),maxf(1,width*.22),true)

func draw_overlay(overlay: Control) -> void:
	if game.mode=="record" and game.arranging and not game.arrange_selection.is_empty():
		var note: Dictionary=game.arrange_selection.note
		if note.kind in ["hold","slide"]:
			var centers=world.trail_centers(note,clampi(ceili(float(note.duration)*32),16,256),true)
			var sides=world.trail_sides(centers)
			var shift=Vector3(0,0,(float(note.time)-game.song_time)*world.travel_speed())
			var width=world.TRAIL_HALF*.65*world.TRAIL_THICKNESS
			for i in centers.size()-1:
				var a: Vector3=centers[i]+shift; var b: Vector3=centers[i+1]+shift
				if not world.depth_visible(maxf(a.z,b.z)) or minf(a.z,b.z)>world.JUDGMENT_DEPTH: continue
				if world.camera.is_position_behind(a) or world.camera.is_position_behind(b): continue
				# Outline the ribbon where the SKD projection draws it.
				for side in [-1,1]:
					var start=world.camera.unproject_position(world.warp_point(a+sides[i]*width*side))
					var finish=world.camera.unproject_position(world.warp_point(b+sides[i+1]*width*side))
					overlay.draw_line(start,finish,Color("7beaff",.8),2,true)
		var note_position=Vector3(world.note_x(float(note.lane)),.2,(float(note.time)-game.song_time)*world.travel_speed())
		var center=world.camera.unproject_position(world.warp_point(note_position))
		if world.depth_visible(note_position.z) and Rect2(Vector2.ZERO,size).has_point(center):
			var pulse=.5+.5*sin(Time.get_ticks_msec()/1000.0*4.0)
			overlay.draw_arc(center,31+pulse*3,0,TAU,48,Color("45d5ff",.6+pulse*.3),3.0,true)

func _draw() -> void:
	if game != null and game.mode == "guide":
		draw_rect(Rect2(Vector2.ZERO,size),Color("06091e")); draw_guide()

func guide_text(text: String, position: Vector2, width: float, font_size: int) -> void:
	draw_string(ThemeDB.fallback_font,position,text,HORIZONTAL_ALIGNMENT_CENTER,width,font_size,Color("eee9ff"))

func draw_guide() -> void:
	draw_rect(Rect2(Vector2(0,size.y*.18),Vector2(size.x,size.y*.69)),Color("030713"))
	guide_text(str(SynkChart.LANES)+" LANES  /  FOLLOW THE LIGHT",Vector2(size.x*.1,size.y*.25),size.x*.8,28)
	var titles=["1. TAP NOTE","2. HOLD NOTE","3. SLIDE NOTE","4. FLICK NOTE"]
	var captions=["Tap when the note hits the line.","Keep holding until the tail ends.","Follow the trail all the way to its end.","Swipe in the arrow direction."]
	for i in 4:
		var x=size.x*(.045+i*.24)
		var w=size.x*.22
		var box=Rect2(Vector2(x,size.y*.3),Vector2(w,size.y*.52))
		var style=StyleBoxFlat.new(); style.bg_color=Color("0d1128"); style.border_color=[Color("52dfff"),Color("b58aff"),Color("b58aff"),Color("ffd447")][i]; style.set_border_width_all(2); style.set_corner_radius_all(18)
		draw_style_box(style,box)
		guide_text(titles[i],Vector2(x,size.y*.36),w,20)
		guide_text(captions[i],Vector2(x,size.y*.77),w,16)
