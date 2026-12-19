extends Control
# SSRG Playables judgement display, laid out like SSRG footage: the judgement word in the middle
# of the highway (about 40% down) with a large combo count under it, both popping on each hit and
# coloured by the grade. Replaces SYNK's judgement text and side combo during SSRG runs only.
const GRADE_COLORS = {"PERFECT": Color("ff7ad9"), "GREAT": Color("63d8ff"), "GOOD": Color("8cf28a"), "MISS": Color("9a9aaa")}
const POP_TIME = .14
const SOURCE_CURVES = preload("res://scripts/ssrg_runtime_curves.gd")
const SOURCE_HUD = preload("res://scripts/ssrg_hud_source_data.gd")
var combo_back:Control
var word_front:Control
var game: Control
var word: Label
var count: Label
var seen_judged = -1
var pop = 0.0
var since_hit = 99.0
var displayed_grade = ""
var seen_combo = -1
var perfect_art: Texture2D = preload("res://assets/ssrg/imported/hud/Text_perpect_super.png")
var ordinary_art: Texture2D = preload("res://assets/ssrg/imported/Text_perpect.png")
var good_art: Texture2D = preload("res://assets/ssrg/imported/Text_good.png")
var miss_art: Texture2D = preload("res://assets/ssrg/imported/Text_miss.png")
var digit_art: Array[Texture2D] = []

# SYNK mode's judgement and combo, from the flat art in assets/hud/combo (cut from
# tools/art/combo_sheet.png by tools/slice_combo_sheet.py). It sits in the top right under
# BEST, clear of the track: the grade word, the combo count, COMBO, and a thin bar that fills
# toward the next milestone. A milestone sends a gold ring out from the count; a broken combo
# leaves the old count as a red outline that drops away.
const COMBO_ART = "res://assets/hud/combo/"
const SYNK_WORDS = {"PERFECT": "perfect_plus", "GREAT": "perfect", "GOOD": "good", "MISS": "miss"}
const SYNK_MILESTONES = [50, 100, 250, 500, 1000]
const SYNK_RING_TIME = .6
const SYNK_BREAK_TIME = 1.0
const SYNK_BREAK_TINT = Color("d9786e")
var synk_digits: Array[Texture2D] = []
var synk_outline: Array[Texture2D] = []
var synk_words: Dictionary = {}
var synk_combo_word: Texture2D
var synk_track: Texture2D
var synk_fill: Texture2D
var synk_ring: Texture2D
var since_ring = 99.0
var since_break = 99.0
var broken_combo = 0

func load_synk_art() -> void:
	for n in 10:
		synk_digits.append(load(COMBO_ART + "digit_%d.png" % n))
		synk_outline.append(load(COMBO_ART + "digit_outline_%d.png" % n))
	for grade in SYNK_WORDS: synk_words[grade] = load(COMBO_ART + "word_%s.png" % SYNK_WORDS[grade])
	synk_combo_word = load(COMBO_ART + "combo.png")
	synk_track = load(COMBO_ART + "bar_track.png")
	synk_fill = load(COMBO_ART + "bar_fill.png")
	synk_ring = load(COMBO_ART + "ring.png")

static func milestone_after(combo: int) -> int:
	for m in SYNK_MILESTONES: if m > combo: return m
	return (combo / 500 + 1) * 500
static func milestone_before(combo: int) -> int:
	var last = 0
	for m in SYNK_MILESTONES: if m <= combo: last = m
	return maxi(last, combo / 500 * 500) if combo >= 1000 else last
static func is_milestone(combo: int) -> bool:
	return combo > 0 and milestone_before(combo) == combo

# Where the combo hangs: under BEST, right-aligned to it (ssrg_score_hud.gd records the spot).
func synk_anchor() -> Dictionary:
	var hud: Control = game.ssrg_score_hud
	if hud and hud.best_unit > 0.0:
		return {"right": get_global_transform_with_canvas().affine_inverse() * hud.best_anchor, "unit": hud.best_unit}
	var unit = minf(size.x / 1280.0, size.y / 720.0)
	return {"right": Vector2(size.x * .86, 47 * unit), "unit": unit}

