class_name SynkVariants
extends RefCounted
# New note types built on the four base kinds (tap, hold, slide, flick). A note carries its
# type in "variant"; the base kind keeps drawing, routing and scoring working, and this
# file adds each type's own rules and look.
#
#   Timing twists   double (tap pair), charge (hold judged on release), ghost (tap that
#                   fades out), echo (faint repeats of a tap)
#   Movement        dir (flick with a direction, "flick_dir"), spin (circle on a pad),
#                   pinch (two slides closing or opening), swap (two slides crossing)
#   Hold variants   pulse (hold re-pressed on each tick), wobble (slide drifting inside
#                   its lane), burst (hold with a second-finger "burst_tap")
#   Risk & reward   bonus (optional tap), fever (chain that starts double score),
#                   shift (a lane-shift warning band; chart-only marker, never judged)
#   Motion          tilt (a tap that runs down the side, off the road; hit by tilting the
#                   phone toward that side, never by a touch; its lane, 0 or 12, picks the side)
const NAMES = {
	"double":"Double tap","charge":"Charge note","ghost":"Ghost note","echo":"Echo note",
	"dir":"Directional flick","spin":"Spin","pinch":"Pinch / spread","swap":"Swap slide",
	"pulse":"Pulse hold","wobble":"Wobble hold","burst":"Burst hold","burst_tap":"Burst hold",
	"bonus":"Bonus note","fever":"Fever note","shift":"Lane shift","tilt":"Tilt note",
}
# Note colours, as hue/saturation/value for the painted art and a tint for marks.
const TINTS = {
	"double":Color("b98cff"), "charge":Color("7fe8ff"), "ghost":Color("dfe8ff"), "echo":Color("8fd0ff"),
	"dir":Color("ff5fa8"), "spin":Color("7dffcf"), "pinch":Color("5ff0e0"), "swap":Color("ff9a5c"),
	"pulse":Color("ff6ad5"), "wobble":Color("9dff6a"), "burst":Color("ffffff"), "burst_tap":Color("ffffff"),
	"bonus":Color("ffd84a"), "fever":Color("ff4fb0"), "shift":Color("ffe27a"), "tilt":Color("5f8dff"),
}
const FLICK_DIRS = {"up":Vector2(0,-1),"left":Vector2(-1,0),"right":Vector2(1,0),"upleft":Vector2(-.7071,-.7071),"upright":Vector2(.7071,-.7071),"down":Vector2(0,1)}
const SsrgRules = preload("res://scripts/ssrg_input_rules.gd")
const FEVER_TIME = 6.0
const SPIN_TURNS = 2.0   # default circles a spin asks for

var game: Node
var fever_until = -INF
var fever_chains: Dictionary = {}   # chain id -> broken
var fever_beat = -1
var spin_trace: Dictionary = {}     # pointer id -> {"at":Vector2,"dir":Vector2}

# Tilt: the phone's roll (steering-wheel turn) away from how the player holds it at rest.
const TILT_ON = 14.0      # degrees of roll that count as a tilt
const TILT_OFF = 8.0      # ... and under this the phone is level again
const TILT_GRACE = .08    # seconds of sensor lag forgiven on a late tilt
var tilt_in_chart = false # whether this run has tilt notes (tilt_note_overlay.gd shows then)
var tilt_flashes: Array = []   # judged tilt notes, {"side","time","grade"}, for the overlay's bursts
var tilt_level = NAN      # the resting roll, in degrees; follows the grip while the phone is level
var tilt_roll = 0.0       # roll away from rest, in degrees (positive: right side down)
var tilt_side = 0         # -1 tilted left, 1 tilted right, 0 level
var tilt_since = -INF     # song time the current tilt began
var tilt_sensor = false   # whether the device reports its angle at all

static func of(n: Dictionary) -> String: return str(n.get("variant",""))

