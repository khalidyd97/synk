extends Node
# SYNK mode's stage: the Aura backdrop (synk_stage_aura.gdshader), drawn on the
# screen-filling quad behind the highway in place of the song artwork and SSRG's stage
# effects. Silk ribbons of amber light and an amber glow in the bottom corners, on black;
# they move with the music, grow brighter the longer the combo and answer a held trail.
const SHADER = preload("res://scripts/synk_stage_aura.gdshader")
var world: Node3D
var material: ShaderMaterial
var energy = 0.0
# The trail being held right now: the ribbons swell and shimmer toward it, and while a slide
# moves they flow the way it goes.
var hold_amount = 0.0     # 0..1, eased in and out
var hold_x = 0.5          # screen x (0..1) of the held trail at the judgment line
var slide_amount = 0.0    # 0..1, how fast the held slide is moving, eased
var flow = 0.0            # how far the slide's motion has pushed the ribbons along
var last_lane = -1.0
var last_count = 0
var lane_speed = 0.0      # the slide's speed across lanes, smoothed so zigzags don't jerk the waves
# Each successful hit: 1 at the hit, fading out (the stage pieces flare with it), and where it
# landed on screen.
var hit_glow = 0.0
# Background previews (godot_tests/capture_synk_backdrops.gd): the stage drawn across the whole
# screen, with no cut-out for the road and no song picture.
var full_stage = false
var hit_x = 0.5
var seen_judged = -1

# The lanes of the holds and slides being held right now.
func held_lanes() -> Array:
	var game = world.game
	var lanes: Array = []
	if not (game.mode == "play" or (game.mode == "paused" and game.paused_mode == "play")): return lanes
	var now: float = world.render_time()
	for i in range(world.first_visible_play_index(), game.live.size()):
		var entry: Dictionary = game.live[i]
		if float(entry.note.time) > now: break
		if entry.started and not entry.done and entry.note.kind in ["hold", "slide"]:
			lanes.append(SynkChart.lane_at(entry.note, now))
	return lanes

func follow_held(delta: float, view: Vector2) -> void:
	var lanes = held_lanes()
	var dt = maxf(delta, 0.0)
	var ease = 1.0 - exp(-dt * 4.0)
	# The waves follow a smoothed speed (about a third of a second), so a zigzag slide's sharp
	# turns and a second trail starting or ending don't make them jump.
	var speed = 0.0
	if lanes.is_empty():
		last_lane = -1.0
		hold_amount = lerpf(hold_amount, 0.0, 1.0 - exp(-dt * 3.0))
	else:
		var lane = 0.0
		for l in lanes: lane += float(l)
		lane /= lanes.size()
		var x: Vector2 = world.camera.unproject_position(Vector3(world.lane_world_x(lane) * world.width_at(1.0), 0, 0)) / view
		hold_x = x.x if hold_amount < .05 else lerpf(hold_x, x.x, ease)
		hold_amount = lerpf(hold_amount, 1.0, ease)
		# Only a moving slide counts: when the set of held trails changes, their average jumps.
		if last_lane >= 0.0 and dt > 0.0 and lanes.size() == last_count:
			speed = clampf((lane - last_lane) / dt, -12.0, 12.0)
		last_lane = lane
	last_count = lanes.size()
	lane_speed = lerpf(lane_speed, speed, 1.0 - exp(-dt * 3.0))
	flow += lane_speed * dt * .12
	slide_amount = lerpf(slide_amount, clampf(absf(lane_speed) / 6.0, 0.0, 1.0), 1.0 - exp(-dt * 2.5))
	material.set_shader_parameter("held", hold_amount)
	material.set_shader_parameter("held_x", hold_x)
	material.set_shader_parameter("slide", slide_amount)
	material.set_shader_parameter("flow", flow)