# Draws a texture by height, its right edge at x; returns the drawn rect.
func art_right(art: Texture2D, right: float, top: float, height: float, tint: Color = Color.WHITE, scale: float = 1.0) -> Rect2:
	var dimensions = Vector2(art.get_width() * height / art.get_height(), height) * scale
	var rect = Rect2(Vector2(right - dimensions.x, top + height * .5 - dimensions.y * .5), dimensions)
	draw_texture_rect(art, rect, false, tint)
	return rect

# A number from the digit art, right-aligned at x.
func digits_right(art: Array[Texture2D], value: int, right: float, top: float, height: float, tint: Color, scale: float = 1.0) -> Rect2:
	var text = str(value)
	var h = height * scale
	var gap = h * .005
	var width = 0.0
	for c in text: width += art[int(c)].get_width() * h / art[int(c)].get_height() + gap
	width -= gap
	var x = right - width
	var y = top + height * .5 - h * .5
	for c in text:
		var tex: Texture2D = art[int(c)]
		var w = tex.get_width() * h / tex.get_height()
		draw_texture_rect(tex, Rect2(x, y, w, h), false, tint)
		x += w + gap
	return Rect2(right - width, y, width, h)

func draw_synk() -> void:
	if synk_digits.is_empty(): load_synk_art()
	var anchor = synk_anchor()
	var unit: float = anchor.unit
	var right: float = anchor.right.x
	var top: float = anchor.right.y + 16 * unit
	# The grade word punches in, holds, then fades.
	var word_art: Texture2D = synk_words.get(displayed_grade, null)
	if word_art:
		var shown = clampf(1.0 - (since_hit - .5) / .3, 0.0, 1.0)
		art_right(word_art, right, top, 19 * unit, Color(1, 1, 1, shown), 1.0 + .12 * pop)
	var digits_top = top + 30 * unit
	var digits_height = 58 * unit
	if game.combo >= 2:
		var milestone = is_milestone(game.combo)
		# A milestone flashes the count gold while its ring spreads.
		var flash = clampf(1.0 - since_ring / SYNK_RING_TIME, 0.0, 1.0)
		var tint = Color.WHITE.lerp(Color("e8c77a"), flash * .8)
		var rect = digits_right(synk_digits, game.combo, right, digits_top, digits_height, tint, 1.0 + .06 * pop)
		if flash > 0.0:
			var reach = lerpf(.8, 2.2, ease(1.0 - flash, .4)) * digits_height
			var ring_rect = Rect2(rect.get_center() - Vector2.ONE * reach * .5, Vector2.ONE * reach)
			draw_texture_rect(synk_ring, ring_rect, false, Color(1, 1, 1, flash))
		# COMBO, then the bar toward the next milestone.
		var label_top = digits_top + digits_height + 4 * unit
		art_right(synk_combo_word, right, label_top, 10 * unit, Color(1, 1, 1, .9))
		var bar_width = 132 * unit
		var bar_height = 5 * unit
		var bar_top = label_top + 18 * unit
		var bar = Rect2(right - bar_width, bar_top, bar_width, bar_height)
		draw_texture_rect(synk_track, bar, false)
		var low = milestone_before(game.combo); var high = milestone_after(game.combo)
		var filled = 1.0 if milestone else clampf(float(game.combo - low) / float(high - low), 0.0, 1.0)
		if filled > 0.0:
			draw_texture_rect_region(synk_fill, Rect2(bar.position, Vector2(bar_width * filled, bar_height)), Rect2(0, 0, synk_fill.get_width() * filled, synk_fill.get_height()))
	elif since_break < SYNK_BREAK_TIME and broken_combo > 0:
		# The broken count, as a red outline that drops and fades.
		var t = since_break / SYNK_BREAK_TIME
		digits_right(synk_outline, broken_combo, right, digits_top + 14 * unit * ease(t, 2.0), digits_height, Color(SYNK_BREAK_TINT, 1.0 - t))

