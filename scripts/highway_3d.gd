extends Node3D
const SsrgNotes = preload("res://scripts/ssrg_note_animation.gd")
const SsrgCurves = preload("res://scripts/ssrg_runtime_curves.gd")

# Gameplay uses one flat canvas with a shared projection curve; the recorder uses a perspective camera.
const CENTER_LANE = (SynkChart.LANES-1)*.5
# Keep the reference taper and original track width, with larger readable note faces.
const HIGHWAY_HALF_WIDTH = 9.75
const EDGE_MARGIN = .2
const NOTE_SCALE = 1.3
const NOTE_WIDTH = 3.1*NOTE_SCALE
const FIT = NOTE_SCALE/1.3
# Every lane, the outer two included, gets the same share of the highway.
const LANE_WIDTH = 62.71392*(9.75/512.0)
const PAD_HALF_WIDTH = HIGHWAY_HALF_WIDTH
const FRAME_HALF_WIDTH = HIGHWAY_HALF_WIDTH
const TRAIL_HALF = .8*NOTE_SCALE
# Every hold and slide trail (all styles and note designs) is drawn this much thicker.
const TRAIL_THICKNESS = 1.15
const TAIL_CAP_SIZE = .65
# How far below the hit flash art its mirrored glow extends, as a fraction of the art height.
# The glowing band of Hold_Note_Pink.png spans u .225 to .68; using exactly that slice keeps
# the trail centered on its notes with its bright edges on the trail's outline.
const TRAIL_REGION = Vector4(.225,.27,.455,.43)
# The tap note art fades in on its left but is cut off at its right edge; trimming the left
# glow centers the note body on its lane.
const CAP_REGION = Vector4(.12,0,.88,1)
const BEAM_MAX_X = HIGHWAY_HALF_WIDTH-NOTE_WIDTH*.5
# Rail thickness for the optional raised style.
const RAIL_WIDTH = .6
# Smoky highway and golden judgment band.
const TRACK_COLOR = Color("050409")
const JUDGMENT_GOLD = Color(1.0,.86,.34)
# Depth of the judgment bar along the highway, in world units.
const JUDGMENT_DEPTH = 2.0
const TRACK_LENGTH = 60.0
# Palette indices represent note types: tap, sustained (hold/slide), flick.
const COLORS = SynkCoverPalette.DEFAULT
# The live palette; each song swaps in colors taken from its cover art.
var colors: Array = COLORS + [COLORS[1]]
var stage_color = Color("0b1030")
var laser_streaks: Node3D
var cover_palette_active = false
# The cover gave one colour, so its palette is shades of it (cover_palette.gd).
var palette_shades = false
var game: Control
var camera: Camera3D
var notes: Dictionary = {}
var note_meshes: Array = []
var materials: Array = []
var effects: Node3D
var recorder_guides: Node3D
var lane_markers: Node3D
var recorder_channels: MeshInstance3D
var recorder_channel_material: ShaderMaterial
var recorder_lit: PackedFloat32Array = PackedFloat32Array()
var guide_material: ShaderMaterial
var active_beams: Array = []
# Light columns that follow each finger touching the highway.
var finger_beams: Array = []
var finger_beam_material: ShaderMaterial
var ssrg_finger_beam_material: ShaderMaterial
var animation_time = 0.0
var animated_materials: Array = []
var play_render_cursor = 0
var reference_note_meshes: Dictionary = {}
var miss_shake_remaining = 0.0
var ssrg_shake_x=0.0
var cover_backdrop: MeshInstance3D
var rail_atmosphere: Node3D
var concept_theme:Node3D
var ssrg_theme: Node3D
var cover_material: ShaderMaterial
var rail_edge_materials: Array = []
# Highway looks: the glossy "gold" rails and band, or the earlier "neon" glow rails.
var gold_nodes: Array = []
var neon_nodes: Array = []
var neon_rail_materials: Array = []
var judgment_borders: Array = []
var highway_shadow_material: ShaderMaterial
var highway_shadow: MeshInstance3D
var judgment_material: ShaderMaterial
var track_materials: Array = []
var track_nodes: Array = []
var sky_material: ShaderMaterial
# The cover plane sits this far in front of the camera, behind the whole highway.
const COVER_DISTANCE = 150.0
const CAMERA_POSITION = Vector3(0,10,10)
const CAMERA_PITCH = -35.0
# Highway angle setting: the camera swings around the judgment bar, keeping its distance and the
# bar's place on screen (touch input relies on it), so only the slope of the highway changes.
const PERSPECTIVE_SCALE = .55
# How far below the screen centre the judgement bar sits (as seen through a 45-degree lens):
# 14 degrees puts it about 80% down the screen, clear of the bottom edge (18 was about 89%).
const BAR_SCREEN_ANGLE = 14.0
const BAR_DISTANCE = 14.142136*PERSPECTIVE_SCALE*cos(deg_to_rad(BAR_SCREEN_ANGLE))/cos(deg_to_rad(BAR_BELOW_CENTER))
const BAR_BELOW_CENTER = rad_to_deg(atan(tan(deg_to_rad(BAR_SCREEN_ANGLE))/PERSPECTIVE_SCALE))
const MIN_ANGLE = 18.0
const MAX_ANGLE = 90.0
# Fixed gameplay lens, including the loading-card transition.
# A closer, wider lens narrows the far end while preserving the judgment bar framing.
const GAMEPLAY_FOV = rad_to_deg(2.0*atan(tan(deg_to_rad(45.0)*.5)/PERSPECTIVE_SCALE))

func material(color: Color, alpha = 1.0) -> StandardMaterial3D:
	var result = StandardMaterial3D.new()
	result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	result.albedo_color = Color(color, alpha)
	result.emission_enabled = true; result.emission = color; result.emission_energy_multiplier = .65
	result.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha < 1.0:
		result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		result.no_depth_test = false
	return result

func mesh_node(mesh: Mesh, parent: Node3D, mat: Material = null) -> MeshInstance3D:
	var node = MeshInstance3D.new(); node.mesh = mesh
	if mat != null: node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin=TRACK_LENGTH+SSRG_STAGE_DISTANCE
	parent.add_child(node)
	return node

func box(parent: Node3D, center: Vector3, dimensions: Vector3, mat: Material) -> MeshInstance3D:
	var mesh = BoxMesh.new(); mesh.size = dimensions
	var node = mesh_node(mesh,parent,mat); node.position = center
	return node

func line(parent: Node3D, a: Vector3, b: Vector3, width: float, mat: Material) -> MeshInstance3D:
	var mesh = CylinderMesh.new(); mesh.top_radius = width*.5; mesh.bottom_radius = width*.5
	mesh.height = maxf(.001,a.distance_to(b)); mesh.radial_segments = 6
	var node = mesh_node(mesh,parent,mat); node.position = (a+b)*.5
	var direction = (b-a).normalized()
	node.quaternion = Quaternion(Vector3.UP,direction)
	return node

# The recorder splits the full highway into 13 equal lanes (wider, easier targets).
# Charts store lane numbers only, so play still places those lanes at SSRG's spacing.
const RECORD_LANE_WIDTH = PAD_HALF_WIDTH*2.0/SynkChart.LANES
func lane_step() -> float: return RECORD_LANE_WIDTH if game.uses_recorder_colors() else LANE_WIDTH
func lane_x(lane: float) -> float: return (lane-CENTER_LANE)*lane_step()
# Where a note is drawn: its lane centre, nudged inward on the outer lanes so the note
# (about two lanes wide) stays inside the rails. Judging and touch still use lane_x.
# Taps are judged on the note itself, not its lane: a touch counts when it lands within the
# note's drawn half-width at the judgement bar (plus a little grace).
func note_reach() -> float:
	if game.uses_skd_stage(): return SSRG_NOTE_SIZE.x * .5 * game.gameplay_note_size() * 1.1
	return NOTE_WIDTH * .5 * game.note_size * 1.1
# SSRG Playables use SSRG's own layout, in its 2D units scaled so its rail edge at the
# judgement line (512 units from centre) meets the rails at x = 9.75: 13 positions 62.7 units
# apart around the centre, and notes and target rings 212 x 116 units.
const SSRG_UNIT = 9.75/512.0
# SSRG footage: judgement line 0.379 screen heights below centre (87.9% down), rails 0.826
# screen heights out from the centre there.
const SSRG_LINE_DOWN = .379
const SSRG_RAIL_OUT = .826
const SSRG_FOOTAGE_ASPECT = 2.246
# Fixed SSRG view, not adjustable: tilt 20 and lens 45, fitted to the rails in SSRG footage.
const SSRG_TILT = 20.0
const SSRG_LENS = 45.0
const SSRG_STEP = 62.71392*SSRG_UNIT
const SSRG_NOTE_SIZE = Vector2(212.0,116.0)*SSRG_UNIT
# SYNK and SSRG share thirteen positions, numbered 0..12.
func ssrg_x(lane: float) -> float: return (lane*12.0/SynkChart.MAX_LANE-6.0)*SSRG_STEP
# Lane <-> world x for touches. SSRG Playables use the SSRG spacing above, so a finger is
# measured in the same lane units as the notes it is judged against.
func lane_world_x(lane: float) -> float: return ssrg_x(lane) if game.uses_skd_stage() else lane_x(lane)
func world_lane(x: float) -> float:
	if game.uses_skd_stage(): return clampf((x/SSRG_STEP+6.0)*SynkChart.MAX_LANE/12.0,0.0,float(SynkChart.MAX_LANE))
	return x/lane_step()+CENTER_LANE
func note_x(lane: float) -> float:
	# Thirteen distinct centres, with the same spacing as SSRG. Never clamp adjacent
	# outer lanes onto one another to fit a wide note face.
	return lane_world_x(lane)
# Notes travel the whole 60-unit track, from the far end to the judgement bar.
func uses_projected_highway() -> bool:
	return game != null and (game.uses_skd_recorder_surface() or (not game.uses_recorder_colors() and (game.mode in ["play","paused"] or game.highway_preview)))
func source_long_visuals() -> bool:
	return uses_projected_highway()
func enhanced_synk_long_visuals() -> bool:
	return false
func visible_length() -> float: return TRACK_LENGTH
func travel_speed() -> float: return TRACK_LENGTH / game.note_travel_seconds()
# Recovered from Perspective2dSettings.ToAcceleration in the supplied APK:
# raw chart progress p becomes q = p^6 for BOTH position and sprite size.
# Gameplay is drawn directly in the original 2D UI coordinate system on X/Z.
# An orthographic camera adds no further perspective to the recovered curve.
const SSRG_APPROACH_POWER = 6.0
func approach_power() -> float:
	return SSRG_APPROACH_POWER
const SSRG_STAGE_DISTANCE = 514.0*SSRG_UNIT
const SSRG_UI_HEIGHT = 640.0
# Correct mode draws notes at half size so dense passages stay separate and easy to pick.
const CORRECT_NOTE_SCALE = .5
# SKD runs: SKD's own note-size option only (main.gd ssrg_note_scale). Elsewhere: SYNK's setting.
func ssrg_art_scale() -> float:
	return game.gameplay_note_size()*(CORRECT_NOTE_SCALE if even_view() else 1.0)
func ssrg_canvas_height() -> float:
	var view=get_viewport().get_visible_rect().size
	var aspect=maxf(.1,view.x/maxf(1.0,view.y))
	# Keep the reference canvas on phones. Narrow landscape screens/tablets
	# must still fit the full outer note sprites and their touch rectangles.
	var playable_width=12.0*62.71392*(1.0+horizon_spread())+212.0*game.gameplay_note_size()+32.0
	if not game.uses_skd_stage():playable_width=(FRAME_HALF_WIDTH*2.0+NOTE_WIDTH*game.note_size)/SSRG_UNIT+32.0
	return maxf(SSRG_UI_HEIGHT,playable_width/aspect)
# Even Correct-mode view: the same stage, but time maps linearly to height and size, from
# EVEN_FAR_SCALE at the far end to 1 at the judgment line. Notes stay on the rails, evenly
# spaced and never smaller than that, and the window runs up to just under the overview bar.
const EVEN_FAR_SCALE = .25
func even_view() -> bool: return game != null and game.uses_even_correct_view()
# Width/size scale at a depth (ssrg_scale in ssrg_warp.gdshaderinc); also the canvas height fraction.
func ssrg_approach(z: float) -> float:
	var progress=maxf(1.0+z/TRACK_LENGTH,0.0)
	if even_view(): return lerpf(EVEN_FAR_SCALE,1.0,progress)
	return pow(progress,approach_power())
# Mirrors ssrg_warp_z() in ssrg_warp.gdshaderinc.
func ssrg_warped_z(z: float) -> float:
	if not uses_projected_highway(): return z
	return SSRG_STAGE_DISTANCE*(ssrg_approach(z)-1.0)
func update_ssrg_warp() -> void:
	var on = 1.0 if uses_projected_highway() else 0.0
	RenderingServer.global_shader_parameter_set("ssrg_warp",Vector4(on,approach_power(),SSRG_STAGE_DISTANCE,TRACK_LENGTH))
	RenderingServer.global_shader_parameter_set("ssrg_reveal_from",stage_reveal_from(reveal_progress()))
	RenderingServer.global_shader_parameter_set("ssrg_even",EVEN_FAR_SCALE if even_view() and uses_projected_highway() else 0.0)
	# A Highway Stage FX scene swinging the road (Sway, Twang) while it runs.
	bend=wild_bend()
	RenderingServer.global_shader_parameter_set("ssrg_bend",bend)
	road_spread=horizon_spread()+wild_spread()
	RenderingServer.global_shader_parameter_set("ssrg_spread",road_spread)
	var shift=bend_at(1.0)
	if ssrg_theme:
		if ssrg_theme.original_stage: ssrg_theme.original_stage.position.x=shift
		if ssrg_theme.hit_layer: ssrg_theme.hit_layer.position.x=shift
# --- Swinging road (Stage FX Sway and Twang) ---------------------------------------------
# The road swings sideways (wild_bend). The screen shows BEND_SHOW seconds of road ahead, so
# the swing is seen coming down the road. Notes, rails, hit flashes and touches all move with
# the road: a lane is always where it is drawn.
const BEND_SHOW = 1.1
var bend = Vector4(0,0,1,1)
# Horizon floor: the road is HORIZON_SPREAD wider, the same factor all the way up, so the
# lanes spread wider at the judgment line and still run straight into the vanishing point. Note sizes and
# heights are unchanged; the camera is unchanged too, except that narrow screens zoom out
# just enough to keep the outer lanes on screen.
const HORIZON_SPREAD = .05   # 5% wider than the standard road
var road_spread = 0.0
func horizon_spread() -> float:
	if game == null or game.synk_highway_design != "horizon" or not game.synk_stage(): return 0.0
	if not uses_projected_highway() or even_view(): return 0.0
	return HORIZON_SPREAD
# Mirrors ssrg_width() in ssrg_warp.gdshaderinc.
func width_at(q: float) -> float:
	return q*(1.0+road_spread)
# Mirrors ssrg_bend_at() in ssrg_warp.gdshaderinc.
func bend_at(q: float) -> float:
	if bend.x==0.0: return 0.0
	var u=((1.0-minf(q,1.0))*bend.w-bend.y)/bend.z
	if u<=0.0 or u>=1.0: return 0.0
	return bend.x*1.299*sin(TAU*u)*sin(PI*u)
# Chart progress (0 far end .. 1 judgment) where notes become visible. SKD gameplay
# reveals at 0.5 behind its album cover; the recorder has no cover, so notes stop
# where the recovered rail art begins instead of drifting above it.
# Kept as an on-screen size (q = progress^power) so the cut-off stays at the rail top for any curve.
const RECORDER_REVEAL_SCALE = 0.0827  # pow(.66, 6)
# Lane grid lines sit between the lanes the current surface draws notes on.
var guides_spacing_skd = false
func layout_recorder_guides() -> void:
	var skd = game.uses_skd_stage()
	if skd == guides_spacing_skd: return
	guides_spacing_skd = skd
	for guide in recorder_guides.get_children():
		if guide.has_meta("boundary"):
			var boundary = int(guide.get_meta("boundary"))
			guide.position.x = (lane_world_x(boundary-1)+lane_world_x(boundary))*.5 if skd else (boundary-.5-CENTER_LANE)*RECORD_LANE_WIDTH
	for marker in lane_markers.get_children():
		if marker.has_meta("lane"): marker.position.x = lane_world_x(int(marker.get_meta("lane"))) if skd else lane_x(int(marker.get_meta("lane")))
func reveal_progress() -> float:
	if even_view(): return 0.0  # the even view shows the whole travel window
	if game != null and game.uses_skd_recorder_surface(): return pow(RECORDER_REVEAL_SCALE,1.0/approach_power())
	return .5
# Forward and inverse of the SKD projection (ssrg_warp.gdshaderinc) for picking and
# screen markers, so taps land where notes are drawn.
func warp_point(p: Vector3) -> Vector3:
	if not uses_projected_highway(): return p
	var q=ssrg_approach(p.z)
	return Vector3(p.x*width_at(q)+bend_at(q),p.y,ssrg_warped_z(p.z))
func unwarp_point(p: Vector3) -> Vector3:
	if not uses_projected_highway(): return p
	var q=maxf(1.0+p.z/SSRG_STAGE_DISTANCE,0.0)
	if even_view(): return Vector3(p.x/maxf(q,.0001),p.y,TRACK_LENGTH*(inverse_lerp(EVEN_FAR_SCALE,1.0,q)-1.0))
	return Vector3(p.x/maxf(width_at(q),.0001),p.y,TRACK_LENGTH*(pow(q,1.0/approach_power())-1.0))
# Whether an unwarped depth is on the visible part of the highway.
func depth_visible(z: float) -> bool:
	return z>=-TRACK_LENGTH*(1.0-reveal_progress()) if uses_projected_highway() else z>=-TRACK_LENGTH
func render_time() -> float:
	if uses_projected_highway() and game.mode=="paused" and game.visual_clock_ready: return game.visual_song_time
	return game.visual_song_time if game.audio.playing and game.mode in ["play","record"] and game.countdown<=0 and game.resume_countdown<=0 else game.song_time
func note_position(lane: float, chart_time: float) -> Vector3:
	return Vector3(note_x(lane), .13, (render_time()-chart_time)*travel_speed())
func apply_camera(shake: Vector3 = Vector3.ZERO) -> void:
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE; camera.fov = GAMEPLAY_FOV
	# SSRG Playables draw their track out to 1500 units (ssrg_stage.gd); other views stop at 260.
	camera.far = 1600.0 if game != null and game.uses_skd_stage() else 260.0
	camera.position = camera_rest_position() + shake; camera.rotation_degrees = Vector3(-highway_angle(), 0, 0)
	# Place the SSRG judgment area near the bottom while preserving the camera's
	# projection for note rendering and touch raycasts together.
	if uses_projected_highway():
		# UI y=280 at the top, y=-234 at judgment. X/Z is a flat UI canvas;
		# camera centre corresponds to original UI (0,0), never a fitted lens.
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		var canvas_height=ssrg_canvas_height()
		camera.size = canvas_height*SSRG_UNIT
		# UI bottom -320 remains attached to the display bottom during fitting.
		var center_ui=canvas_height*.5-320.0
		camera.position = Vector3(0,30,-(234.0+center_ui)*SSRG_UNIT)+shake
		camera.rotation_degrees = Vector3(-90,0,0)
	if game != null and game.mode == "record" and not uses_projected_highway(): orient_recorder_notes()

func orient_recorder_notes() -> void:
	# Recorder artwork lies on the track; perspective foreshortens it as the camera tilts.
	for entry in notes.values():
		orient_recorder_note(entry.node)

func orient_recorder_note(node: Node3D) -> void:
	for child in node.get_children():
		if child.has_meta("recorder_billboard"):
			child.rotation=Vector3(-PI*.5,0,0)
			if child.has_meta("flick_axis"):
				child.rotate_object_local(Vector3.FORWARD,float(child.get_meta("flick_direction"))*PI*.5)
				child.set_meta("flick_axis",Basis(Vector3.RIGHT,-PI*.5)*child.get_meta("flick_axis_local"))

func _ready() -> void:
	var aids=preload("res://scripts/record_aids.gd").new(); aids.world=self; add_child.call_deferred(aids)
	camera = Camera3D.new(); add_child(camera); camera.current = true
	camera.near = .1; camera.far = 260
	apply_camera()
	var environment = WorldEnvironment.new(); environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("06091e")
	var sky_shader = Shader.new()
	sky_shader.code = """shader_type sky;
	void sky() {
		COLOR = vec3(0.012, 0.013, 0.035);
	}"""
	sky_material = ShaderMaterial.new(); sky_material.shader = sky_shader
	var sky = Sky.new(); sky.sky_material = sky_material
	environment.environment.sky = sky; environment.environment.background_mode = Environment.BG_SKY
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("46356c")
	add_child(environment)
	for color in COLORS:
		materials.append(material(color))
		note_meshes.append(make_note_mesh(color))
	build_track()
	ssrg_theme=preload("res://scripts/ssrg_highway.gd").new(); ssrg_theme.world=self; add_child(ssrg_theme)
	build_effects()
	laser_streaks=preload("res://scripts/laser_streaks.gd").new(); add_child(laser_streaks); laser_streaks.build(self)
	build_play_aids()
	build_cover_backdrop()
	concept_theme=preload("res://scripts/concept_highway.gd").new();concept_theme.world=self;add_child(concept_theme)
	rail_atmosphere=preload("res://scripts/stage_rail_effects.gd").new(); rail_atmosphere.world=self; add_child(rail_atmosphere)