func update(on: bool, delta: float) -> void:
	var backdrop: MeshInstance3D = world.cover_backdrop
	if backdrop == null: return
	if not on:
		if material != null and backdrop.material_override == material: backdrop.material_override = world.cover_material
		return
	var game = world.game
	if material == null:
		material = ShaderMaterial.new(); material.shader = SHADER; material.render_priority = -20
	if backdrop.material_override != material: backdrop.material_override = material
	backdrop.visible = true
	var view: Vector2 = world.get_viewport().get_visible_rect().size
	if view.y <= 0: return
	# The highway's far end on screen: the stage is built around it.
	var vanish: Vector2 = world.camera.unproject_position(Vector3(0, 0, -492.0 * world.SSRG_UNIT)) / view
	var beats = (world.render_time() - game.chart_offset()) * game.chart_bpm() / 60.0
	# Energy: SYNK mode has no rave, so the stage builds with the combo and drops on a miss.
	var target = clampf(float(game.combo) / 120.0, 0.0, 1.0)
	energy = lerpf(energy, target, 1.0 - exp(-delta * 3.0))
	material.set_shader_parameter("vanish", vanish)
	# The rails' lines on screen, so the stage never draws under the highway between them.
	# The Horizon floor has no rails: its road ends at its own edge lines (ssrg_stage.gd horizon_edge),
	# straight on the stage canvas, so take those, at the far end and on the judged line.
	var stage = world.ssrg_theme.original_stage if world.ssrg_theme else null
	var horizon_road: bool = game.synk_highway_design == "horizon" and stage != null
	for side in [-1, 1]:
		var far: Vector2 = world.camera.unproject_position(Vector3(side * 27.0 * world.SSRG_UNIT, 0, -492.0 * world.SSRG_UNIT)) / view
		var near: Vector2 = world.camera.unproject_position(Vector3(side * 607.5 * world.SSRG_UNIT * (1.0 + world.road_spread), 0, 86.0 * world.SSRG_UNIT)) / view
		if horizon_road:
			var edge_x: float = side * stage.horizon_edge(world) * world.SSRG_STEP
			# Its tip: the road runs all the way up (almost to the vanishing point).
			var far_z: float = -world.SSRG_STAGE_DISTANCE * 0.996
			var far_q: float = 1.0 + far_z / world.SSRG_STAGE_DISTANCE
			far = world.camera.unproject_position(Vector3(edge_x * world.width_at(far_q), 0, far_z)) / view
			near = world.camera.unproject_position(Vector3(edge_x * world.width_at(1.0), 0, 0)) / view
		material.set_shader_parameter("road_left" if side < 0 else "road_right", Vector4(far.x, far.y, near.x, near.y))
	if full_stage:
		# The road's top below the screen: nothing on screen counts as under it.
		for name in ["road_left", "road_right"]: material.set_shader_parameter(name, Vector4(0.5, 5.0, 0.5, 6.0))
	material.set_shader_parameter("aspect", view.x / view.y)
	material.set_shader_parameter("beat", fposmod(beats, 1.0))
	material.set_shader_parameter("energy", energy)
	material.set_shader_parameter("tone", world.synk_tone("stage"))
	material.set_shader_parameter("bass", world.loudness)
	material.set_shader_parameter("mids", world.loudness_mids)
	# The recorder turns the song's artwork off behind the highway, but keeps SYNK mode's stage
	# at the player's own brightness so the recorder looks like the highway they play on.
	var brightness: float = game.features.effect("Background brightness")
	if game.uses_recorder_colors(): brightness = float(game.features.effects.get("Background brightness", 1.0))
	material.set_shader_parameter("brightness", brightness)
	material.set_shader_parameter("horizon", 1.0 if game.synk_highway_design == "horizon" else 0.0)
	# The Horizon road builds up the screen through the stage's entrance; the dark under it follows.
	var intro = game.stage_intro
	material.set_shader_parameter("road_build", intro.entrance_raw() if intro != null and intro.running() else 1.0)
	# A "go wild" note just hit (highway_3d.gd go_wild).
	material.set_shader_parameter("wild", world.wild_level())
	material.set_shader_parameter("wild_t", maxf(world.wild_age, 0.0))
	material.set_shader_parameter("wild_scene", SynkWildScenes.index(world.wild_scene))
	# In play, the stage's shader with just the scene playing built in (highway_3d.gd stage_fx_shader).
	var shader: Shader = world.stage_fx_shader(SHADER)
	if material.shader != shader: material.shader = shader
	material.set_shader_parameter("bar_screen", world.wild_bar_screen())
	material.set_shader_parameter("note_screen", world.wild_note_screen())
	material.set_shader_parameter("style", int(game.SYNK_BACKDROP_STYLES.get(game.synk_backdrop_style, 6)))
	# The song's background (set_cover keeps it, or the blurred album art, on the cover material),
	# blended in under the stage; none in the recorder, which turns the song's artwork off.
	var cover_mat: ShaderMaterial = world.cover_material
	var photo: Texture2D = cover_mat.get_shader_parameter("cover_blurred") if cover_mat else null
	var photo_on: bool = photo != null and not bool(cover_mat.get_shader_parameter("plain")) and not game.uses_recorder_colors() and not full_stage
	material.set_shader_parameter("photo_on", photo_on)
	if photo_on:
		material.set_shader_parameter("photo", photo)
		material.set_shader_parameter("photo_aspect", float(photo.get_width()) / maxf(1.0, photo.get_height()))
	follow_held(delta, view)
	material.set_shader_parameter("beats_total", beats)
	if game.judged != seen_judged:
		if seen_judged >= 0 and game.judged > seen_judged and game.judgement != "MISS":
			hit_glow = 1.0
			hit_x = (world.camera.unproject_position(Vector3(world.lane_world_x(float(game.flash_lane)) * world.width_at(1.0), 0, 0)) / view).x
		seen_judged = game.judged
	hit_glow = maxf(0.0, hit_glow - delta / .45)
	material.set_shader_parameter("hit", hit_glow * hit_glow)
	material.set_shader_parameter("hit_x", hit_x)