func _draw() -> void:
	if not visible: return
	if game.synk_mode():
		draw_synk(); return
	var art: Texture2D=grade_art(displayed_grade)
	if art and displayed_grade=="PERFECT":
		var rect=super_word_rect()
		# Keep the complete word readable; never overlay the differently shaped
		# effects-atlas PERFECT or darken it with the reconstructed colour loop.
		# (Imported SSRG songs instead take SKD's colour loop and additive copy: super_word_tint, word_front.)
		if not game.ssrg_imported_run():
			var shadow=rect;shadow.position.y+=maxf(1.0,rect.size.y/27.0)
			draw_texture_rect(art,shadow,false,Color(0,0,0,word.modulate.a*.65))
		draw_texture_rect(art,rect,false,super_word_tint())
	elif art:
		draw_texture_rect(art,word_rect(),false,Color(1,1,1,word.modulate.a))
	if not SOURCE_CURVES.combo_visible(since_hit,game.combo): return
	draw_source_combo(self,false)

# effects-1 (imported SSRG songs): SKD jud_super/trans loops JudgementSuperPerfect (WrapMode 2, stepped
# keys) into UISpriteColor &2967, whose Widget is this word: grey .794, red, grey, green, grey, blue, grey
# every 1/6 s. SYNK's own charts keep the plain white word.
func super_word_tint() -> Color:
	if game.ssrg_imported_run() and not SsrgGameArt.colors.has("super_word"): return Color(SOURCE_CURVES.super_color(since_hit),word.modulate.a)
	return Color(SsrgGameArt.color("super_word",Color.WHITE),word.modulate.a)

# The PERFECT / GOOD / MISS word: SKD's placement on imported SSRG songs (effects-3), otherwise the
# user's accepted central layout with source-relative miss placement.
func word_rect() -> Rect2:
	if game.ssrg_imported_run(): return skd_word_rect()
	var art: Texture2D=grade_art(displayed_grade)
	var unit = minf(size.x / 1280.0, size.y / 720.0)
	var source_scale=SOURCE_CURVES.judgement_scale(since_hit,word.text=="MISS")
	var source_offset=SOURCE_CURVES.judgement_offset(since_hit,word.text=="MISS")*unit
	var source_dimensions=Vector2(192,70) if displayed_grade=="MISS" else Vector2(art.get_width(),54)
	var dimensions = source_dimensions*(44.0/54.0)*unit*source_scale
	var center=Vector2(size.x*.5,size.y*.40)
	if displayed_grade=="MISS": center.y+=65.0*(44.0/54.0)*unit
	return Rect2(center+source_offset-dimensions*.5, dimensions)

func super_word_rect() -> Rect2:
	var unit=game.size.y/game.field.world.ssrg_canvas_height()
	var sampled:Vector3=SOURCE_CURVES.sample("JudgementGood05","scale","trans","",since_hit,Vector3.ONE)
	var scale_now=Vector2(sampled.x,sampled.y)
	var dimensions=Vector2(272,54)*unit*scale_now
	return Rect2(Vector2(size.x*.5,size.y*.5-60*unit)-dimensions*.5,dimensions)

# effects-3 (imported SSRG songs): SKD IngameScene judgement subtree, on the same stage-canvas unit as
# S.PERFECT. jud_perfect / jud_good sit at UI y=+60 with their sprites at the widget sizes Text_perpect
# 272x54 and Text_good 180x54. jud_miss sits at y=+45, and its Text_miss widget (192x70) is a child of
# the JudgementBreak-animated 'trans' at local y=-50, so trans scales that offset as well as the word.
const SKD_WORD_SIZES={"GREAT":Vector2(272,54),"GOOD":Vector2(180,54),"MISS":Vector2(192,70)}
func skd_word_rect() -> Rect2:
	var unit=game.size.y/game.field.world.ssrg_canvas_height()
	var miss=displayed_grade=="MISS"
	var scale_now=SOURCE_CURVES.judgement_scale(since_hit,miss)
	var trans:Vector3=SOURCE_CURVES.sample("JudgementBreak","position","trans","",since_hit,Vector3.ZERO) if miss else Vector3.ZERO
	var ui_centre=Vector2(trans.x,45.0+trans.y-50.0*scale_now.y) if miss else Vector2(0,60)
	var dimensions=SKD_WORD_SIZES.get(displayed_grade,Vector2(272,54))*scale_now*unit
	return Rect2(Vector2(size.x*.5+ui_centre.x*unit,size.y*.5-ui_centre.y*unit)-dimensions*.5,dimensions)

