extends Node3D
# Shared gameplay stage using the recovered SSRG artwork and 2D projection.
#   - the song's photo at full brightness behind a see-through track with solid white rails
#   - grey target rings on the chart's lanes that turn white as a note arrives
#   - a thin light line up each lane while a finger holds it
#   - ordinary hits use the original 11-frame A sequence at 33 frames per second
# Play and the recorder share this visual surface; the recorder still owns its
# capture, correction, take, and history behavior.
# Packaged NoteCoolbomb / NoteCoolbomb_Star: Current 0..11 at 33 frames/s.
# Frame 11 is the terminal hide boundary, not a twelfth image.
const HIT_FPS = 33.0
const HIT_LIFE = 11.0/HIT_FPS
const HOLD_RETRIGGER = HIT_LIFE*.3
# SYNK's sparks play slower than the flash, drifting up and fading over about half a second.
const SPARK_FPS = 18.0
const SPARK_LIFE = 10.0/SPARK_FPS
# The sparks are drawn live by this shader, so they glide every frame (tools/make_synk_mode_art.py
# keeps the same sparks in its hit_* preview frames).
const SPARK_SHADER = preload("res://scripts/synk_hit_sparks.gdshader")
var world: Node3D
var hit_pool: Array = []
var hits: Array = []
# A flick's hit is the ordinary Effect_A flash, kept on the judgment bar like a tap, plus a
# spray of short spark streaks flung up and out from the bar so the impact reads as an
# explosive splash in the flick's up direction.
var flick_sparks: Array = []
const FLICK_SPARK_LIFE = .3   # the longest a spark lives; each one picks its own, shorter or equal
const FLICK_SPARK_COUNT = 13   # halved: half as many shards
const SYNK_FLICK_SPARK_COUNT = 8   # SYNK mode: a few streaks
const FLICK_SPARK_SHADER = preload("res://scripts/flick_spark.gdshader")
const FLICK_RISE_SHADER = preload("res://scripts/flick_rise.gdshader")
# SYNK mode draws its hit quad this much larger than SSRG's, room for the note-sized core...
const SYNK_HIT_SCALE = 1.5
# ...and draws SSRG's flash itself (ssrg_hit.gdshader "procedural") at exactly SSRG's size in it.
const SYNK_FLARE_SCALE = 1.0/SYNK_HIT_SCALE
# SYNK mode's saved flash frames are drawn at this share of the hit quad (as before the shader).
const SYNK_FRAMES_SCALE = .7
# false: SYNK mode plays its saved flash frames; true: the shader-drawn impact.
const SYNK_PROCEDURAL_HITS = false
# true: SYNK mode plays SSRG's own hit effect as SSRG's IngameRenderer does (ssrg_exact): Effect_A
# in its own cyan, one per channel, rewound by each hit and by a held note past .3 of its run.
# false: SYNK's own look (saved frames or shader, note-sized core, lane-held shards).
const SYNK_SSRG_HITS = true
const ROAD_HIT = preload("res://scripts/road_hit.gdshader")
const ROAD_POOL_SIZE = 32
# SYNK's own hit styles (Settings > Hit effects > Hit style), drawn on the road. They keep SKD's
# lanes, starts and rewinds; only their pictures run on their own clock, so a held lane's
# rewinds never flicker. All share scripts/hit_pieces.gdshaderinc.
const HIT_LOOKS = {
	"splash": preload("res://scripts/splash_hit.gdshader"),
	"lotus": preload("res://scripts/lotus_hit.gdshader"),
	"hole": preload("res://scripts/hole_hit.gdshader"),
	"equalizer": preload("res://scripts/equalizer_hit.gdshader"),
}
const LOOK_LIFE = .42
const LOOK_CROSSING = .42   # how strong a hit is on a lane a slide only passes through
const LOOK_THROWS = [Vector2(0,1), Vector2(1,.25), Vector2(0,-.35), Vector2(-1,.25)]   # a flick's up, right, down, left
const ROAD_IMPACT_SCALE = 1.75
var road_mesh: ArrayMesh

func road_hits() -> bool:
	return world.uses_projected_highway() and not (world.game.uses_ssrg_gameplay() and world.game.ssrg_imported_run())
# SYNK mode with SSRG's hits: SSRG's per-channel Effect_A behaviour, as its IngameRenderer does.
# SYNK mode's flash art: "" plays SSRG's own Effect_A exactly; a set name instead loads 11 frames of
# the same rhythm (5:3, black = clear) from assets/ssrg/hit_sets/<name>/Effect_A_01..11.png, played
# by the same per-lane logic. Per set: scale, how much larger than SSRG's flash it is drawn (to cover
# the same footprint), and extras, the replica embellishments (an oval haze, a swirl over the note,
# opening on its brightest frame). gold_gem (warm gold, crystal shards) matches the Pill gems.
const SYNK_HIT_SETS = {
	"water_bloom_bright": {"scale": 1.35, "extras": true},
	"gold_gem": {"scale": 1.5, "extras": false},
}
const SYNK_HIT_SET = "gold_gem"
func synk_set_extras() -> bool: return bool(SYNK_HIT_SETS.get(synk_hit_set, {}).get("extras", true))
func synk_set_scale() -> float: return float(SYNK_HIT_SETS.get(synk_hit_set, {}).get("scale", SYNK_SET_ORB_SCALE))
var synk_hit_set = ""
var synk_set_frames: Array[Texture2D] = []
func use_synk_hit_set(set_name: String) -> void:
	synk_hit_set = set_name; synk_set_frames.clear()
	if set_name == "": return
	for index in range(1,12):
		var path="res://assets/ssrg/hit_sets/%s/Effect_A_%02d.png" % [set_name, index]
		if ResourceLoader.exists(path): synk_set_frames.append(load(path))
	if synk_set_frames.size() != 11: synk_set_frames.clear()
func ssrg_exact() -> bool:
	return SYNK_SSRG_HITS and world.game.synk_art() and not road_hits()
# SKD's per-lane hold and slide flashes (IngameRenderer.RenderCoolbomb / RenderLongCoolbombTouch):
# one flash per lane; a held note's flash rewinds to its start once past .3 of its run (0.1 s; the
# legacy NoteCoolbomb clip is 12 frames over 0.333 s); it sits on the lane under the finger
# (touch AutoAimChannelId, else the lane the touch began on); entering another lane restarts that
# lane's flash while the old one plays out; letting go lets it play out where it is. Every SSRG-stage
# run works this way: imported SSRG songs, SYNK's own songs and SYNK mode (its road hits keep their art).
func skd_channel_hits() -> bool:
	return ssrg_exact() or world.game.uses_ssrg_gameplay()
# SKD's flash art and colour (Effect_A's own cyan for every note): imported songs and SYNK mode's
# replica. SYNK's own songs keep their look (note colours), only the behaviour is SKD's.
func skd_hit_look() -> bool:
	return ssrg_exact() or (world.game.ssrg_imported_run() and world.game.uses_ssrg_gameplay() and not world.game.synk_art())
func synk_hit_look() -> bool:
	return world.game.synk_art() and not SYNK_SSRG_HITS
var active = false
var countdown_sweep_number = -1
var countdown_sweep_step = -1
var countdown_sweep_tail = 0.0
var countdown_sweep_hue = -1.0
var countdown_sweep_color = Color.WHITE
var original_stage: Node3D
var source_background: Node3D
var background_bank:Array=[]
var imported_frames: Array[Texture2D] = []
var special_frames: Array[Texture2D] = []
var synk_frames: Array[Texture2D] = []
# The same flash in two parts: its bloom alone and its sparks alone. A held or slide-crossing
# flash plays its bloom back and forth while its sparks fly on and fade away.
var synk_core_frames: Array[Texture2D] = []

func _ready() -> void:
	use_synk_hit_set(SYNK_HIT_SET)
	for index in range(1,12):
		var path="res://assets/ssrg/imported/Effect_A_%02d.png" % index
		if ResourceLoader.exists(path): imported_frames.append(load(path))
		var special_path="res://assets/ssrg/imported/Effect_B_%02d.png" % index
		if ResourceLoader.exists(special_path): special_frames.append(load(special_path))
		# SYNK mode's own flash, same frame count and rhythm (tools/make_synk_mode_art.py).
		var synk_path="res://assets/synk_mode/hit_%02d.png" % index
		if ResourceLoader.exists(synk_path): synk_frames.append(load(synk_path))
		var core_path="res://assets/synk_mode/hit_core_%02d.png" % index
		if ResourceLoader.exists(core_path): synk_core_frames.append(load(core_path))
	original_stage=preload("res://scripts/ssrg_stage.gd").new(); add_child(original_stage)
	source_background=preload("res://scripts/ssrg_background.gd").new();add_child(source_background);source_background.configure(0)
	background_bank.append(source_background)
	for profile in range(1,4):
		var background=preload("res://scripts/ssrg_background.gd").new();add_child(background);background.configure(profile);background.hide();background_bank.append(background)
	refresh()

func refresh() -> void:
	active = world.game.uses_skd_stage()
	visible = active
	if original_stage:
		original_stage.configure(world)
		for child in get_children():
			# SYNK mode's backdrop is a plain Node with nothing to hide.
			if child != original_stage and child != source_background and "visible" in child: child.visible=false
	if source_background:source_background.visible=active and world.game.countdown<=0
	if world.cover_material:
		world.cover_material.set_shader_parameter("photo", active)
		# hud-5/hud-15: only an imported SSRG run uses SKD's static photo and fever clips.
		var imported: bool = active and world.game.ssrg_imported_run()
		world.cover_material.set_shader_parameter("static_photo", imported)
		world.cover_material.set_shader_parameter("skd_fever_clips", imported)

