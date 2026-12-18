extends Control

# Song intro before gameplay: a loading screen built from the cover art and the song's colors,
# then an entrance where the cover and details slide away over the stationary highway.
const LOAD_TIME = 5.0
const ENTER_TIME = 2.40
# The post-load handoff is deliberately serial: first resolve the full-screen
# artwork into its Gaussian version, crossfade that unchanged dim background into
# the gameplay backdrop, then reveal the highway while moving the card.
const LOADING_UI_FADE_TIME = .24
const BLUR_TIME = .32
const BACKGROUND_FADE_TIME = .20
const BACKDROP_DIM = .70
const NAVY = Color(.006,.008,.025)
const TIPS = [
	"Hold notes: keep your finger down until the ring reaches the bar.",
	"Slides: move your finger through every connector to the final note.",
	"Flicks: swipe in the arrow's direction as the note hits the bar.",
	"Notes feel early or late? Tune the timing offset in Audio & sync.",
	"Customize the rails, band and colors in Settings → Visual effects.",
	"Chords: tap every note in the row at the same time.",
]

var game: Control
var elapsed = 0.0
var load_time = LOAD_TIME
var backdrop: ColorRect
var backdrop_art: TextureRect
var fx: Control
var card: Panel
var card_art: TextureRect
var card_rim: Panel
var reflection: TextureRect
var eyebrow: Label
var title: Label
var meta_label: Label
var status: Label
var percent: Label
var tip: Label
var bar: Control
# The redesigned card: the artist under the title, the details as chips, a tip pill.
var artist: Label
var chip_row: HBoxContainer
var tip_pill: Panel
var chips: Array = []
var loading_shadow = NAVY
var accent = Color("a36aff")
var accent_2 = Color("38baff")
var blur_backdrop = true
var info_x = 0.0
var info_width = 0.0
# Every song: the cover glides into the play_cover panel instead of sliding away.
var play_cover: Control
var gliding = false
# Pressing Play: the cover starts where it sat in the song list and grows into the loading card.
const ARRIVE_TIME = .55
# Share of the entrance the cover takes to glide from the loading card to the road's far end.
const COVER_LAND = .5
var arrive_from = Rect2()
var arriving = false
# flow-9/-10/-13 (imported SSRG songs only): SKD's run start. The loading view (ssrg_skd_loading.gd, drawn
# by ssrg_skd_flow.gd) shows for the loading time, IngameLoadingScene.SetStateGoToIngame (0xF4D0C0) fades it
# to black over 0.7 s (Fade.Out, timeLength from rodata 0x251B138), IngameView.GameReady (0x144426C) fades
# the ready stage in from black over 1.0 s (Fade.In, s4 at 0x14443BC), then OnDelayTime (0x14444B8) waits
# Random.Range(1, DelayMillisecondsMax=3000) ms (cctor 0x14464F0) before GameFireRun. Retry always loads.
const SKD_LOADING_FADE_OUT = .7
const SKD_FADE_IN = 1.0
const SKD_DELAY_MAX_MS = 3000
var skd = false
var skd_delay = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop = ColorRect.new(); add_child(backdrop); backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = NAVY; backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop_art = TextureRect.new(); add_child(backdrop_art); backdrop_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; backdrop_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blur_material=ShaderMaterial.new();blur_material.shader=preload("res://scripts/loading_blur.gdshader")
	backdrop_art.material=blur_material
	# Gradient wash, light streaks and the equalizer are drawn here, between backdrop and card.
	fx = Control.new(); add_child(fx); fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE; fx.draw.connect(draw_fx)
	reflection = TextureRect.new(); add_child(reflection); reflection.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reflection.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; reflection.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	reflection.flip_v = true
	var fade = ShaderMaterial.new(); fade.shader = Shader.new()
	fade.shader.code = "shader_type canvas_item;\nvoid fragment(){ vec4 c=texture(TEXTURE,UV); COLOR=vec4(c.rgb,c.a*0.28*pow(max(0.0,1.0-UV.y*2.2),1.6)); }"
	reflection.material = fade
	card = Panel.new(); add_child(card); card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_art = TextureRect.new(); card.add_child(card_art); card_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; card_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	card_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rounded = ShaderMaterial.new(); rounded.shader = preload("res://scripts/rounded_image.gdshader")
	rounded.set_shader_parameter("radius",22.0); card_art.material = rounded
	card_rim = Panel.new(); card.add_child(card_rim); card_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bold = FontVariation.new(); bold.base_font = ThemeDB.fallback_font; bold.variation_embolden = .8
	var spaced = FontVariation.new(); spaced.base_font = ThemeDB.fallback_font; spaced.variation_embolden = .5; spaced.spacing_glyph = 5
	eyebrow = caption(19,accent_2,spaced)
	title = caption(66,Color("fbf7ff"),bold)
	title.max_lines_visible = 2
	artist = caption(30,Color(1,1,1,.72))
	meta_label = caption(21,Color("cbbcff")); meta_label.visible = false
	chip_row = HBoxContainer.new(); add_child(chip_row); chip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip_row.add_theme_constant_override("separation",12)
	status = caption(17,Color("cfd6ff"),spaced)
	var heavy = FontVariation.new(); heavy.base_font = ThemeDB.fallback_font; heavy.variation_embolden = 1.0
	percent = caption(17,Color("fbf7ff"),heavy); percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	percent.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	tip_pill = Panel.new(); add_child(tip_pill); tip_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip = caption(18,Color(.82,.84,.98,.8)); tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	bar = Control.new(); add_child(bar); bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(draw_bar)
	resized.connect(layout)
	visible = false