# effects-2 (imported SSRG songs): jud_super/trans/sprite_ (GO 786) is a same-shape Text_perpect_super
# copy at z -7000, in front of the word, on the additive 'Unlit/Transparent SrcAlpha One' material, tinted
# (.361,.361,.361,.361). It is not in UISpriteColor &2967's widgets, so it never takes the colour loop.
func super_front_shown() -> bool:
	return visible and not game.synk_mode() and game.ssrg_imported_run() and displayed_grade=="PERFECT"
func draw_super_front() -> void:
	if not super_front_shown():return
	var tint=SOURCE_HUD.SUPER_BACK_TINT
	word_front.draw_texture_rect(perfect_art,super_word_rect(),false,Color(tint,tint.a*word.modulate.a))

func combo_rects() -> Array[Rect2]:
	var result:Array[Rect2]=[]
	var digits=str(game.combo)
	var unit=game.size.y/game.field.world.ssrg_canvas_height()
	var sampled:Vector3=SOURCE_CURVES.sample("JudgementGood05" if displayed_grade=="PERFECT" else "JudgementGood","scale","trans","",since_hit,Vector3.ONE)
	var scale_now=Vector2(sampled.x,sampled.y)*unit
	var step=172.0/3.0 if displayed_grade=="GOOD" else 176.0/3.0
	var center=Vector2(size.x*.5,size.y*.5+SOURCE_HUD.COMBO_Y*unit)
	for i in digits.length():
		var dimensions=Vector2(60 if displayed_grade=="GOOD" and i==digits.length()-1 else 56,90)*scale_now
		var offset=Vector2((i-(digits.length()-1)*.5)*step,0)*scale_now
		result.append(Rect2(center+offset-dimensions*.5,dimensions))
	return result

func combo_tint(back:bool) -> Color:
	var tint=SOURCE_HUD.SUPER_BACK_TINT if back else (SOURCE_HUD.SUPER_TINT if displayed_grade=="PERFECT" else Color.WHITE)
	# effects-1 (imported SSRG songs): the four front combo_super digits are UISpriteColor &2967's
	# AdditionalWidgets, so they wear the same JudgementSuperPerfect colour as the word. The additive
	# back digits (combo_super/sprite_) are not, and keep their constant tint.
	if not back and displayed_grade=="PERFECT" and game.ssrg_imported_run():
		# A game pack with its own S·PERFECT colour (super_word) keeps it instead of SKD's colour cycle.
		tint=Color(SsrgGameArt.color("super_word",Color.WHITE),tint.a) if SsrgGameArt.colors.has("super_word") else Color(SOURCE_CURVES.super_color(since_hit),tint.a)
	if displayed_grade!="PERFECT":tint.a*=SOURCE_CURVES.word_alpha(since_hit)
	return tint

