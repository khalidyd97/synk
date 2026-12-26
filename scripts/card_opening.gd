extends Control
# Opening a pack: the finger tears the top off (a tap does it too) and the cards inside show behind the torn
# edge. The pack sinks, and they rise out of its mouth one after another and settle in a row, face down; the
# best one comes last, after a held breath when it is Gold or better. A tap hurries this along. Each card
# turns over when it is tapped or the finger slides across it. The pack was already paid for and its cards
# saved by card_store.gd, so this only shows them.
signal closed
signal again
signal looked_at(card: Dictionary)
const Arcade = preload("res://scripts/arcade_style.gd")
const Store = preload("res://scripts/card_store.gd")
const CardFace = preload("res://scripts/card_face.gd")
const CardPack = preload("res://scripts/card_pack.gd")
const CoinButton = preload("res://scripts/coin_button.gd")
const UiSound = preload("res://scripts/ui_sound.gd")
const PACK_HEIGHT = 640.0
const CARD_WIDTH = 270.0
const CARD_GAP = 26.0
# The way out of the pack, in seconds after the top is off.
const SINK_FROM = .10
const SINK_TIME = .46
const FIRST_OUT = .50
const APART = .17         # between one card and the next
const HOLD_BREATH = .55   # more before a Gold card or better
const FLIGHT = .66
const LEAVE_TIME = .38    # the empty pack drops away
const HURRY = 3.0
const IN_PACK = .84       # how wide the cards lie in the pack, in pack widths
const PEEK = .085         # their top edge, in pack widths from the top: above the tear, behind the strip
const DONE_AT = .5   # letting go past here finishes the tear

var shop: Control
var phase = "off"   # "tear", "deal", "turn", "done"
var pulls: Array = []
var pack: Control
var glow: TextureRect
var hint: Label
var faces: Array = []
var notes: Array = []   # what is written under each card
var sparks: Control
var beam: Control        # light out of the pack's mouth, behind the cards
var lining: Control      # the inside of the pack's back, behind the cards
var out_time = 0.0       # how far the way out has come
var pace = 1.0
var sent = 0             # cards on their way
var beam_power = 0.0
var home = Vector2.ZERO  # where the pack is held while it is torn
var bursts: Array = []  # {"at", "age", "color", "big"}
var reveal: Button
var more: Button
var done: Button
var pressing = false
var moved = false
var press_at = Vector2.ZERO
var opened_at = 0
var clock = 0.0
var tearing: Tween
var play: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP; visible = false
	var dark = ColorRect.new(); dark.color = Color(.028, .028, .034, 1); dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark); dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The room is dark well past this control: the shop's canvas stops at the safe area.
	dark.offset_left = -600; dark.offset_top = -600; dark.offset_right = 600; dark.offset_bottom = 600
	glow = TextureRect.new(); glow.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(glow)
	var soft = GradientTexture2D.new(); soft.width = 256; soft.height = 256; soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(.5, .5); soft.fill_to = Vector2(1, .5)
	var ramp = Gradient.new(); ramp.offsets = PackedFloat32Array([0, .35, .7, 1]); ramp.colors = PackedColorArray([Color(1, 1, 1, .85), Color(1, 1, 1, .32), Color(1, 1, 1, .08), Color(1, 1, 1, 0)])
	soft.gradient = ramp; glow.texture = soft; glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	beam = Control.new(); beam.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(beam); beam.draw.connect(draw_beam)
	var bright = CanvasItemMaterial.new(); bright.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; beam.material = bright
	lining = Control.new(); lining.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(lining); lining.draw.connect(draw_lining)
	pack = CardPack.new(); add_child(pack)
	hint = words("Swipe across the top to open", 30, Color(Arcade.TEXT, .8))
	reveal = pill("Turn all over", "surface", turn_all)
	more = pill("Open another", "surface", func(): again.emit())
	done = pill("Done", "primary", close)
	sparks = Control.new(); sparks.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(sparks)
	sparks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); sparks.draw.connect(draw_sparks)
	resized.connect(layout)

func words(text: String, font_size: int, color: Color) -> Label:
	var label = Label.new(); label.text = text; label.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(label)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Arcade.sans(600)); label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color); return label