func caption(font_size: int, color: Color, font: Font = null) -> Label:
	var label = Label.new(); add_child(label)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",font_size); label.add_theme_color_override("font_color",color)
	label.add_theme_color_override("font_shadow_color",Color(0,0,.02,.75)); label.add_theme_constant_override("shadow_offset_y",3)
	label.add_theme_color_override("font_outline_color",Color(0,0,.02,.55))
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if font: label.add_theme_font_override("font",font)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func song_colors(cover: Texture2D=null) -> Array:
	# Loading follows the displayed artwork independently of the gameplay color setting.
	if cover==null and game!=null: cover=game.cover_texture_for_id(str(game.song.id))
	if cover!=null:
		var image=cover.get_image()
		if image!=null and not image.is_empty():
			var palette=SynkCoverPalette.from_image(image)
			if palette.from_cover:
				loading_shadow=palette.stage.darkened(.55)
				return [palette.notes[0],palette.notes[1]]
			# Monochrome covers get neutral accents rather than unrelated neon colors.
			loading_shadow=Color(.008,.008,.008)
			return [Color(.70,.70,.70),Color(.86,.86,.86)]
	loading_shadow=NAVY
	return [Color("a36aff"),Color("38baff")]

func begin(cover: Texture2D, tint: Color, song_title: String, details: String, skip_loading: bool) -> void:
	skd = game != null and game.ssrg_imported_run()
	if skd:
		skip_loading = false; arrive_from = Rect2()
		var forced_delay = float(game.get("skd_start_delay_override")) if game.get("skd_start_delay_override") != null else -1.0
		skd_delay = forced_delay if forced_delay >= 0.0 else randi_range(1, SKD_DELAY_MAX_MS - 1) / 1000.0
	var song_id=str(game.song.id) if game and not game.song.is_empty() else ""
	var backdrop_source=game.stage_backdrop_for_id(song_id) if game else cover
	blur_backdrop=game==null or (not game.has_background(song_id) and game.has_album_art(song_id))
	backdrop_art.texture=backdrop_source;backdrop_art.self_modulate=tint
	for art in [card_art,reflection]: art.texture=cover;art.self_modulate=tint
	# Only an album-art fallback receives the Gaussian treatment. A dedicated
	# gameplay background remains sharp while retaining the same fixed dimming.
	var blurred=preload("res://scripts/gaussian_blur.gd").of(backdrop_source,72,4.0) if backdrop_source and blur_backdrop else backdrop_source
	backdrop_art.material.set_shader_parameter("blurred_art",blurred if blurred else backdrop_source)
	backdrop_art.material.set_shader_parameter("blur_amount",1.0 if skip_loading and blur_backdrop else 0.0)
	backdrop_art.material.set_shader_parameter("dim_amount",BACKDROP_DIM)
	var picked = song_colors(cover); accent = picked[0]; accent_2 = picked[1]
	backdrop.color=loading_shadow
	backdrop_art.material.set_shader_parameter("artwork_palette",1.0)
	backdrop_art.material.set_shader_parameter("palette_primary",accent)
	backdrop_art.material.set_shader_parameter("palette_secondary",accent_2)
	status.add_theme_color_override("font_color",accent_2.lightened(.65))
	tip.add_theme_color_override("font_color",Color(accent_2.lightened(.8),.8))
	eyebrow.add_theme_color_override("font_color",accent_2.lightened(.25))
	title.text = song_title.to_upper(); meta_label.text = details
	artist.text = str(game.song.get("artist","")) if game and not game.song.is_empty() else ""
	chips = []
	for part in details.split("•"):
		if part.strip_edges() != "": chips.append(part.strip_edges())
	build_chips()
	var pill = StyleBoxFlat.new(); pill.bg_color = Color(0,0,0,.32); pill.set_corner_radius_all(40)
	pill.border_color = Color(1,1,1,.08); pill.set_border_width_all(1)
	tip_pill.add_theme_stylebox_override("panel",pill)
	tip.text = "TIP   " + TIPS[randi() % TIPS.size()]
	style_cover(cover,tint)
	load_time = 0.0 if skip_loading else LOAD_TIME
	elapsed = 0.0; visible = true
	if skd and game.get("skd_flow"): game.skd_flow.loading.setup(song_title,str(game.song.get("artist","")),int(game.ssrg_lane_count),cover,backdrop_source if backdrop_source else cover,game.ssrg_playables.group_art(game.song,"emblem") if game.ssrg_playables else null)
	arriving = arrive_from.has_area() and not skip_loading
	layout(); animate()
	if not arriving: arrive_from = Rect2()