func draw_source_combo(target:CanvasItem,back:bool) -> void:
	if game.synk_mode():return
	if not visible or not SOURCE_CURVES.combo_visible(since_hit,game.combo):return
	if back and displayed_grade!="PERFECT":return
	var fonts=SOURCE_HUD.SUPER_BACK if back else (SOURCE_HUD.SUPER if displayed_grade=="PERFECT" else (SOURCE_HUD.GOOD if displayed_grade=="GOOD" else SOURCE_HUD.PERFECT))
	var tint=combo_tint(back)
	var value=str(game.combo)
	var rects=combo_rects()
	for i in value.length():target.draw_texture_rect(fonts[int(value[i])],rects[i],false,tint)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	word = make_label(.36, .44, 44)
	count = make_label(.44, .6, 72)
	visible = false
	for texture in SOURCE_HUD.SUPER:digit_art.append(texture)
	combo_back=Control.new();add_child(combo_back);combo_back.mouse_filter=Control.MOUSE_FILTER_IGNORE
	combo_back.show_behind_parent=true
	var additive=CanvasItemMaterial.new();additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;combo_back.material=additive
	combo_back.draw.connect(func():draw_source_combo(combo_back,true))
	word_front=Control.new();add_child(word_front);word_front.mouse_filter=Control.MOUSE_FILTER_IGNORE
	word_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var front_additive=CanvasItemMaterial.new();front_additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;word_front.material=front_additive
	word_front.draw.connect(draw_super_front)

func grade_art(grade: String) -> Texture2D:
	match grade:
		"PERFECT": return perfect_art
		"GREAT": return ordinary_art
		"GOOD": return good_art
		"MISS": return miss_art
	return null

static func grade_text(grade:String) -> String:
	return "S.PERFECT" if grade=="PERFECT" else ("PERFECT" if grade=="GREAT" else grade)

func make_label(top: float, bottom: float, size: int) -> Label:
	var label = Label.new(); add_child(label)
	label.anchor_left = .25; label.anchor_right = .75; label.anchor_top = top; label.anchor_bottom = bottom
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font = game.hit_label.get_theme_font("font") if game.hit_label else null
	if font: label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, .55)); label.add_theme_constant_override("outline_size", 10)
	return label

func _process(delta: float) -> void:
	var playing = game.uses_ssrg_gameplay() and game.mode in ["play", "paused"] and game.countdown <= 0 and not game.finishing
	visible = playing
	if not playing:
		seen_judged = game.judged
		seen_combo = game.combo
		since_hit = 99.0
		since_ring = 99.0; since_break = 99.0; broken_combo = 0
		displayed_grade = ""
		return
	if game.judged != seen_judged or game.combo != seen_combo:
		if game.combo < seen_combo and seen_combo >= 10: broken_combo = seen_combo; since_break = 0.0
		if game.combo > seen_combo and is_milestone(game.combo): since_ring = 0.0
		seen_combo = game.combo
		seen_judged = game.judged; pop = 1.0; since_hit = 0.0
		var grade = str(game.judgement)
		displayed_grade=grade
		var color: Color = Color.WHITE
		# SYNK's internal GREAT is the source game's ordinary PERFECT grade.
		word.text = grade_text(grade)
		word.add_theme_color_override("font_color", color)
		count.add_theme_color_override("font_color", Color.WHITE.lerp(color, .25))
	if game.mode == "play":
		pop = maxf(0.0, pop - delta / POP_TIME); since_hit += delta
		since_ring += delta; since_break += delta
	count.text = str(game.combo) if game.combo > 0 else ""
	count.visible = false
	word.visible = grade_art(displayed_grade)==null
	for label in [word, count]: label.pivot_offset = label.size * .5
	word.scale = SOURCE_CURVES.judgement_scale(since_hit,word.text=="MISS")
	var source_offset=SOURCE_CURVES.judgement_offset(since_hit,word.text=="MISS")*minf(size.x/1280.0,size.y/720.0)
	word.offset_top=source_offset.y; word.offset_bottom=source_offset.y
	count.scale = SOURCE_CURVES.judgement_scale(since_hit)
	# Native EndRender auto-hides the word and its combo after the source clip.
	word.modulate.a = (1.0 if since_hit<SOURCE_CURVES.SUCCESS_LIFETIME_SECONDS else 0.0) if displayed_grade=="PERFECT" else SOURCE_CURVES.word_alpha(since_hit,displayed_grade=="MISS")
	combo_back.queue_redraw()
	word_front.queue_redraw()
	queue_redraw()