func reset() -> void:
	fever_until = -INF; fever_chains.clear(); fever_beat = -1; spin_trace.clear()
	tilt_level = NAN; tilt_roll = 0.0; tilt_side = 0; tilt_since = -INF; tilt_flashes.clear()

# --- Tilt notes --------------------------------------------------------------------------
# Not on the road: tilt_note_overlay.gd draws them sliding in from the side of the screen.
# Notes no finger can take: touches pass them by.
static func untouched(n: Dictionary) -> bool: return of(n) == "tilt"

# -1 for a note on the left side, 1 on the right.
static func tilt_dir(n: Dictionary) -> int: return -1 if float(n.lane) < float(SynkChart.MAX_LANE)*.5 else 1

# The device's roll in degrees, positive with its right side lower; NAN without a sensor.
# Godot hands gravity over in screen axes (x to the right), turned for landscape already.
static func device_roll() -> float:
	var g: Vector3 = Input.get_gravity()
	if g.length() < .1: g = Input.get_accelerometer()
	if g.length() < .1: return NAN
	return rad_to_deg(asin(clampf(g.x/g.length(), -1.0, 1.0)))

# Each frame: which way the phone is tilted. The arrow keys (or A and D) tilt on a computer.
func read_tilt(delta: float) -> void:
	var side = 0
	var roll = device_roll()
	tilt_sensor = not is_nan(roll)
	if tilt_sensor:
		if bool(game.extras.settings.get("tilt_reverse", false)): roll = -roll
		if is_nan(tilt_level): tilt_level = roll
		tilt_roll = roll-tilt_level
		if tilt_side != 0 and tilt_roll*tilt_side > TILT_OFF: side = tilt_side
		elif absf(tilt_roll) >= TILT_ON: side = 1 if tilt_roll > 0 else -1
		# While the phone is level, the resting angle slowly follows the player's grip.
		if side == 0 and absf(tilt_roll) < TILT_OFF*.75: tilt_level = lerpf(tilt_level, roll, clampf(delta*.5, 0.0, 1.0))
	var keys = (1 if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D) else 0)-(1 if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A) else 0)
	if keys != 0: side = keys
	if side != tilt_side:
		tilt_side = side; tilt_since = game.song_time

# An unstarted tilt note. Tilted its way as it reaches the line: hit, judged by when the tilt
# began (already tilted is on time). Returns true when handled here.
func update_tilt(entry: Dictionary) -> bool:
	var n: Dictionary = entry.note
	if of(n) != "tilt": return false
	var at = float(n.time)
	var t = game.song_time
	if t >= at and tilt_side == tilt_dir(n):
		var late = maxf(0.0, tilt_since-at)
		var error = maxf(0.0, late-TILT_GRACE)
		entry.started = true; entry.pointer = -999; entry.error = error; entry.timing_error = late
		game.judge(entry, error)
	elif t > at+game.hit_good_window("tap")+TILT_GRACE:
		game.judge(entry, -1)
	return true

# --- Rules -----------------------------------------------------------------------------
func fever_active() -> bool: return game.song_time < fever_until

# Notes that hold their own sustain rules: SSRG's long-note sweep leaves them alone.
static func own_sustain(n: Dictionary) -> bool: return of(n) in ["charge","pulse","spin"]

# Optional notes are not part of the chart's judgement count.
static func counted(n: Dictionary) -> bool: return of(n) != "bonus"

# The next time a pulse hold wants a press, or {} once its ticks are done.
func next_pulse_tick(entry: Dictionary) -> Dictionary:
	var checks: Array = entry.note.get("checkpoints",[])
	var i = int(entry.get("checks_done",0))
	if i >= checks.size(): return {}
	return {"time":float(entry.note.time)+float(checks[i]),"index":i}