# The details (difficulty, BPM, section, Auto play) as chips: the first in the song's colour.
func build_chips() -> void:
	for old in chip_row.get_children(): old.queue_free()
	for i in chips.size():
		var chip = PanelContainer.new(); chip_row.add_child(chip); chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var look = StyleBoxFlat.new(); look.set_corner_radius_all(40)
		look.content_margin_left = 22; look.content_margin_right = 22; look.content_margin_top = 8; look.content_margin_bottom = 8
		if i == 0: look.bg_color = accent.darkened(.1); look.shadow_color = Color(accent,.35); look.shadow_size = 12
		else: look.bg_color = Color(1,1,1,.07); look.border_color = Color(1,1,1,.16); look.set_border_width_all(1)
		chip.add_theme_stylebox_override("panel",look)
		var text = Label.new(); chip.add_child(text); text.text = str(chips[i])
		var spaced = FontVariation.new(); spaced.base_font = ThemeDB.fallback_font; spaced.variation_embolden = .7; spaced.spacing_glyph = 2
		text.add_theme_font_override("font",spaced)
		text.add_theme_color_override("font_color",Color("0b0b10") if i == 0 and accent.get_luminance() > .55 else Color.WHITE)
		text.set_meta("chip_text",true)

func style_cover(cover: Texture2D, tint: Color) -> void:
	# Glow behind the cover, and a light rim drawn over its rounded edge.
	var frame = StyleBoxFlat.new(); frame.bg_color = accent.darkened(.92); frame.set_corner_radius_all(22)
	frame.shadow_color = Color(accent,.24); frame.shadow_size = 24
	card.add_theme_stylebox_override("panel",frame)
	var rim = StyleBoxFlat.new(); rim.bg_color = Color(0,0,0,0); rim.set_corner_radius_all(22)
	rim.border_color = Color(accent.lerp(Color.WHITE,.45),.45); rim.set_border_width_all(2)
	card_rim.add_theme_stylebox_override("panel",rim)
	gliding = game != null and play_cover != null and not game.uses_recorder_colors()
	if gliding: play_cover.style_from(cover,tint,frame,rim)

func show_gameplay_cover(cover: Texture2D, tint: Color) -> void:
	skd = false
	accent = song_colors(cover)[0]
	style_cover(cover,tint)
	skip()
	if gliding: play_cover.take_over()

# Called just before begin(): the on-screen rectangle the cover flies in from.
func arrive(global_rect: Rect2) -> void:
	var to_local = get_global_transform_with_canvas().affine_inverse()
	arrive_from = Rect2(to_local * global_rect.position, to_local.basis_xform(global_rect.size))