func build_cover_backdrop() -> void:
	# Child of the camera so it always fills the view; drawn first so the highway blends over it.
	cover_material = ShaderMaterial.new(); cover_material.shader = preload("res://scripts/cover_backdrop.gdshader")
	cover_material.render_priority = -20
	for index in 4:cover_material.set_shader_parameter("ssrg_fever_%d" % index,load("res://assets/ssrg/imported/presentation/Fever_bg_%d.png" % (index+1)))
	animated_materials.append(weakref(cover_material))
	cover_backdrop = mesh_node(QuadMesh.new(),camera,cover_material)
	cover_backdrop.position = Vector3(0,0,-COVER_DISTANCE)
	cover_backdrop.visible = false

func set_cover(texture: Texture2D, tint: Color, album_art: bool = false) -> void:
	cover_material.set_shader_parameter("cover",texture)
	# Dedicated gameplay backgrounds remain sharp. Gaussian blur is reserved for
	# album artwork filling in because the song has no authored background.
	var blurred = preload("res://scripts/gaussian_blur.gd").of(texture,72,4.0) if texture and album_art else texture
	cover_material.set_shader_parameter("album_art",album_art and blurred != null)
	cover_material.set_shader_parameter("cover_blurred",blurred)
	cover_material.set_shader_parameter("tint",tint)
	cover_material.set_shader_parameter("strength",1.0)
	# With no background or album art, the stage behind the highway is plain black.
	cover_material.set_shader_parameter("plain",texture == null)
	cover_material.set_shader_parameter("image_aspect",float(texture.get_width())/maxf(1.0,texture.get_height()) if texture else 1.0)
	cover_backdrop.visible = true

var blurred_covers: Dictionary = {}
# Shrinking to a few pixels and scaling back up smoothly gives a soft, cheap blur.
func blurred_cover(texture: Texture2D) -> Texture2D:
	var key = texture.get_instance_id()
	if blurred_covers.has(key): return blurred_covers[key]
	var image = texture.get_image()
	if image == null: return null
	if image.is_compressed(): image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(20,20,Image.INTERPOLATE_LANCZOS)
	image.resize(256,256,Image.INTERPOLATE_CUBIC)
	blurred_covers[key] = ImageTexture.create_from_image(image)
	return blurred_covers[key]

# --- SYNK mode adaptive colours ---
# SYNK mode's art is painted in shades of gold. With adaptive colours and a real cover, each
# piece is turned from its own gold to the colour the cover gives its role: taps take the
# cover's first colour, holds and slides the second, flicks the third, and the stage (rails,
# judgment bar, lane markers, backdrop) follows the first.
const SYNK_ART_HUES = {"tap": .09, "hold": .05, "flick": .10, "stage": .075}
# The Pill notes' own hues: gold holds, orange flicks. Taps are painted white: adaptive colours
# turn their hue but white has almost no colour to turn, so they stay white.
const PILL_ART_HUES = {"tap": .54, "hold": .12, "flick": .09, "stage": .075}
# Ceramic Crystal and Prism Glass: blue taps, gold holds, coral flicks (measured from their art).
# Prism Circle: gold holds and coral flicks; its silver taps have no colour to turn, so they stay silver.
const GEM_ART_HUES = {"ceramic": {"tap": .57, "hold": .10, "flick": .04, "stage": .075}, "prism": {"tap": .57, "hold": .10, "flick": .04, "stage": .075},
	"prism_circle": {"tap": .65, "hold": .107, "flick": .008, "stage": .075}}
const SYNK_PLAIN_TONE = Vector3(0, 1, 1)
# Where the round note sits in its sprite (centre x, centre y, radius x, radius y, in UV),
# for the note shapes (scripts/synk_note_shape.gdshaderinc). Taps and holds span
# x 2..208, y 10..109 of 212 x 116; a flick's disc spans x 71..695, y 409..709 of 768 x 768;
# a lane marker is drawn around (106, 66.7) with radii 102.8 x 43.5.
const SYNK_NOTE_BOX = Vector4(105.0/212.0, 59.5/116.0, 103.0/212.0, 49.5/116.0)
const SYNK_FLICK_BOX = Vector4(383.0/768.0, 559.0/768.0, 312.0/768.0, 150.0/768.0)
const SYNK_GUIDE_BOX = Vector4(.5, .575, .485, .375)
# role -> (hue turn, saturation scale, value scale); empty while the gold is used as painted.
var synk_tones: Dictionary = {}
func synk_tone(role: String) -> Vector3:
	# The road (rails, judgment bar, lane marks, Horizon floor): the cover's stage colour with adaptive
	# colours, otherwise black and gray: its gold art drained of colour and dimmed a little.
	if role == "road": return synk_tones.get("stage", SYNK_ROAD_GRAY)
	return synk_tones.get(role, SYNK_PLAIN_TONE)
const SYNK_ROAD_GRAY = Vector3(0, 0, .78)
# A gold colour constant, turned the same way as the art of that role.
func synk_toned(role: String, gold: Color) -> Color:
	var tone: Vector3 = synk_tone(role)
	if tone == SYNK_PLAIN_TONE: return gold
	if tone.y == 0.0: return Color.from_hsv(0.0, 0.0, minf(gold.v * tone.z, 1.0), gold.a)
	return Color.from_hsv(fposmod(gold.h + tone.x, 1.0), clampf(gold.s * tone.y, 0.0, 1.0), minf(gold.v * tone.z, 1.0), gold.a)
func update_synk_tones() -> void:
	synk_tones.clear()
	if game == null or game.highway_style != "synk" or not cover_palette_active: return
	var targets = {"tap": colors[0], "hold": colors[1], "flick": colors[2], "stage": colors[0]}
	for role in targets:
		var target: Color = targets[role]
		# Blues and violets are dark at full strength: ease them toward white so they glow like the gold does.
		var cool = clampf(1.0 - absf(wrapf(target.h - .68, -.5, .5)) / .16, 0.0, 1.0)
		# The pale piece is pushed harder: the flick, or the tap for Glass and Champagne notes,
		# whose taps are the cream ones and flicks the deep gold.
		var pale_role = "tap" if game.synk_note_design in ["glass","champagne"] else "flick"
		var richness = (2.0 if role == pale_role else 1.0) * (1.0 - .28 * cool)
		var art_hue: float = GEM_ART_HUES.get(game.synk_note_design, PILL_ART_HUES)[role] if game.synk_gem_notes() else SYNK_ART_HUES[role]
		# A cover with one colour gives shades of it (cover_palette.gd), which differ in depth and
		# lightness, not hue: the turn then carries each shade's saturation and value as well, so a
		# pale flick and a deep hold stay apart instead of all turning to the same colour.
		var value := 1.0
		if palette_shades:
			richness *= clampf(target.s / .72, .3, 1.4)
			value = clampf(target.v, .5, 1.0)
		synk_tones[role] = Vector3(wrapf(target.h - art_hue, -.5, .5), richness, value)

# Recolors notes, rails, the judgment bar, track and sky to the cover's colors.
func apply_palette(palette: Dictionary) -> void:
	# Cached hit materials belong to the previous palette.
	clear_hit_effects()
	colors = palette.notes.duplicate()
	if colors.size()==3: colors.append(colors[1])
	cover_palette_active = palette.from_cover
	palette_shades = int(palette.get("hues", 3)) == 1
	stage_color = palette.stage
	update_synk_tones()
	materials.clear(); note_meshes.clear()
	for color in colors:
		materials.append(material(color))
		note_meshes.append(make_note_mesh(color))
	refresh_highway_look()
	finger_beam_material.set_shader_parameter("tint",element_color("beams",colors[0]))
	ssrg_finger_beam_material.set_shader_parameter("tint",element_color("beams",Color(0,.7843137383,1)))
	for beam in active_beams:
		var mat: ShaderMaterial = beam.get_child(0).material_override
		mat.set_shader_parameter("tint",element_color("beams",colors[1])); mat.set_shader_parameter("recolor",true)
	# Notes already on screen were built with the old colors.
	clear_notes()

func update_cover_backdrop() -> void:
	var viewport_size = get_viewport().get_visible_rect().size
	if viewport_size.y <= 0: return
	var aspect = viewport_size.x/viewport_size.y
	var height = camera.size*1.04 if camera.projection==Camera3D.PROJECTION_ORTHOGONAL else 2.0*COVER_DISTANCE*tan(deg_to_rad(camera.fov*.5))*1.04
	(cover_backdrop.mesh as QuadMesh).size = Vector2(height*aspect,height)
	cover_material.set_shader_parameter("screen_aspect",aspect)
	# Track the projected rail silhouette without moving the camera or highway geometry.
	for side in [-1,1]:
		var far_world=Vector3(side*FRAME_HALF_WIDTH,0,-50)
		var near_world=Vector3(side*FRAME_HALF_WIDTH,0,0)
		if game.uses_skd_stage():
			far_world=Vector3(side*27.0*SSRG_UNIT,0,-492.0*SSRG_UNIT)
			near_world=Vector3(side*607.5*SSRG_UNIT,0,86.0*SSRG_UNIT)
		elif uses_projected_highway():
			far_world=Vector3(side*FRAME_HALF_WIDTH*ssrg_approach(-50),0,ssrg_warped_z(-50))
		var far_point=camera.unproject_position(far_world)/viewport_size
		var near_point=camera.unproject_position(near_world)/viewport_size
		var slope=(near_point.x-far_point.x)/maxf(.001,near_point.y-far_point.y)
		var top_x=far_point.x-far_point.y*slope
		cover_material.set_shader_parameter("glow_left_rail" if side==-1 else "glow_right_rail",Vector2(top_x,top_x+slope))
	# A soft brightness kick on every beat while the song plays.
	var beat = 0.0
	if game.mode=="play" and game.audio.playing:
		var beats = maxf(0.0,game.song_time)*float(game.chart_bpm())/60.0
		beat = exp(-(beats-floorf(beats))*5.0)
		cover_material.set_shader_parameter("glow_beat",.5+.5*cos(beats*TAU))
	elif game.mode!="paused": cover_material.set_shader_parameter("glow_beat",0.0)
	beat = clampf(maxf(beat * .6, loudness) + flare * .8, 0.0, 1.5)
	cover_material.set_shader_parameter("beat",beat)
	if flare > 0.0: cover_material.set_shader_parameter("glow_beat", 1.0)
	cover_material.set_shader_parameter("brightness",game.features.effect("Background brightness"))

func make_note_mesh(color: Color) -> ArrayMesh:
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outline = [Vector2(-.34,-.25),Vector2(.34,-.25),Vector2(.43,-.16),Vector2(.43,.16),Vector2(.34,.25),Vector2(-.34,.25),Vector2(-.43,.16),Vector2(-.43,-.16)]
	var levels = [.035,.11,.23,.27]
	var scales = [.84,1.0,1.0,.88]
	var shades = [color.darkened(.65),color.darkened(.2),color,Color("fff1ff")]
	for level in 3:
		for i in 8:
			var j = (i+1)%8
			var a: Vector2 = outline[i]*scales[level]; var b: Vector2 = outline[j]*scales[level]
			var c: Vector2 = outline[j]*scales[level+1]; var d: Vector2 = outline[i]*scales[level+1]
			var vertices = [Vector3(a.x,levels[level],a.y),Vector3(b.x,levels[level],b.y),Vector3(c.x,levels[level+1],c.y),Vector3(d.x,levels[level+1],d.y)]
			for index in [0,1,2,0,2,3]:
				st.set_color(shades[level] if index < 2 else shades[level+1]); st.add_vertex(vertices[index])
	for i in 8:
		var a: Vector2 = outline[i]*.88; var b: Vector2 = outline[(i+1)%8]*.88
		st.set_color(color.lightened(.35)); st.add_vertex(Vector3(0,.27,0))
		st.set_color(color); st.add_vertex(Vector3(a.x,.27,a.y)); st.add_vertex(Vector3(b.x,.27,b.y))
	st.generate_normals()
	var mat = material(Color.WHITE); mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = false
	st.set_material(mat)
	return st.commit()

func track_material(color: Color, opacity: float) -> ShaderMaterial:
	# See-through highway that also dissolves into the background at its far end.
	var result = ShaderMaterial.new(); result.shader = preload("res://scripts/track_surface.gdshader")
	result.set_shader_parameter("color",color); result.set_shader_parameter("opacity",opacity)
	return result

func build_track() -> void:
	# The highway is see-through so the cover art behind the stage glows through the lanes.
	# Low render priority draws it before the notes and effects, which stay crisp on top.
	var base_material = track_material(TRACK_COLOR,.30); base_material.render_priority = -10
	track_materials.append(base_material)
	track_nodes.append(box(self,Vector3(0,-.15,-28),Vector3(FRAME_HALF_WIDTH*2.0+.15,.25,64),base_material))
	var surface = PlaneMesh.new(); surface.size = Vector2(FRAME_HALF_WIDTH*2.0,60)
	var surface_material = track_material(TRACK_COLOR,.55); surface_material.render_priority = -9
	track_materials.append(surface_material)
	var rail = mesh_node(surface,self,surface_material); rail.position = Vector3(0,.008,-30)
	track_nodes.append(rail)
	# A translucent, darkened echo of the judgment color sits beneath the rails.
	highway_shadow_material=ShaderMaterial.new()
	highway_shadow_material.shader=preload("res://scripts/highway_shadow.gdshader")
	highway_shadow_material.render_priority=-8
	var shadow_plane=PlaneMesh.new(); shadow_plane.size=Vector2(FRAME_HALF_WIDTH*2.0,TRACK_LENGTH)
	highway_shadow=mesh_node(shadow_plane,self,highway_shadow_material)
	highway_shadow.name="HighwayColorShadow"; highway_shadow.position=Vector3(0,.014,-TRACK_LENGTH*.5)
	# Recording-only guides make lane targets readable without adding lines to gameplay.
	recorder_guides = Node3D.new(); recorder_guides.name = "RecorderGuides"; add_child(recorder_guides)
	guide_material = ShaderMaterial.new();guide_material.shader=preload("res://scripts/synk_canvas_color.gdshader")
	guide_material.set_shader_parameter("color",Color("777bd561"))
	for boundary in range(1,SynkChart.LANES):
		var guide_mesh = PlaneMesh.new(); guide_mesh.size = Vector2(.035,60+JUDGMENT_DEPTH*.5)
		var guide = mesh_node(guide_mesh,recorder_guides,guide_material)
		guide.position = Vector3((boundary-.5-CENTER_LANE)*RECORD_LANE_WIDTH,.055,(-60+JUDGMENT_DEPTH*.5)*.5)
		guide.set_meta("boundary",boundary)
	var marker_material = ShaderMaterial.new();marker_material.shader=preload("res://scripts/synk_canvas_color.gdshader")
	marker_material.set_shader_parameter("color",Color("8be8ffb8"))
	lane_markers = Node3D.new(); lane_markers.name = "LaneMarkers"; recorder_guides.add_child(lane_markers)
	for lane in SynkChart.LANES:
		var marker_mesh = PlaneMesh.new(); marker_mesh.size = Vector2(.22,.62)
		var marker = mesh_node(marker_mesh,lane_markers,marker_material)
		marker.position = Vector3(lane_x(lane),.052,-.03)
		marker.set_meta("lane",lane)
	# Recorder pad: SSRG's thirteen channels drawn as slots that light under a finger.
	var channel_mesh = PlaneMesh.new(); channel_mesh.size = Vector2(PAD_HALF_WIDTH*2.0,JUDGMENT_DEPTH)
	recorder_channel_material = ShaderMaterial.new(); recorder_channel_material.shader = preload("res://scripts/recorder_channels.gdshader")
	recorder_channel_material.set_shader_parameter("span",SynkChart.LANES*RECORD_LANE_WIDTH/(PAD_HALF_WIDTH*2.0))
	recorder_channel_material.render_priority = 1
	recorder_channels = mesh_node(channel_mesh,self,recorder_channel_material)
	recorder_channels.name = "RecorderChannels"; recorder_channels.position = Vector3(0,.05,0); recorder_channels.visible = false
	recorder_guides.visible = false
	# Gold look: raised glossy rails, each casting a soft shadow onto the lanes beside it.
	for side in [-1,1]:
		var tube = CylinderMesh.new(); tube.top_radius = RAIL_WIDTH*.5; tube.bottom_radius = RAIL_WIDTH*.5
		tube.height = 64; tube.radial_segments = 24; tube.rings = 1; tube.cap_top = false; tube.cap_bottom = false
		var edge_material = ShaderMaterial.new(); edge_material.shader = preload("res://scripts/rail_tube.gdshader")
		edge_material.set_shader_parameter("tint",colors[1] if side==1 else colors[0])
		edge_material.set_shader_parameter("tint_amount",.12 if cover_palette_active else 0.0)
		rail_edge_materials.append(edge_material)
		var edge = mesh_node(tube,self,edge_material)
		edge.position = Vector3(side*(FRAME_HALF_WIDTH+RAIL_WIDTH*.5),RAIL_WIDTH*.32,-28); edge.rotation_degrees.x = 90
		gold_nodes.append(edge)
		var shadow_mesh = PlaneMesh.new(); shadow_mesh.size = Vector2(.9,60)
		var shadow_material = ShaderMaterial.new(); shadow_material.shader = preload("res://scripts/rail_shadow.gdshader")
		shadow_material.set_shader_parameter("flip",side==1); shadow_material.render_priority = -8
		var shadow = mesh_node(shadow_mesh,self,shadow_material)
		shadow.position = Vector3(side*(FRAME_HALF_WIDTH-.45),.02,-30)
		gold_nodes.append(shadow)
	# Neon look: flat glowing rail strips with light running along them.
	for side in [-1,1]:
		var strip = PlaneMesh.new(); strip.size = Vector2(.28,64)
		var strip_material = ShaderMaterial.new(); strip_material.shader = preload("res://scripts/rail_edge.gdshader")
		animated_materials.append(weakref(strip_material))
		neon_rail_materials.append(strip_material)
		var neon_edge = mesh_node(strip,self,strip_material)
		neon_edge.position = Vector3(side*(FRAME_HALF_WIDTH-.03),.035,-28)
		neon_nodes.append(neon_edge)
	# A bit deeper than the visible note face so the hit line reads clearly.
	var judgment_mesh = QuadMesh.new(); judgment_mesh.size = Vector2(PAD_HALF_WIDTH*2.0,JUDGMENT_DEPTH)
	judgment_material = ShaderMaterial.new(); judgment_material.shader = preload("res://scripts/judgment_bar.gdshader")
	# Fixed canvas layers: road, band, ribbons, note faces, then hit effects.
	# Transparent distance sorting must not put the band over approaching notes.
	judgment_material.render_priority=-6 if uses_projected_highway() else 0
	animated_materials.append(weakref(judgment_material))
	var judgment_bar = mesh_node(judgment_mesh,self,judgment_material)
	judgment_bar.name = "JudgmentPads"
	judgment_bar.position = Vector3(0,.035,0); judgment_bar.rotation_degrees.x = -90
	for edge in [-1,1]:
		var edge_mesh = QuadMesh.new(); edge_mesh.size = Vector2(PAD_HALF_WIDTH*2.0,.025)
		var border_material=ShaderMaterial.new();border_material.shader=preload("res://scripts/synk_canvas_color.gdshader")
		border_material.render_priority=-5 if uses_projected_highway() else 0
		border_material.set_shader_parameter("color",Color(Color("fff1cf"),.85))
		var border = mesh_node(edge_mesh,judgment_bar,border_material)
		border.position = Vector3(0,edge*JUDGMENT_DEPTH*.5,.005)
		judgment_borders.append(border.material_override)
	refresh_highway_look()

# A player's custom color, or null to follow the style and song palette.
func custom_color(key: String) -> Variant:
	if game!=null and game.uses_recorder_colors(): return null
	# The SBTS skin is drawn as SBTS draws it: no colour theme or picked rail / bar colour.
	if game!=null and game.own_art_skin(): return null
	var role="rail" if key=="rail_color" else "band"
	if game!=null and game.highway_colors=="theme" and game.gameplay_colors.has(role): return element_color(role,Color.WHITE)
	var value = str(game.get(key)) if game != null and game.get(key) != null else ""
	return Color.from_string(value,Color.BLACK) if value != "" else null

func element_color(key: String,fallback: Color) -> Color:
	if game!=null and game.own_art_skin(): return fallback
	# A hit colour picked on the Hit effects page wins over theme and adaptive colours.
	if key in ["hits","sparks"] and game!=null and str(game.get("hit_color"))!="" and not game.uses_recorder_colors():
		return Color.from_string(str(game.hit_color),fallback)
	return SynkGameplayColors.resolve(game,key,fallback) if game!=null else fallback

const SYNK_MODE_HOLD = Color("ff7a2e")
func trail_color(palette: int) -> Color:
	if game.old_ssrg_ui() and palette in [1,3]: return Color("edb65c")
	if game.synk_art() and palette in [1,3]: return synk_toned("hold",SYNK_MODE_HOLD)
	if source_long_visuals() and palette in [1,3]: return Color("f9d568")
	if palette in [1,3] and game.uses_recorder_colors(): return Color("f9d568")
	return element_color("slide_trail" if palette==3 else "hold_trail",colors[palette])

func rail_glow_colors() -> Array:
	var custom=custom_color("rail_color")
	var gold=game.uses_recorder_colors() or game.highway_style=="gold"
	var left: Color=custom if custom!=null else (JUDGMENT_GOLD if gold and not cover_palette_active else colors[0])
	var right: Color=custom if custom!=null else (JUDGMENT_GOLD if gold and not cover_palette_active else colors[1])
	# SYNK mode's rails glow in its own coral and amber, not the song cover's colours.
	if game.synk_stage() and custom==null: left=synk_toned("road",SYNK_MODE_RAIL_GLOW[0]); right=synk_toned("road",SYNK_MODE_RAIL_GLOW[1])
	return [element_color("glow",left),element_color("glow",right)]