# A fresh press on a channel: a pulse hold whose next tick is near takes it.
func take_pulse_press(channel: int, at: float, id: int) -> bool:
	for i in range(game.first_live_index(), game.live.size()):
		var entry: Dictionary = game.live[i]
		if float(entry.note.time) > at + 1.0: break
		if entry.done or not entry.started or of(entry.note) != "pulse": continue
		if roundi(float(entry.note.lane)*12.0/float(SynkChart.MAX_LANE)) != channel: continue
		var tick = next_pulse_tick(entry)
		if tick.is_empty(): continue
		var error = absf(at-float(tick.time))
		if error > SsrgRules.good_window(): continue
		entry.pointer = id
		entry.checks_done = int(tick.index)+1
		game.pass_checkpoint(entry, float(entry.note.lane), error, SsrgRules.grade(error))
		return true
	return false

# Started charge, pulse and spin notes. Returns true when handled here.
func update_started(entry: Dictionary) -> bool:
	var n: Dictionary = entry.note
	var kind = of(n)
	if not own_sustain(n): return false
	var t = game.song_time
	var end_at = float(n.time)+float(n.duration)
	var good = SsrgRules.good_window()
	if kind == "charge":
		# Charge: hold through the trail, let go exactly as its end crosses the line.
		var owner = int(entry.pointer)
		var p: Dictionary = game.pointers.get(owner, {})
		if p.is_empty() or p.get("ssrg_ended", false):
			var at = float(p.get("ssrg_event_time", t)) if not p.is_empty() else t
			var error = at-end_at
			# Letting go more than a moment early is a miss: the release is the whole point.
			if p.get("ssrg_canceled", false) or error < -minf(good,.15): game.judge(entry,-1)
			else: game.judge(entry, absf(error))
		elif t > end_at+good: game.judge(entry,-1)
		else: entry.charge = clampf((t-float(n.time))/maxf(.01,float(n.duration)),0.0,1.0)
		return true
	if kind == "pulse":
		var tick = next_pulse_tick(entry)
		if not tick.is_empty() and t > float(tick.time)+good:
			# A tick nobody pressed: a miss, but the hold carries on.
			entry.checks_done = int(tick.index)+1
			game.judged += 1; game.judgment_counts.MISS += 1; game.combo = 0; game.judgement = "MISS"; game.flash = 1
			game.performance_samples.append({"time":float(tick.time),"weight":0.0,"amount":1})
		if t >= end_at and next_pulse_tick(entry).is_empty(): game.judge(entry, float(entry.get("error",0.0)))
		return true
	if kind == "spin":
		track_spin(entry)
		if t >= end_at:
			var need = float(n.get("turns",SPIN_TURNS))
			var share = float(entry.get("spin_turns",0.0))/maxf(.1,need)
			if share >= 1.0: game.judge(entry,0.0,true,"PERFECT")
			elif share >= .7: game.judge(entry,0.0,true,"GREAT")
			elif share >= .4: game.judge(entry,0.0,true,"GOOD")
			else: game.judge(entry,-1)
		return true
	return false

# Spin: every finger on the screen adds how far its direction of travel has turned.
func track_spin(entry: Dictionary) -> void:
	var turned = 0.0
	for id in game.pointers:
		var p: Dictionary = game.pointers[id]
		var at: Vector2 = p.position*Vector2(game.field.size.x/maxf(1.0,game.field.size.y),1.0)
		var trace: Dictionary = spin_trace.get(id, {})
		if trace.is_empty(): spin_trace[id] = {"at":at,"dir":Vector2.ZERO}; continue
		var step: Vector2 = at-trace.at
		if step.length() < .006: continue
		var dir = step.normalized()
		if trace.dir != Vector2.ZERO: turned = maxf(turned, absf(trace.dir.angle_to(dir)))
		spin_trace[id] = {"at":at,"dir":dir}
	for id in spin_trace.keys():
		if not game.pointers.has(id): spin_trace.erase(id)
	entry.spin_turns = float(entry.get("spin_turns",0.0))+turned/TAU