# The card's resting rectangle on the loading screen, or on its way there from the song list.
func home_rect(appear: float) -> Rect2:
	var side = card_side()
	if not arriving: return Rect2(card_home()+Vector2(0,(1.0-appear)*25),Vector2(side,side))
	var k = smoothstep(0.0,ARRIVE_TIME,elapsed)
	var rect = Rect2(arrive_from.position.lerp(card_home(),k),arrive_from.size.lerp(Vector2(side,side),k))
	rect.position.y -= sin(k*PI)*size.y*.03
	if k >= 1.0: arriving = false; arrive_from = Rect2()
	return rect

func skip() -> void:
	elapsed = load_time + enter_time(); visible = false

func enter_time() -> float: return SKD_LOADING_FADE_OUT + SKD_FADE_IN + skd_delay if skd else ENTER_TIME

func running() -> bool: return visible and elapsed < load_time + enter_time()

# Whether the stage itself is on screen: always once the intro is over, and for an imported song from
# the moment its loading view has faded to black (GameReady's fade-in shows the ready stage and HUD).
func stage_visible() -> bool: return not running() or (skd and elapsed >= load_time + SKD_LOADING_FADE_OUT)
func skd_loading_visible() -> bool: return skd and elapsed < load_time + SKD_LOADING_FADE_OUT
# Black over everything: the loading view fading out (0.7 s), then the stage fading in (1.0 s).
func skd_black_alpha() -> float:
	if not skd or not visible: return 0.0
	var after = elapsed - load_time
	if after < 0.0: return 0.0
	if after < SKD_LOADING_FADE_OUT: return after / SKD_LOADING_FADE_OUT
	return clampf(1.0 - (after - SKD_LOADING_FADE_OUT) / SKD_FADE_IN, 0.0, 1.0)

# 0 while the loading screen is up, easing to 1 as the stage finishes entering.
func entrance() -> float:
	if not visible: return 1.0
	if skd: return 0.0 if skd_loading_visible() else 1.0
	var background_wait=(LOADING_UI_FADE_TIME+BLUR_TIME+BACKGROUND_FADE_TIME) if load_time>0.0 else 0.0
	var e = clampf((elapsed-load_time-background_wait)/maxf(.001,ENTER_TIME-background_wait),0.0,1.0)
	return e * e * (3.0 - 2.0 * e)

# 0..1 straight through the stage's entrance (after the loading card has gone); 1 once it is over.
func entrance_raw() -> float:
	if not visible or skd: return 1.0
	var background_wait=(LOADING_UI_FADE_TIME+BLUR_TIME+BACKGROUND_FADE_TIME) if load_time>0.0 else 0.0
	return clampf((elapsed-load_time-background_wait)/maxf(.001,ENTER_TIME-background_wait),0.0,1.0)

# Separate windows let the world assemble in readable layers without moving the camera.
func reveal_part(start:float,finish:float) -> float:
	if not visible or skd:return 1.0
	var background_wait=(LOADING_UI_FADE_TIME+BLUR_TIME+BACKGROUND_FADE_TIME) if load_time>0.0 else 0.0
	var raw=clampf((elapsed-load_time-background_wait)/maxf(.001,ENTER_TIME-background_wait),0.0,1.0)
	return smoothstep(start,finish,raw)

func card_side() -> float: return minf(size.y*.62,size.x*.30)

# The cover sits right of centre, a little high; the record slides out from behind its right side.
func card_home() -> Vector2:
	var drift = sin(elapsed*1.3)*size.y*.006 if visible else 0.0
	return Vector2(size.x*.555,(size.y-card_side())*.40+drift)