const SYNK_MODE_RAIL_GLOW = [Color("ff6b3d"), Color("ffc36b")]

# Applies the chosen highway style, custom rail/band colors and highway darkness.
func refresh_highway_look() -> void:
	if judgment_material == null or track_materials.size() < 2: return
	var concept=game.highway_style in preload("res://scripts/concept_highway.gd").STYLES and not game.uses_recorder_colors() and not game.uses_ssrg_gameplay()
	var prism = game != null and game.uses_skd_stage()
	var gold = game == null or (game.highway_style=="gold" and not game.uses_skd_stage())
	var darkness = clampf(float(game.get("highway_opacity")),.3,1.6) if game != null and game.get("highway_opacity") != null else 1.0
	judgment_material.render_priority=-6 if uses_projected_highway() else 0
	if game.uses_recorder_colors(): darkness=1.0
	for node in gold_nodes: node.visible = gold
	for node in neon_nodes: node.visible = not gold and not prism and not concept
	get_node("JudgmentPads").position.z=0.0
	get_node("JudgmentPads").scale=Vector3.ONE
	get_node("JudgmentPads").visible=not prism
	if ssrg_theme: ssrg_theme.refresh()
	var rail = custom_color("rail_color")
	var band = custom_color("band_color")
	# Tap color on the left rail, sustained on the right, unless the player picked one color.
	for i in 2:
		var tint: Color = rail if rail != null else (colors[1] if i==1 else colors[0])
		rail_edge_materials[i].set_shader_parameter("tint",tint)
		rail_edge_materials[i].set_shader_parameter("tint_amount",1.0 if rail != null else 0.0)
		neon_rail_materials[i].set_shader_parameter("tint",tint)
	if gold:
		judgment_material.shader = preload("res://scripts/judgment_bar.gdshader")
		# Adaptive colors pull the band toward the artwork's main color; the theme keeps it golden.
		var base: Color = Color("1b1c20") if game.uses_recorder_colors() else (Color8(255,220,65,149) if game.uses_ssrg_gameplay() else (band if band != null else JUDGMENT_GOLD))
		judgment_material.set_shader_parameter("base_color",base)
		judgment_material.set_shader_parameter("sweep_color",Color("2c2d33") if game.uses_recorder_colors() else base.lerp(Color.WHITE,.6))
		track_materials[0].set_shader_parameter("color",stage_color.darkened(.88) if cover_palette_active else TRACK_COLOR)
		track_materials[1].set_shader_parameter("color",stage_color.darkened(.85) if cover_palette_active else TRACK_COLOR)
		track_materials[0].set_shader_parameter("opacity",minf(.95,.30*darkness))
		track_materials[1].set_shader_parameter("opacity",minf(.95,.55*darkness))
		for m in track_materials: m.set_shader_parameter("near_fraction",.72)
	else:
		judgment_material.shader = preload("res://scripts/judgment_neon.gdshader")
		judgment_material.set_shader_parameter("base_color",band if band != null else (colors[1].lerp(Color.WHITE,.15) if cover_palette_active else Color(.60,.36,1.0)))
		judgment_material.set_shader_parameter("sweep_color",band.lerp(Color.WHITE,.45) if band != null else (colors[0].lerp(Color.WHITE,.45) if cover_palette_active else Color(.68,.91,1.0)))
		track_materials[0].set_shader_parameter("color",stage_color.darkened(.45) if cover_palette_active else Color("080b25"))
		track_materials[1].set_shader_parameter("color",stage_color if cover_palette_active else Color("0b1030"))
		track_materials[0].set_shader_parameter("opacity",minf(.95,.36*darkness))
		track_materials[1].set_shader_parameter("opacity",minf(.95,.42*darkness))
		for m in track_materials: m.set_shader_parameter("near_fraction",1.0)
	for m in judgment_borders:
		m.render_priority=-5 if uses_projected_highway() else 0
		m.set_shader_parameter("color",Color(Color("f4f1ea"),.18) if game.uses_recorder_colors() else Color(Color("fff1cf") if gold else Color("ead6ff"),.85 if gold else 1.0))
	var judgment_color: Color=judgment_material.get_shader_parameter("base_color")
	highway_shadow_material.set_shader_parameter("tint",judgment_color.darkened(.65))
	highway_shadow_material.set_shader_parameter("opacity",.2)
	for m in track_materials:
		m.set_shader_parameter("color",element_color("track",m.get_shader_parameter("color")))
	# The source rail sprites already contain the translucent black road. Old
	# rectangular 3D floor passes otherwise tint the whole orthographic canvas blue.
	var original_stage=game.uses_skd_stage()
	for node in track_nodes: node.visible=not original_stage and not concept
	if original_stage:
		for m in track_materials: m.set_shader_parameter("opacity",0.0)
	if highway_shadow: highway_shadow.visible=not original_stage and not concept
	if cover_material:
		var glow=rail_glow_colors()
		cover_material.set_shader_parameter("rail_glow_left",glow[0])
		cover_material.set_shader_parameter("rail_glow_right",glow[1])
		# The soft glow that spread outside the rails is removed.
		cover_material.set_shader_parameter("rail_glow_opacity",0.0)

	if concept_theme:concept_theme.refresh()

func build_effects() -> void:
	finger_beam_material = ShaderMaterial.new(); finger_beam_material.shader = preload("res://scripts/finger_beam.gdshader")
	# Drawn over the judgment bar so the lit lane reads all the way down to the bar's near edge.
	finger_beam_material.render_priority = 2
	finger_beam_material.set_shader_parameter("rail_half_width",FRAME_HALF_WIDTH)
	finger_beam_material.set_shader_parameter("ssrg_beam_reach",SSRG_BEAM_REACH)
	finger_beam_material.set_shader_parameter("ssrg_beam_art",preload("res://assets/ssrg/imported/beam_original.png"))
	# Original atlas material uses SrcAlpha/OneMinusSrcAlpha, not additive glow.
	ssrg_finger_beam_material=ShaderMaterial.new()
	ssrg_finger_beam_material.shader=preload("res://scripts/ssrg_beam.gdshader")
	ssrg_finger_beam_material.render_priority=-6
	ssrg_finger_beam_material.set_shader_parameter("ssrg_beam_reach",SSRG_BEAM_REACH)
	ssrg_finger_beam_material.set_shader_parameter("ssrg_beam_art",preload("res://assets/ssrg/imported/beam_original.png"))
	ssrg_finger_beam_material.set_shader_parameter("tint",element_color("beams",Color(0,.7843137383,1)))
	var beam_mesh = PlaneMesh.new(); beam_mesh.size = Vector2(NOTE_WIDTH,58+JUDGMENT_DEPTH*.5)
	for i in 13:
		var finger_beam = mesh_node(beam_mesh,self,finger_beam_material)
		finger_beam.position = Vector3(0,.045,(-58+JUDGMENT_DEPTH*.5)*.5); finger_beam.visible = false
		finger_beams.append(finger_beam)
	for lane in SynkChart.LANES:
		var beam = Node3D.new(); add_child(beam); beam.position = Vector3(lane_x(lane),.08,0)
		own_material(artwork(beam,"Hit_Effect_Pink",1,Vector3(0,1.35*FIT,0),Vector2(4.4,3.3)*FIT,Vector4(0,0,1,1),.75))  # each lane glow pulses on its own
		beam.visible = false; active_beams.append(beam)

# --- Shared note materials ------------------------------------------------------------
# Every note of the same look uses one material, so a dense chart draws with a handful of
# materials instead of hundreds. A note that needs its own state (a held trail being eaten,
# a missed note turning grey, a recorder ghost) gets a private copy at that moment.
var shared_materials: Dictionary = {}
var ssrg_note_materials: Array = []
func shared(key: String, build: Callable) -> Material:
	if shared_materials.has(key): return shared_materials[key]
	var mat: Material = build.call()
	mat.set_meta("shared", true)
	if mat.has_meta("ssrg_palette"): ssrg_note_materials.append(weakref(mat))
	shared_materials[key] = mat
	return mat
func clear_shared_materials() -> void:
	shared_materials.clear()
	ssrg_note_materials.clear()
	ssrg_animation_frame=-1
# Gives this mesh its own copy of a shared material before it is changed.
func own_material(mesh: GeometryInstance3D) -> Material:
	var mat: Material = mesh.material_override
	if mat == null and mesh is MeshInstance3D and mesh.mesh: mat = mesh.mesh.surface_get_material(0)
	if mat == null or not mat.has_meta("shared"): return mat
	var copy: Material = mat.duplicate()
	copy.remove_meta("shared")
	mesh.material_override = copy
	if copy is ShaderMaterial: animated_materials.append(weakref(copy))
	if copy.has_meta("ssrg_palette"): ssrg_note_materials.append(weakref(copy))
	return copy

func asset_material(name: String, palette: int, region = Vector4(0,0,1,1), opacity = 1.0) -> ShaderMaterial:
	return shared("asset|%s|%d|%s|%s|%s|%s|%s" % [name, palette, region, opacity, colors[palette], game.uses_recorder_colors(), long_head_tint(palette)], func(): return build_asset_material(name, palette, region, opacity))
# Hold and slide heads take their ribbon's colour (SSRG gold where the ribbon is gold).
func long_head_tint(palette: int) -> Color:
	return trail_color(palette) if palette in [1,3] else colors[palette]
func build_asset_material(name: String, palette: int, region = Vector4(0,0,1,1), opacity = 1.0) -> ShaderMaterial:
	var mat = ShaderMaterial.new(); mat.shader = load("res://scripts/neon_asset.gdshader")
	if name.begins_with("Tap_") and game.uses_recorder_colors():
		mat.shader=preload("res://scripts/recorder_note.gdshader")
		mat.render_priority=2
	if uses_projected_highway() and not game.uses_ssrg_gameplay() and name.begins_with("Tap_"):
		mat.shader=preload("res://scripts/synk_canvas_art.gdshader");mat.render_priority=3
	mat.set_shader_parameter("artwork",load("res://assets/neon/"+name+".png"))
	mat.set_shader_parameter("region",region); mat.set_shader_parameter("opacity",opacity)
	if name.begins_with("Hit_"):mat.set_shader_parameter("project_geometry",false);mat.set_shader_parameter("note_brightness_applies",false)
	# Blue tap artwork keeps its gradient; sustained and flick art takes its type color.
	mat.set_shader_parameter("recolor",palette!=0 or cover_palette_active or game.highway_style in preload("res://scripts/concept_highway.gd").STYLES or (game.highway_colors=="theme" and game.gameplay_colors.has("tap"))); mat.set_shader_parameter("tint",long_head_tint(palette))
	mat.set_shader_parameter("motion",.7 if name.begins_with("Hold_") else (.35 if name.begins_with("Flick_") else .12))
	if name.begins_with("Tap_") or name.begins_with("Hold_") or name.begins_with("Flick_") or name.begins_with("Slide_"):
		mat.set_shader_parameter("glow_pulse",.18)
	animated_materials.append(weakref(mat))
	return mat

func touch_hit_position(lane: float,pointer_id: int) -> Vector3:
	var x=lane_world_x(lane)
	if game.pointers.has(pointer_id) and game.pointers[pointer_id].has("world"):
		x=game.pointers[pointer_id].world.x
	# Follow horizontal touch movement, but never let the burst drift up/down the track.
	return Vector3(clampf(x,-HIGHWAY_HALF_WIDTH,HIGHWAY_HALF_WIDTH),.035,0)

# Every hit flash is drawn by the SKD hit pipeline, in the hit style chosen on the Hit
# effects page (SKD art or Lumen).
func uses_ssrg_hits() -> bool:
	return ssrg_theme != null

func spawn_hit(lane: float, kind: String, direction: int = 0, sustain_entry: Dictionary = {},pointer_id: int=-999) -> void:
	if ssrg_theme: ssrg_theme.spawn(lane, kind, sustain_entry, pointer_id, direction)

# Shader warm-up. The Compatibility renderer compiles a shader the first time a material is
# drawn, which on phones stalls a frame or more; doing it mid-song reads as random stutter.
# While the loading card covers the stage, draw one of every note look, trail, ring and hit
# effect far down the highway for a few frames so every shader is ready before play starts.
var prewarmed: Dictionary = {}
# --- First-draw warm-up ---------------------------------------------------------------
# The graphics driver prepares a shader the first time something using it is drawn. Drawing
# the whole stage for the first time in one frame froze the screen when Play was pressed
# (seconds on a cold start), and pieces that only appear later (lane guides, background
# particles, touch beams) stalled the song when they first showed. So while the loading
# card covers the stage, the camera draws nothing but one small stand-in per shader, a
# frame apiece; the stage itself appears once everything it will draw is ready.
# The recorder and the Settings previews have no card: there the stage is held back the
# same way, but only for the frames a look seen for the first time actually needs.
const WARM_LAYER = 1 << 19
var warming = false
var warm_queue: Array = []
var warm_total = 0
var warm_seen: Dictionary = {}   # shaders already drawn since launch
var warm_stand_in: Node3D
var warm_wait = 0
var warm_cull_mask = 0
var warm_covered = true
var warm_look = ""

func begin_warmup(covered: bool = true) -> void:
	if warming:
		# A loading card arrived mid warm-up: look again once its notes and samples exist.
		if covered and not warm_covered: warm_covered = true; warm_wait = 2
		return
	warm_queue.clear(); warm_total = 0; warm_covered = covered
	if covered:
		# Nodes added this frame, some of them deferred, exist by the time the scan runs.
		warm_wait = 2
	else:
		# Nothing hides the stage, so it is only held back when there is something to prepare.
		warm_wait = 0
		var samples = build_warm_samples()
		warm_scan()
		for key in samples:
			notes[key].node.queue_free(); notes.erase(key)
		if warm_queue.is_empty(): return
	warming = true
	warm_cull_mask = camera.cull_mask
	camera.cull_mask = WARM_LAYER

# Whether the stage is being drawn at all: during play and recording, and behind a Settings
# preview. Menus switch it off.
func stage_drawn() -> bool:
	return game.highway_preview or game.mode not in ["menu", "guide", "library", "editor"]

# The first time the stage is drawn in a look (the recorder, a Settings preview, another
# highway or hit style), prepare that look's shaders before showing it.
func watch_stage_look() -> void:
	var look = ""
	if stage_drawn():
		var mode: String = game.paused_mode if game.mode == "paused" else game.mode
		if game.highway_preview and mode not in ["play", "record"]: mode = "preview%d" % game.highway_preview_users.size()
		look = "%s %s %s %s %s %s" % [mode, game.highway_style, game.uses_skd_stage(), game.note_shape, game.get("trail_style"), game.hit_style]
	if look == warm_look: return
	warm_look = look
	# Only while frames are really running (a held stage needs them to be released). Play is
	# left to its loading card; without one it shows the stage at once, as before.
	if look != "" and is_processing() and not look.begins_with("play "): begin_warmup(false)

# Things a look builds only when they are first needed: one of each, built out of sight, so
# the scan knows their shaders. Returns the keys of sample notes for the caller to remove.
func build_warm_samples() -> Array:
	# A pooled hit flash in the style in use.
	ssrg_theme.prefill(1)
	var keys: Array = []
	if not game.uses_recorder_colors(): return keys
	# The recorder builds notes as they are captured or scroll in: one of each kind, as a
	# captured note and as a ghost of the existing chart.
	for kind in ["tap", "hold", "slide", "flick"]:
		for recording in [true, false]:
			var note = SynkChart.note(0, 6, kind)
			if kind in ["hold", "slide"]: note.duration = .5
			if kind == "slide":
				note.end_lane = 8; note.path = [{"offset": 0.0, "lane": 6.0}, {"offset": .5, "lane": 8.0}]
			if kind == "flick": note.direction = 0
			var key = "warm sample %d" % keys.size()
			build_note_node(key, note, recording)
			if not notes.has(key): continue
			if not recording: style_record_ghost(notes[key].node)
			notes[key].node.visible = false
			keys.append(key)
	return keys

func end_warmup() -> void:
	if not warming: return
	warming = false; warm_queue.clear()
	if is_instance_valid(warm_stand_in): warm_stand_in.queue_free()
	warm_stand_in = null
	camera.cull_mask = warm_cull_mask

func warmup_progress() -> float:
	if not warming: return 1.0
	return float(warm_total - warm_queue.size()) / float(warm_total + 1)

func step_warmup() -> void:
	if not warming: return
	if is_instance_valid(warm_stand_in): warm_stand_in.queue_free()
	warm_stand_in = null
	# Only while the stage it prepares is wanted: leaving it, or skipping the loading card that
	# covered it, ends the hold.
	var wanted = stage_drawn()
	if warm_covered: wanted = game.mode in ["play", "paused"] and game.stage_intro != null and game.stage_intro.visible
	if not wanted: end_warmup(); return
	if warm_wait > 0:
		warm_wait -= 1
		if warm_wait == 0: warm_scan()
		return
	if warm_queue.is_empty():
		# Notes are still being built; their shaders are picked up once they all exist.
		if prebuilding: return
		warm_scan()
		if warm_queue.is_empty(): end_warmup(); return
	var item: Dictionary = warm_queue.pop_front()
	warm_stand_in = make_warm_stand_in(item)
	# A Stage FX copy drawn now can be used in play from here on (stage_fx_shader).
	if stage_fx_keys.has(item.material): stage_fx_ready[stage_fx_keys[item.material]] = true

func warm_scan() -> void:
	var found: Array = []
	# Everything on screen now.
	var stack: Array = get_children()
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == warm_stand_in or (node is Node3D and not node.visible): continue
		if node is GeometryInstance3D: found.append(node)
		stack.append_array(node.get_children())
	# The chart's notes, built hidden ahead of time.
	for entry in notes.values():
		if is_instance_valid(entry.node): found.append_array(entry.node.find_children("*", "GeometryInstance3D", true, false))
	# Pieces that only show later in the song.
	for piece in warm_late_pieces():
		if piece is Material: warm_add(piece, false, 0, false, false)
		elif is_instance_valid(piece): found.append(piece)
	for node in found: warm_collect(node)

# Hidden when a song starts, shown during it. Without this their shaders would be prepared
# mid-song, at the moment they first appear.
func warm_late_pieces() -> Array:
	var pieces: Array = []
	if ssrg_theme and ssrg_theme.visible:
		pieces.append(ssrg_finger_beam_material)
	if ssrg_theme:
		# The hit layer lives outside the stage, including on Gold and Neon.
		pieces.append_array(ssrg_theme.late_pieces())
	pieces.append_array(stage_fx_warm_pieces())
	# Touch beams and slide beams, hidden until a finger lands.
	pieces.append(finger_beam_material)
	for beam in finger_beams.slice(0, 1) + active_beams.slice(0, 1):
		if not is_instance_valid(beam): continue
		if beam is GeometryInstance3D: pieces.append(beam)
		pieces.append_array(beam.find_children("*", "GeometryInstance3D", true, false))
	return pieces

func warm_collect(node: GeometryInstance3D) -> void:
	var instanced = false; var format = 0; var colors = false; var custom = false
	var used: Array = []
	if node is MultiMeshInstance3D:
		if node.multimesh == null: return
		instanced = true; format = node.multimesh.transform_format
		colors = node.multimesh.use_colors; custom = node.multimesh.use_custom_data
		if node.material_override == null and node.multimesh.mesh:
			for i in node.multimesh.mesh.get_surface_count(): used.append(node.multimesh.mesh.surface_get_material(i))
	elif node is CPUParticles3D:
		# Particles draw as one instanced batch carrying colour and custom data.
		instanced = true; format = MultiMesh.TRANSFORM_3D; colors = true; custom = true
		if node.material_override == null and node.mesh:
			for i in node.mesh.get_surface_count(): used.append(node.mesh.surface_get_material(i))
	elif node is MeshInstance3D and node.mesh and node.material_override == null:
		for i in node.mesh.get_surface_count(): used.append(node.get_active_material(i))
	if node.material_override: used.append(node.material_override)
	if node.material_overlay: used.append(node.material_overlay)
	for mat in used: warm_add(mat, instanced, format, colors, custom)

func warm_add(mat: Material, instanced: bool, format: int, colors: bool, custom: bool) -> void:
	if mat == null: return
	# Materials sharing a shader share its prepared program; an instanced batch needs its own.
	var program = warm_program(mat)
	if program == "": return
	var key = "%s:%s" % [program, "%d%d%d" % [format, int(colors), int(custom)] if instanced else "-"]
	if warm_seen.has(key): return
	warm_seen[key] = true
	warm_queue.append({"material": mat, "instanced": instanced, "format": format, "colors": colors, "custom": custom})
	warm_total += 1

# What tells two materials' shaders apart. A written shader is itself; a built-in material
# generates its shader from its switches and which textures it has, not from its colours.
func warm_program(mat: Material) -> String:
	if mat is ShaderMaterial: return str(mat.shader.get_rid().get_id()) if mat.shader else ""
	if not mat is BaseMaterial3D: return ""
	var switches: Array = []
	for property in mat.get_property_list():
		if not (property.usage & PROPERTY_USAGE_STORAGE) or property.name == "render_priority" or str(property.name).begins_with("resource_"): continue
		if property.type in [TYPE_BOOL, TYPE_INT]: switches.append(mat.get(property.name))
		elif property.type == TYPE_OBJECT: switches.append(mat.get(property.name) != null)
	return "built-in%d" % hash(switches)

func make_warm_stand_in(item: Dictionary) -> Node3D:
	var quad = QuadMesh.new(); quad.size = Vector2.ONE * .001
	var node: GeometryInstance3D
	if item.instanced:
		var batch = MultiMesh.new()
		batch.transform_format = item.format; batch.use_colors = item.colors; batch.use_custom_data = item.custom
		batch.mesh = quad; batch.instance_count = 1
		if item.format == MultiMesh.TRANSFORM_2D: batch.set_instance_transform_2d(0, Transform2D.IDENTITY)
		else: batch.set_instance_transform(0, Transform3D.IDENTITY)
		node = MultiMeshInstance3D.new(); node.multimesh = batch
	else:
		node = MeshInstance3D.new(); node.mesh = quad
	node.material_override = item.material
	node.layers = WARM_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 1000.0
	camera.add_child(node); node.position = Vector3(0, 0, -2.0)
	return node