# Auto play: pulse ticks, charge fill and spin turns advance on their own.
func autoplay(entry: Dictionary) -> void:
	var n: Dictionary = entry.note
	var kind = of(n)
	if kind == "pulse":
		var tick = next_pulse_tick(entry)
		if not tick.is_empty() and game.song_time >= float(tick.time):
			entry.checks_done = int(tick.index)+1
			game.pass_checkpoint(entry, float(n.lane), 0.0, "PERFECT")
	elif kind == "charge":
		entry.charge = clampf((game.song_time-float(n.time))/maxf(.01,float(n.duration)),0.0,1.0)
	elif kind == "spin":
		entry.spin_turns = (game.song_time-float(n.time))/maxf(.01,float(n.duration))*float(n.get("turns",SPIN_TURNS))

# A directional flick's swipe: far enough along its arrow, and mostly that way.
static func flick_swiped(displacement: Vector2, dir_name: String, lifted: bool) -> bool:
	var d: Vector2 = FLICK_DIRS.get(dir_name, FLICK_DIRS.up)
	var along = displacement.dot(d)
	var across = absf(displacement.cross(d))
	if along >= .03 and along > across*1.0: return true
	return lifted and along >= .012 and along > across*1.6

# Bonus notes: a hit adds score with no combo; a miss costs nothing. Returns true if handled.
func judge_bonus(entry: Dictionary, error: float) -> bool:
	if of(entry.note) != "bonus": return false
	entry.done = true
	if error < 0: return true
	for i in 2: game.add_points("PERFECT")
	game.field.world.spawn_hit(float(entry.note.lane),"tap",0,{},int(entry.get("pointer",-999)))
	burst_flash(float(entry.note.lane), 1)
	return true

# After a judgement: fever chains, burst flashes and fever's double score.
func after_judged(entry: Dictionary, grade: String) -> void:
	var kind = of(entry.note)
	if kind == "fever":
		var chain = str(entry.note.get("chain","0"))
		if grade in ["MISS","GOOD"]: fever_chains[chain] = true
		elif bool(entry.note.get("chain_end",false)) and not fever_chains.get(chain,false):
			fever_until = game.song_time+FEVER_TIME
			for lane in SynkChart.LANES: game.field.world.spawn_hit(float(lane),"flick")
			game.field.world.rail_flare()
	if kind == "burst_tap" and grade != "MISS": burst_flash(float(entry.note.lane), 2)
	if kind == "tilt":
		tilt_flashes.append({"side":tilt_dir(entry.note),"time":game.field.world.render_time(),"grade":grade})
		if tilt_flashes.size() > 8: tilt_flashes.pop_front()
	if grade != "MISS" and fever_active(): game.add_points(grade)

func burst_flash(lane: float, reach: int) -> void:
	for k in range(-reach, reach+1):
		if k == 0: continue
		var l = clampf(lane+k*1.0, 0.0, float(SynkChart.MAX_LANE))
		game.field.world.spawn_hit(l,"tap")
	game.field.world.rail_flare()

# Each frame of play: fever keeps the rails flaring on the beat.
func process() -> void:
	read_tilt(game.get_process_delta_time())
	# A lane-shift band reaching the line sweeps a flash across every lane.
	for entry in game.variant_decor:
		if entry.started or game.song_time < float(entry.note.time): continue
		entry.started = true
		for lane in SynkChart.LANES: game.field.world.spawn_hit(float(lane),"tap")
		game.field.world.rail_flare()
	if not fever_active(): return
	var beat = floori((game.song_time-game.chart_offset())*game.chart_bpm()/60.0)
	if beat != fever_beat:
		# Double score: the rails flare on every beat and the edge lanes flash every other one.
		fever_beat = beat; game.field.world.rail_flare()
		if beat % 2 == 0:
			for lane in [0.0, float(SynkChart.MAX_LANE)]: game.field.world.spawn_hit(lane,"flick")