func layout() -> void:
	var side=card_side()
	card.size=Vector2(side,side);card.pivot_offset=card.size*.5
	card_art.material.set_shader_parameter("rect_size",card.size)
	reflection.size=Vector2(side,side*.3)
	info_x=size.x*.065;info_width=size.x*.455
	var h=size.y
	eyebrow.position=Vector2(info_x,h*.13);eyebrow.size=Vector2(info_width,h*.04)
	eyebrow.add_theme_font_size_override("font_size",clampi(roundi(h*.024),13,22))
	title.position=Vector2(info_x,h*.165);title.size=Vector2(info_width,h*.29)
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	title.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	title.add_theme_font_size_override("font_size",clampi(roundi(h*.086),30,84))
	artist.position=Vector2(info_x,h*.465);artist.size=Vector2(info_width,h*.06)
	artist.add_theme_font_size_override("font_size",clampi(roundi(h*.040),16,38))
	chip_row.position=Vector2(info_x,h*.555)
	for chip in chip_row.get_children():
		for text in chip.get_children(): text.add_theme_font_size_override("font_size",clampi(roundi(h*.025),12,24))
	meta_label.visible=false
	# The loader runs under the text: status and a large percentage above a glowing bar.
	var bar_right=info_x+info_width
	status.position=Vector2(info_x,h*.765);status.size=Vector2(info_width,h*.04)
	status.add_theme_font_size_override("font_size",clampi(roundi(h*.022),12,21))
	percent.position=Vector2(bar_right-size.x*.2,h*.715);percent.size=Vector2(size.x*.2,h*.09)
	percent.add_theme_font_size_override("font_size",clampi(roundi(h*.062),26,64))
	bar.position=Vector2(info_x,h*.825);bar.size=Vector2(bar_right-info_x,maxf(6.0,h*.008))
	var tip_h=h*.058
	tip.add_theme_font_size_override("font_size",clampi(roundi(h*.022),12,20))
	var tip_w=minf(bar.size.x,tip.get_theme_font("font").get_string_size(tip.text,HORIZONTAL_ALIGNMENT_LEFT,-1,tip.get_theme_font_size("font_size")).x+tip_h*1.2)
	tip_pill.position=Vector2(info_x,h*.885);tip_pill.size=Vector2(tip_w,tip_h)
	tip.position=tip_pill.position+Vector2(tip_h*.6,0);tip.size=Vector2(tip_w-tip_h*1.2,tip_h)

func vanishing_point() -> Vector2:
	# Far end of the highway, converted from the stage's screen space into this control.
	if game == null or game.field == null: return Vector2(size.x * .5, size.y * .1)
	var far = game.field.get_global_transform_with_canvas() * game.field.project(game.field.world.CENTER_LANE, 1.0)
	return get_global_transform_with_canvas().affine_inverse() * far

# The bar shows real work: the chart's notes being built and the stage's shaders being
# prepared. It never runs ahead of them, and the card stays up until they're done (small
# charts finish well inside the minimum time).
func build_progress() -> float:
	if game == null or game.field == null: return 1.0
	return minf(game.field.world.prebuild_progress(), game.field.world.warmup_progress())
func load_progress() -> float:
	if load_time <= 0.0: return 1.0
	var t = clampf(elapsed / (load_time * .9), 0.0, 1.0)
	return minf(1.0 - pow(1.0 - t, 2.2), build_progress())

func _process(delta: float) -> void:
	if not visible: return
	if game and game.mode == "play":
		# The first loading frames can stall while the chart builds; the arrival still plays out.
		elapsed += minf(delta,.034) if arriving else delta
		# Hold on the loading card until every note is built.
		if load_time > 0.0 and build_progress() < 1.0: elapsed = minf(elapsed, load_time * .95)
	elif game and game.mode != "paused": visible = false; return
	animate()
	if elapsed >= load_time + enter_time():
		visible = false
		if gliding: play_cover.take_over()