# --- Hit effects ---------------------------------------------------------------------
func spawn(lane: float, kind: String, sustain_entry: Dictionary, pointer_id: int, direction: int = -1, crossing: bool = false) -> void:
	# SSRG (IngameRenderer.RenderCoolbomb): one Effect_A per channel (NoteCoolbombs[channel]); a
	# new hit rewinds that channel's flash rather than adding another.
	var exact = skd_channel_hits()
	var replica = ssrg_exact()   # SYNK mode's replica frames, swirl and Effect_A cyan
	var channel = flash_lane_index(world.note_x(lane)) if exact else -1
	if exact:
		for i in range(hits.size()-1,-1,-1):
			var old: Dictionary = hits[i]
			if int(old.get("channel",-1)) != channel: continue
			hits.remove_at(i); release(old)
		# A hold or slide head: from now on its touch drives its lane's flash every frame (drive_held_channels).
		if not sustain_entry.is_empty(): drive(sustain_entry, kind, pointer_id)
	# Under a burst of crossings, recycle a fading light in place. Removing
	# entries here would invalidate the reverse iteration in advance_hits.
	var h: Dictionary = {}
	if hit_pool.is_empty() and hits.size() >= ROAD_POOL_SIZE and road_hits():
		for old in hits:
			if old.sustain_entry.is_empty() and (h.is_empty() or old.age > h.age): h = old
	var recycled = not h.is_empty()
	if not recycled: h = hit_pool.pop_back() if not hit_pool.is_empty() else make_hit()
	h.channel = channel; h.open_age = 0.0; h.hold_level = 0.0; h.touch_only = false
	style_hit(h)
	# B belongs to source special event/item notes. Ordinary taps and sustains use A.
	var frames=special_frames if kind=="special" else imported_frames
	# SYNK mode: its own saved flash frames (tools/make_synk_mode_art.py), drawn like SSRG's.
	if kind!="special" and synk_hit_look() and not synk_frames.is_empty() and not SYNK_PROCEDURAL_HITS: frames=synk_frames
	if kind!="special" and replica and not synk_set_frames.is_empty(): frames=synk_set_frames
	h.frames=frames
	h.age = 0.0; h.spark_age = 0.0; h.split = false; h.looping = false; h.pulse = crossing; h.no_sparks = crossing; h.sustain_entry = sustain_entry; h.pointer_id = pointer_id; h.kind = kind
	# Sustains follow their owned physical contact across the judgment line.
	var x=world.note_x(lane)
	# SYNK mode: the flash sits exactly on the note's displayed lane, never snapped to the
	# key grid or moved to the finger.
	var strict = world.game.synk_art()
	if world.game.ssrg_playable_run and not sustain_entry.is_empty() and not strict:x=sustain_finger_x(sustain_entry,world.game.pointers,x)
	h.x = x if strict else lane_flash_x(x); h.placed = false; h.glide_left = GLIDE_AFTER
	# SSRG: the flash sits on its channel, where the channel's Effect_A object stands.
	if exact: h.x = world.note_x(flash_lane_value(channel))
	# Keep the physical lane occupied by this sustain.  SKD starts another Effect_A
	# instance whenever the finger enters a different lane; the older instances keep
	# playing, which makes a fast slide read as a continuous chain of impacts.
	h.last_cross_lane = flash_lane_index(x)
	if h.road:
		h.procedural = false
		h.cover_age = -1.0
		h.spark_node.visible = false
		h.node.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*world.game.hit_size), flash_point(h.x))
		var pitch = synk_lane_width()/world.width_at(1.0)
		var size = minf(pitch,world.SSRG_STEP*1.65)*ROAD_IMPACT_SCALE
		var slope = 1.0-world.EVEN_FAR_SCALE if world.even_view() else world.approach_power()
		h.lane = Vector4(h.x,pitch,size,world.TRACK_LENGTH/(world.SSRG_STAGE_DISTANCE*slope))
		h.material.set_shader_parameter("lane",h.lane)
		var color = lumen_tint(kind) if h.style=="lumen" else hit_tint(kind)
		var recolor = h.style=="lumen" or world.game.hit_color!="" or NOTE_HIT_KEYS.has(kind)
		if (h.style=="ssrg" or HIT_LOOKS.has(h.style)) and world.game.synk_art() and world.game.hit_color=="":
			color = world.synk_toned("stage",SYNK_NOTE_COLORS.tap)
			recolor = true
		h.material.set_shader_parameter("recolor",recolor)
		h.material.set_shader_parameter("tint",color)
		if HIT_LOOKS.has(h.style):
			var way = LOOK_THROWS[direction] if kind=="flick" and direction>=0 and direction<LOOK_THROWS.size() else Vector2.ZERO
			h.material.set_shader_parameter("throw_way",way)
		else: h.material.set_shader_parameter("lumen",h.style=="lumen")
		h.material.set_shader_parameter("seed",randf()*100.0)
		update_road_hit(h,0.0)
		h.node.visible = true
		if not recycled: hits.append(h)
		return
	# SYNK_PROCEDURAL_HITS: the impact drawn live by ssrg_hit.gdshader instead of the frames.
	h.procedural = SYNK_PROCEDURAL_HITS and h.style == "ssrg" and kind != "special" and synk_hit_look()
	h.material.set_shader_parameter("procedural", h.procedural)
	if not frames.is_empty(): h.material.set_shader_parameter("atlas", frames[0])
	# Replica sets fill their frame with haze: faded to an oval so the glow never ends in a box.
	h.material.set_shader_parameter("oval_fade", 1.0 if frames == synk_set_frames and not frames.is_empty() and synk_set_extras() else 0.0)
	h.node.position = flash_point(h.x)
	h.node.rotation = world.camera.rotation
	h.material.set_shader_parameter("opacity", world.game.features.effect("Hit flashes"))
	h.material.set_shader_parameter("frame", 0.0)
	h.material.set_shader_parameter("core_alpha", 1.0)
	h.material.set_shader_parameter("art_scale", (SYNK_FLARE_SCALE if h.procedural else SYNK_FRAMES_SCALE) if synk_hit_look() and kind != "special" else 1.0)
	h.spark_node.visible = false
	h.spark_material.set_shader_parameter("seed", randf() * 100.0)
	if h.procedural:
		h.material.set_shader_parameter("seed", randf() * 100.0)
		h.material.set_shader_parameter("hold", 0.0); h.material.set_shader_parameter("soft", 0.0)
		h.spark_material.set_shader_parameter("count", float(SPARK_COUNT))
	h.hold_level = 0.0
	if h.style == "lumen":
		h.material.set_shader_parameter("tint", lumen_tint(kind))
		h.material.set_shader_parameter("direction", float(direction) if kind == "flick" else -1.0)
		h.material.set_shader_parameter("seed", randf() * 100.0)
		h.material.set_shader_parameter("particles", world.game.features.effect("Particles"))
	# Hit effects page: size, and an optional colour over the source art.
	# Imported SSRG songs draw SKD's coolbomb at its own size (310x186 under def_c_trans 2x, every parent
	# 1x), so the Hit effects size setting does not apply there; it still sizes SYNK's own charts and looks.
	var size_setting = 1.0 if world.game.ssrg_imported_run() and world.game.uses_ssrg_gameplay() and not world.game.synk_art() else world.game.hit_size
	h.node.scale = Vector3.ONE * size_setting * (1.0 if world.game.uses_ssrg_gameplay() else SYNK_HIGHWAY_SCALE) * (SYNK_HIT_SCALE if synk_hit_look() else 1.0)
	# A flash set: drawn larger than SSRG's flash, to cover the same footprint.
	if replica and frames == synk_set_frames and not frames.is_empty(): h.node.scale *= synk_set_scale()
	h.node.rotation = world.camera.rotation
	# SYNK mode: the shards and motes rise inside the note's own lane instead of flying out
	# over its neighbours (synk_hit_sparks.gdshader "spread").
	var spread = 1.0
	if synk_hit_look() and kind != "special":
		var px = 2.0*world.SSRG_UNIT*HIT_SCALE*h.node.scale.x
		spread = clampf(synk_lane_width()*.5*.8/(SPARK_REACH_PX*px), .05, 1.0)
	h.spark_material.set_shader_parameter("spread", spread)
	if h.style == "ssrg":
		# A colour picked on the Hit effects page wins. Imported SSRG songs (like SKD) draw Effect_A's own
		# cyan for every note; SYNK's own charts colour each flash by its note. Special notes keep Effect_B.
		var recolor = world.game.hit_color != "" or (NOTE_HIT_KEYS.has(kind) and not skd_hit_look())
		# SSRG itself draws Effect_A's own cyan for every note; only a picked colour changes it.
		h.material.set_shader_parameter("tint", hit_tint(kind) if recolor else Color.WHITE)
		h.material.set_shader_parameter("recolor", recolor)
		# SYNK mode's flash sets are painted gold: they turn to the song's colours with the stage
		# (the road, rails and judgment bar), unless a colour is picked on the Hit effects page.
		h.material.set_shader_parameter("tone", world.synk_tone("stage") if replica and not recolor and frames == synk_set_frames else Vector3(0, 1, 1))
	stop_cover(h)
	# SYNK mode: the note just hit is covered by a bright core its own size (not a slide
	# crossing a lane, where no note sits).
	if h.style == "ssrg" and synk_hit_look() and NOTE_HIT_KEYS.has(kind): start_cover(h, kind, false)
	# A replica flash set: the hit note is hidden under a swirl of its own size (ssrg_hit "swirl").
	if h.style == "ssrg" and replica and frames == synk_set_frames and not frames.is_empty() and NOTE_HIT_KEYS.has(kind) and synk_set_extras():
		start_cover(h, kind, false); h.swirl = true
		# The hit lands at full strength on the touch frame: the flash opens on its brightest
		# frames instead of building up to them over the next few frames.
		h.age = SYNK_HIT_OPEN_FRAME/HIT_FPS; h.open_age = h.age
		# Sized to the note as drawn on the line (the cover's own size runs wide and tall here).
		h.cover_size *= SWIRL_FIT; h.material.set_shader_parameter("cover_size", h.cover_size)
		h.material.set_shader_parameter("swirl", true)
		h.material.set_shader_parameter("swirl_seed", randf()*TAU)
		h.material.set_shader_parameter("swirl_t", 0.0)
		h.material.set_shader_parameter("cover_tint", Color.from_string(world.game.hit_color, SWIRL_TINT) if world.game.hit_color != "" else SWIRL_TINT)
	h.node.visible = true; hits.append(h)
	# SYNK mode: a flick lights the same hit as every other note, without SSRG's splash.
	if kind == "flick" and not synk_hit_look() and not replica:
		spawn_flick_sparks(h.x, h.node.scale.x)