func prewarm() -> void:
	var key = str(game.note_shape) + str(game.get("trail_style")) + str(game.hit_style)
	if prewarmed.has(key): return
	prewarmed[key] = true
	var group = Node3D.new(); group.name = "ShaderPrewarm"; add_child(group); group.position.z = -30.0
	make_cap(group, 1, 0, 0)
	var flick = SynkChart.note(0, 3, "flick"); flick.direction = 0; make_flick(group, flick, 2)
	var hold = SynkChart.note(0, 5, "hold"); hold.duration = .5; make_ribbon(group, hold, 1)
	var slide = SynkChart.note(0, 7, "slide"); slide.duration = .5; slide.end_lane = 9
	slide.path = [{"offset": 0.0, "lane": 7.0}, {"offset": .5, "lane": 9.0}]; make_ribbon(group, slide, 1)
	# Hits are pooled hidden, so their shader would otherwise compile at the first hit of the
	# song (a ~120 ms freeze on a fresh install). Draw one now, behind the loading card.
	ssrg_theme.prefill(); ssrg_theme.spawn(5, "tap", {}, -999)
	for beam in finger_beams.slice(0, 1): beam.visible = true
	for i in 4: await get_tree().process_frame
	if is_instance_valid(group): group.queue_free()
	# Keep the warm-up hit: it goes back into the pool for the song to reuse.
	if ssrg_theme:
		for hit in ssrg_theme.hits: ssrg_theme.release(hit)
		ssrg_theme.hits.clear()

# Fill the hit-flash pool before play, so even a dense opening never builds one mid-song.
func prefill_hits() -> void:
	ssrg_theme.prefill()

# --- Play aids -------------------------------------------------------------------------
# Lane hints, the hit-window preview, combo flares, chord lines,
# Hidden/Sudden modifiers and a loudness-driven stage pulse. Settings live in game.extras.
var window_bands: Array = []
var flare = 0.0
var chords: Array = []
var loudness = 0.0        # the song's bass right now, 0..1
var loudness_mids = 0.0   # the song's melody range right now, 0..1
var spectrum: AudioEffectSpectrumAnalyzerInstance

func play_mode(key: String) -> bool:
	return game != null and game.get("extras") != null and game.extras.play_mode(key)

func extras_setting(key: String, fallback: Variant) -> Variant:
	if game == null or game.get("extras") == null: return fallback
	return game.extras.settings.get(key, fallback)

func build_play_aids() -> void:
	# PERFECT and GREAT bands on the judgment line, shown during the countdown.
	for i in 2:
		var band = mesh_node(PlaneMesh.new(), self, material(Color("7dffcf") if i == 0 else Color("6fc8ff"), .22 if i == 0 else .12))
		band.position = Vector3(0, .05 + i * .002, 0); band.visible = false; window_bands.append(band)
	# Loudness from the master bus, for a stage that pulses with the music rather than a metronome.
	var analyzer = AudioEffectSpectrumAnalyzer.new(); analyzer.buffer_length = .1; analyzer.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_512
	AudioServer.add_bus_effect(0, analyzer)
	spectrum = AudioServer.get_bus_effect_instance(0, AudioServer.get_bus_effect_count(0) - 1)

func refresh_play_aids() -> void:
	pass  # Settings are read every frame; nothing needs rebuilding.

func rail_flare() -> void:
	flare = 1.0

# --- Stage FX ("go wild" notes) --------------------------------------------------------
# A note marked with a "go wild" scene (wild_scenes.gd) sets the stage off when it is hit, for the
# scene's time, in step with the song's beat. Here: the camera, the rail flare and the hit bursts;
# the road and sky draw the rest (synk_horizon_floor.gdshader and synk_stage_aura.gdshader,
# wild_scene).
const WILD_BURST_STEP = .07   # seconds between each pair of fanned bursts, from the middle out
var wild_age = -1.0
var wild_scene = "prism"
var wild_time = 3.2
# How long it lasts follows the note: a tap or flick is a quick hit (full for WILD_TAP_HOLD, then
# easing out over WILD_TAP_FADE); a hold or slide keeps it going while it is held and eases out over
# WILD_SUSTAIN_FADE once it ends (or is let go early).
const WILD_TAP_HOLD = .7
const WILD_TAP_FADE = .5
const WILD_SUSTAIN_FADE = .6
var wild_entry: Dictionary = {}   # the hold or slide keeping it going
var wild_fade_from = -1.0         # when its ease-out began (seconds into it), or -1 while it is full
var wild_fade = .5
var wild_bursts: Array = []
# Ripple: the lane its rings spread from (the hit note's).
var wild_lane = 6.0
func wild_lanes() -> Array:
	var lanes = game.ssrg_lane_count if game.uses_ssrg_gameplay() else SynkChart.LANES
	return [lanes, int(lanes / 2)]
func go_wild(scene: String = "prism", lane: float = -1.0, entry: Dictionary = {}) -> void:
	if scene not in SynkWildScenes.ORDER: scene = "prism"
	wild_scene = scene
	wild_age = 0.0; wild_bursts.clear()
	var note: Dictionary = entry.get("note", {})
	if str(note.get("kind", "")) in ["hold", "slide"] and float(note.get("duration", 0.0)) > .04:
		# As long as the note: open-ended until the hold ends (update_wild), its length plus a margin at most.
		wild_entry = entry; wild_fade_from = -1.0; wild_fade = WILD_SUSTAIN_FADE
		wild_time = float(note.duration) + 1.0 + WILD_SUSTAIN_FADE
	else:
		wild_entry = {}; wild_fade = WILD_TAP_FADE; wild_fade_from = WILD_TAP_HOLD
		wild_time = WILD_TAP_HOLD + WILD_TAP_FADE
	var count: int = wild_lanes()[0]; var middle: int = wild_lanes()[1]
	wild_lane = lane if lane >= 0.0 else float(middle)
	match scene:
		"glow", "dust", "spotlights", "shimmer", "heartbeat", "lanechase", "comets", "bloom", "equalizer", "neongrid", "lasers", "hyperspace":
			rail_flare()
		"aurora", "starfall", "fireflies", "sunrise", "rain", "haze", "breeze", "candle", "moonlight", "sparkle",\
				"tide", "halo", "petals", "bubbles", "afterglow", "echo":
			pass
		"pulse":
			rail_flare()
			for burst in [middle, middle - 4, middle + 4]:
				if burst >= 0 and burst < count: wild_bursts.append({"at": 0.0 if burst == middle else .08, "lane": float(burst)})
		"prism":
			rail_flare(); shake_on_miss()
			for step in range(0, middle + 1, 2):
				for burst in ([middle] if step == 0 else [middle - step, middle + step]):
					if burst >= 0 and burst < count: wild_bursts.append({"at": step / 2 * WILD_BURST_STEP, "lane": float(burst)})
		"ripple":
			wild_bursts.append({"at": 0.0, "lane": wild_lane})
		# Note focus: everything starts from the hit note (wild_note_screen).
		"blossom", "vortex", "ring", "glitter", "petalburst", "fizz", "mandala", "hearts", "portal", "throb", "flame", "crystal":
			pass
		"starburst", "fountain", "pillar", "flare", "laserfan", "spotlight", "confetti", "radar", "orbit", "rocket", "soundwave", "rainbow":
			rail_flare()
		"shockwave", "lightning", "shatter":
			rail_flare(); shake_on_miss()
			wild_bursts.append({"at": 0.0, "lane": wild_lane})
			for side in [-1, 1]:
				if wild_lane + side * 2 >= 0.0 and wild_lane + side * 2 < count: wild_bursts.append({"at": .09, "lane": wild_lane + side * 2})
		"firework":
			# The shell bursts overhead a moment after the hit (synk_horizon_floor.gdshader wild_firework).
			rail_flare()
			wild_bursts.append({"at": 0.0, "lane": wild_lane})
		# Highway: the road itself moves (wild_bend, wild_spread) or is repainted (the road shader).
		"sway", "swell", "lanesurge":
			rail_flare()
		"twang", "dancefloor":
			rail_flare()
			wild_bursts.append({"at": 0.0, "lane": wild_lane})
	wild_bursts.sort_custom(func(a, b): return float(a.at) < float(b.at))
# --- Stage FX shaders in play ---
# While a song plays, the stage and the Horizon road draw with a copy of their shader holding just the
# scene playing, or none (wild_scenes.gd shader_with): far less for the phone's GPU to run each frame.
# Only copies prepared behind the loading card are used (a first draw mid-song would stall it while
# the driver builds it); anything else keeps the shader with every scene, which is prepared too.
const STAGE_FX_STAGE = preload("res://scripts/synk_stage_aura.gdshader")
const STAGE_FX_ROAD = preload("res://scripts/synk_horizon_floor.gdshader")
var stage_fx_ready: Dictionary = {}       # "shader path|scene" of the copies prepared (drawn once)
var stage_fx_materials: Dictionary = {}   # one material per copy, to prepare it with
var stage_fx_keys: Dictionary = {}        # those materials' "shader path|scene"
func stage_fx_playing() -> bool:
	return game != null and (game.mode == "play" or (game.mode == "paused" and game.paused_mode == "play"))
func stage_fx_shader(base: Shader) -> Shader:
	if not stage_fx_playing(): return base
	var key = "%s|%d" % [base.resource_path, SynkWildScenes.index(wild_scene) if wild_age >= 0.0 else -1]
	return SynkWildScenes.built[key] if stage_fx_ready.has(key) else base
# The copies this song can use, for the loading card to prepare (warm_late_pieces).
func stage_fx_warm_pieces() -> Array:
	var pieces: Array = []
	if not stage_fx_playing() or not game.synk_stage(): return pieces
	var chart_notes: Array = []
	for entry in game.live: chart_notes.append(entry.note)
	var scenes: Array = SynkWildScenes.used(chart_notes, game.chart_config())
	var bases: Array = [STAGE_FX_STAGE]
	if game.synk_highway_design == "horizon": bases.append(STAGE_FX_ROAD)
	for base in bases:
		pieces.append(stage_fx_material(base, ""))
		for scene in scenes:
			var key = "%s|%d" % [base.resource_path, scene]
			# Already drawn for an earlier song: its program is still prepared.
			if stage_fx_ready.has(key): continue
			pieces.append(stage_fx_material(SynkWildScenes.shader_with(base, scene), key))
	return pieces
func stage_fx_material(shader: Shader, key: String) -> ShaderMaterial:
	if not stage_fx_materials.has(shader):
		var mat = ShaderMaterial.new(); mat.shader = shader
		stage_fx_materials[shader] = mat
		if key != "": stage_fx_keys[mat] = key
	return stage_fx_materials[shader]

# 0..1: full while it lasts, then easing out.
func wild_level() -> float:
	if wild_age < 0.0: return 0.0
	if wild_fade_from < 0.0: return 1.0
	return 1.0 - smoothstep(wild_fade_from, wild_fade_from + wild_fade, wild_age)
# Ripple's centre in the road shader's lane units (0 down the middle of the road).
func wild_origin() -> float: return note_x(wild_lane) / SSRG_STEP if uses_projected_highway() else wild_lane - float(wild_lanes()[1])
# Where the road's far end is on screen (0..1), where Sunrise, Hyperspace and Lasers start from.
func wild_vanish_screen() -> Vector2:
	var view = get_viewport().get_visible_rect().size
	if view.x <= 0.0: return Vector2(.5, .05)
	return camera.unproject_position(warp_point(Vector3(0, 0, -SSRG_STAGE_DISTANCE * .996))) / view
# Where the judgment bar's middle is on screen (0..1), for Spotlights' aim.
func wild_bar_screen() -> Vector2:
	var view = get_viewport().get_visible_rect().size
	if view.x <= 0.0: return Vector2(.5, .85)
	return camera.unproject_position(warp_point(Vector3.ZERO)) / view
# --- Highway scenes: the road itself moves ---
# Sway: an S-swing (ssrg_bend) running up the road from the line to the far
# end, toward the hit note's side first and the other way on the next pass, one pass every
# SWAY_PASS seconds. Twang: the whole road quivers between the line and the far end like a plucked
# string, ringing out (plucked again on every beat while a hold lasts). Both are held at the
# line itself, so the judgment bar never moves. Swell: the road widens on every beat.
const SWAY_PASS = 1.3
const SWAY_WAVE = .9
const SWAY_LANES = 1.6
const TWANG_LANES = 1.4
const TWANG_HZ = 3.2
const SWELL_KICK = .16
func wild_moves_road() -> bool:
	return wild_age >= 0.0 and wild_scene in ["sway", "twang", "swell"] and game != null and game.mode in ["play", "paused"] \
		and uses_projected_highway() and not even_view()
func wild_beats() -> float: return (render_time() - game.chart_offset()) * game.chart_bpm() / 60.0
func wild_bend() -> Vector4:
	var none = Vector4(0, 0, 1, 1)
	if not wild_moves_road(): return none
	var level = wild_level()
	if wild_scene == "sway":
		var pass_index = floori(wild_age / SWAY_PASS)
		var side = 1.0 if wild_lane >= float(wild_lanes()[1]) else -1.0
		if pass_index % 2 == 1: side = -side
		# It sets off just above the line (never over it) and swells in as it goes.
		var into = fmod(wild_age, SWAY_PASS)
		var travelled = into * BEND_SHOW / SWAY_PASS
		return Vector4(SWAY_LANES * SSRG_STEP * side * level * smoothstep(0.0, .2, into), travelled, SWAY_WAVE, BEND_SHOW)
	if wild_scene == "twang":
		var ring = exp(-wild_age * 1.7)
		if not wild_entry.is_empty(): ring = maxf(ring, .6 * exp(-fposmod(wild_beats(), 1.0) * 3.0))
		var amount = TWANG_LANES * SSRG_STEP * sin(wild_age * TAU * TWANG_HZ) * ring * level
		return Vector4(amount if absf(amount) > .0001 else .0001, 0.0, BEND_SHOW, BEND_SHOW)
	return none
func wild_spread() -> float:
	if not wild_moves_road() or wild_scene != "swell": return 0.0
	return (SWELL_KICK * pow(1.0 - fposmod(wild_beats(), 1.0), 3.0) + .06 * exp(-wild_age * 5.0)) * wild_level()
# Where the hit note is on screen (0..1, y down): on the judgment line in its lane (a held slide's
# lane as it moves, update_wild). The Note focus scenes start from here.
func wild_note_screen() -> Vector2:
	var view = get_viewport().get_visible_rect().size
	if view.x <= 0.0: return Vector2(.5, .85)
	return camera.unproject_position(warp_point(Vector3(note_x(wild_lane), 0, 0))) / view
func update_wild(delta: float) -> void:
	if wild_age < 0.0: return
	if game.mode not in ["play", "paused"]: wild_age = -1.0; wild_bursts.clear(); return
	if game.mode == "paused": return
	wild_age += delta
	# A held slide carries its scene's focus along with it.
	var held_note: Dictionary = wild_entry.get("note", {})
	if str(held_note.get("kind", "")) == "slide" and not bool(wild_entry.get("done", false)):
		wild_lane = SynkChart.lane_at(held_note, game.song_time)
	# A hold or slide: once it is done (held to its end, or let go early), ease out.
	if wild_fade_from < 0.0 and (wild_entry.is_empty() or bool(wild_entry.get("done", false)) or wild_age >= wild_time - wild_fade):
		wild_fade_from = wild_age; wild_time = wild_age + wild_fade
	while not wild_bursts.is_empty() and wild_age >= float(wild_bursts[0].at):
		spawn_hit(float(wild_bursts.pop_front().lane), "tap")
	if wild_age >= wild_time: wild_age = -1.0; wild_entry = {}

# --- Combo multiplier effect -------------------------------------------------------------
# Each time the score multiplier steps up (every 100 combo): a gold wave sweeps from the
# judgement line to the horizon with a bright leading edge, the judgement bar glows gold,
# and the rails flare.
const GOLD = Color("ffd257")
var gold_wave: MeshInstance3D
var gold_bar: MeshInstance3D
var gold_age = -1.0
func gold_material(edge_only: bool) -> ShaderMaterial:
	var m = ShaderMaterial.new(); m.shader = preload("res://scripts/gold_wave.gdshader")
	m.set_shader_parameter("edge_only", 1.0 if edge_only else 0.0)
	m.render_priority=1 if uses_projected_highway() and not game.uses_ssrg_gameplay() else 4
	return m
func multiplier_wave() -> void:
	if gold_wave == null:
		# Leading edge at the far end of the band (UV.y 0), trail behind it toward the player.
		var band = PlaneMesh.new(); band.size = Vector2(HIGHWAY_HALF_WIDTH * 2.0, 14.0)
		gold_wave = mesh_node(band, self, gold_material(false))
		var bar = PlaneMesh.new(); bar.size = Vector2(HIGHWAY_HALF_WIDTH * 2.0, JUDGMENT_DEPTH * 2.2)
		gold_bar = mesh_node(bar, self, gold_material(true))
	gold_age = 0.0; rail_flare()
	for node in [gold_wave, gold_bar]: node.visible = true
func update_multiplier_wave(delta: float) -> void:
	if gold_age < 0.0: return
	if game.mode != "paused": gold_age += delta
	var t = clampf(gold_age / 1.5, 0.0, 1.0)
	if uses_projected_highway():
		var q=pow(1.0-t,SSRG_APPROACH_POWER)
		gold_wave.position=Vector3(0,.07,SSRG_STAGE_DISTANCE*(q-1.0))
		gold_wave.scale.x=q
	else:
		gold_wave.position = Vector3(0, .07, -ease(t, .6) * 62.0 + 7.0)
		gold_wave.scale.x=1.0
	gold_bar.position = Vector3(0, .08, 0)
	(gold_wave.material_override as ShaderMaterial).set_shader_parameter("strength", 1.0 - t * t)
	(gold_bar.material_override as ShaderMaterial).set_shader_parameter("strength", .9 * (1.0 - clampf(gold_age / 1.0, 0.0, 1.0)))
	if t >= 1.0:
		gold_age = -1.0
		for node in [gold_wave, gold_bar]: node.visible = false

func update_play_aids(delta: float) -> void:
	var playing = game.mode == "play" or (game.mode == "paused" and game.paused_mode == "play")
	var counting = game.mode == "play" and game.countdown > 0
	var show_bands = counting and play_mode("window_preview")
	for i in window_bands.size():
		window_bands[i].visible = show_bands
		if show_bands:
			var window = game.extras.perfect_window() if i == 0 else game.extras.great_window()
			(window_bands[i].mesh as PlaneMesh).size = Vector2(HIGHWAY_HALF_WIDTH * 2.0, maxf(.05, window * travel_speed() * 2.0))
	flare = maxf(0.0, flare - delta * 1.6)
	if spectrum and game.audio.playing:
		var low = spectrum.get_magnitude_for_frequency_range(30, 180).length()
		var target = clampf(low * 6.0, 0.0, 1.0)
		loudness = lerpf(loudness, target, 1.0 - exp(-delta * (18.0 if target > loudness else 5.0)))
		var mid_target = clampf(spectrum.get_magnitude_for_frequency_range(400, 4000).length() * 9.0, 0.0, 1.0)
		loudness_mids = lerpf(loudness_mids, mid_target, 1.0 - exp(-delta * (14.0 if mid_target > loudness_mids else 4.0)))
	else:
		loudness = lerpf(loudness, 0.0, 1.0 - exp(-delta * 5.0)); loudness_mids = lerpf(loudness_mids, 0.0, 1.0 - exp(-delta * 4.0))
	# Chord lines follow their notes.
	if playing:
		for chord in chords:
			var t = float(chord.time)
			var visible_now = t - render_time() <= game.note_travel_seconds() and render_time() - t < .2 and not chord_done(chord)
			chord.node.visible = visible_now
			if visible_now: chord.node.position.z = (render_time() - t) * travel_speed()
	else:
		for chord in chords: chord.node.visible = false

func chord_done(chord: Dictionary) -> bool:
	for index in chord.indices:
		if index < game.live.size() and not game.live[index].done: return false
	return true

func build_chords() -> void:
	for chord in chords: chord.node.queue_free()
	chords.clear()
	if not game.uses_recorder_colors(): return  # Chord lines only in the recorder.
	var by_time: Dictionary = {}
	for i in game.live.size():
		var key = roundi(float(game.live[i].note.time) * 1000.0)
		if not by_time.has(key): by_time[key] = []
		by_time[key].append(i)
	var line_material = canvas_line_material(Color("f2ecff"), .55); line_material.render_priority = 1
	for key in by_time:
		var indices: Array = by_time[key]
		if indices.size() < 2: continue
		var low = 99.0; var high = -1.0
		for i in indices:
			low = minf(low, float(game.live[i].note.lane)); high = maxf(high, float(game.live[i].note.lane))
		if high - low < 1.0: continue
		var mesh = PlaneMesh.new(); mesh.size = Vector2(lane_world_x(high) - lane_world_x(low), .14)
		var node = mesh_node(mesh, self, line_material)
		node.position = Vector3((lane_world_x(low) + lane_world_x(high)) * .5, .16, 0); node.visible = false
		chords.append({"time": key / 1000.0, "indices": indices, "node": node})

# Hidden: notes vanish as they approach the line. Sudden: notes appear late, partway down.
func modifier_hides(z: float) -> bool:
	var distance = -z
	if play_mode("sudden") and distance > visible_length() * .5: return true
	if play_mode("hidden") and distance < visible_length() * .28 and distance > .5: return true
	return false

