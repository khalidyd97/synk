extends Control
# Opening a pack: the finger tears the top off (a tap does it too), the cards are dealt face down, and each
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
	pack.strip.modulate.a = 1.0
	for face in faces: face.queue_free()
	for note in notes: note.queue_free()
	faces = []; notes = []
	for i in pulls.size():
		var face = CardFace.new(); add_child(face); face.visible = false; face.show_back = true
		face.show_card(pulls[i], shop.cover_of(pulls[i])); faces.append(face)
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
	pack.position = Vector2((size.x - pack.size.x) * .5, size.y * .44 - tall * .5)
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
	play.tween_property(pack.strip, "position", Vector2(size.x * .12, -size.y * .5), .5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	play.tween_property(pack.strip, "rotation", 1.3, .5); play.tween_property(pack.strip, "modulate:a", 0.0, .4).set_delay(.1)
	play.tween_property(glow, "modulate:a", .85, .16); play.tween_property(glow, "modulate:a", .30, .7).set_delay(.2)
	var from = pack.position + pack.size * .5
	for i in faces.size():
		var face = faces[i]; var place = row_place(i); var wait = .12 + i * .07
		face.position = from - place.size * .5; face.scale = Vector2.ONE * .8; face.rotation = 0.0; face.modulate.a = 0.0; face.visible = true
		play.tween_property(face, "modulate:a", 1.0, .08).set_delay(wait)
		play.tween_property(face, "position", place.position, .42).set_delay(wait).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		play.tween_property(face, "scale", Vector2.ONE, .42).set_delay(wait).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	play.tween_property(pack, "position:y", size.y * 1.15, .45).set_delay(.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	play.chain().tween_callback(dealt)
func dealt() -> void:
	phase = "turn"; pack.visible = false; pack.strip.position = Vector2.ZERO; layout()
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
	else: note.text = "Have it · +%d coins" % int(pull.refund); note.add_theme_color_override("font_color", Color(Arcade.TEXT, .62))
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
	elif phase == "turn": turn_all()
	elif phase == "done": close()
func close() -> void:
	stop(); visible = false; closed.emit()

# --- Light ---
func burst(at: Vector2, color: Color, big: bool) -> void: bursts.append({"at": at, "age": 0.0, "color": color, "big": big, "seed": bursts.size() * 7 + 3})
func _process(delta: float) -> void:
	if not visible: return
	clock += delta
	if phase == "tear" and pack.visible:
		pack.sheen = clock * .22
		if not pressing: pack.rotation = sin(clock * 1.1) * .012
	# Turned foil cards keep catching the light.
	if phase in ["turn", "done"]:
		for i in faces.size():
			if int(pulls[i].grade) >= Store.GOLD and not faces[i].show_back and not faces[i].has_meta("turning"): faces[i].sheen = fposmod(clock * .16 + i * .2, 1.0)
	if bursts.is_empty(): return
	for b in bursts: b.age += delta
	bursts = bursts.filter(func(b): return b.age < 1.1); sparks.queue_redraw()
func draw_sparks() -> void:
	for b in bursts:
		var t = b.age / 1.1; var out = 1.0 - pow(1.0 - t, 3.0); var reach = 420.0 if b.big else 230.0
		sparks.draw_arc(b.at, 40.0 + reach * out, 0, TAU, 72, Color(b.color, .55 * pow(1.0 - t, 2.0)), 2.0 + 8.0 * (1.0 - t), true)
		for i in (34 if b.big else 12):
			var h = float(hash(Vector2i(i, b.seed)) % 1000) / 1000.0; var h2 = float(hash(Vector2i(b.seed, i + 91)) % 1000) / 1000.0
			var way = Vector2.from_angle(TAU * h); var far = reach * (.5 + .9 * h2) * out
			var at = b.at + way * (60.0 + far) + Vector2(0, 130.0 * t * t)
			sparks.draw_circle(at, (3.0 + 5.0 * h2) * (1.0 - t), Color(b.color.lerp(Color.WHITE, h2 * .6), 1.0 - t * t), true, -1, true)