# SYNK mode's impact core (ssrg_hit.gdshader "cover"): the flash lights a disc the size and
# shape of the note at full strength on the hit frame, holds it for a couple of frames and
# fades it as the bloom builds, so the note is hidden under light the instant it is hit.
# Its radius follows the note itself (note size setting, head or end cap), never the hit
# size setting, and only swells a little past the outline.
const COVER_HOLD = .045
const COVER_FADE = .12
const COVER_SWELL = .08
const SWIRL_LIFE = .34   # as ssrg_hit.gdshader's SWIRL_LIFE
const SWIRL_TINT = Color("57e3ff")
const SWIRL_FIT = Vector2(.78, .6)
const SYNK_SET_ORB_SCALE = 1.35   # replica sets: the flash (its orb) this much larger
const SYNK_HIT_OPEN_FRAME = 2.0   # replica sets: the flash opens on this frame (its brightest)
# Head art 212x116 and end caps 132x72 (highway_3d make_ssrg_cap), as drawn on the line. The
# disc's outline sits a little inside the art's frame; flicks are drawn on the same disc.
const COVER_HEAD = Vector2(212.0, 116.0)
const COVER_TAIL = Vector2(132.0, 72.0)
const COVER_FIT = Vector2(.53, .5)
# ...then drawn this much larger, so its glow spills a little past the note.
const COVER_GROW = 1.15
func start_cover(h: Dictionary, kind: String, tail: bool) -> void:
	var node: Node3D = h.node
	var quad: Vector2 = (node.mesh as QuadMesh).size*node.scale.x
	var note = (COVER_TAIL if tail else COVER_HEAD)*COVER_FIT*COVER_GROW*world.SSRG_UNIT*world.ssrg_art_scale()
	var center = Vector2(.5, .5)
	# The flash floats off the line (flash_point), so it is drawn at another scale and spot than
	# the note: match them on screen, where the player sees them.
	var cam: Camera3D = world.camera
	var on_line = Vector3(float(h.x)*world.width_at(1.0), .13, 0)
	var flash: Vector3 = node.position
	if cam.is_inside_tree() and not cam.is_position_behind(on_line) and not cam.is_position_behind(flash):
		var side = cam.global_transform.basis.x.normalized()
		var at_line = cam.unproject_position(on_line+side)-cam.unproject_position(on_line)
		var at_flash = cam.unproject_position(flash+side)-cam.unproject_position(flash)
		if at_flash.length() > .001:
			var ratio = at_line.length()/at_flash.length()
			note *= ratio
			# UV runs down the quad; screen pixels per flash-plane unit give the offset in UV.
			var offset = (cam.unproject_position(on_line)-cam.unproject_position(flash))/at_flash.length()
			center += Vector2(offset.x/quad.x, offset.y/quad.y)
	h.cover_size = Vector2(note.x/quad.x, note.y/quad.y)
	h.material.set_shader_parameter("cover_size", h.cover_size)
	h.material.set_shader_parameter("cover_center", center)
	h.material.set_shader_parameter("cover_tint", hit_tint(kind))
	h.cover_age = 0.0
	h.material.set_shader_parameter("cover", 1.0)

func stop_cover(h: Dictionary) -> void:
	h.cover_age = -1.0; h.swirl = false
	if h.road: return
	h.material.set_shader_parameter("swirl", false)
	h.material.set_shader_parameter("cover", 0.0)

func advance_cover(h: Dictionary, delta: float, playing: bool) -> void:
	var age = float(h.get("cover_age", -1.0))
	if age < 0.0: return
	if playing: age += delta
	h.cover_age = age
	if h.get("swirl", false):
		h.material.set_shader_parameter("swirl_t", age)
		if age >= SWIRL_LIFE: stop_cover(h)
		return
	var k = clampf((age-COVER_HOLD)/COVER_FADE, 0.0, 1.0)
	h.material.set_shader_parameter("cover", 1.0-k*k*(3.0-2.0*k))
	h.material.set_shader_parameter("cover_size", h.cover_size*(1.0+COVER_SWELL*k))
	if k >= 1.0: h.cover_age = -1.0

# The flick splash: short spark streaks sprayed up and out from the judgment bar, like the
# streaky shards of the Effect_A hit flash. They fan across a wide arc (mostly up, some almost
# sideways), arc back under gravity, and each is turned along its flight.
# Spark quads are pooled: a flick needs 26 at once, and building and freeing that many
# meshes and materials on every flick stutters on phones. All share one mesh; each keeps its
# own material (its seed, colour and fade are its own) and is sized by its node's scale.
var flick_spark_pool: Array = []
var flick_spark_mesh: QuadMesh
func take_flick_spark(parent: Node3D) -> Dictionary:
	while not flick_spark_pool.is_empty():
		var spare: Dictionary = flick_spark_pool.pop_back()
		if is_instance_valid(spare.node): return spare
	if flick_spark_mesh == null:
		flick_spark_mesh = QuadMesh.new()
		flick_spark_mesh.size = Vector2(0.26, FLICK_SPARK_MAX_LENGTH / 1.3) * world.FIT   # slim streaks
	var mat = ShaderMaterial.new(); mat.shader = FLICK_SPARK_SHADER; mat.render_priority = 9
	var node = world.mesh_node(flick_spark_mesh, parent, mat)
	node.visible = false
	return {"node": node, "material": mat}
func return_flick_spark(spark: Dictionary) -> void:
	if not is_instance_valid(spark.node): return
	spark.node.visible = false
	flick_spark_pool.append({"node": spark.node, "material": spark.material})

func spawn_flick_sparks(x: float, flash_scale: float = 1.0) -> void:
	# SYNK mode throws SSRG's splash too (in SYNK's flick colour), from a flash of SSRG's size,
	# with fewer streaks, all of them rising straight up the note's own lane.
	var synk = synk_hit_look()
	if synk: flash_scale *= SYNK_FLARE_SCALE
	var up = world.camera.basis.y.normalized()
	var sidev = world.camera.basis.x.normalized()
	var origin = flash_point(x)
	var tint = Color.from_string(world.game.hit_color, Color.WHITE) if world.game.hit_color != "" else Color.WHITE
	var parent: Node3D = hit_layer if hit_layer != null else self
	# Match the Effect_A flash: its cyan while hot, its deeper blue as it dies (or the colour
	# picked on the Hit effects page).
	# The flash's colour: the picked hit colour, or the flick note's own.
	var glow = hit_tint("flick")
	var deep = glow.darkened(.35)
	# Sparks rise out of the flash's bright disc, not from one point at its centre.
	var disc = Vector2(620, 372) * world.SSRG_UNIT * HIT_SCALE * flash_scale * Vector2(.1, .04)
	var lane_half = synk_lane_width() * .5
	if synk: disc.x = minf(disc.x, lane_half * .3)
	# Shrink the whole splash's travel so even the tallest spark stops at the middle of the screen.
	var reach = flick_splash_reach(origin, up)
	var fit = clampf((reach - FLICK_SPARK_MAX_LENGTH * .5 * world.FIT) / (flick_spark_max_rise() * world.FIT), 0.0, 1.0)
	for i in (SYNK_FLICK_SPARK_COUNT if synk else FLICK_SPARK_COUNT):
		var spark = take_flick_spark(parent)
		var node: MeshInstance3D = spark.node
		var mat: ShaderMaterial = spark.material
		mat.set_shader_parameter("tint", tint)
		mat.set_shader_parameter("glow", glow)
		mat.set_shader_parameter("deep", deep)
		mat.set_shader_parameter("seed", randf() * 100.0)
		mat.set_shader_parameter("age", 0.0)
		var size = 0.7 + randf() * 0.6
		var spot = Vector2(randf() * 2.0 - 1.0, randf() * 2.0 - 1.0)
		var base = origin + sidev * (spot.x * absf(spot.x) * disc.x) + up * (spot.y * disc.y)
		node.position = base
		node.visible = false
		# Mostly up: the sum of two randoms clusters angles near vertical, and none goes
		# wider than FLICK_SPARK_SPREAD either side.
		var angle = (randf() + randf() - 1.0) * deg_to_rad(FLICK_SPARK_SPREAD)
		# Faster the closer to vertical, so the tallest sparks shoot straight up.
		var speed = (FLICK_SPARK_MIN_SPEED + randf() * FLICK_SPARK_EXTRA_SPEED) * world.FIT * (1.0 + 0.45 * cos(angle * 1.8)) * fit
		var up_speed = cos(angle) * speed
		var side_speed = sin(angle) * speed
		# Each spark dies at its own random time, so the spray thins out gradually.
		var life = FLICK_SPARK_LIFE * (0.6 + randf() * 0.4)
		# SYNK mode: no streak drifts out of the note's lane before it dies.
		if synk and absf(side_speed) * life > lane_half * .5: side_speed = signf(side_speed) * lane_half * .5 / life
		flick_sparks.append({"node": node, "material": mat, "age": -randf_range(FLICK_SPARK_DELAY.x, FLICK_SPARK_DELAY.y), "life": life, "base": base, "up_speed": up_speed, "side_speed": side_speed, "gravity": FLICK_SPARK_GRAVITY * world.FIT * fit, "size": size})
		orient_flick_spark(node, side_speed, up_speed, Vector3.ONE * size)
	spawn_flick_flare(origin, up, tint, parent, minf(reach, FLICK_FLARE_SIZE.y * world.FIT))

# How far up (in world units, along the camera's up) the splash may reach from `origin`
# before it would pass the middle of the screen.
func flick_splash_reach(origin: Vector3, up: Vector3) -> float:
	var cam: Camera3D = world.camera
	var middle = cam.get_viewport().get_visible_rect().size.y * FLICK_SPLASH_TOP
	var from = cam.unproject_position(origin)
	var pixels_per_unit = from.y - cam.unproject_position(origin + up).y
	if pixels_per_unit <= 0.0: return INF
	return maxf(0.0, from.y - middle) / pixels_per_unit * FLICK_SPLASH_HEIGHT_SCALE