func animate() -> void:
	# Imported songs draw SKD's loading view and fades (ssrg_skd_flow.gd); SYNK's card stays hidden.
	for part in [backdrop,backdrop_art,fx,card,reflection,eyebrow,title,meta_label,status,percent,tip,bar]: part.visible = not skd
	if skd: return
	var appear=smoothstep(0.0,.5,elapsed) if load_time>0 else 1.0
	var e=entrance()
	# Loading stays completely sharp. Only a genuinely completed load starts this clock.
	var after_load=maxf(0.0,elapsed-load_time)
	var ui_alpha=0.0 if load_time<=0.0 else appear*(1.0-smoothstep(0.0,LOADING_UI_FADE_TIME,after_load))
	var blur_start=LOADING_UI_FADE_TIME
	var blur_progress=1.0 if load_time<=0.0 else smoothstep(blur_start,blur_start+BLUR_TIME,after_load)
	# Softly out of focus from the start, so the card reads over any picture (the blur is the same as
	# the gameplay backdrop's, so the hand-off below still matches).
	backdrop_art.material.set_shader_parameter("blur_amount",1.0 if blur_backdrop else 0.0)
	blur_progress=blur_progress
	# Blur never changes brightness. Once it is fully resolved, crossfade to the
	# identically blurred gameplay backdrop before any highway geometry enters.
	var background_start=LOADING_UI_FADE_TIME+BLUR_TIME
	var background_mix=1.0 if load_time<=0.0 else smoothstep(background_start,background_start+BACKGROUND_FADE_TIME,after_load)
	var curtain_alpha=1.0-background_mix
	backdrop.color=Color(loading_shadow,curtain_alpha)
	backdrop_art.modulate.a=.62*appear*curtain_alpha
	backdrop_art.pivot_offset=size*.5;backdrop_art.scale=Vector2.ONE*1.06
	if gliding: glide_card(appear)
	else:
		var rest=home_rect(appear); card.size=rest.size; card.pivot_offset=card.size*.5
		card_art.material.set_shader_parameter("rect_size",card.size)
		card.position=rest.position+Vector2(e*e*size.x*.35,0)
		card.rotation=-.025*(1.0-e)
		card.scale=Vector2.ONE*lerpf(.96,1.0,appear)
		card.modulate=Color(.9,.9,.9,ui_alpha if not arriving else 1.0-smoothstep(0.0,.8,e))
	reflection.visible=false
	# The text comes in one line after another, sliding in from the left.
	var parts=[eyebrow,title,artist,chip_row]
	for i in parts.size():
		var rise=smoothstep(.05+i*.07,.45+i*.07,elapsed) if load_time>0 else 1.0
		var item: Control=parts[i]
		item.modulate.a=ui_alpha*rise
		item.position.x=info_x-(1.0-rise)*size.x*.02
	for label in [status,percent,tip]:label.modulate.a=ui_alpha
	tip_pill.modulate.a=ui_alpha
	bar.modulate=Color(1,1,1,ui_alpha)
	eyebrow.text="UP NEXT"
	var progress=load_progress()
	status.text=stage_status(progress)
	percent.text="%d%%" % roundi(progress*100)
	# A gleam crosses the cover once, as loading completes.
	var gleam=clampf((elapsed-load_time*.9)/.7,0.0,1.0) if load_time>0 else 1.0
	card_art.material.set_shader_parameter("hit_glow",1.0 if gleam>0.0 and gleam<1.0 else 0.0)
	card_art.material.set_shader_parameter("glare_progress",gleam)
	bar.queue_redraw();fx.queue_redraw()

# What the loader is doing, from the real work it waits for (build_progress).
func stage_status(progress: float) -> String:
	if progress>=1.0: return "READY TO PLAY"
	if game and game.field and game.field.world.prebuild_progress()<1.0: return "BUILDING NOTES"
	if game and game.field and game.field.world.warmup_progress()<1.0: return "PREPARING EFFECTS"
	return "ALMOST READY"

# The cover keeps full opacity and travels on an eased curve from the loading card to the
# gameplay panel's rectangle, shrinking as it goes, so the hand-off has no visible jump.
func glide_card(appear: float) -> void:
	# It lands as the Horizon road's rails meet at the far end (synk_horizon_floor.gdshader build).
	var raw=clampf(entrance_raw()/COVER_LAND,0.0,1.0)
	var t=raw*raw*raw*(raw*(raw*6.0-15.0)+10.0)
	var flying=arriving
	var start=home_rect(appear)
	var target=play_cover.target_rect()
	var to_local=get_global_transform_with_canvas().affine_inverse()*play_cover.get_global_transform_with_canvas()
	var end=Rect2(to_local*target.position,to_local.basis_xform(target.size))
	card.size=start.size.lerp(end.size,t);card.pivot_offset=card.size*.5
	card.position=start.position.lerp(end.position,t)
	# A gentle lift along the way instead of a straight line.
	card.position.y-=sin(t*PI)*size.y*.04
	card.rotation=-.025*(1.0-t)*(1.0-t)
	card.scale=Vector2.ONE*lerpf(.96,1.0,appear)
	var light=lerpf(.9,1.0,t)
	card.modulate=Color(light,light,light,1.0 if flying else appear)
	card_art.material.set_shader_parameter("rect_size",card.size)