func pill(text: String, role: String, action: Callable) -> Button:
	var button = CoinButton.new(); button.caption = text; button.role = role; add_child(button)
	button.pressed.connect(action); button.visible = false; return button

# --- The show ---
func start(which: Dictionary, cards: Array, cover: Texture2D = null) -> void:
	stop(); pulls = cards; phase = "tear"; visible = true; opened_at = 0; bursts = []; pressing = false
	pack.show_pack(which, cover); pack.tear = 0.0; pack.modulate = Color.WHITE; pack.scale = Vector2.ONE; pack.rotation = 0; pack.visible = true
	pack.strip.modulate.a = 1.0; pack.strip.position = Vector2.ZERO
	out_time = 0.0; pace = 1.0; sent = 0; beam_power = 0.0
	for face in faces: face.queue_free()
	for note in notes: note.queue_free()
	faces = []; notes = []
	for i in pulls.size():
		var face = CardFace.new(); add_child(face); face.visible = false; face.show_back = true
		face.show_card(pulls[i], shop.cover_of(pulls[i])); faces.append(face)
		move_child(face, pack.get_index())   # behind the pack's front, before its lining
		var note = words("", 26, Arcade.TEXT); note.visible = false; notes.append(note)
	move_child(sparks, -1)
	reveal.visible = false; more.visible = false; done.visible = false; hint.visible = true; hint.text = "Swipe across the top to open"
	glow.modulate = Color(best_color(), .22)
	layout()
	pack.modulate.a = 0.0; pack.scale = Vector2.ONE * .8
	play = create_tween().set_parallel(true)
	play.tween_property(pack, "modulate:a", 1.0, .2)
	play.tween_property(pack, "scale", Vector2.ONE, .45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func stop() -> void:
	for tween in [play, tearing]:
		if tween and tween.is_running(): tween.kill()
	phase = "off"
func best_color() -> Color:
	var best = 0
	for pull in pulls: best = maxi(best, int(pull.grade))
	return Store.GRADES[best].color

func row_place(index: int) -> Rect2:
	var gap = CARD_GAP; var count = maxi(1, pulls.size())
	var wide = minf(CARD_WIDTH, (size.x - 40.0 - gap * (count - 1)) / count)
	var left = (size.x - wide * count - gap * (count - 1)) * .5
	return Rect2(left + index * (wide + gap), size.y * .44 - wide * CardFace.TALL * .5, wide, wide * CardFace.TALL)

func layout() -> void:
	if pack == null: return
	var tall = minf(PACK_HEIGHT, size.y * .76)
	pack.size = Vector2(tall / CardPack.TALL, tall); pack.pivot_offset = pack.size * .5
	home = Vector2((size.x - pack.size.x) * .5, size.y * .44 - tall * .5)
	if phase != "deal": pack.position = home
	lining.size = pack.size; lining.pivot_offset = pack.pivot_offset; lining.queue_redraw()
	hint.position = Vector2(0, size.y - 96); hint.size = Vector2(size.x, 60)
	var reach = size.y * 2.0; glow.size = Vector2.ONE * reach; glow.position = Vector2(size.x, size.y * .88) * .5 - glow.size * .5
	for i in faces.size():
		var place = row_place(i); faces[i].size = place.size; faces[i].pivot_offset = place.size * .5
		if phase in ["turn", "done"]: faces[i].position = place.position
		notes[i].position = Vector2(place.position.x - 10, place.end.y + 14); notes[i].size = Vector2(place.size.x + 20, 40)
	var bottom = size.y - 116.0
	reveal.size = Vector2(340, 104); reveal.position = Vector2((size.x - 340) * .5, bottom)
	more.size = Vector2(440, 104); done.size = Vector2(300, 104)
	more.position = Vector2(size.x * .5 - 380, bottom); done.position = Vector2(size.x * .5 + 80, bottom)

# --- The finger ---
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed: pressing = true; moved = false; press_at = event.position
		elif pressing:
			pressing = false
			if phase == "tear": let_go()
			elif phase == "deal" and not moved: pace = HURRY
			elif phase in ["turn", "done"] and not moved: tap(event.position)
	elif event is InputEventMouseMotion and pressing:
		if event.position.distance_to(press_at) > 14.0: moved = true
		if phase == "tear" and moved: follow(event.position)
		elif phase == "turn" and moved: slide(event.position)

# The tear runs to exactly where the finger is; it never closes up again under it.
func follow(at: Vector2) -> void:
	if tearing and tearing.is_running(): return
	var along = (at.x - pack.position.x) / pack.size.x
	if along > pack.tear and absf(at.y - pack.position.y - CardPack.RIP * pack.size.x) < pack.size.y * .45:
		if int(along * 9.0) > int(pack.tear * 9.0): buzz(8)
		pack.tear = along; glow.modulate.a = .22 + .45 * pack.tear
		if pack.tear >= .98: rip()
func let_go() -> void:
	if tearing and tearing.is_running(): return
	if not moved or pack.tear > DONE_AT:
		tearing = create_tween()
		tearing.tween_property(pack, "tear", 1.0, .30 * (1.0 - pack.tear) + .04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tearing.tween_callback(rip)
	elif pack.tear > 0.0:
		tearing = create_tween(); tearing.tween_property(pack, "tear", 0.0, .22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
func tap(at: Vector2) -> void:
	var i = card_under(at)
	if i < 0: return
	if faces[i].show_back: turn(i)
	elif not faces[i].has_meta("turning"): looked_at.emit(pulls[i])
func slide(at: Vector2) -> void:
	var i = card_under(at)
	if i >= 0 and faces[i].show_back: turn(i)
func card_under(at: Vector2) -> int:
	for i in faces.size():
		if row_place(i).grow(8).has_point(at): return i
	return -1
func buzz(ms: int) -> void:
	if shop.game.extras and bool(shop.game.extras.settings.get("vibration", true)): Input.vibrate_handheld(ms)

# --- Off comes the top, out come the cards ---
func rip() -> void:
	if phase != "tear": return
	phase = "deal"; pack.tear = 1.0; hint.visible = false; pressing = false; buzz(25); UiSound.play(self, "whoosh")
	burst(pack.position + Vector2(pack.size.x * .5, CardPack.RIP * pack.size.x), best_color(), true)
	if play and play.is_running(): play.kill()
	pack.modulate.a = 1.0; pack.scale = Vector2.ONE
	play = create_tween().set_parallel(true)
	play.tween_property(pack.strip, "position", Vector2(size.x * .14, -size.y * .5), .5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	play.tween_property(pack.strip, "rotation", 1.3, .5); play.tween_property(pack.strip, "modulate:a", 0.0, .4).set_delay(.1)
	play.tween_property(glow, "modulate:a", .75, .16); play.tween_property(glow, "modulate:a", .30, .9).set_delay(.2)
	out_time = 0.0; sent = 0; pace = 1.0

func rare_last() -> bool: return not pulls.is_empty() and int(pulls[-1].grade) >= Store.GOLD
func leaves_at(index: int) -> float:
	return FIRST_OUT + index * APART + (HOLD_BREATH if index == faces.size() - 1 and rare_last() else 0.0)
static func ease_out(t: float) -> float: return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)
static func span(from: float, to: float, t: float) -> float: return smoothstep(0.0, 1.0, clampf((t - from) / maxf(.001, to - from), 0.0, 1.0))

# Where a card lies in the pack: it moves and turns with it. Also its size against its place in the row.
func in_pack(index: int) -> Dictionary:
	var w = pack.size.x; var loose = index - (faces.size() - 1) * .5
	var middle = Vector2(w * (.5 + loose * .007), w * (PEEK + IN_PACK * CardFace.TALL * .5 + (faces.size() - 1 - index) * .006))
	return {"at": pack.get_transform() * middle, "turn": pack.rotation + loose * .006, "scale": w * IN_PACK / faces[index].size.x * pack.scale.x}
func put(face: Control, at: Vector2, turn_by: float, grow: float) -> void:
	face.position = at - face.size * .5; face.rotation = turn_by; face.scale = Vector2.ONE * grow

# The whole way out, posed from out_time alone.
func pose_out() -> void:
	var t = out_time; var last = faces.size() - 1
	# The pack sinks until its mouth is just under the row, kicks back as each card leaves, and drops away.
	var low = row_place(0).end.y + 34.0 - CardPack.RIP * pack.size.x
	var y = lerpf(home.y, low, span(SINK_FROM, SINK_FROM + SINK_TIME, t)); var shake = 0.0
	for i in faces.size():
		var since = t - leaves_at(i)
		if since > 0.0: y += 60.0 * since / .06 * exp(1.0 - since / .06) * .28
	if rare_last():
		var wait = clampf((t - leaves_at(last) + HOLD_BREATH) / HOLD_BREATH, 0.0, 1.0)
		if t < leaves_at(last): shake = wait * wait
		beam_power = maxf(.55 * span(0.0, .3, t), 1.0 if t >= leaves_at(last) else shake)
	else: beam_power = .55 * span(0.0, .3, t)
	var gone = clampf((t - leaves_at(last) - FLIGHT * .55) / LEAVE_TIME, 0.0, 1.0)
	beam_power *= 1.0 - gone
	pack.position = Vector2(home.x + sin(t * 71.0) * 5.0 * shake, y + (size.y * 1.12 - low) * gone * gone)
	pack.rotation = sin(t * 57.0) * .012 * shake
	for i in faces.size():
		var start = in_pack(i); var place = row_place(i); var goal = place.get_center()
		var p = clampf((t - leaves_at(i)) / FLIGHT, 0.0, 1.0)
		if p <= 0.0: put(faces[i], start.at, start.turn, start.scale); continue
		# Up out of the mouth first, then across to its place, with a lean into the curve.
		var across = span(.26, 1.0, p); var side = clampf((goal.x - start.at.x) / maxf(1.0, size.x * .5), -1.0, 1.0)
		var at = Vector2(lerpf(start.at.x, goal.x, across), lerpf(minf(start.at.y, low + pack.size.x * .69), goal.y, ease_out(p)) - 46.0 * sin(PI * p))
		put(faces[i], at, side * .34 * sin(PI * p) * (1.0 - .3 * p), lerpf(start.scale, 1.0, across) + .05 * sin(PI * p))
	while sent <= last and t >= leaves_at(sent):
		var best = sent == last and rare_last(); var from = Vector2(size.x * .5, low + CardPack.RIP * pack.size.x)
		if best: burst(from, best_color(), true); UiSound.play(self, "bonus"); buzz(30)
		else: puff(from, Arcade.TEXT); UiSound.play(self, "click"); buzz(8)
		sent += 1
	if t >= leaves_at(last) + maxf(FLIGHT, FLIGHT * .55 + LEAVE_TIME): dealt()
func dealt() -> void:
	phase = "turn"; pack.visible = false; pack.strip.position = Vector2.ZERO; pack.rotation = 0.0; beam_power = 0.0; beam.queue_redraw(); lining.visible = false
	for face in faces: face.rotation = 0.0; face.scale = Vector2.ONE
	layout()
	hint.visible = false; reveal.visible = true; fade_in(reveal)

func turn(index: int) -> void:
	var face = faces[index]
	if not face.show_back or face.has_meta("turning"): return
	face.set_meta("turning", true)
	var grade = int(pulls[index].grade); var rare = grade >= Store.GOLD
	var half = .10 if not rare else .16
	var tween = create_tween()
	tween.tween_property(face, "scale", Vector2(0.02, 1.06), half).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(func():
		face.show_back = false
		buzz(35 if rare else 10)
		if rare: UiSound.play(self, "bonus"); glow.modulate = Color(Store.GRADES[grade].color, .7); create_tween().tween_property(glow, "modulate:a", .34, .9)
		if grade >= 1: burst(row_place(index).get_center(), Store.GRADES[grade].color, rare))
	tween.tween_property(face, "scale", Vector2.ONE, half * 1.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func(): face.remove_meta("turning"))
	# The light crosses it once; that does not hold up a second tap.
	if not rare: create_tween().tween_property(face, "sheen", 1.0, .7).from(0.0).set_delay(half)
	var note = notes[index]; var pull = pulls[index]
	if pull.fresh: note.text = "New"; note.add_theme_color_override("font_color", Color("ff8a5b"))
	elif pull.better: note.text = "Now " + str(Store.GRADES[grade].name); note.add_theme_color_override("font_color", Store.GRADES[grade].color)
	else: note.text = "Have it · +%d coins" % int(pull.refund) if int(pull.refund) > 0 else "Have it"; note.add_theme_color_override("font_color", Color(Arcade.TEXT, .62))
	note.visible = true; note.modulate.a = 0.0; create_tween().tween_property(note, "modulate:a", 1.0, .2).set_delay(half * 2.0)
	opened_at += 1
	if opened_at == faces.size(): finish()
func turn_all() -> void:
	reveal.visible = false
	for i in faces.size():
		if not faces[i].show_back: continue
		get_tree().create_timer(i * .13).timeout.connect(func(): if phase == "turn" and i < faces.size(): turn(i))
func finish() -> void:
	phase = "done"; reveal.visible = false
	shop.set_again(more); more.visible = true; done.visible = true; fade_in(more, .35); fade_in(done, .35)
func fade_in(what: Control, wait: float = 0.0) -> void:
	what.modulate.a = 0.0; create_tween().tween_property(what, "modulate:a", 1.0, .2).set_delay(wait)

# Back: past the show to its end first, then out.
func back() -> void:
	if phase == "tear":
		if not (tearing and tearing.is_running()): moved = false; let_go()
	elif phase == "deal": pace = HURRY
	elif phase == "turn": turn_all()
	elif phase == "done": close()
func close() -> void:
	stop(); visible = false; closed.emit()

# --- Light ---
func burst(at: Vector2, color: Color, big: bool) -> void: bursts.append({"at": at, "age": 0.0, "color": color, "big": big, "seed": bursts.size() * 7 + 3})
func puff(at: Vector2, color: Color) -> void: bursts.append({"at": at, "age": 0.0, "color": color, "big": false, "soft": true, "seed": randi() % 900})
func _process(delta: float) -> void:
	if not visible: return
	clock += delta
	if phase == "deal": out_time += delta * pace; pose_out()
	elif phase == "tear" and not faces.is_empty():
		# The cards lie in the pack from the start; the front hides all of them until it is torn.
		beam_power = .5 * pack.tear
		for i in faces.size():
			var lie = in_pack(i); put(faces[i], lie.at, lie.turn, lie.scale); faces[i].visible = pack.tear > .01
	lining.visible = phase in ["tear", "deal"] and pack.tear > .01
	lining.position = pack.position; lining.rotation = pack.rotation; lining.scale = pack.scale
	if phase in ["tear", "deal"]: beam.queue_redraw()
	if phase == "tear" and pack.visible:
		pack.sheen = clock * .22
		if not pressing: pack.rotation = sin(clock * 1.1) * .012
	# Turned foil cards keep catching the light.
	if phase in ["turn", "done"]:
		for i in faces.size():
			# Light runs along the row of cards still to be turned.
			if faces[i].show_back: faces[i].sheen = fposmod(clock * .24 - i * .09, 1.0)
			if int(pulls[i].grade) >= Store.GOLD and not faces[i].show_back and not faces[i].has_meta("turning"): faces[i].sheen = fposmod(clock * .16 + i * .2, 1.0)
	if bursts.is_empty(): return
	for b in bursts: b.age += delta
	bursts = bursts.filter(func(b): return b.age < 1.1); sparks.queue_redraw()
# The dark inside of the wrap's back, a little taller than the torn front, with the same ragged edge.
func draw_lining() -> void:
	if pack.pack.is_empty(): return
	var w = pack.size.x; var points = PackedVector2Array(); var edge = PackedVector2Array()
	for i in 41:
		var x = lerpf(.008, .992, i / 40.0); edge.append(Vector2(x, .128 + .005 * sin(x * 53.0 + 2.0) + .004 * sin(x * 131.0)) * w)
	points.append_array(edge); points.append(Vector2(w * .992, w * .5)); points.append(Vector2(w * .008, w * .5))
	lining.draw_colored_polygon(points, Color(str(pack.pack.colors[1])).darkened(.45))
	lining.draw_polyline(edge, Color("d8d2c6"), 3.0, true)

# Light from the mouth of the pack, in the colour of its best card: a soft fan, rays in it, and dust rising.
func draw_beam() -> void:
	if beam_power <= .01 or pack.size.x < 1.0: return
	var w = pack.size.x; var place = pack.get_transform(); var wide = w * .94 * (pack.tear if phase == "tear" else 1.0)
	var left = place * Vector2(w * .03, w * CardPack.RIP); var right = left + Vector2(wide, 0); var middle = (left + right) * .5
	var color = best_color().lerp(Color.WHITE, .12); var high = size.y * (.5 + .5 * beam_power)
	var clear = Color(color, 0.0)
	fan(left, right, middle, 1.9, high, Color(color, .30 * beam_power), clear)
	fan(left.lerp(middle, .25), right.lerp(middle, .25), middle, 1.5, high * .8, Color(color, .26 * beam_power), clear)
	for i in 9:
		var at = (i + .5) / 9.0; var sway = sin(clock * (.7 + .11 * i) + i * 2.1)
		var from = left.lerp(right, at); var thin = wide * (.012 + .010 * (i % 3))
		var way = Vector2((at - .5) * 1.5 + .10 * sway, -1.0) * high * (.7 + .25 * float((i * 5) % 7) / 7.0)
		var see = Color(color.lerp(Color.WHITE, .4), (.16 + .12 * sway) * beam_power)
		# Bright along its middle, nothing at its sides.
		for half in [-1.6, 1.6]:
			beam.draw_polygon(PackedVector2Array([from, from + Vector2(thin * half, 0), from + way + Vector2(thin * half * 4.0, 0), from + way]), PackedColorArray([see, clear, clear, clear]))
	for i in 26:
		var life = fposmod(clock * (.28 + .02 * (i % 7)) + i * .381, 1.0); var at = fposmod(i * .618, 1.0)
		var spot = left.lerp(right, at) + Vector2((at - .5) * life * w * .9 + sin(clock * 1.7 + i) * 12.0, -life * high * .8)
		beam.draw_circle(spot, 2.0 + 2.6 * float(i % 4) / 3.0, Color(color.lerp(Color.WHITE, .5), .8 * beam_power * sin(PI * life)), true, -1, true)
func fan(left: Vector2, right: Vector2, middle: Vector2, spread: float, high: float, near: Color, far: Color) -> void:
	# Three strips across, so the sides fade out too.
	var a = left.lerp(right, .3); var b = left.lerp(right, .7); var up = Vector2(0, -high)
	var top = func(p: Vector2) -> Vector2: return middle + (p - middle) * spread + up
	beam.draw_polygon(PackedVector2Array([left, a, top.call(a), top.call(left)]), PackedColorArray([far, near, far, far]))
	beam.draw_polygon(PackedVector2Array([a, b, top.call(b), top.call(a)]), PackedColorArray([near, near, far, far]))
	beam.draw_polygon(PackedVector2Array([b, right, top.call(right), top.call(b)]), PackedColorArray([near, far, far, far]))

func draw_sparks() -> void:
	for b in bursts:
		if b.get("soft", false):
			# Bits of foil tossed up as a card leaves the pack.
			for i in 9:
				var h = float(hash(Vector2i(i, b.seed)) % 1000) / 1000.0; var h2 = float(hash(Vector2i(b.seed, i + 91)) % 1000) / 1000.0
				var t = b.age / .7
				if t >= 1.0: continue
				var at = b.at + Vector2((h - .5) * pack.size.x * (.7 + .8 * t), -(120.0 + 190.0 * h2) * ease_out(t) + 210.0 * t * t)
				sparks.draw_circle(at, (2.0 + 3.0 * h2) * (1.0 - t), Color(b.color, .8 * (1.0 - t)), true, -1, true)
			continue
		var t = b.age / 1.1; var out = 1.0 - pow(1.0 - t, 3.0); var reach = 420.0 if b.big else 230.0
		sparks.draw_arc(b.at, 40.0 + reach * out, 0, TAU, 72, Color(b.color, .55 * pow(1.0 - t, 2.0)), 2.0 + 8.0 * (1.0 - t), true)
		for i in (34 if b.big else 12):
			var h = float(hash(Vector2i(i, b.seed)) % 1000) / 1000.0; var h2 = float(hash(Vector2i(b.seed, i + 91)) % 1000) / 1000.0
			var way = Vector2.from_angle(TAU * h); var far = reach * (.5 + .9 * h2) * out
			var at = b.at + way * (60.0 + far) + Vector2(0, 130.0 * t * t)
			sparks.draw_circle(at, (3.0 + 5.0 * h2) * (1.0 - t), Color(b.color.lerp(Color.WHITE, h2 * .6), 1.0 - t * t), true, -1, true)