# The highest rise (in FIT units) the fastest, straight-up spark reaches before it dies.
func flick_spark_max_rise() -> float:
	var top_speed = (FLICK_SPARK_MIN_SPEED + FLICK_SPARK_EXTRA_SPEED) * 1.45
	var t = minf(top_speed / (2.0 * FLICK_SPARK_GRAVITY), FLICK_SPARK_LIFE)
	return top_speed * t - FLICK_SPARK_GRAVITY * t * t

# The upward flare: one tall straight streak that shoots up from the hit and fades fast,
# drawn with the spark shader so it shares the white-core, cyan-glow look.
const FLICK_FLARE_LIFE = .22
const FLICK_FLARE_SIZE = Vector2(3.2, 11.0)
var flick_flares: Array = []
func spawn_flick_flare(origin: Vector3, up: Vector3, tint: Color, parent: Node3D, height: float, lean: float = 0.0) -> void:
	var mesh = QuadMesh.new(); mesh.size = Vector2(FLICK_FLARE_SIZE.x * world.FIT, height)
	var mat = ShaderMaterial.new(); mat.shader = FLICK_SPARK_SHADER; mat.render_priority = 9
	mat.set_shader_parameter("tint", tint); mat.set_shader_parameter("glow", hit_tint("flick")); mat.set_shader_parameter("bend", 0.0); mat.set_shader_parameter("sharpness", 10.0)
	var node = world.mesh_node(mesh, parent, mat)
	node.rotation = world.camera.rotation
	flick_flares.append({"node": node, "material": mat, "age": 0.0, "base": origin, "up": up, "height": height, "lean": lean})
	advance_flick_flares(0.0, false)

# SYNK mode's flick hit: the note's chevrons released upward through a soft plume, drawn on
# one quad by flick_rise.gdshader. It replaces the spray of spark streaks there.
const FLICK_RISE_LIFE = .42
const FLICK_RISE_HEIGHT = 15.0   # tallest, in FIT units; never past the splash's screen limit
func spawn_flick_rise(x: float, flash_scale: float) -> void:
	var up = world.camera.basis.y.normalized()
	var origin = flash_point(x)
	var parent: Node3D = hit_layer if hit_layer != null else self
	var width = 620.0 * world.SSRG_UNIT * HIT_SCALE * flash_scale * .30   # chevrons as wide as the note's
	var height = maxf(width, minf(flick_splash_reach(origin, up), FLICK_RISE_HEIGHT * world.FIT))
	var mesh = QuadMesh.new(); mesh.size = Vector2(width, height)
	var mat = ShaderMaterial.new(); mat.shader = FLICK_RISE_SHADER; mat.render_priority = 9
	mat.set_shader_parameter("glow", hit_tint("flick")); mat.set_shader_parameter("aspect", height / width); mat.set_shader_parameter("seed", randf() * 100.0)
	# Shader-drawn notes (Bar and the rest) draw slimmer arrows than the painted flick: the released chevrons match them.
	if world.game.synk_drawn_note_design():
		mat.set_shader_parameter("arrow_span", .45); mat.set_shader_parameter("arrow_width", .055); mat.set_shader_parameter("arrows", 2)
	var node = world.mesh_node(mesh, parent, mat)
	node.rotation = world.camera.rotation
	flick_flares.append({"node": node, "material": mat, "age": 0.0, "base": origin, "up": up, "height": height, "rise": true})
	advance_flick_flares(0.0, false)

func advance_flick_flares(delta: float, playing: bool) -> void:
	var opacity = world.game.features.effect("Hit flashes")
	for i in range(flick_flares.size() - 1, -1, -1):
		var f: Dictionary = flick_flares[i]
		if playing: f.age += delta
		var rising: bool = f.get("rise", false)
		var k = f.age / (FLICK_RISE_LIFE if rising else FLICK_FLARE_LIFE)
		if k >= 1.0:
			f.node.queue_free(); flick_flares.remove_at(i); continue
		if rising:
			f.node.position = f.base + f.up * (f.height * .5)
			f.node.rotation = world.camera.rotation
			f.material.set_shader_parameter("age", k)
			f.material.set_shader_parameter("opacity", opacity)
			continue
		# Shoots up fast (eased), stretching tall, while it fades.
		var grow = 1.0 - pow(1.0 - k, 3.0)
		var length = lerpf(.35, 1.0, grow)
		var lean: float = f.get("lean", 0.0)
		var along: Vector3 = f.up * cos(lean) + world.camera.basis.x.normalized() * sin(lean)
		face_camera(f.node, -lean, Vector3(lerpf(1.0, .55, k), length, 1.0))
		f.node.position = f.base + along * (f.height * length * .5)
		f.material.set_shader_parameter("opacity", opacity * (1.0 - k) * (1.0 - k))

const FLICK_SPARK_GRAVITY = 10.0
# Sparks burst out as the flash reaches full size (its frames 2-3 at 33 fps), in seconds.
const FLICK_SPARK_DELAY = Vector2(.03, .09)
const FLICK_SPARK_SPREAD = 14.0  # widest angle from straight up, in degrees
const FLICK_SPARK_MIN_SPEED = 32.0
const FLICK_SPARK_EXTRA_SPEED = 20.0
const FLICK_SPARK_MAX_LENGTH = 4.5  # longest spark streak, in FIT units
# The splash never rises past this fraction of the screen height from the top (.5 = the middle).
const FLICK_SPLASH_TOP = .5
# Then stretched past that by this much (1.2 = 20% higher than the middle of the screen).
const FLICK_SPLASH_HEIGHT_SCALE = 1.2
# Face the camera, then turn the strand so its head points along its current flight.
func orient_flick_spark(node: Node3D, side_speed: float, up_speed: float, size: Vector3 = Vector3.ONE) -> void:
	face_camera(node, atan2(-side_speed, up_speed), size)

# Face the camera, turned `angle` in the screen plane, then sized. Built in one basis: turning
# a node that is already squashed (rotate_object_local) skews it instead of turning it.
func face_camera(node: Node3D, angle: float, size: Vector3 = Vector3.ONE) -> void:
	node.basis = Basis.from_euler(world.camera.rotation) * Basis(Vector3.BACK, angle) * Basis.from_scale(size)

func advance_flick_sparks(delta: float, playing: bool) -> void:
	var up = world.camera.basis.y.normalized()
	var sidev = world.camera.basis.x.normalized()
	var opacity = world.game.features.effect("Hit flashes")
	for i in range(flick_sparks.size() - 1, -1, -1):
		var f: Dictionary = flick_sparks[i]
		if playing: f.age += delta
		var a: float = f.age
		if a >= f.life:
			return_flick_spark(f); flick_sparks.remove_at(i); continue
		# Waiting for the flash to bloom before bursting out of it.
		f.node.visible = a >= 0.0
		if a < 0.0: continue
		var gravity: float = f.gravity
		# Ballistic arc: fast up, pulled back down so the column peaks tall then falls.
		f.node.position = f.base + up * (f.up_speed * a - gravity * a * a) + sidev * (f.side_speed * a)
		var k = a / f.life
		# Streaks shorten to small specks as they cool, like the shards the flash leaves behind.
		orient_flick_spark(f.node, f.side_speed, f.up_speed - 2.0 * gravity * a, Vector3(1.0 - 0.35 * k, 1.0 - 0.75 * k, 1.0) * float(f.size))
		f.material.set_shader_parameter("age", k)
		f.material.set_shader_parameter("opacity", opacity * (1.0 - k * k))

# How fast a flash crosses lanes, and how long it may keep going after its note has ended.
const GLIDE_LANES_PER_SECOND = 30.0
const GLIDE_AFTER = .3
func glide_speed() -> float:
	return GLIDE_LANES_PER_SECOND*absf(world.note_x(1.0)-world.note_x(0.0))

# A flash sits on one of the chart's lanes, as in SKD: the lane nearest the finger, and never
# outside the first and last one, however far the finger strays.
func lane_flash_x(x: float) -> float:
	return world.note_x(flash_lane_value(flash_lane_index(x)))

func flash_lane_step() -> float:
	var last = float(SynkChart.MAX_LANE)
	# 13 keys use every lane, 7 keys every second one, 4 keys every fourth.
	return last / float(maxi(1, world.game.gameplay_lane_count() - 1))

func flash_lane_index(x: float) -> int:
	var last = float(SynkChart.MAX_LANE)
	var step = flash_lane_step()
	var lane = clampf(world.world_lane(x), 0.0, last)
	return clampi(int(roundf(lane / step)),0,world.game.gameplay_lane_count()-1)

func flash_lane_value(index: int) -> float:
	return clampf(float(index)*flash_lane_step(),0.0,float(SynkChart.MAX_LANE))

func emit_crossed_lane_hits(h: Dictionary, x: float) -> void:
	var current=flash_lane_index(x)
	var previous=int(h.get("last_cross_lane",current))
	if current==previous:return
	var direction=1 if current>previous else -1
	# Emit every intermediate lane even if a fast move crosses several between
	# rendered frames. Revisiting a lane emits again, just like a new finger entry.
	for index in range(previous+direction,current+direction,direction):
		# A crossing leaves a ripple. Only the moving head emits a column and sparks.
		spawn(flash_lane_value(index),"slide",{},-999,-1,true)
		if not h.road: stop_cover(hits.back())
	h.last_cross_lane=current