# --- Look ------------------------------------------------------------------------------
var badge_textures: Dictionary = {}

# White marks drawn once, then tinted per note with source_tint.
func badge(name: String) -> ImageTexture:
	if badge_textures.has(name): return badge_textures[name]
	var w = 512 if name == "shift" else 128
	var h = 128 if name == "shift" else 128
	var img = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var p = Vector2((x+.5)/w*2.0-1.0, (y+.5)/h*2.0-1.0)
			if name == "shift": p.x *= float(w)/h
			var d = badge_distance(name, p)
			var core = clampf(1.0-smoothstep(0.0, .035, d), 0.0, 1.0)
			var glow = exp(-maxf(d,0.0)*maxf(d,0.0)/.012)*.55
			var a = clampf(core+glow*(1.0-core), 0.0, 1.0)
			img.set_pixel(x, y, Color(1,1,1,a))
	img.generate_mipmaps()
	var tex = ImageTexture.create_from_image(img)
	badge_textures[name] = tex
	return tex

static func seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa = p-a; var ba = b-a
	return (pa-ba*clampf(pa.dot(ba)/ba.dot(ba),0.0,1.0)).length()

func badge_distance(name: String, p: Vector2) -> float:
	match name:
		"ring": return absf(p.length()-.62)-.07
		"thin_ring": return absf(p.length()-.7)-.035
		"dot": return p.length()-.3
		"arrow":
			# A bold chevron pointing up.
			return minf(seg(p,Vector2(-.55,.25),Vector2(0,-.35)), seg(p,Vector2(0,-.35),Vector2(.55,.25)))-.11
		"spin":
			var ang = atan2(p.y, p.x)
			var r = absf(p.length()-.6)-.07
			var gap = fposmod(ang, TAU/3.0) < .5
			var d = r if not gap else 1.0
			# Three arrowheads chasing round the ring.
			for k in 3:
				var a0 = k*TAU/3.0+.5
				var tip = Vector2(cos(a0),sin(a0))*.6
				var back = Vector2(cos(a0-.45),sin(a0-.45))
				d = minf(d, minf(seg(p,tip,back*.42), seg(p,tip,back*.8))-.06)
			return d
		"star":
			var ang = atan2(p.y, p.x)+PI*.5
			var k = fposmod(ang, TAU/5.0)-TAU/10.0
			var rad = lerpf(.32,.78,pow(absf(cos(k*2.5)),6.0))
			return p.length()-rad
		"pips": return minf((p-Vector2(-.32,0)).length(),(p-Vector2(.32,0)).length())-.2
		"shift":
			# <  >  arrows across a wide band.
			var d = 1.0
			for cx in [-2.4,-1.2,1.2,2.4]:
				var s = 1.0 if cx > 0 else -1.0
				var c = Vector2(cx,0)
				d = minf(d, minf(seg(p,c+Vector2(-.25*s,-.45),c+Vector2(.25*s,0)), seg(p,c+Vector2(.25*s,0),c+Vector2(-.25*s,.45)))-.1)
			d = minf(d, seg(p,Vector2(-.6,0),Vector2(.6,0))-.08)
			return d
	return 1.0

# Adds a variant's marks to a freshly built note node and recolours its head.
# A shader parameter the note never set reads as null: use the shader's default then.
func shader_float(m: ShaderMaterial, name: String, fallback: float) -> float:
	var value = m.get_shader_parameter(name)
	return float(value) if value != null else fallback