func draw_fx() -> void:
	var after_load=maxf(0.0,elapsed-load_time)
	var alpha=0.0 if load_time<=0.0 else (1.0-smoothstep(0.0,LOADING_UI_FADE_TIME,after_load))
	var w=size.x;var h=size.y
	if alpha>0.0:
		# Shade on the left for the text, and toward the bottom for the loader.
		fx.draw_polygon(PackedVector2Array([Vector2(0,0),Vector2(w*.62,0),Vector2(w*.62,h),Vector2(0,h)]),PackedColorArray([Color(0,0,0,.62*alpha),Color(0,0,0,0),Color(0,0,0,0),Color(0,0,0,.70*alpha)]))
		fx.draw_polygon(PackedVector2Array([Vector2(0,h*.62),Vector2(w,h*.62),Vector2(w,h),Vector2(0,h)]),PackedColorArray([Color(0,0,0,0),Color(0,0,0,0),Color(0,0,0,.55*alpha),Color(0,0,0,.55*alpha)]))
	# The record and the glow behind the cover follow the cover, also while it glides away.
	var side=card.size.x
	var center=card.position+card.size*.5
	var cover_alpha=card.modulate.a
	if alpha>0.0:
		# A soft spotlight of the song's colour behind the cover.
		for i in 18:
			var k=float(i)/17.0
			fx.draw_circle(center,side*(1.05-k*.6),Color(accent,.018*alpha))
	# The record: out from behind the cover as loading runs, back in once it is done.
	var out=smoothstep(.15,1.0,elapsed/maxf(.001,load_time*.75)) if load_time>0 else 0.0
	out*=1.0-smoothstep(0.0,.35,after_load)
	if out<=.001 or cover_alpha<=.01: return
	var radius=side*.47
	var disc=center+Vector2(side*.40*out,0)
	var spin=elapsed*TAU*.55
	var a=alpha*cover_alpha
	fx.draw_circle(disc,radius,Color(.02,.02,.025,a))
	# Grooves, and two sheens turning with it.
	for i in 14:
		var r=radius*(.40+.57*float(i)/13.0)
		fx.draw_arc(disc,r,0,TAU,96,Color(1,1,1,(.035 if i%3 else .06)*a),1.0,true)
	for side_sheen in [0.0,PI]:
		fx.draw_arc(disc,radius*.72,spin+side_sheen,spin+side_sheen+.7,32,Color(1,1,1,.07*a),radius*.5,true)
	fx.draw_arc(disc,radius*.995,0,TAU,128,Color(accent.lerp(Color.WHITE,.5),.18*a),1.5,true)
	# The label in the song's colour, with a small hole.
	fx.draw_circle(disc,radius*.33,Color(accent.darkened(.15),a))
	fx.draw_arc(disc,radius*.25,spin,spin+2.2,32,Color(1,1,1,.22*a),radius*.04,true)
	fx.draw_circle(disc,radius*.045,Color(.02,.02,.025,a))

func draw_bar() -> void:
	var width=bar.size.x;var height=bar.size.y;var fill=load_progress()
	var r=height*.5
	bar.draw_style_box(rounded_box(Color(1,1,1,.10),r),Rect2(0,0,width,height))
	if fill<=0:return
	var end=maxf(height,width*fill)
	# Glow under the fill, then the fill in the song's colours, then a bright head.
	bar.draw_style_box(rounded_box(Color(accent,.18),r*3.0),Rect2(0,-height,end,height*3.0))
	var grad=PackedColorArray([accent.darkened(.05),accent_2.lerp(Color.WHITE,.25)])
	var steps=24
	for i in steps:
		var x0=end*float(i)/steps;var x1=end*float(i+1)/steps
		bar.draw_rect(Rect2(x0,height*.08,x1-x0+.5,height*.84),grad[0].lerp(grad[1],float(i)/steps))
	bar.draw_circle(Vector2(end,r),r*1.25,Color.WHITE)
	bar.draw_circle(Vector2(end,r),r*3.0,Color(accent_2.lerp(Color.WHITE,.5),.25))

func rounded_box(color: Color, radius: float) -> StyleBoxFlat:
	var box=StyleBoxFlat.new(); box.bg_color=color; box.set_corner_radius_all(roundi(radius)); box.anti_aliasing=true
	return box