# Countdown reveal: every number carries one empty slide gesture. Three and one
# travel left-to-right; two travels right-to-left. These have no gameplay entry.
func update_countdown_sweep(remaining:float) -> void:
	# SYNK mode counts down on a quiet highway: no flashes sweep the lanes.
	if remaining<=0.0 or world.game.synk_art():
		countdown_sweep_number=-1
		countdown_sweep_step=-1
		return
	var number=clampi(ceili(remaining),1,3)
	if number!=countdown_sweep_number:
		countdown_sweep_number=number
		countdown_sweep_step=-1
		countdown_sweep_hue=randf() if countdown_sweep_hue<0.0 else fmod(countdown_sweep_hue+randf_range(.22,.78),1.0)
		countdown_sweep_color=Color.from_hsv(countdown_sweep_hue,.78,1.0)
	var fraction=remaining-floorf(remaining)
	var progress=0.0 if is_zero_approx(fraction) else 1.0-fraction
	var last=world.game.gameplay_lane_count()-1
	# Divide the second into one slot per lane so the final lane fires before the
	# number changes, rather than requiring an unreachable exact progress of 1.
	var target=clampi(floori(progress*float(last+1)),0,last)
	for step in range(countdown_sweep_step+1,target+1):
		var index=step if number in [3,1] else last-step
		spawn(flash_lane_value(index),"slide",{},-999)
		var hit:Dictionary=hits[-1]
		hit.material.set_shader_parameter("tint",countdown_sweep_color)
		if not hit.road and hit.style=="ssrg":hit.material.set_shader_parameter("recolor",true)
		countdown_sweep_tail=HIT_LIFE
	countdown_sweep_step=maxi(countdown_sweep_step,target)

# Where a flash goes: the note's point on the judgement line, pulled toward the camera along
# the line of sight. It shows exactly on that point on screen (lifting it instead made outer
# flashes drift off the line and look tilted) and draws in front of the track.
const FLASH_PULL = 3.0
# One key's width across the judgment line, in world units: the width of a note's lane.
func synk_lane_width() -> float:
	return flash_lane_step()*absf(world.note_x(1.0)-world.note_x(0.0))*world.width_at(1.0)

func flash_point(x: float) -> Vector3:
	# x is across the unspread road; the Horizon floor's lanes sit wider at the line.
	var on_line = Vector3(x*world.width_at(1.0), .035, 0)
	if road_hits(): return on_line + Vector3.UP*FLASH_PULL
	return on_line + Vector3.UP*FLASH_PULL if world.game.uses_ssrg_gameplay() else on_line + (world.camera.global_position - on_line).normalized() * FLASH_PULL

# The recording confirms the packaged def_c_trans 2x footprint is used at full size.
const HIT_SCALE = 1.0
var hit_layer: Node3D
# On SYNK's wider perspective lanes the source art is drawn a little larger.
const SYNK_HIGHWAY_SCALE = 1.25
func make_hit() -> Dictionary:
	# Source centered 310x186 sprite under def_c_trans scale (2,2,1).
	var mesh = QuadMesh.new(); mesh.size = Vector2(620,372)*world.SSRG_UNIT*HIT_SCALE
	# Subdivided so SYNK mode can bend it to the road's perspective smoothly (ssrg_lie_on_road).
	mesh.subdivide_width = 12; mesh.subdivide_depth = 8
	var mat = ShaderMaterial.new(); mat.render_priority = 6
	# Hits live on their own layer, so they also show when the SSRG stage itself is hidden.
	if hit_layer == null:
		hit_layer = Node3D.new(); hit_layer.name = "SSRGHitLayer"; world.add_child.call_deferred(hit_layer)
	var node = world.mesh_node(mesh, hit_layer, mat); node.rotation = world.camera.rotation; node.visible = false
	# SYNK's sparks: a quad twice as tall standing on the flash, its lower half over the flash,
	# so they can shoot well up the screen.
	# Each spark is its own small quad (synk_hit_sparks.gdshader places them), so a slide's run of
	# flashes only draws the pixels round its sparks.
	var spark_mat = ShaderMaterial.new(); spark_mat.shader = SPARK_SHADER; spark_mat.render_priority = 6
	spark_mat.set_shader_parameter("quad_size", Vector2(mesh.size.x, mesh.size.y*2.0))
	var spark_node = MultiMeshInstance3D.new(); spark_node.multimesh = spark_multimesh(); spark_node.material_override = spark_mat
	spark_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spark_node.extra_cull_margin = world.TRACK_LENGTH+world.SSRG_STAGE_DISTANCE
	node.add_child(spark_node); spark_node.position = Vector3(0, mesh.size.y*.5, 0); spark_node.visible = false
	var h = {"sprite": mesh, "node": node, "material": mat, "spark_node": spark_node, "spark_material": spark_mat, "age": 0.0, "sustain_entry": {}, "pointer_id": -999, "kind": "tap", "style": ""}
	style_hit(h)
	return h

# One spark quad per spark of tools/make_synk_mode_art.py hit(), shared by every flash.
const SPARK_COUNT = 8   # halved: half as many shards
# SYNK mode while a hold or slide is held: this many sparks each time the last ones have
# faded, and how fast the held glow fades once let go.
const HELD_SPARKS = 2
const SPARK_REACH_PX = 84.0   # widest sideways throw of a shard in synk_hit_sparks.gdshader, sprite px
const HOLD_GLOW_FADE = .14
var shared_spark_multimesh: MultiMesh
func spark_multimesh() -> MultiMesh:
	if shared_spark_multimesh == null:
		var quad = QuadMesh.new(); quad.size = Vector2.ONE
		shared_spark_multimesh = MultiMesh.new(); shared_spark_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		shared_spark_multimesh.mesh = quad; shared_spark_multimesh.instance_count = SPARK_COUNT
		for i in SPARK_COUNT: shared_spark_multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	return shared_spark_multimesh

# The hit styles share everything above: their place on the lanes, the starts and the sustain
# re-triggers. Only the picture differs.
#   SKD:    the source flash artwork.
#   Lumen:  SYNK's own flash, drawn by lumen_hit.gdshader, coloured by note type.
#   HIT_LOOKS: SYNK's own, on SYNK's road.
const STYLE_SHADERS = {"ssrg": preload("res://scripts/ssrg_hit.gdshader"), "lumen": preload("res://scripts/lumen_hit.gdshader")}
func hit_style() -> String:
	# Imported SSRG playback always uses its original flash style.
	# Other SYNK highways keep the player's SKD/Lumen preference.
	if world.game.uses_ssrg_gameplay() and not road_hits(): return "ssrg"
	if HIT_LOOKS.has(world.game.hit_style): return world.game.hit_style if road_hits() else "ssrg"
	return "lumen" if world.game.hit_style == "lumen" else "ssrg"

func style_hit(h: Dictionary) -> void:
	var style = hit_style()
	var road = road_hits()
	if h.get("style", "") == style and h.road == road: return
	h.style = style
	h.road = road
	if HIT_LOOKS.has(style): h.material.shader = HIT_LOOKS[style]; h.node.mesh = look_mesh(style); return
	h.material.shader = ROAD_HIT if road else STYLE_SHADERS[style]
	h.node.mesh = road_hit_mesh() if road else h.sprite

# A style's pieces in one surface, the piece's number in Y (hit_pieces.gdshaderinc).
var look_meshes = {}
func look_mesh(style: String) -> ArrayMesh:
	if look_meshes.has(style): return look_meshes[style]
	var surface = SurfaceTool.new(); surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var square = [-1.0, 1.0]
	var base = add_look_grid(surface, 0, 0, [-1.32, 1.32], [-.66,-.42,-.2,0.0,.012,.2,.42,.66])
	match style:
		"splash":   # the crown, then twelve beads
			base = add_look_grid(surface, base, 1, range(73).map(func(i): return i/72.0), [0.0,.3,.6,.85,1.0])
			for i in 12: base = add_look_grid(surface, base, 2+i, square, square)
		"lotus":   # sixteen petals, then ten motes
			for i in 16: base = add_look_grid(surface, base, 1+i, [-1.0,-.5,0.0,.5,1.0], range(10).map(func(i): return i/9.0))
			for i in 10: base = add_look_grid(surface, base, 17+i, square, square)
		"hole":   # the hole on one upright square, then ten sparks
			base = add_look_grid(surface, base, 1, square, square)
			for i in 10: base = add_look_grid(surface, base, 2+i, square, square)
		"equalizer":   # twenty-four bars, then ten pixels
			for i in 24: base = add_look_grid(surface, base, 1+i, square, [0.0, 1.0])
			for i in 10: base = add_look_grid(surface, base, 25+i, square, square)
	look_meshes[style] = surface.commit()
	return look_meshes[style]
static func add_look_grid(surface: SurfaceTool, base: int, piece: int, columns: Array, rows: Array) -> int:
	var across = columns.size()
	for z in rows:
		for x in columns: surface.add_vertex(Vector3(x, piece, z))
	for row in rows.size()-1:
		for column in across-1:
			var a = base+row*across+column
			for index in [a, a+1, a+across, a+across, a+1, a+across+1]: surface.add_index(index)
	return base+across*rows.size()

# One indexed surface per pool, with layer number in Y. The strips, shards,
# sparks and low dome fit in one draw.
func road_hit_mesh() -> ArrayMesh:
	if road_mesh: return road_mesh
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base = 0
	for layer in 12:
		if layer >= 2 and layer < 6:
			surface.add_vertex(Vector3(0.0,layer,0.0))
			for tip in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
				surface.add_vertex(Vector3(tip.x,layer,tip.y))
			for face in 4:
				surface.add_index(base)
				surface.add_index(base+1+face)
				surface.add_index(base+1+(face+1)%4)
			base += 5
			continue
		var rows = [-1.0,1.0]
		var half_width = 1.0
		if layer == 0:
			rows = [-.62,-.39,-.19,0.0,.012,.19,.39,.62]
			half_width = 1.27
		elif layer == 1:
			rows = [0.0,.012,.15,.3,.5,.7,.9,1.1,1.35,1.6,1.85,2.1]
			half_width = .5
		for i in rows.size():
			surface.add_vertex(Vector3(-half_width,layer,rows[i]))
			surface.add_vertex(Vector3(half_width,layer,rows[i]))
			if i > 0:
				for j in [0,1,2,2,1,3]: surface.add_index(base-2+j)
			base += 2
	const DOME_SIDES = 16
	surface.add_vertex(Vector3(0,12,0))
	var pole = base
	base += 1
	for ring_radius in [.52,.84,1.0]:
		for side in DOME_SIDES:
			var angle = TAU*float(side)/DOME_SIDES
			surface.add_vertex(Vector3(cos(angle)*ring_radius,12,sin(angle)*ring_radius))
		for side in DOME_SIDES:
			var next = (side+1)%DOME_SIDES
			if base == pole+1:
				for index in [pole,base+side,base+next]: surface.add_index(index)
			else:
				var inner = base-DOME_SIDES
				for index in [inner+side,base+side,inner+next,inner+next,base+side,base+next]:
					surface.add_index(index)
		base += DOME_SIDES
	road_mesh = surface.commit()
	return road_mesh