func decorate(world: Node, node: Node3D, note: Dictionary) -> void:
	var kind = of(note)
	if kind == "" or not world.uses_projected_highway(): return
	var tint: Color = TINTS.get(kind, Color.WHITE)
	var head: GeometryInstance3D = node.get_child(0) if node.get_child_count() > 0 else null
	var parts: Dictionary = {}
	if kind not in ["shift"]:
		# Turn the head and trail from their gold to the variant's colour.
		var delta = tint.h-.096
		var saturation = 1.0 if tint.s > .3 else .2
		for child in node.get_children():
			if not child is GeometryInstance3D: continue
			var m = world.own_material(child)
			if not m is ShaderMaterial or m.shader == null: continue
			var code: String = m.shader.code
			if code.contains("reference_note_body"):
				m.set_shader_parameter("hue_shift", shader_float(m, "hue_shift", 0.0)+delta)
				m.set_shader_parameter("saturation_scale", shader_float(m, "saturation_scale", 1.0)*saturation)
				m.set_shader_parameter("core_tint", tint)
				m.set_shader_parameter("bar_glow", tint)
				if child == head: parts.head_material = m
			elif m.get_shader_parameter("beam_tone") != null:
				var tone: Vector3 = m.get_shader_parameter("beam_tone")
				m.set_shader_parameter("beam_tone", Vector3(tone.x+delta, tone.y*saturation, tone.z))
				m.set_shader_parameter("line_glow", tint)
				m.set_shader_parameter("tint", tint)
	var lane = float(note.lane)
	match kind:
		"double": parts.mark = add_badge(world, node, "pips", lane, 0.0, .42, tint, Vector2(0,.62))
		"charge": parts.ring = add_badge(world, node, "ring", lane, float(note.duration), 1.05, tint)
		"echo": parts.mark = add_badge(world, node, "thin_ring", lane, 0.0, .95, tint)
		"dir":
			var arrow = add_badge(world, node, "arrow", lane, 0.0, .62, Color(1,1,1), Vector2.ZERO)
			var d: Vector2 = FLICK_DIRS.get(str(note.get("flick_dir","up")), FLICK_DIRS.up)
			arrow.rotate_object_local(Vector3.BACK, -atan2(d.x, -d.y))
			arrow.set_meta("variant_lift", Vector2(d.x, -d.y))
			parts.arrow = arrow
		"spin":
			parts.ring = add_badge(world, node, "spin", lane, 0.0, 1.7, tint)
		"pulse":
			var ticks: Array = []
			for offset in note.get("checkpoints",[]): ticks.append(add_badge(world, node, "ring", lane, float(offset), 1.05, tint))
			parts.ticks = ticks
		"burst_tap": parts.mark = add_badge(world, node, "star", lane, 0.0, .9, Color("fff2a8"))
		"bonus": parts.mark = add_badge(world, node, "star", lane, 0.0, .8, tint)
		"tilt":
			# Never on the road: the side overlay draws it.
			for child in node.get_children(): child.visible = false
		"fever": parts.mark = add_badge(world, node, "star", lane, 0.0, .55, Color("ffd0f0"), Vector2(0,.55))
		"shift":
			for child in node.get_children(): child.visible = false
			# As wide as the road (the projection scales it with the lanes).
			var base = 116.0*world.SSRG_UNIT*world.ssrg_art_scale()
			var road = (world.note_x(float(SynkChart.MAX_LANE))-world.note_x(0.0))*.92
			parts.band = add_badge(world, node, "shift", float(SynkChart.MAX_LANE)*.5, 0.0, road/base*.25, tint, Vector2.ZERO, Vector2(4.0,1.0))
	node.set_meta("variant_parts", parts)

func add_badge(world: Node, parent: Node3D, name: String, lane: float, offset: float, size: float, tint: Color, lift: Vector2 = Vector2.ZERO, aspect: Vector2 = Vector2.ONE) -> MeshInstance3D:
	var base = 116.0*world.SSRG_UNIT*world.ssrg_art_scale()
	var quad = QuadMesh.new(); quad.size = Vector2(base*size*aspect.x, base*size*aspect.y)
	var m = ShaderMaterial.new(); m.shader = preload("res://scripts/reference_note.gdshader")
	m.set_shader_parameter("artwork", badge(name)); m.set_shader_parameter("approach_glow", false)
	m.set_shader_parameter("source_tint", tint); m.set_shader_parameter("note_brightness_applies", false)
	m.render_priority = 3
	var mark = world.mesh_node(quad, parent, m)
	mark.position = Vector3(world.note_x(lane)+lift.x*base, .14+lift.y*base, -offset*world.travel_speed())
	mark.rotation = world.camera.rotation
	mark.extra_cull_margin = world.TRACK_LENGTH+world.SSRG_STAGE_DISTANCE
	mark.set_meta("variant_mark", true)
	return mark