func clear_hit_effects() -> void:
	# Pooled effects for the previous chart are freed; prefill_hits builds the next set.
	if ssrg_theme: ssrg_theme.clear_hits()
	ssrg_beam_release.clear()

func clear_notes() -> void:
	clear_shared_materials()
	play_render_cursor=0
	prebuilding=false; prebuild_queue.clear(); prebuild_total=0
	for entry in notes.values(): entry.node.queue_free()
	notes.clear()

func animate_effects(delta: float) -> void:
	var running = game.mode in ["play","record"] or game.highway_preview
	if running: animation_time += delta
	# Every highway shader reads this one global clock (project setting shader_globals/synk_time).
	RenderingServer.global_shader_parameter_set("synk_time",animation_time)
	update_ssrg_warp()

func artwork(parent: Node3D, name: String, palette: int, position_value: Vector3, dimensions: Vector2, region = Vector4(0,0,1,1), opacity = 1.0) -> MeshInstance3D:
	var quad = QuadMesh.new(); quad.size = dimensions
	var node = mesh_node(quad,parent,asset_material(name,palette,region,opacity))
	node.position = position_value; node.rotation = camera.rotation
	node.set_meta("recorder_billboard",true)
	return node

func palette_for_kind(kind: String) -> int:
	if kind=="flick": return 2
	if kind=="slide": return 3
	if kind=="hold": return 1
	return 0

# Tails reuse the exact head artwork, with their own relative size.
# end_art: a hold or slide's end gem that wears its design's tail art at full size (Ceramic, Prism).
func make_cap(parent: Node3D, lane: float, offset: float, palette: int, recording = false, size = 1.0, end_art = false) -> MeshInstance3D:
	size*=game.gameplay_note_size()
	var position_value = Vector3(note_x(lane),.2,offset*travel_speed()*(1 if recording else -1))
	# Holds and slides follow the chosen note shape like taps: round shapes use SSRG's
	# round long-note puck, rectangles keep the rectangle head in the ribbon's gold.
	var long_puck=palette in [1,3] and game.round_notes()
	# Recorder "Realistic notes" toggle: every captured/ghost note wears the real gameplay
	# puck instead of a flat recorder note, lifted above the recorder stage like the slide puck.
	if recording and game.uses_recorder_real_notes():
		var real=make_ssrg_cap(parent,position_value,palette,size,end_art)
		var real_base: ShaderMaterial=real.material_override
		real.material_override=shared("ssrg_rec|%s" % real_base.get_instance_id(), func():
			var m: ShaderMaterial=real_base.duplicate(); m.render_priority=2; return m)
		return real
	# The classic recorder has its own flat note, whatever style is chosen for play.
	if game.uses_recorder_colors() and not game.uses_skd_recorder_surface():
		return make_recorder_cap(parent,position_value,palette,size)
	if recording and game.uses_skd_recorder_surface():
		return make_calm_cap(parent,position_value,palette,size)
	if (not recording and (ssrg_theme and ssrg_theme.active or source_long_visuals() and long_puck)) or (recording and long_puck):
		var cap=make_ssrg_cap(parent,position_value,palette,size,end_art)
		if recording:
			# Recorder slide pucks sit above the gold ribbon, like the other recorder note faces.
			var base: ShaderMaterial=cap.material_override
			cap.material_override=shared("ssrg_rec|%s" % base.get_instance_id(), func():
				var m: ShaderMaterial=base.duplicate(); m.render_priority=2; return m)
		elif enhanced_synk_long_visuals() and palette in [1,3]:make_source_long_glow(parent,position_value,size)
		return cap
	if game.round_notes():
		return make_circle_cap(parent,position_value,palette,size)
	return artwork(parent,"Tap_Note_Blue" if palette==0 else "Tap_Note_Pink",palette,position_value,Vector2(NOTE_WIDTH,1.4*FIT)*size,CAP_REGION)

# The recorder's note: a flat rounded bar on the track, one design for taps, holds, slides
# and flicks, told apart by colour. Captured notes and ghosts of the existing chart share it.
# Tap blue, hold gold (its ribbon's colour), flick pink, slide green.
const RECORDER_NOTE_COLORS = [Color("45c8ff"), Color("ffc94a"), Color("ff6fb5"), Color("6ee7a0")]
func make_recorder_cap(parent: Node3D, position_value: Vector3, palette: int, size = 1.0) -> MeshInstance3D:
	var dimensions = Vector2(NOTE_WIDTH, NOTE_WIDTH * .5) * size
	var tint: Color = RECORDER_NOTE_COLORS[clampi(palette, 0, 3)]
	var mat = shared("recorder_note|%d" % palette, func():
		var m = ShaderMaterial.new(); m.shader = preload("res://scripts/recorder_flat_note.gdshader"); m.render_priority = 2
		m.set_shader_parameter("tint", tint); m.set_shader_parameter("aspect", dimensions.x / dimensions.y)
		return m)
	var mesh_key = "recorder_note|%s" % size
	if not reference_note_meshes.has(mesh_key):
		var quad = QuadMesh.new(); quad.size = dimensions
		reference_note_meshes[mesh_key] = quad
	var head = mesh_node(reference_note_meshes[mesh_key], parent, mat)
	head.position = Vector3(position_value.x, .14, position_value.z)
	head.rotation = Vector3(-PI * .5, 0, 0)
	head.set_meta("recorder_billboard", true)
	return head

# The SKD recorder's note: a flat matte disc in a soft colour per type (tap blue, hold gold,
# flick rose, slide mint). It sits where the SKD puck would, a little smaller, with no gloss
# or halo, so a busy take stays calm to look at while recording and correcting.
const RECORDER_CALM_COLORS = [Color("8cc4e6"), Color("e6c47c"), Color("ee9a9a"), Color("8fd3b0")]
const RECORDER_CALM_SCALE = .62
func make_calm_cap(parent: Node3D, position_value: Vector3, palette: int, size = 1.0) -> MeshInstance3D:
	var tail = size < game.gameplay_note_size()*.99
	var tint: Color = RECORDER_CALM_COLORS[clampi(palette,0,3)]
	var shape:int=game.synk_note_shape_index()
	var mat = shared("recorder_calm|%d|%d" % [palette,shape], func():
		var m = ShaderMaterial.new(); m.shader = preload("res://scripts/recorder_calm_note.gdshader"); m.render_priority = 3
		m.set_shader_parameter("tint",tint); m.set_shader_parameter("note_shape",shape); return m)
	var mesh_key = "recorder_calm|%s|%s|%s" % [size,tail,ssrg_art_scale()]
	if not reference_note_meshes.has(mesh_key):
		var quad = QuadMesh.new()
		quad.size = (Vector2(132,72) if tail else Vector2(212,116))*SSRG_UNIT*ssrg_art_scale()*RECORDER_CALM_SCALE
		reference_note_meshes[mesh_key]=quad
	var head = mesh_node(reference_note_meshes[mesh_key],parent,mat)
	head.position = Vector3(position_value.x,.13,position_value.z)
	head.rotation = camera.rotation
	head.extra_cull_margin=TRACK_LENGTH+SSRG_STAGE_DISTANCE
	ssrg_billboards.append(weakref(head))
	return head

func make_circle_cap(parent: Node3D, position_value: Vector3, palette: int, size = 1.0) -> MeshInstance3D:
	# The supplied artwork already contains its perspective and thickness.
	# Face the camera once so it keeps that silhouette rather than flattening twice.
	var radius = 1.16*NOTE_SCALE*size
	var role=["tap","hold","flick","slide"][palette]
	# Artwork, its base hue (rotated to each note colour) and its aspect ratio.
	var puck = game.note_shape=="puck"
	var art: Texture2D = preload("res://assets/neon/Circle_Note_Puck.png") if puck else preload("res://assets/neon/Circle_Note_Reference.png")
	var base_hue = .76 if puck else .53
	var mat = shared("circle|%s|%d|%s|%s|%s" % [game.note_shape, palette, colors[palette], game.highway_colors, game.uses_recorder_colors()], func():
		var m = ShaderMaterial.new(); m.shader = preload("res://scripts/reference_note.gdshader")
		if game.uses_recorder_colors():m.render_priority=2
		if uses_projected_highway():
			m.shader=preload("res://scripts/synk_canvas_note.gdshader");m.render_priority=3
		m.set_shader_parameter("artwork",art)
		m.set_shader_parameter("hue_shift",colors[palette].h-base_hue)
		if game.highway_colors=="theme" and not game.uses_recorder_colors() and (game.gameplay_colors.has(role) or game.highway_style in preload("res://scripts/concept_highway.gd").STYLES):
			m.set_shader_parameter("saturation_scale",colors[palette].s/.78)
			m.set_shader_parameter("value_scale",colors[palette].v)
		return m)
	var mesh_key = "%s|%s" % [game.note_shape, size]
	if not reference_note_meshes.has(mesh_key):
		var quad = QuadMesh.new()
		# The puck art has no wide halo margin, so it is drawn a little narrower.
		var width = radius/.4*(.72 if puck else 1.0)
		quad.size = Vector2(width,width*art.get_height()/art.get_width())
		reference_note_meshes[mesh_key]=quad
	var head = mesh_node(reference_note_meshes[mesh_key],parent,mat)
	head.position = Vector3(position_value.x,.38*size,position_value.z)
	head.rotation = camera.rotation
	head.set_meta("recorder_billboard",true)
	return head

# SKD SpecialType: 0 CollectEvent, 1 Superstar, 2 Bomb, 3 ItemLv1, 4 ItemLv2.
const SKD_SPECIAL_SCALE = {1: 1.1, 3: 1.2, 4: 1.5}
# SSRG style: glossy pucks coloured by note type (blue tap, gold hold, pink flick, green slide);
# tail caps use the small gold end puck. SYNK's own art in assets/ssrg.
const SSRG_ART=[preload("res://assets/ssrg/hold.png"),preload("res://assets/ssrg/tap.png"),preload("res://assets/ssrg/flick.png"),preload("res://assets/ssrg/slide.png")]
const FLAT_NOTE_ROWS = 12
func make_ssrg_cap(parent: Node3D, position_value: Vector3, palette: int, size = 1.0, end_art = false) -> MeshInstance3D:
	var tail = size < game.gameplay_note_size()*.99
	# A full-size end gem can still wear the tail frames (its own art, not the small tail quad).
	var tail_art: bool = tail or end_art
	# Connector pucks along slides (and the end puck) are the head note's own art at 60%.
	var phase=fposmod((render_time()-game.chart_offset())*game.chart_bpm()/60.0,1.0)
	var skin:String=game.note_skin()
	# SYNK mode's art notes (Glass, Champagne) swap in their own art, painted in SYNK's golds so
	# adaptive colours turn them like the disc.
	var glass:bool=skin=="synk" and game.synk_art_notes()
	var art_skin:String="synk_"+game.synk_note_design if glass else skin
	var art := ssrg_cap_artwork(palette,tail_art,phase,art_skin)
	# Note thickness: extra quad height under the art, as a share of the art's height.
	# SYNK mode note design: 1 draws a glowing bar in place of the disc art (no side wall).
	var design:int=game.synk_note_design_index() if skin=="synk" else 0
	var wall=0.0 if tail or design>0 or glass else synk_note_wall()
	# SYNK mode adaptive colours: the gold art turned to this note type's colour.
	var tone:Vector3=synk_tone(["tap","hold","flick","hold"][palette]) if skin=="synk" else SYNK_PLAIN_TONE
	# SYNK mode note shape: heads are bent into the chosen outline; the slim end caps are not.
	var shape:int=game.synk_note_shape_index() if skin=="synk" and not tail else 0
	# Lying on the road (their material key already names the design); cut into rows so each narrows cleanly.
	var flat:bool=skin=="synk" and game.synk_flat_notes()
	var mat = shared("ssrg|%d|%s|%s|%s|%s|%d|%d|%s" % [palette,tail,art_skin,wall,tone,shape,design,tail_art], func():
		var m = ShaderMaterial.new(); m.shader = preload("res://scripts/reference_note.gdshader")
		m.set_shader_parameter("artwork",art); m.set_shader_parameter("approach_glow",false)
		m.set_meta("ssrg_palette",palette);m.set_meta("ssrg_tail",tail_art);m.set_meta("ssrg_skin",art_skin)
		# SYNK mode's discs grow more vibrant and glowing as they come down the highway.
		if skin=="synk" and not glass: m.set_shader_parameter("approach_vibrance",1.0)
		m.set_shader_parameter("wall",wall)
		# SSRG notes keep the source game's full brightness; the Notes brightness setting is SYNK mode's.
		if skin!="synk": m.set_shader_parameter("note_brightness_applies",false)
		m.set_shader_parameter("note_shape",shape); m.set_shader_parameter("shape_box",SYNK_NOTE_BOX)
		m.set_shader_parameter("road_lean",game.synk_note_lean())
		m.set_shader_parameter("note_design",design); m.set_shader_parameter("bar_glow",synk_bar_glow(palette))
		m.set_shader_parameter("core_tint",Color("4fc8ff") if palette==0 else Color("ffc23a"))
		# Flicks share the source puck silhouette, but use a vivid rose treatment so
		# they cannot be mistaken for blue taps during a fast approach.
		if palette==2 and skin!="synk":
			m.set_shader_parameter("hue_shift",.37)
			m.set_shader_parameter("saturation_scale",1.25)
			m.set_shader_parameter("value_scale",1.12)
			m.set_shader_parameter("core_tint",Color("ff4fa8"))
		if tone!=SYNK_PLAIN_TONE:
			m.set_shader_parameter("hue_shift",tone.x); m.set_shader_parameter("saturation_scale",tone.y); m.set_shader_parameter("value_scale",tone.z)
		return m)
	var mesh_key = "ssrg|%s|%s|%s|%s|%s|%s|%s" % [size, tail, palette,ssrg_art_scale(),skin,wall,flat]
	if not reference_note_meshes.has(mesh_key):
		# Packaged IngameRenderer maximum sizes, before the shared p^6 scale.
		var quad = QuadMesh.new()
		quad.size = (Vector2(132,72) if tail else Vector2(212,116))*SSRG_UNIT*ssrg_art_scale()
		quad.center_offset.y = -quad.size.y*wall*.5; quad.size.y *= 1.0+wall
		if flat: quad.subdivide_depth=FLAT_NOTE_ROWS
		reference_note_meshes[mesh_key]=quad
	var head = mesh_node(reference_note_meshes[mesh_key],parent,mat)
	head.position = Vector3(position_value.x,.13,position_value.z)
	head.rotation = camera.rotation
	head.set_meta("ssrg_long_start",palette in [1,3] and not tail)
	# The GPU projects the raw timing depth onto a short 2D canvas. CPU frustum
	# culling must cover that displacement or notes pop in late despite p>=.5.
	head.extra_cull_margin=TRACK_LENGTH+SSRG_STAGE_DISTANCE
	ssrg_billboards.append(weakref(head))
	return head

# The Glow bar note design's halo colour per note type (tap, hold, flick, slide), turned
# with the adaptive colours like the disc art.
const SYNK_BAR_GLOWS = [Color("ff8a2a"), Color("ffc23a"), Color("ff5a7a"), Color("ffc23a")]
func synk_bar_glow(palette: int) -> Color:
	return synk_toned(["tap","hold","flick","hold"][clampi(palette,0,3)], SYNK_BAR_GLOWS[clampi(palette,0,3)])

# SYNK mode's note thickness setting, as wall depth in px of the 212 px wide disc art.
const SYNK_NOTE_WALL_PX = [0.0, 7.5, 13.5, 21.0]
func synk_note_wall(art_height: float = 116.0, art_disc_width: float = 212.0) -> float:
	if not game.synk_art(): return 0.0
	return SYNK_NOTE_WALL_PX[clampi(game.note_thickness,0,3)]*art_disc_width/212.0/art_height

func ssrg_cap_artwork(palette: int, tail: bool, phase: float, skin: String) -> Texture2D:
	return SsrgNotes.artwork(palette in [1,3],not tail,phase,skin)

func make_source_long_glow(parent: Node3D, position_value: Vector3, size: float) -> void:
	var mesh=PlaneMesh.new()
	mesh.size=Vector2.ONE*(2.8 if size>=game.gameplay_note_size()*.99 else 1.9)*game.gameplay_note_size()
	var mat=shared("synk_long_glow",func():
		var result=ShaderMaterial.new();result.shader=preload("res://scripts/source_long_glow.gdshader")
		result.render_priority=-2
		return result)
	var glow=mesh_node(mesh,parent,mat)
	glow.name="LongNoteGlow"
	glow.position=Vector3(position_value.x,.14,position_value.z)
	glow.extra_cull_margin=TRACK_LENGTH+SSRG_STAGE_DISTANCE

# SSRG notes face the camera; when the view is changed mid-song they turn to face it again.
var ssrg_billboards: Array = []
func face_ssrg_billboards() -> void:
	var alive: Array = []
	for ref in ssrg_billboards:
		var node = ref.get_ref()
		if node: node.rotation = camera.rotation; alive.append(ref)
	ssrg_billboards = alive

func make_tail_cap(parent: Node3D, lane: float, offset: float, palette: int, recording = false) -> MeshInstance3D:
	var cap=make_cap(parent,lane,offset,palette,recording,TAIL_CAP_SIZE)
	# Keep its filled center above the ribbon instead of sinking with the smaller sprite.
	if game.round_notes() and not game.uses_ssrg_gameplay() and not source_long_visuals(): cap.position.y=.38*game.gameplay_note_size()
	cap.name="SustainEndCap"
	return cap

# The flick arrow matches the flick note's own colour (never the old green "arrows"
# colour): the SSRG puck's core tint (cyan tap, gold otherwise), or the note palette colour.
func flick_arrow_color(palette: int) -> Color:
	if game.uses_ssrg_gameplay():
		return Color("4fc8ff") if palette == 0 else Color("ffc23a")
	return element_color(["tap","hold","flick","slide"][clampi(palette,0,3)], colors[palette])

const FLICK_FRAMES = [
	preload("res://assets/neon/flick/flick_1.png"),
	preload("res://assets/neon/flick/flick_2.png"),
	preload("res://assets/neon/flick/flick_3.png"),
	preload("res://assets/neon/flick/flick_4.png"),
	preload("res://assets/neon/flick/flick_5.png"),
	preload("res://assets/neon/flick/flick_6.png"),
]

# SYNK mode's flick (tools/make_synk_mode_art.py): a hot-pink puck and a rising cream chevron,
# in the same 768 px frame layout, so it animates and bounces exactly like the flick above.
const SYNK_FLICK_FRAMES = [
	preload("res://assets/synk_mode/flick1.png"),
	preload("res://assets/synk_mode/flick2.png"),
	preload("res://assets/synk_mode/flick3.png"),
	preload("res://assets/synk_mode/flick4.png"),
	preload("res://assets/synk_mode/flick5.png"),
	preload("res://assets/synk_mode/flick6.png"),
]
func flick_frames() -> Array:
	return SYNK_FLICK_FRAMES if game.synk_art() else FLICK_FRAMES

# 10 steps make one full up-and-down bounce, so this is about 1.6 bounces a second.
const FLICK_LOOP_STEPS_PER_SECOND = 16.0

func flick_frame_material(frame: int) -> ShaderMaterial:
	var projected = uses_projected_highway()
	var synk = game.synk_art()
	# The flick's disc is 623 px wide in its 768 px frame.
	var design: int = game.synk_note_design_index() if synk else 0
	# SYNK mode's art notes (Glass, Champagne) have their own flick frames.
	var art_set: String = game.synk_note_design if synk and game.synk_art_notes() else ""
	var wall = 0.0 if design > 0 or art_set != "" else synk_note_wall(768.0, 623.0)
	var tone: Vector3 = synk_tone("flick") if synk else SYNK_PLAIN_TONE
	var shape: int = game.synk_note_shape_index() if synk else 0
	return shared("flick_frame|%s|%d|%s|%s|%s|%d|%d|%s" % [projected, frame, synk, wall, tone, shape, design, art_set], func():
		var material = ShaderMaterial.new()
		material.shader = preload("res://scripts/synk_canvas_note.gdshader") if projected else preload("res://scripts/reference_note.gdshader")
		material.render_priority = 3
		var frames: Array = SsrgNotes.art_note_set(art_set, "flick") if art_set != "" else (SYNK_FLICK_FRAMES if synk else FLICK_FRAMES)
		material.set_shader_parameter("artwork", frames[frame])
		material.set_shader_parameter("road_lean", game.synk_note_lean())
		if synk and art_set == "": material.set_shader_parameter("approach_vibrance",1.0)
		if not synk: material.set_shader_parameter("note_brightness_applies",false)
		material.set_shader_parameter("hue_shift",tone.x); material.set_shader_parameter("saturation_scale",tone.y); material.set_shader_parameter("value_scale",tone.z)
		# The disc takes the note shape; the chevrons above it keep theirs.
		material.set_shader_parameter("note_shape",shape); material.set_shader_parameter("shape_box",SYNK_FLICK_BOX); material.set_shader_parameter("shape_keep_above",1.0)
		material.set_shader_parameter("note_design",design); material.set_shader_parameter("bar_glow",synk_bar_glow(2))
		# Only the disc gets a side wall, not the chevrons above it.
		material.set_shader_parameter("wall",wall); material.set_shader_parameter("wall_from_uv",400.0/768.0)
		# Rows above y=380 of the 768 px frame hold only the chevron and its sparks.
		material.set_shader_parameter("full_bright_above_uv", 380.0 / 768.0)
		return material)

# Width of the square flick frame quad (the 636 px disc spans its 768 px frame).
func flick_note_width() -> float:
	# ssrg_art_scale() already holds the note size setting; apply it once, like every other note.
	var disc_width = 212.0 * SSRG_UNIT * ssrg_art_scale() if game.uses_ssrg_gameplay() else NOTE_WIDTH * game.gameplay_note_size()
	return disc_width * 768.0 / 636.0