# SYNK's road flash keeps SKD's timing: at each of the 11 frames of SKD's flash (33 a second), the moment of
# road_hit.gdshader's own bloom that is as bright, against its peak, as SKD's frame is against its own. So
# it peaks on frame 2 (60 ms) as SKD's does, not at 95 ms, just before a held lane restarts it.
const SKD_FLASH_PHASES = [0.040, 0.129, 0.291, 0.466, 0.520, 0.541, 0.554, 0.576, 0.610, 0.768, 0.897, 1.000]
func skd_flash_phase(age: float) -> float:
	var frame = clampf(age*HIT_FPS, 0.0, float(SKD_FLASH_PHASES.size()-1))
	var from = mini(int(frame), SKD_FLASH_PHASES.size()-2)
	return lerpf(SKD_FLASH_PHASES[from], SKD_FLASH_PHASES[from+1], frame-from)
func update_road_hit(h: Dictionary, shown: float) -> void:
	var game = world.game
	if h.x != h.lane.x:
		h.lane.x = h.x
		h.material.set_shader_parameter("lane",h.lane)
	if HIT_LOOKS.has(h.style):
		var look_age = float(h.spark_age)
		h.material.set_shader_parameter("state",Vector4(minf(look_age/LOOK_LIFE,1.0),ease(float(h.hold_level),.5),look_age,LOOK_CROSSING if h.pulse or h.get("touch_only",false) else 1.0))
		h.material.set_shader_parameter("particles",game.features.effect("Particles"))
		h.material.set_shader_parameter("opacity",game.features.effect("Hit flashes"))
		return
	var air = fmod(h.spark_age,HIT_LIFE) if h.looping else minf(h.spark_age/HIT_LIFE,1.0)
	var phase = h.age/(2.0*HOLD_RETRIGGER) if h.pulse else shown/HIT_LIFE
	if not h.pulse and skd_channel_hits(): phase = skd_flash_phase(shown)
	h.material.set_shader_parameter("clocks",Vector3(phase,air,float(h.pulse)))
	h.material.set_shader_parameter("particles",game.features.effect("Particles"))
	h.material.set_shader_parameter("opacity",game.features.effect("Hit flashes"))

# Lumen's colours follow the notes: blue taps, gold holds and slides (their connectors are
# gold), pink flicks. A colour chosen on the Hit effects page replaces them.
# The note colour a default-coloured hit flash takes, by note kind.
const NOTE_HIT_KEYS = {"tap": "tap", "hold": "hold", "slide": "slide", "flick": "flick"}
# SSRG notes are drawn from their own art, so the flash matches that art's colour
# (sampled from tap.png, hold.png and the flick puck) rather than the theme palette.
const SSRG_NOTE_COLORS = {"tap": Color("19acf5"), "hold": Color("ebb521"), "slide": Color("ebb521"), "flick": Color("fa1068")}
# SYNK mode's note colours (tools/make_synk_mode_art.py): shades of gold. Gold taps, copper holds and slides, champagne flicks.
const SYNK_NOTE_COLORS = {"tap": Color("ffb43c"), "hold": Color("ff7a2e"), "slide": Color("ff7a2e"), "flick": Color("ffe9c0")}
func hit_tint(kind: String) -> Color:
	if world.game.hit_color != "": return Color.from_string(world.game.hit_color, Color.WHITE)
	# SYNK mode: taps, holds, slides and flicks all light the same hit, in one colour.
	if synk_hit_look(): return world.synk_toned("tap", SYNK_NOTE_COLORS.tap)
	if world.game.uses_ssrg_gameplay(): return SSRG_NOTE_COLORS.get(kind, SSRG_NOTE_COLORS.tap)
	return world.element_color(NOTE_HIT_KEYS.get(kind, "tap"), LUMEN_COLORS.get(kind, LUMEN_COLORS.tap))

const LUMEN_COLORS = {"tap": Color("4fd2ff"), "hold": Color("ffc94a"), "slide": Color("ffc94a"), "flick": Color("ff6fb5"), "special": Color("b993ff")}
func lumen_tint(kind: String) -> Color:
	if world.game.hit_color != "": return Color.from_string(world.game.hit_color, Color.WHITE)
	return world.element_color("hits", LUMEN_COLORS.get(kind, LUMEN_COLORS.tap))

func release(h: Dictionary) -> void:
	h.node.visible = false; hit_pool.append(h)

func resume_sustain(entry:Dictionary) -> void:
	# SKD: a touch back on its long note just drives that note's lane again.
	if skd_channel_hits():
		drive(entry, str(entry.note.kind), int(entry.get("pointer",-999)))
		drive_held_channels(false)
		return
	for hit in hits:
		if hit.sustain_entry.get("key","")==entry.get("key",""):return
	spawn(SynkChart.lane_at(entry.note,world.game.song_time),str(entry.note.kind),entry,int(entry.pointer))

# A connector or the end of a hold or slide was scored. SKD calls RenderCoolbomb(note, isFirst) for every
# linked note as it is first judged (UpdateViewNotes 0x143FBF4 -> 0xF56C10): that note's own lane flash
# starts over from its first frame at once, however far along it was. (Its hold ticks call it too, but a
# long note's repeat, isFirst false, returns without drawing.)
func node_hit(entry: Dictionary, lane: float) -> void:
	if not skd_channel_hits(): resume_sustain(entry); return
	spawn(lane, str(entry.note.kind), {}, int(entry.get("pointer",-999)))
	for h in hits:
		if int(h.get("channel",-1)) == flash_lane_index(world.note_x(lane)): stop_cover(h)   # no note head sits there: no swirl
	drive(entry, str(entry.note.kind), int(entry.get("pointer",-999)))

# --- SKD's held-note flashes (IngameView.UpdateViewNotes -> RenderLongCoolbomb -> RenderLongCoolbombTouch) ---
# SKD keeps one flash per lane and ties none of them to a note. Every frame it collects the touches
# holding a long note and calls RenderLongCoolbombTouch(channel) for each: channel -1 (outside the
# track) does nothing; otherwise that lane's flash restarts if it has stopped or passed .3 of its run.
# A lane no touch drives just plays its flash out and hides. So two touches on one lane share its
# flash, and a slide leaving a lane leaves that flash to finish. (SKD tracks two touches; SYNK all.)
var driven: Array = []   # {"entry", "kind", "pointer"} for each long note whose touch drives a lane
func drive(entry: Dictionary, kind: String, pointer_id: int) -> void:
	for d in driven:
		if is_same(d.entry, entry): d.kind = kind; d.pointer = pointer_id; return
	driven.append({"entry": entry, "kind": kind, "pointer": pointer_id})

# The lane a held note's touch drives (IngameTouch.ChannelId: AutoAimChannelId, else OriginChannelId),
# on the chart's keys; -1 for a touch outside the track area.
func held_channel(entry: Dictionary) -> int:
	var game = world.game
	# Autoplay and previews have no touch to read: the lane under the displayed note.
	var held_x = world.note_x(SynkChart.lane_at(entry.note, world.render_time()))
	var aimed = skd_touch_channel(entry, game.pointers)
	if aimed == -1: return -1
	# No finger on the note: SKD's UpdateLongTouch (0x14437C4) returns -1, so nothing drives a lane.
	if aimed == -2 and not (game.auto_play or game.highway_preview):
		if not holds_note(entry, game.pointers): return -1
		held_x = sustain_finger_x(entry, game.pointers, held_x)
	if aimed >= 0: held_x = world.note_x(float(aimed)*float(SynkChart.MAX_LANE)/12.0)
	return flash_lane_index(held_x)

func drive_held_channels(playing: bool) -> void:
	var game = world.game
	if game.mode not in ["play", "paused"] and not game.highway_preview: driven.clear(); return
	# sustain_entry on a flash only records which held note drove it this frame (no ownership).
	for h in hits: h.sustain_entry = {}; h.pointer_id = -999
	for i in range(driven.size()-1, -1, -1):
		var d: Dictionary = driven[i]
		if not sustain_effect_active(d.entry, world.render_time(), game.ssrg_playable_run): driven.remove_at(i); continue
		var channel = held_channel(d.entry)
		if channel >= 0: poke_channel(channel, d, playing)

# RenderLongCoolbombTouch(channel): start the lane's flash if it has none; rewind it once past .3 of
# its run. A SYNK-mode replica flash restarts on the bright frame it opened on (open_age).
func poke_channel(channel: int, d: Dictionary, playing: bool) -> void:
	var h: Dictionary = {}
	for other in hits:
		if int(other.get("channel", -1)) == channel: h = other
	if h.is_empty():
		spawn(flash_lane_value(channel), str(d.kind), {}, int(d.pointer))
		h = hits[hits.size()-1]
		stop_cover(h)   # no note sits there: no swirl
		h.touch_only = true
		if HIT_LOOKS.has(h.style): update_road_hit(h, 0.0)
	elif playing and float(h.age) > HOLD_RETRIGGER + float(h.get("open_age", 0.0)):
		h.age = float(h.get("open_age", 0.0))
		var frame_index = int(float(h.age)*HIT_FPS)
		# A road hit redraws from its age (update_road_hit); sprite flashes need their frame now.
		if h.road: pass
		elif h.style == "lumen": h.material.set_shader_parameter("frame", float(mini(10, frame_index)))
		elif not h.frames.is_empty(): h.material.set_shader_parameter("atlas", h.frames[mini(h.frames.size()-1, frame_index)])
	h.sustain_entry = d.entry; h.pointer_id = int(d.pointer)