# Per frame, for a visible note with marks.
func animate(world: Node, node: Node3D, entry: Dictionary) -> void:
	var parts: Dictionary = node.get_meta("variant_parts", {})
	if parts.is_empty(): return
	var n: Dictionary = entry.note
	var kind = of(n)
	var z = node.position.z   # how far past the judgement line the note's head is
	var travel = world.travel_speed()
	var time = world.animation_time
	match kind:
		"ghost":
			# Bright far away, gone by the last third of the road.
			# How far down the screen the note is, 0 at the horizon and 1 on the line.
			var q = world.ssrg_approach(z)
			var shown = 1.0-smoothstep(.35, .62, q)
			if parts.has("head_material"): parts.head_material.set_shader_parameter("opacity", shown)
		"echo":
			if parts.has("head_material"): parts.head_material.set_shader_parameter("opacity", .55)
			parts.mark.material_override.set_shader_parameter("source_tint", Color(TINTS.echo, .5+.4*sin(time*TAU*2.0)))
		"charge":
			var fill = float(entry.get("charge",0.0))
			var ring: MeshInstance3D = parts.ring
			var held = entry.started and not entry.done
			ring.scale = Vector3.ONE*(1.0+(.25*sin(time*TAU*4.0)*fill if held else 0.0))
			ring.material_override.set_shader_parameter("source_tint", Color(TINTS.charge.lerp(Color.WHITE, fill), .45+.55*fill))
		"dir":
			var arrow: MeshInstance3D = parts.arrow
			var lift: Vector2 = arrow.get_meta("variant_lift")
			var base = 116.0*world.SSRG_UNIT*world.ssrg_art_scale()
			var nudge = (.35+.18*sin(time*TAU*2.0))*base
			arrow.position = Vector3(world.note_x(float(n.lane))+lift.x*nudge, .14+lift.y*nudge, 0.0)
		"spin":
			var ring: MeshInstance3D = parts.ring
			var active = entry.started and not entry.done
			# Once started, the pad waits on the judgement line and spins as the finger turns.
			ring.position.z = -z if active and z > 0.0 else 0.0
			var turns = float(entry.get("spin_turns",0.0))
			ring.rotation = world.camera.rotation
			ring.rotate_object_local(Vector3.BACK, -turns*TAU if active else -time*1.5)
			var need = float(n.get("turns",SPIN_TURNS))
			ring.material_override.set_shader_parameter("source_tint", Color(TINTS.spin.lerp(Color.WHITE, .5*clampf(turns/need,0,1)), .9))
		"pulse":
			var done = int(entry.get("checks_done",0))
			for i in parts.ticks.size():
				var tick: MeshInstance3D = parts.ticks[i]
				tick.visible = i >= done
				tick.scale = Vector3.ONE*(1.0+.15*sin(time*TAU*2.0+i))
		"bonus", "fever", "burst_tap":
			parts.mark.rotation = world.camera.rotation
			parts.mark.rotate_object_local(Vector3.BACK, time*2.0)
		"shift":
			# Pulses on its way down, then fades as it reaches the line.
			var q = world.ssrg_approach(z)
			parts.band.material_override.set_shader_parameter("source_tint", Color(TINTS.shift, (.55+.45*sin(time*TAU*3.0))*(1.0-smoothstep(.75,.95,q))))