func make_animated_flick(parent: Node3D, lane: float) -> void:
	var size = game.gameplay_note_size()
	var width = flick_note_width()
	var wall = synk_note_wall(768.0, 623.0)
	var flat: bool = game.synk_flat_notes()
	var mesh_key = "flick_animation|%s|%s|%s" % [width, wall, flat]
	if not reference_note_meshes.has(mesh_key):
		var quad = QuadMesh.new()
		quad.size = Vector2(width, width)
		# The disc centre is at y=553 in the 768 px frame.
		quad.center_offset.y = width * (553.0 / 768.0 - 0.5) - width*wall*.5
		quad.size.y *= 1.0+wall
		if flat: quad.subdivide_depth = FLAT_NOTE_ROWS*2
		reference_note_meshes[mesh_key] = quad
	var sprite = mesh_node(reference_note_meshes[mesh_key], parent, flick_frame_material(0))
	sprite.name = "AnimatedFlick"
	sprite.position = Vector3(note_x(lane), .38 * size, 0.0)
	sprite.rotation = camera.rotation
	sprite.set_meta("recorder_billboard", true)

func make_flick(parent: Node3D, note: Dictionary, palette: int, recording = false) -> void:
	# SSRG special item notes swap their head artwork, so they keep the static puck.
	if not recording and not game.uses_recorder_colors() and not note.has("ssrg_special") and not note.has("flick_dir"):
		make_animated_flick(parent, float(note.lane))
		return
	make_cap(parent,float(note.lane),0,palette,recording and game.uses_skd_recorder_surface())
	# A directional flick draws its own arrow (note_variants).
	if note.has("flick_dir") and not recording: return
	# Flicks are up-only. A single compact chevron sits directly on the road plane
	# over the puck, preserving the highway perspective with no upright geometry.
	var highway_forward=Vector3.FORWARD
	for i in 1:
		var above = (.34 if game.uses_ssrg_gameplay() else .30)*FIT*game.gameplay_note_size()
		var base = Vector3(note_x(note.lane),.17,-above)
		var arrow_mesh = PlaneMesh.new(); arrow_mesh.size=Vector2(3.45,1.52)*FIT*game.gameplay_note_size()
		if game.uses_ssrg_gameplay(): arrow_mesh.size*=1.25
		var arrow_tint = Color(1.0, 1.0, 1.0)  # flick arrow: pure white with a soft glow
		var arrow_material = shared("arrow|%d|%s" % [palette, arrow_tint], func():
			var m = ShaderMaterial.new(); m.shader=preload("res://scripts/flick_arrow.gdshader")
			if uses_projected_highway() and not game.uses_ssrg_gameplay():
				m.shader=preload("res://scripts/synk_canvas_arrow.gdshader");m.render_priority=4
			m.set_shader_parameter("tint",arrow_tint); return m)
		var arrow = mesh_node(arrow_mesh,parent,arrow_material)
		arrow.position=base
		arrow.set_meta("flick_direction",0)
		arrow.set_meta("flick_axis_local",highway_forward)
		arrow.set_meta("flick_base",base)
		arrow.set_meta("flick_axis",highway_forward)
		arrow.set_meta("flick_chevron_index",i)

# Trails run through the middle of their notes: just above the track for flat rectangle
# notes, and at half height through the thicker circle pucks.
func trail_height() -> float:
	if source_long_visuals(): return .13
	return (.38 if game.round_notes() else .09)*game.gameplay_note_size()

func trail_centers(note: Dictionary, count: int, recording = false) -> Array:
	var duration = float(note.duration)
	var result: Array = []
	for i in count+1:
		var t = duration*i/count
		var point = Vector3(note_x(SynkChart.lane_at(note,note.time+t)),trail_height(),-t*travel_speed())
		if recording: point.z = -point.z
		result.append(point)
	return result

# Unit vectors across the trail at each center point. They are perpendicular to the averaged
# direction of travel, so a slide that cuts sideways keeps the same visible width as a straight
# hold instead of pinching thin, and neighbouring segments join without kinks.
func trail_sides(centers: Array) -> Array:
	var result: Array = []
	for i in centers.size():
		var before: Vector3 = centers[maxi(i-1,0)]; var after: Vector3 = centers[mini(i+1,centers.size()-1)]
		var direction = Vector3(after.x-before.x,0,after.z-before.z)
		if direction.length() < .0001: direction = Vector3(0,0,-1)
		direction = direction.normalized()
		var side = Vector3(-direction.z,0,direction.x)
		if side.x < 0: side = -side
		result.append(side)
	return result

# Miter joins meet at the exact connector without narrowing either segment.
func connector_sides(centers: Array) -> Array:
	var sides: Array=[]
	for i in centers.size():
		var incoming: Vector3=centers[i]-centers[maxi(0,i-1)]
		var outgoing: Vector3=centers[mini(centers.size()-1,i+1)]-centers[i]
		if incoming.length_squared()<.000001: incoming=outgoing
		if outgoing.length_squared()<.000001: outgoing=incoming
		incoming=incoming.normalized(); outgoing=outgoing.normalized()
		var first=Vector3(-incoming.z,0,incoming.x)
		var second=Vector3(-outgoing.z,0,outgoing.x)
		if first.x<0: first=-first
		if second.x<0: second=-second
		var joined=first+second
		var miter=joined.normalized() if joined.length_squared()>.0001 else second
		sides.append(miter*minf(4.0,1.0/maxf(.1,miter.dot(second))))
	return sides

# SYNK mode's beam width as a share of the 212-unit note sprite: a thin glass channel.
const SYNK_BEAM_WIDTH = .24
# With Pill notes the beam is the gold pill drawn out long, 75% as wide as the pill (whose body is .925 of its 212 px frame).
const SYNK_PILL_BEAM_WIDTH = .52
# Ceramic and Prism: the band fills the notch in their hold heads and tails (about 48% of the note).
const SYNK_NOTCHED_BEAM_WIDTH = .48
func synk_gem_beam_width() -> float: return SYNK_NOTCHED_BEAM_WIDTH if game.synk_gem_end_art() else SYNK_PILL_BEAM_WIDTH
const SYNK_THIN_LINE_WIDTH = .08   # the Glow bar design's hold line, as a share of the note's width
# How long (in beam half-widths) the beam's first piece is: it fades in over it, rising out of
# the note ring rather than showing a corner beside it.
const SYNK_BEAM_LEAD = 1.4
# SYNK mode's slide beam: samples per second along its curve, and the longest straight piece.
const SYNK_BEAM_SAMPLES = 120.0
const SYNK_BEAM_PIECE = .6
# A path cut into pieces no longer than `piece`, so the highway's perspective bends each smoothly.
# Repeated points (two rounded bends meeting at the same midpoint) are dropped: the trail
# shader reads a point equal to its neighbour as the trail's start or end and cuts it level there.
static func finer_path(points: Array, piece: float) -> Array:
	var result: Array = [points[0]]
	for i in range(1, points.size()):
		var from: Vector3 = result[-1]; var to: Vector3 = points[i]
		if from.distance_to(to) < .001: continue
		var steps = clampi(ceili(from.distance_to(to) / piece), 1, 256)
		for step in range(1, steps+1): result.append(from.lerp(to, float(step)/steps))
	return result
# One quad per straight segment of a hold or slide, for solid_trail.gdshader "band": the segment's ends in
# CUSTOM0 and the points before and after it in CUSTOM2; the shader places and shapes it on screen.
func add_band(st: SurfaceTool, note: Dictionary, half_width: float) -> void:
	var bends: Array=[]
	var path: Array=note.path if note.kind=="slide" else [{"offset":0.0,"lane":note.lane},{"offset":note.duration,"lane":note.lane}]
	for point in path:
		var bend=Vector2(note_x(float(point.lane)),-float(point.offset)*travel_speed())
		if bends.is_empty() or bends[-1].distance_to(bend)>.0001: bends.append(bend)
	add_band_points(st,bends,half_width)
func add_band_points(st: SurfaceTool, bends: Array, half_width: float) -> void:
	for i in bends.size()-1:
		var a: Vector2=bends[i]; var b: Vector2=bends[i+1]
		var before: Vector2=bends[maxi(i-1,0)]; var after: Vector2=bends[mini(i+2,bends.size()-1)]
		for corner in [Vector2(0,-1),Vector2(1,-1),Vector2(1,1),Vector2(0,-1),Vector2(1,1),Vector2(0,1)]:
			st.set_uv(Vector2(corner.y*.5+.5,corner.x)); st.set_uv2(corner)
			st.set_custom(0,Color(a.x,a.y,b.x,b.y)); st.set_custom(1,Color(0,0,half_width,1))
			st.set_custom(2,Color(before.x,before.y,after.x,after.y)); st.set_custom(3,Color(0,0,0,0))
			st.set_color(Color.WHITE)
			var at: Vector2=a.lerp(b,corner.x)
			st.add_vertex(Vector3(at.x+corner.y*half_width,trail_height(),at.y))