func clear_hits() -> void:
	if original_stage:original_stage.clear_touch_feedback()
	for hit in hits+hit_pool:
		hit.node.hide();hit.node.queue_free()
	hits.clear();hit_pool.clear();driven.clear()
	for f in flick_sparks: return_flick_spark(f)
	flick_sparks.clear()
	for f in flick_flares: f.node.queue_free()
	flick_flares.clear()
	for background in background_bank:
		background.particles.clear();background.elapsed=0.0;background.frame_credit=0.0;background.momentum=0.0; background.hide()
	if world.cover_material:
		world.cover_material.set_shader_parameter("ssrg_fever_weights",Vector4.ZERO)
		world.cover_material.set_shader_parameter("ssrg_fever_dark",0.0)
		world.cover_material.set_shader_parameter("ssrg_siren",0.0)
	siren_age=-1.0
	hold_backgrounds_still(0.0)

# SYNK mode's own stage (synk_backdrop.gd): it takes over the backdrop behind the highway.
var synk_backdrop: Node
func update_synk_backdrop(on: bool, delta: float = 0.0) -> void:
	if synk_backdrop == null:
		if not on: return
		synk_backdrop = preload("res://scripts/synk_backdrop.gd").new(); synk_backdrop.world = world; add_child(synk_backdrop)
	synk_backdrop.update(on, delta)

# Hidden when a song starts and shown during it: lane guides, touch marks, the background
# particles with their fever versions, and the pooled hit flashes.
func late_pieces() -> Array:
	var pieces: Array = []
	if original_stage: pieces.append_array(original_stage.receptors + original_stage.feedback_marks)
	for root in [source_background, hit_layer] + background_bank:
		if is_instance_valid(root): pieces.append_array(root.find_children("*", "GeometryInstance3D", true, false))
	# Flick sparks first appear at the first flick hit, and the SYNK stage when
	# SYNK mode's backdrop takes over: without this their shaders are prepared mid-song.
	if warm_materials.is_empty():
		for shader in [FLICK_SPARK_SHADER, FLICK_RISE_SHADER, ROAD_HIT]:
			var mat = ShaderMaterial.new(); mat.shader = shader; warm_materials.append(mat)
	pieces.append_array(warm_materials)
	if world.game.highway_style == "synk":
		update_synk_backdrop(true)
		if synk_backdrop and synk_backdrop.material: pieces.append(synk_backdrop.material)
	return pieces
var warm_materials: Array = []

func prefill(count: int = -1) -> void:
	# Space for two simultaneous full-width slide sweeps and their heads.
	if count < 0: count = ROAD_POOL_SIZE if road_hits() else 16
	while hit_pool.size() + hits.size() < count: hit_pool.append(make_hit())
	# Pooled flashes take the style in use now, so the warm-up prepares the right picture.
	for h in hit_pool: style_hit(h)

static func sustain_effect_active(entry:Dictionary,at:float,ssrg:bool) -> bool:
	if entry.is_empty():return false
	if not ssrg:return not entry.done
	# Recoverable contact gaps do not end the linked connector effect. A tail
	# may score early, but its light must still reach the physical last connector.
	return not entry.done or at<=float(entry.get("ssrg_effect_until",-INF))

# SKD RenderLongCoolbomb(on, l, r) (UpdateViewNotes 0x1441450-0x14414b4) passes LongL/LongR.Touch's
# channel: IngameTouch.AutoAimChannelId (+0x20, the slide node the finger aims at) when it is not -1,
# else OriginChannelId (+0x34, the channel under the finger). RenderLongCoolbombTouch (0xF56DB8) then
# rewinds that channel's def_c_N, wherever the trail is drawn. ssrg_touch_router keeps the same channel
# (0..12) in a contact's ssrg_channel. Returns -1 for a touch outside the track area, -2 for no touch.
static func skd_touch_channel(entry:Dictionary,contacts:Dictionary) -> int:
	for keys in [["ssrg_long_touch","ssrg_long_identity"],["sustain_last_pointer","sustain_last_identity"]]:
		var id=int(entry.get(keys[0],-999))
		if contacts.has(id) and int(contacts[id].get("ssrg_identity",0))==int(entry.get(keys[1],-1)) and contacts[id].has("ssrg_channel"):
			return int(contacts[id].ssrg_channel)
	return -2

# Whether the finger that last held this note is still on the screen.
static func holds_note(entry: Dictionary, contacts: Dictionary) -> bool:
	var touch: Dictionary = contacts.get(int(entry.get("sustain_last_pointer",entry.get("pointer",-999))), {})
	return not touch.is_empty() and not touch.get("ssrg_ended",false) and int(touch.get("ssrg_identity",0)) == int(entry.get("sustain_last_identity",-1))

static func sustain_finger_x(entry:Dictionary,contacts:Dictionary,fallback:float) -> float:
	var owner=int(entry.get("sustain_last_pointer",entry.get("pointer",-999)))
	if contacts.has(owner):
		var contact:Dictionary=contacts[owner]
		# A reused Android finger index belongs to a new contact, not this chain.
		if int(contact.get("ssrg_identity",0))==int(entry.get("sustain_last_identity",-1)):
			entry.ssrg_effect_x=float(contact.world.x)
	# Keep the last finger position during a recoverable gap or early tail lift.
	return float(entry.get("ssrg_effect_x",fallback))

func _process(delta: float) -> void:
	# SYNK mode's stage behind the highway, in the recorder too when SYNK mode is the chosen highway.
	update_synk_backdrop(active and world.game.synk_stage(), delta)
	if not active:
		# The "SSRG" hit style on SYNK's Gold and Neon highways: only the hit art runs.
		var game = world.game
		advance_hits(delta,(game.mode == "play" and game.countdown<=0 and game.resume_countdown<=0) or game.highway_preview)
		return
	original_stage.update(world)
	var game = world.game
	var playing = (game.mode == "play" and game.countdown<=0 and game.resume_countdown<=0) or game.highway_preview
	countdown_sweep_tail=maxf(0.0,countdown_sweep_tail-delta)
	var hit_playing=playing or countdown_sweep_tail>0.0
	var presentation=game.ssrg_presentation
	var using_state=presentation and presentation.active
	var weights=presentation.weights if using_state else [1.0,0.0,0.0,0.0]
	var custom=world.custom_color("lasers")
	# SYNK mode drops SSRG's stage effects (lasers, fever art); its own backdrop replaces them.
	var synk=game.synk_art()
	for index in background_bank.size():
		var background=background_bank[index]
		background.intensity=0.0 if synk else game.features.effect("Lasers")*float(weights[index])
		background.tint=custom if custom!=null else Color.WHITE
		background.visible=game.mode in ["play","paused"] and game.countdown<=0 and not game.finishing and background.intensity>0
		if background.visible:background.advance(delta,not playing or game.resume_countdown>0)
	if world.cover_material:
		var dark=0.0
		if using_state:
			for index in 6:dark+=float(presentation.phase_weights[index])*float(presentation.DATA.PROFILES[index].background_alpha)
		world.cover_material.set_shader_parameter("ssrg_fever_weights",Vector4(weights[0],weights[1],weights[2],weights[3]) if using_state and not synk else Vector4.ZERO)
		world.cover_material.set_shader_parameter("ssrg_fever_dark",0.0 if synk else dark)
		update_skd_backdrop(game,using_state and not synk)
	if using_state and not game.sbts_ssrg_ui():
		world.ssrg_finger_beam_material.set_shader_parameter("tint",world.element_color("beams",presentation.beam_color))
	update_sbts_beams(game)
	original_stage.update_hold_blink(world,delta,playing)
	update_siren(delta,playing)
	advance_hits(delta,hit_playing)

# The SBTS skin's touch beams: press line_1-5, one per rave level like its judgment bar, drawn in their
# own colours (a beam colour picked in Settings still tints them). Other skins keep SKD's tinted strip.
const SKD_BEAM_ART=preload("res://assets/ssrg/imported/beam_original.png")
var sbts_beam_shown=-1
func update_sbts_beams(game: Control) -> void:
	var index:int=game.sbts_rave_index() if game.sbts_ssrg_ui() else 0
	var mat:ShaderMaterial=world.ssrg_finger_beam_material
	if index>0: mat.set_shader_parameter("tint",world.element_color("beams",Color.WHITE))
	if index==sbts_beam_shown: return
	sbts_beam_shown=index
	mat.set_shader_parameter("art_color",index>0)
	mat.set_shader_parameter("ssrg_beam_art",load("res://assets/ssrg/sbts/beam%d.png" % index) if index>0 else SKD_BEAM_ART)

# hud-5 / hud-15 (imported SSRG songs only). Each fever_N_bg layer runs its own fixed-time looping
# alpha clip (fever_1..4_bg.anim, PlayAutomatically, WrapMode 2) instead of SYNK's beat-synced cosine, and
# fades in and out linearly (presentation.bg_weights). The song background is a static UITexture (bg
# 1136x1136, no Animation on resize_bg), so the breathing zoom is off. SYNK's own charts keep both.
func update_skd_backdrop(game: Control, fever_on: bool) -> void:
	var imported: bool = game.ssrg_imported_run()
	var presentation = game.ssrg_presentation
	world.cover_material.set_shader_parameter("skd_fever_clips",imported)
	world.cover_material.set_shader_parameter("static_photo",imported)
	if not imported: return
	var w: Array = presentation.bg_weights if fever_on else [0.0,0.0,0.0,0.0]
	world.cover_material.set_shader_parameter("ssrg_fever_weights",Vector4(w[0],w[1],w[2],w[3]))
	var t: float = game.hud_motion_time
	world.cover_material.set_shader_parameter("ssrg_fever_pulse",Vector4(SOURCE_CURVES.fever_bg_alpha(0,t),SOURCE_CURVES.fever_bg_alpha(1,t),SOURCE_CURVES.fever_bg_alpha(2,t),SOURCE_CURVES.fever_bg_alpha(3,t)))