func make_ribbon(parent: Node3D, note: Dictionary, palette: int, recording = false) -> void:
	var duration = float(note.duration)
	# The recorder draws captured holds and slides with SYNK mode's glass channel too when SYNK
	# mode is the chosen highway, so a take looks as it will in play.
	var recorder_beam=recording and note.kind in ["hold","slide"] and game.synk_stage() and source_long_visuals()
	var source_visual=source_long_visuals() and (not recording or recorder_beam)
	var old_source=source_visual and game.old_ssrg_ui()
	var half_width = TRAIL_HALF*.65
	# SSRG footage: holds and slides are a thin bar, about 23 px times p wide where the
	# note is 148 px times p (0.12 of the 212-unit sprite); drawn a little thicker, at 0.16.
	if source_visual: half_width = 116.0*.4*.5*SSRG_UNIT*ssrg_art_scale()
	if old_source: half_width = 116.0*.48*.5*SSRG_UNIT*ssrg_art_scale()
	# SYNK mode's hold is a beam of light as wide as the ring it rises from.
	var synk_beam=source_visual and game.synk_stage()
	# (Drawn as one joined ribbon, which takes its half-width as given.)
	if synk_beam: half_width = 212.0*.5*(synk_gem_beam_width() if game.synk_gem_notes() else SYNK_BEAM_WIDTH)*SSRG_UNIT*ssrg_art_scale()
	# The Glow bar note design's holds and slides are a super thin line of light instead.
	var thin_line=synk_beam and game.synk_drawn_note_design()
	if thin_line: half_width = 212.0*.5*SYNK_THIN_LINE_WIDTH*SSRG_UNIT*ssrg_art_scale()
	# Recorder holds and slides share SSRG's look on the flat recorder highway: thin gold ribbon,
	# cream core, a slow shimmer flowing toward the line, and SSRG pucks at every turn.
	var recorder_slide=recording and note.kind in ["hold","slide"] and not recorder_beam
	if recorder_slide: half_width = 116.0*.4*.5*SSRG_UNIT*game.note_size*1.05
	# Imported SSRG songs: one constant line width, as SKD's (both ends of a segment read Size2d, 116 high,
	# for every note of the chain), and SKD's segment reveal.
	var skd_line = source_visual and not recording and game.ssrg_imported_run() and not game.synk_stage() and not old_source
	half_width *= TRAIL_THICKNESS
	# Player setting (Settings > Gameplay > Trail width): scale hold/slide trails wider or thinner.
	half_width *= game.trail_width
	var count = clampi(ceili(duration*96),32,1024)
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0,SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(1,SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(2,SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(3,SurfaceTool.CUSTOM_RGBA_FLOAT)
	var edge = SurfaceTool.new(); edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centers = trail_centers(note,count,recording)
	var sides = trail_sides(centers)
	var ordered_segments:Array=[]
	var split_source=game.uses_ssrg_gameplay() and not recording and note.has("ssrg_orders")
	if note.kind=="slide" and note.path.size()>1 and (source_visual or recording):
		centers=[]
		var shape_points:Array=note.path.duplicate(true)
		for offset_value in note.get("checkpoints",[]):
			var offset=float(offset_value)
			if offset<=0.0 or offset>=duration or shape_points.any(func(point):return absf(float(point.offset)-offset)<.001):continue
			var anchor={"offset":offset,"lane":SynkChart.lane_at(note,float(note.time)+offset)}
			var insert_at=shape_points.size()-1
			for point_index in range(1,shape_points.size()):
				if float(shape_points[point_index].offset)>offset:insert_at=point_index;break
			shape_points.insert(insert_at,anchor)
		# Curved bend points are sampled along the shared lane curve; corners stay sharp.
		var any_curve=note.path.any(func(point): return bool(point.get("curve",false)))
		for point_index in shape_points.size():
			var point=shape_points[point_index]
			if any_curve and point_index>0:
				var from_offset=float(shape_points[point_index-1].offset); var to_offset=float(point.offset)
				for step in range(1,10):
					var sample_offset=lerpf(from_offset,to_offset,step/10.0)
					centers.append(Vector3(note_x(SynkChart.lane_at(note,float(note.time)+sample_offset)),trail_height(),sample_offset*travel_speed()*(1.0 if recording else -1.0)))
			centers.append(Vector3(note_x(float(point.lane)),trail_height(),float(point.offset)*travel_speed()*(1.0 if recording else -1.0)))
		count=centers.size()-1
		sides=connector_sides(centers)
	elif source_visual and note.kind!="slide":
		centers=[]
		for offset in [0.0]+solid_trail_offsets(note):
			centers.append(Vector3(note_x(float(note.lane)),trail_height(),float(offset)*travel_speed()*(1.0 if recording else -1.0)))
		count=centers.size()-1;sides=connector_sides(centers)
	# SYNK mode's glass channel follows the very curve its note travels (SynkChart.lane_at),
	# sampled finely, so it bends smoothly and the perspective never kinks it between bend points.
	# Paths of sharp corners (SSRG's) run straight from bend marker to bend marker, each corner
	# under its marker (make_solid_trail_joints), cut into short pieces.
	if synk_beam and note.kind=="slide" and note.path.size()>1:
		var sharp=not note.path.any(func(point): return bool(point.get("curve",false)))
		if sharp:
			centers=finer_path(centers,SYNK_BEAM_PIECE)
		else:
			centers=trail_centers(note,clampi(ceili(duration*SYNK_BEAM_SAMPLES),24,1200),recording)
		count=centers.size()-1; sides=connector_sides(centers)
	elif synk_beam and centers.size()>1:
		centers=finer_path(centers,SYNK_BEAM_PIECE)
		count=centers.size()-1; sides=connector_sides(centers)
	# SYNK mode's beam starts level under its note and ends level under its end marker
	# (solid_trail.gdshader), fading in and out over a short length at each end, so a slanted
	# slide shows no corner poking out from under either.
	var beam_along: Array=[]
	var beam_length=0.0
	if synk_beam:
		beam_along.append(0.0)
		for i in range(1,centers.size()):
			beam_length+=(centers[i]-centers[i-1]).length(); beam_along.append(beam_length)
	var lead_length=half_width*SYNK_BEAM_LEAD
	# The gem beam (Pill, Circle) is thickened on sideways stretches (solid_trail.gdshader
	# PILL_MIN_THICKNESS), but not where a note or connector sits on it: there it stays level and
	# exactly their width, so the note covers it and each collar joins its two pieces cleanly.
	# Each point carries how much it may thicken: 0 under its note and end marker (up to just
	# inside their half-width) and right at a bend's collar, 1 once clear of them. Distances are
	# measured on screen at the judgment line's scale.
	var beam_thicken: Array=[]
	# 1 at the far end, where the trail stays square to its path to fit under its end gem, 0 clear of it.
	var beam_square: Array=[]
	if synk_beam and game.synk_gem_notes():
		var ends: Array=[centers[0],centers[centers.size()-1]]
		var bends: Array=[]
		if note.kind=="slide":
			for point in note.path.slice(1,note.path.size()-1):
				bends.append(Vector3(note_x(float(point.lane)),0,float(point.offset)*travel_speed()*(1.0 if recording else -1.0)))
		var depth_scale: float=SSRG_STAGE_DISTANCE*approach_power()/TRACK_LENGTH if uses_projected_highway() else 1.0
		var reach: float=106.0*SSRG_UNIT*ssrg_art_scale()
		var screen=func(c: Vector3, n: Vector3) -> float: return Vector2(c.x-n.x,(c.z-n.z)*depth_scale).length()
		for c in centers:
			var at_end=INF; var at_bend=INF
			for n in ends: at_end=minf(at_end,screen.call(c,n))
			for n in bends: at_bend=minf(at_bend,screen.call(c,n))
			beam_thicken.append(minf(smoothstep(reach*.45,reach*.95,at_end),smoothstep(reach*.05,reach*.5,at_bend)))
			beam_square.append(1.0-smoothstep(reach*.2,reach*1.6,screen.call(c,ends[1])))
	# SYNK mode slides that change lanes in straight lines: every point carries the two bend points
	# around it (CUSTOM3), so the trail shader draws each segment as one straight line on screen,
	# bend marker to bend marker, instead of bowing with the highway's speed curve.
	var straight=synk_beam and not recording and note.kind=="slide" and note.path.size()>1 and not note.path.any(func(point): return bool(point.get("curve",false)))
	var bend_around:Array=[]
	if straight:
		var bends:Array=[]
		for point in note.path:
			var bend=Vector3(note_x(float(point.lane)),0,-float(point.offset)*travel_speed())
			if bends.is_empty() or (bends[-1]-bend).length()>.0001: bends.append(bend)
		for c in centers:
			var at=-1
			for b in bends.size():
				if absf(c.z-bends[b].z)<.0001 and absf(c.x-bends[b].x)<.001: at=b; break
			if at>=0:
				bend_around.append(Color(bends[maxi(at-1,0)].x,bends[maxi(at-1,0)].z,bends[mini(at+1,bends.size()-1)].x,bends[mini(at+1,bends.size()-1)].z))
			else:
				var k=0
				while k<bends.size()-2 and c.z<bends[k+1].z: k+=1
				bend_around.append(Color(bends[k].x,bends[k].z,bends[k+1].x,bends[k+1].z))
	# The gem designs' holds and straight-segment slides are one continuous band with round elbows.
	var band=synk_beam and not recording and game.synk_gem_notes() and uses_projected_highway() and (straight or note.kind=="hold")
	if band:
		add_band(st,note,half_width)
		count=0; split_source=false   # no ribbon pieces
	for i in count:
		var a: Vector3 = centers[i]; var b: Vector3 = centers[i+1]
		var sa: Vector3 = sides[i]; var sb: Vector3 = sides[i+1]
		var source=source_visual
		# One continuous face avoids three overlapping copies making dark
		# triangles where a sharp slide changes direction.
		var layers=[0] if source and (old_source or not game.uses_ssrg_gameplay()) else ([3,0,1,2] if source and enhanced_synk_long_visuals() else ([0,1,2] if source else [0]))
		for layer in layers:
			var color=Color8(255,188,52) if layer==3 else [Color8(255,199,33),Color8(255,242,111),Color8(255,220,89)][layer]
			for index in [0,1,2,0,2,3]:
				var anchor=i if index in [0,3] else i+1
				var previous:Vector3=centers[maxi(0,anchor-1)]
				var following:Vector3=centers[mini(centers.size()-1,anchor+1)]
				st.set_uv([Vector2(0,float(i)/count),Vector2(0,float(i+1)/count),Vector2(1,float(i+1)/count),Vector2(1,float(i)/count)][index])
				# Source l1/l2/l3 are uniform chips. CUSTOM1 retains their colors
				# and the fixed horizontal 0/1/2-pixel expansions for each quad.
				st.set_custom(1,Color((7.0 if layer==3 else float(layer))*SSRG_UNIT,color.r,color.g,color.b) if source else Color(0,1,1,1))
				# SYNK mode's beam has no colour chips: it carries how far this point is from the
				# trail's far end, and the beam's half-width, so the shader can round that end off.
				# The last value is 0 at the trail's two ends, under its note and its end marker, so
				# the beam fades in and out there.
				if synk_beam:
					var along: float=beam_along[anchor]
					st.set_custom(1,Color(float(layer)*SSRG_UNIT,absf(centers[centers.size()-1].z-[a.z,b.z,b.z,a.z][index]),half_width,clampf(minf(along,beam_length-along)/maxf(lead_length,.0001),0.0,1.0)))
				st.set_uv2(Vector2([a.z,b.z,b.z,a.z][index],[-1.0,-1.0,1.0,1.0][index]))
				st.set_custom(0,Color(a.x,a.z,b.x,b.z) if source else Color(0,0,0,0))
				st.set_custom(2,Color(previous.x,previous.z,following.x,following.z))
				st.set_custom(3,bend_around[anchor] if straight else Color(0,0,0,0))
				st.set_color(Color(beam_thicken[anchor] if anchor<beam_thicken.size() else 1.0,beam_square[anchor] if anchor<beam_square.size() else 0.0,0,1))
				st.add_vertex([a-sa*half_width,b-sb*half_width,b+sb*half_width,a+sa*half_width][index])
		for side in [-1,1]:
			var lift = Vector3(0,.01,0)
			for index in [0,1,2,0,2,3]:
				edge.add_vertex([a+sa*(side*half_width-.012),b+sb*(side*half_width-.012),b+sb*(side*half_width+.012),a+sa*(side*half_width+.012)][index]+lift)
		if split_source:
			ordered_segments.append({"mesh":st.commit(),"offset":-a.z/travel_speed()})
			st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_custom_format(0,SurfaceTool.CUSTOM_RGBA_FLOAT);st.set_custom_format(1,SurfaceTool.CUSTOM_RGBA_FLOAT);st.set_custom_format(2,SurfaceTool.CUSTOM_RGBA_FLOAT);st.set_custom_format(3,SurfaceTool.CUSTOM_RGBA_FLOAT)
	var solid=game.trail_style=="solid" or source_visual or recorder_slide
	var trail_material: ShaderMaterial
	if solid:
		var pill_beam=synk_beam and game.synk_gem_notes()
		# A little inside the gem's own edge, so its soft edge and lean never uncover the trail.
		var end_gem: Vector2=start_gem_half(recording)*end_gem_scale(half_width,recording)*.92 if pill_beam else Vector2.ZERO
		trail_material=shared("solid_trail|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [trail_color(palette),half_width,source_visual,enhanced_synk_long_visuals(),game.uses_ssrg_gameplay(),old_source,recorder_slide,synk_beam,thin_line,straight,skd_line,pill_beam,[band,game.synk_flat_notes(),end_gem]], func():
			var m=ShaderMaterial.new(); m.shader=preload("res://scripts/solid_trail.gdshader")
			if uses_projected_highway() and not recording: m.render_priority=-4
			m.set_shader_parameter("source_art",source_visual)
			m.set_shader_parameter("synk_beam",synk_beam)
			m.set_shader_parameter("thin_line",thin_line); m.set_shader_parameter("line_glow",synk_bar_glow(palette))
			m.set_shader_parameter("pill_beam",pill_beam)
			m.set_shader_parameter("band",band)
			m.set_shader_parameter("end_gem",end_gem)
			if game.synk_flat_notes(): m.set_shader_parameter("end_rise",.85)
			m.set_shader_parameter("straight_segments",straight)
			if synk_beam: m.set_shader_parameter("beam_profile",preload("res://assets/synk_mode/trail_profile.png")); m.set_shader_parameter("beam_tone",synk_tone("hold"))
			m.set_shader_parameter("old_ssrg_art",old_source)
			# SKD submits every linked section as its own RenderLongLine call.  Keeping
			# the sections independent also preserves the three l1/l2/l3 alpha layers;
			# a joined/mitered band changes both the corner silhouette and brightness.
			# SYNK mode's wide beam is a single face, so it is joined: every bend is one
			# mitred corner instead of two square-cut pieces meeting.
			m.set_shader_parameter("joined_source",synk_beam)
			m.set_shader_parameter("enhanced_synk",enhanced_synk_long_visuals())
			m.set_shader_parameter("ssrg_line_x_scale",ssrg_art_scale()*1.3 if source_visual else 1.0)
			m.set_shader_parameter("ssrg_ribbon",recorder_slide)
			# notes-5: SKD's LineCutOut shows each node-to-node segment whole once its near node passes 0.5.
			m.set_shader_parameter("segment_reveal",skd_line or band)
			m.set_shader_parameter("tint",trail_color(palette)); m.set_shader_parameter("ssrg_half_width",half_width); return m)
	else:
		var still = note.kind=="hold"
		trail_material=shared("art_trail|%d|%s|%s" % [palette, trail_color(palette), still], func():
			var m=build_asset_material("Hold_Note_Pink",palette,TRAIL_REGION,.85)
			m.set_shader_parameter("projected_ribbon",true)
			m.render_priority=-4 if uses_projected_highway() else 0
			m.set_shader_parameter("tint",trail_color(palette))
			if still:
				m.set_shader_parameter("motion",0.0); m.set_shader_parameter("glow_pulse",0.0)
			return m)
	if split_source:
		for segment in ordered_segments:
			segment.mesh.surface_set_material(0,trail_material)
			var mesh=mesh_node(segment.mesh,parent)
			mesh.set_meta("checkpoint_offset",segment.offset)
	else:
		st.set_material(trail_material); mesh_node(st.commit(),parent)
	if solid:
		make_solid_trail_joints(parent,note,palette,recording,half_width)
	else:
		var edge_material = shared("ribbon_edge|%s" % trail_color(palette), func():
			var m = ShaderMaterial.new(); m.shader = preload("res://scripts/ribbon_edge.gdshader")
			m.render_priority=-3 if uses_projected_highway() else 0
			m.set_shader_parameter("color",trail_color(palette).lightened(.4));m.set_shader_parameter("projected_ribbon",true); return m)
		edge.set_material(edge_material); mesh_node(edge.commit(),parent)
	# Checkpoint dots: glowing beads where the finger must be when they reach the bar.
	if note.has("checkpoints") and not solid:
		var dot_material = shared("bead", func():
			var m = ShaderMaterial.new(); m.shader = preload("res://scripts/ribbon_edge.gdshader")
			m.set_shader_parameter("color",Color("fff4ff")); return m)
		var halo_material = shared("halo|%s" % trail_color(palette), func():
			var m = ShaderMaterial.new(); m.shader = preload("res://scripts/ribbon_edge.gdshader")
			m.set_shader_parameter("color",trail_color(palette).lightened(.55)); return m)
		for offset in note.checkpoints:
			var at = float(offset)
			var dot_position = Vector3(note_x(SynkChart.lane_at(note,note.time+at)),trail_height()+.07,-at*travel_speed()*(-1 if recording else 1))
			var halo_mesh = CylinderMesh.new(); halo_mesh.top_radius=.62*FIT; halo_mesh.bottom_radius=.62*FIT; halo_mesh.height=.02; halo_mesh.radial_segments=24
			var halo = mesh_node(halo_mesh,parent,halo_material); halo.position = dot_position
			var bead_mesh = SphereMesh.new(); bead_mesh.radius=.34*FIT; bead_mesh.height=.24*FIT; bead_mesh.radial_segments=16; bead_mesh.rings=6
			var bead = mesh_node(bead_mesh,parent,dot_material); bead.position = dot_position+Vector3(0,.06,0)
	var end_lane=SynkChart.lane_at(note,note.time+duration)
	var end_cap: MeshInstance3D
	if synk_beam and game.synk_gem_notes():
		# The slide/hold ends on its start note's own gem, smaller, so it reads as the place to let go
		# and not as another note: just wide enough to cover the trail's end (end_gem_scale).
		# Ceramic and Prism wear their tail frames, notched on the side the band comes in.
		end_cap=make_cap(parent,end_lane,duration,palette,recording,1.0,game.synk_notched_gem())
		end_cap.scale=Vector3.ONE*end_gem_scale(half_width,recording)
		end_cap.name="SustainEndCap"
		# The end gem is not the head (which vanishes under the hit flash when the note is hit), so
		# clear that mark: it stays shown the whole way down and covers the beam's end cleanly.
		end_cap.set_meta("ssrg_long_start", false)
	else:
		end_cap=make_tail_cap(parent,end_lane,duration,palette,recording)
		# SYNK mode ends its trail with the same round marker that marks a slide's bends.
		if synk_beam: use_synk_connector(end_cap)
	if solid:
		end_cap.set_meta("solid_trail_joint",true); end_cap.set_meta("checkpoint_offset",duration)

func solid_trail_offsets(note: Dictionary) -> Array:
	# Path anchors add visual continuation caps without changing gameplay judgments.
	var duration=float(note.duration)
	var offsets: Array=[duration] if duration>0 else []
	var checkpoints: Array=note.get("checkpoints",[]).duplicate()
	# Shape anchors bend the ribbon; only timed continuation nodes get caps.
	for value in checkpoints:
		var offset=float(value)
		if not is_finite(offset) or offset<=0 or offset>=duration: continue
		if not offsets.any(func(existing): return is_equal_approx(float(existing),offset)): offsets.append(offset)
	offsets.sort()
	return offsets

# How much larger than the tail cap SYNK mode draws a slide's bend marker and the trail's end:
# a little wider than its thin beam.
# A gem hold or slide ends on its start gem, sized from that gem and the trail: this much wider than the
# trail, never under half the start gem nor over all of it. The trail's end is cut to fit under the gem
# (solid_trail.gdshader end_gem), so none of it shows past the gem at any slant or trail width.
const SYNK_END_GEM_COVER=1.1
const SYNK_END_GEM_LEAST=.5
# How much of its frame each design's gem fills, half width over frame width, and its height over width.
const SYNK_GEM_FACES={"prism_circle":Vector2(.425,.615),"circle":Vector2(.395,.588),"pill":Vector2(.47,.326),"ceramic":Vector2(.494,.347),"prism":Vector2(.494,.347)}
# Half the width and height of the start gem as drawn at the judgment line.
func start_gem_half(recording: bool) -> Vector2:
	var frame: float=212.0*SSRG_UNIT*ssrg_art_scale()
	if recording and game.uses_skd_recorder_surface() and not game.uses_recorder_real_notes():
		return Vector2(.5,.5*116.0/212.0)*frame*RECORDER_CALM_SCALE   # the recorder's flat disc fills its frame
	var face: Vector2=SYNK_GEM_FACES.get(game.synk_note_design,Vector2(.4,.588))
	return Vector2(face.x,face.x*face.y)*frame
func end_gem_scale(half_width: float, recording: bool) -> float:
	return clampf(half_width*SYNK_END_GEM_COVER/start_gem_half(recording).x,SYNK_END_GEM_LEAST,1.0)
const SYNK_CONNECTOR_SCALE=1.6
const SYNK_PILL_CONNECTOR_SCALE=1.12   # the collar frame is the tail's, so its band spans the pill beam exactly
const SYNK_NOTCHED_CONNECTOR_SCALE=.87   # Ceramic and Prism's collars fill their 132 px frame: a little wider than their beam
const SYNK_GLOW_BAR_CONNECTOR_SCALE=.75   # with Glow bar notes: a small bead on the thin line
func use_synk_connector(cap: MeshInstance3D) -> void:
	var tone:Vector3=synk_tone("hold")
	# With Pill notes the marker is a flush collar: a thin cream band lying across the beam,
	# exactly as wide as it (tools/make_synk_pill_connectors.py), so it reads as part of the trail.
	var pill:bool=game.synk_gem_notes()
	var folder: String=game.synk_gem_art_folder()
	var art:Texture2D=load("res://assets/synk_mode/%s/collar.png" % folder) if pill else preload("res://assets/synk_mode/connector.png")
	cap.material_override=shared("synk_connector|%s|%s|%s" % [tone,pill,folder], func():
		var m=ShaderMaterial.new(); m.shader=preload("res://scripts/reference_note.gdshader")
		m.set_shader_parameter("artwork",art); m.set_shader_parameter("approach_glow",false); m.set_shader_parameter("road_lean",game.synk_note_lean())
		m.set_shader_parameter("hue_shift",tone.x); m.set_shader_parameter("saturation_scale",tone.y); m.set_shader_parameter("value_scale",tone.z)
		# Prism Circle's connector is a plain white dot: pure white whatever the song's colours or the
		# Notes brightness.
		if pill and folder=="prism_circle": m.set_shader_parameter("note_brightness_applies",false); m.set_shader_parameter("value_scale",1.0)
		return m)
	var connector_scale: float=SYNK_GLOW_BAR_CONNECTOR_SCALE if game.synk_drawn_note_design() else ((SYNK_NOTCHED_CONNECTOR_SCALE if game.synk_gem_end_art() else SYNK_PILL_CONNECTOR_SCALE) if pill else SYNK_CONNECTOR_SCALE)
	# The pill collar lies across the beam, so it widens and narrows with the Trail width setting.
	if pill: connector_scale*=game.trail_width
	cap.scale=Vector3.ONE*connector_scale
func make_solid_trail_joints(parent: Node3D,note: Dictionary,palette: int,recording: bool,half_width: float) -> void:
	var offsets=solid_trail_offsets(note)
	var material=shared("joint|%s" % trail_color(palette), func():
		var m=ShaderMaterial.new(); m.shader=preload("res://scripts/solid_trail.gdshader")
		m.set_shader_parameter("tint",trail_color(palette)); m.set_shader_parameter("joint",true); return m)
	var disc=PlaneMesh.new(); disc.size=Vector2.ONE*half_width*3.0
	for offset in offsets:
		# The endpoint is the smaller note cap, rather than a second disc beneath it.
		if is_equal_approx(float(offset),float(note.duration)): continue
		if source_long_visuals() or recording:
			var cap=make_tail_cap(parent,SynkChart.lane_at(note,float(note.time)+float(offset)),float(offset),palette,recording)
			cap.name="SlideTurnCap"
			# SYNK mode marks a bend with its own bright round marker, not a smaller copy of the note.
			if game.synk_stage(): use_synk_connector(cap)
			cap.set_meta("solid_trail_joint",true); cap.set_meta("checkpoint_offset",offset)
			continue
		var joint=mesh_node(disc,parent,material)
		joint.set_meta("solid_trail_joint",true); joint.set_meta("checkpoint_offset",offset)
		joint.position=Vector3(note_x(SynkChart.lane_at(note,float(note.time)+offset)),trail_height()+.015,offset*travel_speed()*(1 if recording else -1))

# Flat lines on the highway that follow the SKD projection (position and rail taper).
func canvas_line_material(color: Color, alpha: float) -> ShaderMaterial:
	var m=ShaderMaterial.new(); m.shader=preload("res://scripts/synk_canvas_color.gdshader")
	m.set_shader_parameter("color",Color(color,alpha)); return m
func make_alignment_lines(parent: Node3D, note: Dictionary, palette: int) -> Array:
	# Recording-only rows across the highway at each note's head (and tail) for lining notes up.
	var result: Array = []
	var line_material = canvas_line_material(colors[palette].lightened(.35),.55)
	var offsets = [0.0]
	if note.kind in ["hold","slide"]: offsets.append(float(note.duration))
	for offset in offsets:
		var line_mesh = PlaneMesh.new(); line_mesh.size = Vector2(PAD_HALF_WIDTH*2.0,.07)
		var row = mesh_node(line_mesh,parent,line_material)
		row.position = Vector3(0,.06,offset*travel_speed())
		result.append(row)
	return result

# --- Chart prebuild -------------------------------------------------------------------
# During the loading screen every note of the chart is built once (head, trail mesh, ring,
# materials) and kept hidden. Play then only shows, moves and hides notes, so nothing is
# created mid-song and high note speeds cannot cause spawn spikes. Work is done in small
# time-boxed batches per frame, so the loading animation never stalls.
const PREBUILD_BUDGET_MS = 6.0
var prebuilding = false
var prebuild_queue: Array = []
var prebuild_total = 0

func build_note_node(key: String, note: Dictionary, recording = false) -> void:
	# Materials this note creates are animated with the note (only while it's visible),
	# not by the global per-frame list, so hundreds of hidden prebuilt notes cost nothing.
	var first_material = animated_materials.size()
	var node = Node3D.new(); add_child(node)
	var palette = palette_for_kind(str(note.kind))
	if note.kind=="flick": make_flick(node,note,palette,recording)
	else: make_cap(node,float(note.lane),0,palette,recording)
	if note.kind in ["hold","slide"]: make_ribbon(node,note,palette,recording)
	if game.uses_ssrg_gameplay() and not recording and note.has("ssrg_special") and game.ssrg_presentation:
		var head=node.get_child(0)
		var mat=own_material(head)
		mat.set_meta("ssrg_special",int(note.ssrg_special));mat.set_meta("ssrg_item",int(note.get("ssrg_item",0)))
		mat.set_shader_parameter("artwork",game.ssrg_presentation.special_art(int(note.ssrg_special),int(note.get("ssrg_item",0)),0.0))
		# SKD draws special notes larger (UpdateNotePosition / RenderNote): Superstar 1.1x, item notes
		# ItemLv1NoteSize 1.2x and ItemLv2NoteSize 1.5x. Imported SSRG songs only.
		if game.ssrg_imported_run(): head.scale*=float(SKD_SPECIAL_SCALE.get(int(note.ssrg_special),1.0))
	if note.has("variant") and not recording: game.variants.decorate(self,node,note)
	# The recorder marks a "go wild" note with a gold star beside its head (as the editor's timeline).
	var wild_mark = SynkWildScenes.of(note)
	if recording and wild_mark != "": game.variants.add_badge(self,node,"star",float(note.lane),0.0,.5,SynkWildScenes.TINTS[wild_mark],Vector2(.62,.3))
	var lines: Array = []
	if recording: lines = make_alignment_lines(node,note,palette)
	var signature = (hash(note) if recording or game.mode=="record" else 0)^hash([game.note_speed,game.ssrg_note_speed() if game.ssrg_playable_run else 0,game.note_shape,game.gameplay_note_size(),game.trail_style,game.uses_ssrg_gameplay(),game.ssrg_skin(),game.uses_skd_recorder_surface(),game.uses_even_correct_view(),game.note_travel_seconds()])
	if uses_projected_highway() and not recording:
		for child in node.get_children():
			if child is GeometryInstance3D:
				child.extra_cull_margin=TRACK_LENGTH+SSRG_STAGE_DISTANCE
				# Native batch order: heads 20,000,000-100*Id; lines
				# 10,000,000-100*Id. Farther notes draw first on this flat canvas.
				child.sorting_offset=-ssrg_note_order(note,float(child.get_meta("checkpoint_offset",0.0)))+(.5 if child.has_meta("variant_mark") else 0.0)
	var own_materials: Array = []
	for ref in animated_materials.slice(first_material):
		var m = ref.get_ref()
		if m and not m.has_meta("shared"): own_materials.append(ref)
	var keep_shared = animated_materials.slice(first_material).filter(func(ref): return ref.get_ref() != null and ref.get_ref().has_meta("shared"))
	animated_materials.resize(first_material); animated_materials.append_array(keep_shared)
	notes[key] = {"node":node,"signature":signature,"lines":lines,"held":false,"prebuilt":false,"materials":own_materials}
	if game.mode=="record" and not uses_projected_highway(): orient_recorder_note(node)

func ssrg_note_order(note: Dictionary, offset: float = 0.0) -> float:
	for point in note.get("ssrg_orders",[]):
		if point is Dictionary and is_equal_approx(float(point.get("offset",-1)),offset): return float(point.get("order",0))
	return float(note.get("ssrg_order",float(note.time)+offset))

func begin_prebuild() -> void:
	clear_notes()
	build_chords()
	prebuild_queue = range(game.live.size())
	prebuild_total = prebuild_queue.size()
	prebuilding = prebuild_total > 0

func step_prebuild() -> void:
	if not prebuilding: return
	var start = Time.get_ticks_usec()
	while not prebuild_queue.is_empty() and (Time.get_ticks_usec() - start) < PREBUILD_BUDGET_MS * 1000.0:
		var i: int = prebuild_queue.pop_front()
		if i >= game.live.size(): continue
		var key: String = game.live[i].key
		if notes.has(key): continue
		build_note_node(key, game.live[i].note)
		notes[key].node.visible = false; notes[key].prebuilt = true
	if prebuild_queue.is_empty(): prebuilding = false

func prebuild_progress() -> float:
	if prebuild_total <= 0: return 1.0
	return 1.0 - float(prebuild_queue.size()) / float(prebuild_total)

# The note-look part of each note's signature, computed once per frame.
var look_signature = 0
var look_signature_frame = -1
func sync_note(key: String, note: Dictionary, visible_keys: Dictionary, recording = false, freeze_time: float = -1.0, held = false) -> void:
	var tail = float(note.time)+float(note.duration)
	var visible_time=freeze_time if freeze_time>=0 else render_time()
	if freeze_time<0:
		if recording:
			if note.time>visible_time or visible_time-tail>game.note_travel_seconds(): return
		elif note.time-visible_time > game.note_travel_seconds() or (visible_time-tail)*travel_speed()>5: return
	visible_keys[key] = true
	if look_signature_frame != Engine.get_process_frames():
		look_signature_frame = Engine.get_process_frames()
		look_signature = hash([game.note_speed,game.ssrg_note_speed() if game.ssrg_playable_run else 0,game.note_shape,game.gameplay_note_size(),game.trail_style,game.uses_ssrg_gameplay(),game.ssrg_skin(),game.uses_skd_recorder_surface(),game.uses_even_correct_view(),game.note_travel_seconds()])
	var signature = (hash(note) if recording or game.mode=="record" else 0)^look_signature
	if notes.has(key) and notes[key].signature != signature:
		notes[key].node.queue_free(); notes.erase(key)
	if not notes.has(key): build_note_node(key, note, recording)
	notes[key].node.visible = true
	# As in SKD, being held changes nothing on the note: its head, connectors and trail slide on through the
	# judgment line until the end has passed it (sustain_passed).
	if held: notes[key].head_hit=true
	notes[key].held = held
	for alignment_line in notes[key].lines: alignment_line.visible = game.note_lines
	notes[key].node.position.z = (visible_time-float(note.time))*travel_speed()
	if recording: notes[key].node.position.z *= -1
	elif not held and modifier_hides(notes[key].node.position.z): notes[key].node.visible = false
	if note.kind=="flick":
		var sprite = notes[key].node.get_node_or_null("AnimatedFlick") as MeshInstance3D
		if sprite:
			# Ping-pong the six frames (1..6..1) on a loop so the chevron keeps bouncing up
			# off the puck and back down all the way to the judgement line.
			var last = FLICK_FRAMES.size() - 1
			var step = posmod(floori((animation_time + float(note.time) * .37) * FLICK_LOOP_STEPS_PER_SECOND), last * 2)
			var frame = step if step <= last else last * 2 - step
			if frame != int(sprite.get_meta("flick_frame", 0)):
				sprite.material_override = flick_frame_material(frame)
				sprite.set_meta("flick_frame", frame)
			return
		# Keep the flat arrow alive with a small glide along the highway. It never lifts
		# toward the camera, so its plane and perspective remain locked to the road.
		var nudge = sin(animation_time*TAU*2.0)*.16
		var pulse01 = .5+.5*sin(animation_time*TAU*2.0)
		var note_z = notes[key].node.position.z
		for arrow in notes[key].node.get_children():
			if not arrow.has_meta("flick_base"): continue
			var fb: Vector3 = arrow.get_meta("flick_base")
			var ax: Vector3 = arrow.get_meta("flick_axis")
			var pos = fb + ax*nudge
			# Lifting the arrow up the track changes its depth, and the SSRG projection scales
			# x by depth. Pre-scale the arrow's x so its projected position stays over the note.
			if uses_projected_highway():
				var q_arrow = ssrg_approach(note_z + pos.z)
				if q_arrow > .0001: pos.x = fb.x * width_at(ssrg_approach(note_z)) / width_at(q_arrow)
			arrow.position = pos
			if arrow.material_override is ShaderMaterial: arrow.material_override.set_shader_parameter("pulse",pulse01)

# Beam sections share the same apex and lane centres as the 2D notes.
func ssrg_beam_lane(lane: float) -> float:
	var slots=maxi(2,game.gameplay_lane_count())
	return roundf(clampf(lane,0,SynkChart.MAX_LANE)/SynkChart.MAX_LANE*(slots-1))*SynkChart.MAX_LANE/(slots-1)
# Original UIPolySprite: apex (0,286), bottom y=-320, width295;
# bottom channel centres are73.75 apart. Use its judgment-plane cross-section.
const SSRG_BEAM_REACH = 520.0*SSRG_UNIT
const SSRG_BEAM_NEAR = 86.0*SSRG_UNIT
func ssrg_beam_center(lane: float) -> float:
	return (lane*12.0/SynkChart.MAX_LANE-6.0)*73.75*(520.0/606.0)*SSRG_UNIT
func ssrg_beam_width() -> float:
	return 295.0*(520.0/606.0)*SSRG_UNIT
var ssrg_beam_release: Dictionary={}
# SYNK mode's lit lane is as wide as a note's face (180 of its 212 px frame), a little inside its edges.
const SYNK_TOUCH_BEAM_WIDTH = 176.0*SSRG_UNIT
var synk_beam_press: Dictionary = {}   # lane -> seconds since the finger touched it
# Where the rail beside the outermost lanes begins, so their light can run right up to it: x its
# inner side on the judgment line, y how high it floats above the road (ssrg_beam.gdshader rail_reach).
const SYNK_RAIL_INNER = 480.0*SSRG_UNIT   # the classic rails' inner line (assets/synk_mode/rail*.png)
const HORIZON_RAIL_HALF = .21   # synk_horizon_floor.gdshader RAIL_TUBE, in lanes
const HORIZON_RAIL_LIFT = .45   # synk_horizon_floor.gdshader RAIL_LIFT
func synk_rail_inner() -> Vector2:
	if game.synk_highway_design=="horizon" and ssrg_theme and ssrg_theme.original_stage:
		return Vector2((ssrg_theme.original_stage.horizon_edge(self)-HORIZON_RAIL_HALF)*SSRG_STEP*width_at(1.0),HORIZON_RAIL_LIFT)
	return Vector2(SYNK_RAIL_INNER,0.0)
func update_finger_beams(delta: float = 0.0) -> void:
	var touches: Array = game.pointers.values() if game.mode=="play" else (game.capture.gestures.values() if game.mode=="record" and game.capture else [])
	var ssrg=game.uses_skd_stage()
	if ssrg and game.mode=="paused": return
	var pressed:Dictionary={}
	if ssrg and game.countdown<=0:
		for touch in touches:
			var lane=ssrg_beam_lane(SynkCapture.lane(touch.position.x))
			if game.ssrg_playable_run and touch.has("ssrg_channel"):
				if int(touch.ssrg_channel)<0 or touch.get("ssrg_ended",false):continue
				lane=float(touch.ssrg_channel)*SynkChart.MAX_LANE/12.0
			elif game.ssrg_playable_run and touch.has("world") and not game.ssrg_touch_lane(touch.world,lane): continue
			pressed[clampi(roundi(lane*12.0/SynkChart.MAX_LANE),0,12)]=lane
	for i in finger_beams.size():
		var beam: MeshInstance3D = finger_beams[i]
		# Reuse one mesh per view; rebuild only when switching view/lane layout.
		# SYNK mode's lit lane lies on the lane itself and runs to the road's own vanishing point.
		var synk=ssrg and game.synk_art()
		var beam_width=SYNK_TOUCH_BEAM_WIDTH*ssrg_art_scale() if synk else ssrg_beam_width()
		var signature=hash([game.gameplay_lane_count(),game.gameplay_note_size(),beam_width,synk]) if ssrg else (-2 if uses_projected_highway() else -1)
		if beam.get_meta("layout",-99)!=signature:
			var mesh=PlaneMesh.new()
			var near=SSRG_BEAM_NEAR if uses_projected_highway() else JUDGMENT_DEPTH*.5
			var reach=(SSRG_STAGE_DISTANCE if synk else SSRG_BEAM_REACH) if uses_projected_highway() else 58.0
			mesh.size=Vector2(beam_width*(1.15 if synk else 1.0) if ssrg else NOTE_WIDTH,reach+near)
			beam.mesh=mesh; beam.position.z=(near-reach)*.5
			beam.material_override=ssrg_finger_beam_material.duplicate() if ssrg else finger_beam_material
			beam.extra_cull_margin=SSRG_STAGE_DISTANCE if ssrg else 0.0
			beam.set_meta("layout",signature)
		if ssrg:
			var age=float(ssrg_beam_release.get(i,SsrgCurves.BEAM_RELEASE_SECONDS))
			if pressed.has(i):
				if age>0.0 or not synk_beam_press.has(i): synk_beam_press[i]=0.0
				else: synk_beam_press[i]+=delta
				age=0.0;beam.position.x=note_x(pressed[i])*width_at(1.0) if synk else ssrg_beam_center(pressed[i])
			else:
				age+=delta; synk_beam_press[i]=float(synk_beam_press.get(i,10.0))+delta
			ssrg_beam_release[i]=age
			var alpha=SsrgCurves.beam_alpha(age) if game.mode in ["play","record"] and game.countdown<=0 else 0.0
			beam.material_override.set_shader_parameter("release_alpha",alpha)
			for parameter in ["tint","intensity"]: beam.material_override.set_shader_parameter(parameter,ssrg_finger_beam_material.get_shader_parameter(parameter))
			# SYNK mode: the lit lane, in the hit flash's colour, in place of the column.
			if synk: beam.material_override.set_shader_parameter("tint",element_color("beams",synk_toned("stage",Color("ffb43c"))))
			beam.material_override.set_shader_parameter("synk_glow",synk)
			if synk:
				beam.material_override.set_shader_parameter("beam_half_width",beam_width*.5)
				var rail=synk_rail_inner()
				beam.material_override.set_shader_parameter("rail_side",-1.0 if i==0 else (1.0 if i==finger_beams.size()-1 else 0.0))
				beam.material_override.set_shader_parameter("rail_reach",rail.x)
				beam.material_override.set_shader_parameter("rail_lift",rail.y)
				beam.material_override.set_shader_parameter("ssrg_beam_reach",SSRG_STAGE_DISTANCE)
				beam.material_override.set_shader_parameter("press_age",float(synk_beam_press.get(i,10.0)))
				beam.material_override.set_shader_parameter("bar_half",ssrg_theme.original_stage.judgment_bar_half(self) if ssrg_theme and ssrg_theme.original_stage else 1.08)
			beam.visible=alpha>0.0
			continue
		beam.visible=i<touches.size()
		if beam.visible:
			var lane=SynkCapture.lane(touches[i].position.x)
			beam.position.x=ssrg_beam_center(ssrg_beam_lane(lane)) if ssrg else clampf(lane_world_x(roundf(lane)),-BEAM_MAX_X,BEAM_MAX_X)

# fade=false keeps the note fully visible (missed holds stay gray and scroll past).
func fade_missed_slide(key: String, age: float, fade_out: bool = true) -> void:
	if source_long_visuals():
		for mesh in notes[key].node.get_children():
			if not mesh is GeometryInstance3D: continue
			var mat=own_material(mesh)
			if mat is ShaderMaterial:
				var successful_head=mesh.get_meta("ssrg_long_start",false) and notes[key].get("head_hit",false)
				mat.set_shader_parameter("source_tint",Color.WHITE if successful_head else SsrgNotes.MISSED_TINT)
				mat.set_shader_parameter("desaturate",0.0);mat.set_shader_parameter("ghost_fade",1.0)
		return
	var gray=clampf(age/.16,0,1)
	var fade=1.0-smoothstep(.40,.9,age) if fade_out else 1.0
	for mesh in notes[key].node.get_children():
		if not mesh is GeometryInstance3D: continue
		var mat: Material=own_material(mesh)
		if mat is ShaderMaterial:
			mat.set_shader_parameter("desaturate",gray)
			mat.set_shader_parameter("ghost_fade",fade)
			mat.set_shader_parameter("motion",0.0)
			mat.set_shader_parameter("glow_pulse",0.0)
		elif mat is StandardMaterial3D:
			mat.emission_enabled=false
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color=Color(.42,.44,.5,fade)

func highway_angle() -> float:
	return clampf(float(game.highway_angle) if game else -CAMERA_PITCH,MIN_ANGLE,MAX_ANGLE)

func camera_rest_position() -> Vector3:
	var to_bar = deg_to_rad(highway_angle()+BAR_BELOW_CENTER)
	return Vector3(0,BAR_DISTANCE*sin(to_bar),BAR_DISTANCE*cos(to_bar))

func shake_on_miss() -> void:
	# Repeated misses refresh the short shake without increasing its strength.
	if game.uses_ssrg_gameplay():
		if miss_shake_remaining<=0:miss_shake_remaining=.3
	else:miss_shake_remaining = .22

func animate_miss_shake(delta: float) -> void:
	if game.mode=="paused": return
	if game.uses_ssrg_gameplay():
		if game.mode!="play" or game.countdown>0 or (game.stage_intro and game.stage_intro.running()):miss_shake_remaining=0
		if miss_shake_remaining>0:
			ssrg_shake_x=(1.0 if ssrg_shake_x<0 else -1.0)*20.0*SSRG_UNIT*(miss_shake_remaining/.3)
			miss_shake_remaining=maxf(0,miss_shake_remaining-delta)
		else:ssrg_shake_x=0
		apply_camera(Vector3(-ssrg_shake_x,0,0))
		# effects-7: a miss shakes only the gameplay layer, as SKD's MainPanel/objects.
		if ssrg_theme: ssrg_theme.hold_backgrounds_still(-ssrg_shake_x if game.ssrg_playable_run else 0.0)
		return
	ssrg_shake_x=0
	if game.mode!="play" or (game.stage_intro and game.stage_intro.running()): miss_shake_remaining=0
	miss_shake_remaining=maxf(0,miss_shake_remaining-delta)
	var strength=miss_shake_remaining/.22
	var phase=(.22-miss_shake_remaining)*90.0
	# The loading card fades away over a stationary highway. No entrance zoom.
	apply_camera(Vector3(sin(phase)*.065,sin(phase*1.3)*.025,0)*strength)

# Loading-to-play handoff. As the loading card glides away, the whole stage draws in from the
# judgment line out to the horizon: a pure depth wipe on ssrg_reveal_from (the chart-progress
# threshold notes/rails/road all honour). Camera, projection and node positions never move, so
# input stays perfectly aligned. Starts at 1.0 (only the line shows) and eases to the resting
# reveal (0.5 in SKD play, behind the album cover).
func stage_reveal_from(rest: float) -> float:
	var intro = game.stage_intro if game else null
	if intro == null or not intro.running(): return rest
	# The loading background has already crossfaded away before this clock begins,
	# so every frame of the road-and-rails depth wipe is visible behind the flying art.
	# Interpolate the projected depth, not chart progress: SSRG's p^6 projection would
	# otherwise reveal most of the visible highway in only a few frames and look like a pop.
	var a = float(intro.reveal_part(0.0, 0.90))
	if even_view():
		var rest_depth=lerpf(EVEN_FAR_SCALE,1.0,rest)
		return inverse_lerp(EVEN_FAR_SCALE,1.0,lerpf(1.0,rest_depth,a))
	var power=approach_power()
	var projected=lerpf(1.0,pow(rest,power),a)
	return pow(projected,1.0/power)

# SKD keeps drawing a whole hold or slide, judged or missed, until its end is this far past the judgment line
# (UpdateViewNotes: Note.End once the judged end's Pos01 is over 1.025), just off the bottom of the screen.
const SUSTAIN_PASSED = .025
func sustain_passed(note: Dictionary) -> bool:
	return render_time()>float(note.time)+float(note.duration)+SUSTAIN_PASSED*game.note_travel_seconds()
func finishing_sustain(entry: Dictionary) -> bool:
	return entry.done and entry.started and entry.note.kind in ["hold","slide"] and not entry.has("missed_at") and not sustain_passed(entry.note)

# A missed sustain remains visible until its tail exits, even after judgment retires it.
func first_visible_play_index() -> int:
	while play_render_cursor<game.live.size():
		var entry: Dictionary=game.live[play_render_cursor]
		if not entry.done: break
		if entry.note.kind in ["hold","slide"] and entry.has("missed_at"):
			if not sustain_passed(entry.note): break
		if finishing_sustain(entry): break
		play_render_cursor+=1
	return play_render_cursor

var shown_keys: Dictionary = {}
var ssrg_animation_frame=-1
func animate_ssrg_notes() -> void:
	if not source_long_visuals(): ssrg_animation_frame=-1;return
	var beat=fposmod((render_time()-game.chart_offset())*game.chart_bpm()/60.0,1.0)
	var frame=SsrgNotes.frame_index(beat)
	if frame==ssrg_animation_frame: return
	ssrg_animation_frame=frame
	var alive: Array = []
	for ref in ssrg_note_materials:
		var mat=ref.get_ref()
		if mat==null: continue
		alive.append(ref)
		if mat.has_meta("ssrg_special") and game.ssrg_presentation:
			mat.set_shader_parameter("artwork",game.ssrg_presentation.special_art(int(mat.get_meta("ssrg_special")),int(mat.get_meta("ssrg_item",0)),beat))
		elif mat.has_meta("ssrg_palette"):
			var palette=int(mat.get_meta("ssrg_palette"))
			mat.set_shader_parameter("artwork",ssrg_cap_artwork(palette,bool(mat.get_meta("ssrg_tail")),beat,str(mat.get_meta("ssrg_skin",""))))
	ssrg_note_materials=alive

# Lights the recorder's channel under each finger that is drawing a note, then fades it.
func update_recorder_channels(delta: float, recording_now: bool) -> void:
	if recorder_channels == null: return
	recorder_channels.visible = recording_now
	if lane_markers: lane_markers.visible = not recording_now
	if not recording_now: return
	if recorder_lit.size() != SynkChart.LANES: recorder_lit.resize(SynkChart.LANES)
	var held: Dictionary = {}
	if game.capture:
		for g in game.capture.gestures.values():
			var lane = clampf(SynkCapture.lane(g.position.x)+float(g.get("lane_shift",0)),0,SynkChart.MAX_LANE)
			held[roundi(lane*12.0/SynkChart.MAX_LANE)] = true
	if game.get("flash") != null and float(game.flash) > .6 and game.get("flash_lane") != null:
		held[clampi(int(game.flash_lane),0,12)] = true
	for i in SynkChart.LANES:
		recorder_lit[i] = 1.0 if held.has(i) else maxf(0.0, recorder_lit[i]-delta*4.0)
	recorder_channel_material.set_shader_parameter("lit",recorder_lit)

func _process(delta: float) -> void:
	if game==null: return
	step_prebuild()
	watch_stage_look()
	step_warmup()
	if rail_atmosphere:
		if uses_projected_highway(): rail_atmosphere.visible = false
		else: rail_atmosphere.update(delta)
	var in_play = game.mode=="play" or (game.mode=="paused" and game.paused_mode=="play")
	var recording_now = game.mode=="record" or (game.mode=="paused" and game.paused_mode=="record")
	# SKD has no editor grid: in SKD view, show SYNK's guides only while correcting a take.
	recorder_guides.visible = (recording_now and not game.uses_skd_recorder_surface()) or (in_play and bool(extras_setting("lane_hints", true)) and not (ssrg_theme and ssrg_theme.active) and not (concept_theme and concept_theme.active))
	if guide_material: guide_material.set_shader_parameter("color",Color(Color("f4f1ea"),.10) if recording_now else Color(Color("777bd5"),.3))
	if recorder_guides.visible: layout_recorder_guides()
	update_recorder_channels(delta,recording_now and not game.uses_skd_recorder_surface())
	update_play_aids(delta)
	update_multiplier_wave(delta)
	update_wild(delta)
	animate_miss_shake(delta)
	update_cover_backdrop()
	laser_streaks.update()
	animate_effects(delta)
	var visible_keys = {}
	for beam in active_beams: beam.visible = false
	update_finger_beams(delta)
	if (game.mode=="play" or (game.mode=="paused" and game.paused_mode=="play")) and game.countdown<=0:
		for i in range(first_visible_play_index(),game.live.size()):
			if game.live[i].note.time>render_time()+game.note_travel_seconds(): break
			if not game.live[i].done:
				var held = game.live[i].started and game.live[i].note.kind in ["hold","slide"]
				sync_note(game.live[i].key,game.live[i].note,visible_keys,false,-1.0,held)
				animate_variant(game.live[i],visible_keys)
				if game.live[i].started and game.live[i].note.kind=="slide" and not game.uses_ssrg_gameplay():
					var lane = SynkChart.lane_at(game.live[i].note,render_time())
					var beam = active_beams[clampi(roundi(lane),0,SynkChart.MAX_LANE)]
					beam.position=touch_hit_position(lane,int(game.live[i].pointer))+Vector3(0,.045,0); beam.visible = true
					var pulse = .5+.5*sin(animation_time*TAU*3.0)
					beam.get_child(0).scale = Vector3(1+pulse*.12,.9+pulse*.25,1)
					beam.get_child(0).material_override.set_shader_parameter("opacity",.45+pulse*.3)
			elif finishing_sustain(game.live[i]):
				sync_note(game.live[i].key,game.live[i].note,visible_keys,false,-1.0,true)
				animate_variant(game.live[i],visible_keys)
			elif game.live[i].note.kind in ["hold","slide"] and game.live[i].has("missed_at") and not sustain_passed(game.live[i].note):
				# A missed hold or slide turns gray and keeps travelling down the highway until it leaves.
				var key: String=game.live[i].key
				sync_note(key,game.live[i].note,visible_keys)
				if notes.has(key) and visible_keys.has(key):
					fade_missed_slide(key,maxf(0,game.song_time-float(game.live[i].missed_at)),false)
		# Chart-only markers (a lane-shift warning band) ride the highway too.
		for entry in game.variant_decor:
			if float(entry.note.time)>render_time()+game.note_travel_seconds(): break
			sync_note(entry.key,entry.note,visible_keys)
			animate_variant(entry,visible_keys)
	animate_ssrg_notes()
	if game.mode=="record" or (game.mode=="paused" and game.paused_mode=="record"):
		if game.overdub:
			for i in game.document.notes.size():
				if game.arranging: sync_note("record"+str(i),game.document.notes[i],visible_keys,true)
				elif game.ghost_recording:
					var key="ghost"+str(i)
					sync_note(key,game.document.notes[i],visible_keys)
					if notes.has(key) and visible_keys.has(key): style_record_ghost(notes[key].node)
		for i in game.capture.notes.size(): sync_note("captured"+str(i),game.capture.notes[i],visible_keys,true)
		for id in game.capture.gestures:
			sync_note("gesture"+str(id),recording_preview(game.capture.gestures[id]),visible_keys,true)
	# Only notes shown last frame can need hiding now, so this stays cheap on long charts.
	for key in shown_keys:
		if visible_keys.has(key) or not notes.has(key): continue
		# Prebuilt chart notes are kept and hidden; anything built on the fly is freed.
		if notes[key].get("prebuilt", false): notes[key].node.visible = false
		else: notes[key].node.queue_free(); notes.erase(key)
	shown_keys = visible_keys

func animate_variant(entry: Dictionary, visible_keys: Dictionary) -> void:
	if not entry.note.has("variant") or not visible_keys.has(entry.key) or not notes.has(entry.key): return
	game.variants.animate(self,notes[entry.key].node,entry)

# A stationary touch emits no drag events. Advance its visual tail using the song
# clock, without changing captured notes, gesture classification or saved timing.
# Only build the visible portion so a minute-long hold stays cheap to render.
func recording_preview(gesture: Dictionary) -> Dictionary:
	var preview: Dictionary=gesture.note.duplicate(true)
	var now=maxf(float(preview.time)+float(preview.duration),render_time())
	preview.duration=now-float(preview.time)
	if preview.kind=="slide":
		preview.path.append({"offset":preview.duration,"lane":clampf(SynkCapture.lane(gesture.position.x)+float(gesture.get("lane_shift",0)),0,SynkChart.MAX_LANE)})
	var start=maxf(float(preview.time),now-game.note_travel_seconds())
	if start>float(preview.time):
		var start_lane=SynkChart.lane_at(preview,start)
		var shift=start-float(preview.time)
		var path: Array=[{"offset":0.0,"lane":start_lane}]
		for point in preview.path:
			if float(point.offset)>shift: path.append({"offset":float(point.offset)-shift,"lane":point.lane})
		preview.path=path if preview.kind=="slide" else []
		preview.time=start; preview.duration=now-start; preview.lane=start_lane
	return preview

func style_record_ghost(node: Node3D) -> void:
	for mesh in node.get_children():
		if not mesh is MeshInstance3D: continue
		var mat: Material=own_material(mesh)
		if mat is ShaderMaterial:
			mat.set_shader_parameter("ghost_fade",.32)
			mat.set_shader_parameter("glow_pulse",0.0)
		elif mat is StandardMaterial3D:
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color.a=.32; mat.emission_enabled=false