# hud-1 (imported SSRG songs only): SKD's low-life siren. RenderFeverAndLifeGauge (f57998-f579c8) calls
# RenderGaugeSiren(life < 0.3334) (0xF57B9C), which only acts when that differs from GaugeSiren's
# animation.isPlaying: AnimationPlayAndShow(on, rewind) shows and replays GaugeRed from 0, or hides it.
# GaugeSiren is the 'white' sprite gauge_bg_color_red under MainPanel/Anchor/fever_bg (z 900, beside the
# fever_bg_color_black darkening, behind the track at z -500): a red layer over the song background that
# the highway and notes draw over. cover_backdrop.gdshader blends it in as ssrg_siren.
var siren_age=-1.0
const SOURCE_CURVES=preload("res://scripts/ssrg_runtime_curves.gd")
func update_siren(delta: float, playing: bool) -> void:
	var game=world.game
	var presentation=game.ssrg_presentation
	var on=game.ssrg_imported_run() and presentation!=null and presentation.active and not game.synk_art() and game.mode in ["play","paused"] and game.countdown<=0 and float(presentation.life)/100.0<SOURCE_CURVES.SIREN_LIFE_BELOW
	if not on: siren_age=-1.0
	elif siren_age<0.0: siren_age=0.0
	elif playing: siren_age+=delta
	if world.cover_material: world.cover_material.set_shader_parameter("ssrg_siren",SOURCE_CURVES.siren_alpha(siren_age) if siren_age>=0.0 else 0.0)

# effects-7 (imported SSRG songs only): SKD RenderMissShake (f58478-f584f8) moves MainPanel/objects
# (notes, lanes, coolbombs, track, bottom bar) only; resize_bg, particle_sorter, fever_bg, hud and
# hud_eff stay still. SYNK shakes the camera, so the background particle layers ride along with it here
# to stay still on screen (the cover/fever backdrop is the camera's child already).
func hold_backgrounds_still(camera_offset_x: float) -> void:
	for background in background_bank:
		if is_instance_valid(background): background.position.x=camera_offset_x

# Time into the flash shown while a sustain loops it: forward to the .3 point, then back and
# forth between there and the second frame (the first is almost empty, so it would blink).
func loop_age(age: float) -> float:
	if age <= HOLD_RETRIGGER: return age
	var low = 1.0/HIT_FPS
	var span = HOLD_RETRIGGER-low
	var u = fmod(age-HOLD_RETRIGGER, span*2.0)
	return HOLD_RETRIGGER-u if u <= span else low+(u-span)

# Source RenderLongCoolbombTouch rewinds after normalized time > .3.
# Independent tap instances intentionally preserve SYNK's uninterrupted dense-hit flow.
func advance_hits(delta: float, playing: bool) -> void:
	advance_flick_sparks(delta, playing)
	advance_flick_flares(delta, playing)
	var game = world.game
	var exact = skd_channel_hits()
	for i in range(hits.size() - 1, -1, -1):
		var h: Dictionary = hits[i]
		# SKD's flashes belong to no note: held touches drive them after this loop (drive_held_channels),
		# so here every flash just plays on and hides at the end of its run.
		var held = false if exact else sustain_effect_active(h.sustain_entry,world.render_time(),game.ssrg_playable_run)
		# A slide too quick for the flash to keep up: once it ends, the flash finishes its way to
		# the last connector for a moment instead of stopping short.
		var finishing = false
		var strict = game.synk_art()
		if not strict and not exact and not held and playing and not h.sustain_entry.is_empty() and h.get("placed",false) and not h.sustain_entry.has("missed_at") and float(h.get("glide_left",0.0)) > 0.0:
			var last: Dictionary = h.sustain_entry.note
			var end_x = lane_flash_x(world.note_x(SynkChart.lane_at(last, float(last.time)+float(last.duration))))
			if absf(end_x-float(h.x)) > .001:
				finishing = true; h.glide_left = float(h.glide_left)-delta
				h.x = move_toward(float(h.x), end_x, maxf(glide_speed(), absf(end_x-float(h.x))/maxf(float(h.glide_left),.016))*delta)
				h.node.position = flash_point(h.x)
		held = held or finishing
		if playing: h.age += delta; h.spark_age = float(h.get("spark_age",0.0))+delta
		# While a hold or slide is held, the flash plays to its .3 point and then reverses, over
		# and over (like SSRG), instead of snapping back to its first frame.
		var procedural: bool = h.get("procedural",false)
		if held and not exact:
			h.looping = true
		elif h.get("looping",false):
			# Let go: carry on forward from the frame on screen.
			h.looping = false
			if not procedural: h.age = loop_age(h.age)
			# The hold or slide ended at the line: its end cap goes under the same bright core.
			if h.style == "ssrg" and synk_hit_look() and not h.sustain_entry.is_empty() and not h.sustain_entry.has("missed_at") and h.sustain_entry.get("done",false):
				start_cover(h, str(h.kind), true)
				# SYNK mode's impact: one final burst, shards and all.
				if procedural:
					h.age = 0.0; h.spark_age = 0.0
					h.spark_material.set_shader_parameter("seed", randf() * 100.0)
					h.spark_material.set_shader_parameter("count", float(SPARK_COUNT))
		# Held: the calm glow comes up; let go, it fades out quickly (never cut off).
		if procedural and playing:
			h.hold_level = 1.0 if held else move_toward(float(h.hold_level), 0.0, delta/HOLD_GLOW_FADE)
		# SYNK's own styles: their held look comes up under a finger and sinks when it leaves.
		if HIT_LOOKS.has(h.style) and playing:
			var pressed: bool = held or (exact and not h.sustain_entry.is_empty())
			h.hold_level = move_toward(float(h.hold_level), 1.0 if pressed else 0.0, delta/(.07 if pressed else .18))
		advance_cover(h, delta, playing)
		var pulse: bool = h.get("pulse",false)
		var frames: Array=h.get("frames",imported_frames)
		# Held and slide-crossing SYNK flashes draw bloom and sparks apart from here on.
		# SYNK flashes draw bloom and sparks apart: the sparks shoot up on their own tall quad.
		if not h.road and h.style == "ssrg" and frames==synk_frames and synk_core_frames.size()==frames.size(): h.split = true
		var split: bool = h.get("split",false)
		var bloom_done: bool = h.age >= (HOLD_RETRIGGER*2.0 if pulse else HIT_LIFE)
		if split or procedural: bloom_done = bloom_done and float(h.spark_age) >= SPARK_LIFE
		if procedural: bloom_done = bloom_done and float(h.hold_level) <= 0.0
		if HIT_LOOKS.has(h.style): bloom_done = float(h.age) >= HIT_LIFE and float(h.spark_age) >= LOOK_LIFE and float(h.hold_level) <= 0.0
		if (not held and bloom_done) or (game.mode not in ["play", "paused"] and not game.highway_preview):
			hits.remove_at(i); release(h); continue
		if held and not exact:
			var x=world.note_x(SynkChart.lane_at(h.sustain_entry.note, world.render_time()))
			if game.ssrg_playable_run and not strict:x=sustain_finger_x(h.sustain_entry,game.pointers,x)
			# A slide lights a fresh flash on every lane it crosses, as in SSRG (SYNK mode too).
			if (h.road or game.ssrg_playable_run or strict) and not exact and h.kind=="slide" and not finishing:emit_crossed_lane_hits(h,x)
			# SYNK mode: the held flash rides the note's displayed lane exactly, under the slide.
			if strict:
				h.x = x; h.placed = true
				h.node.position = flash_point(h.x)
			# The flash rests on lanes and glides between them, so it visibly passes every
			# connector of a slide rather than jumping from one to the next.
			elif not finishing:
				var target = lane_flash_x(x)
				h.x = move_toward(float(h.x), target, glide_speed()*delta) if h.get("placed",false) else target
				h.placed = true
				h.node.position = flash_point(h.x)
		var shown_age = h.age
		if h.get("looping",false): shown_age = loop_age(h.age)
		elif pulse: shown_age = h.age if h.age <= HOLD_RETRIGGER else maxf(0.0, HOLD_RETRIGGER*2.0-h.age)
		var frame_index = int(shown_age*HIT_FPS)
		if h.road:
			update_road_hit(h,shown_age)
			continue
		if h.style == "lumen":
			h.material.set_shader_parameter("frame", float(mini(10, frame_index)))
			h.material.set_shader_parameter("particles", game.features.effect("Particles"))
		elif split:
			# The bloom follows the loop; the sparks only ever play forward, once, and fade out.
			var bloom_gone: bool = pulse and h.age >= HOLD_RETRIGGER*2.0
			h.material.set_shader_parameter("atlas",synk_core_frames[clampi(frame_index,0,synk_core_frames.size()-1)])
			h.material.set_shader_parameter("core_alpha",0.0 if bloom_gone else 1.0)
			var spark_t = float(h.spark_age)*SPARK_FPS/10.0
			var spark_mat: ShaderMaterial = h.spark_material
			h.spark_node.visible = spark_t < 1.0 and not h.get("no_sparks",false)
			spark_mat.set_shader_parameter("t",spark_t)
			for key in ["tint","recolor","opacity"]: spark_mat.set_shader_parameter(key,h.material.get_shader_parameter(key))
		elif procedural:
			# The impact plays forward once (a slide's lane crossing swells and settles back);
			# a held note's breathing glow takes over after it.
			h.material.set_shader_parameter("frame", (shown_age if pulse else float(h.age))*HIT_FPS)
			h.material.set_shader_parameter("hold", ease(float(h.hold_level), .4))
			# Held: a couple of small sparks now and then, never a strobe.
			if held and playing and float(h.spark_age) >= SPARK_LIFE:
				h.spark_age = 0.0
				h.spark_material.set_shader_parameter("seed", randf() * 100.0)
				h.spark_material.set_shader_parameter("count", float(HELD_SPARKS))
			# A few slim shards and motes thrown up out of it (synk_hit_sparks.gdshader).
			var shard_t = float(h.spark_age)*SPARK_FPS/10.0
			h.spark_node.visible = shard_t < 1.0 and not h.get("no_sparks",false)
			h.spark_material.set_shader_parameter("t",shard_t)
			for key in ["tint","recolor","opacity"]: h.spark_material.set_shader_parameter(key,h.material.get_shader_parameter(key))
		elif not frames.is_empty(): h.material.set_shader_parameter("atlas",frames[mini(frames.size()-1,frame_index)])
		h.material.set_shader_parameter("opacity",game.features.effect("Hit flashes"))
	if exact: drive_held_channels(playing)
