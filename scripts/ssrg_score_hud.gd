extends Control
const SOURCE=preload("res://scripts/ssrg_hud_source_data.gd")
# Source level10 top-left HUD artwork. Score/energy values remain SYNK's rules.
var game:Control
var digits:Array[Texture2D]=[]
var artwork:Dictionary=preload("res://scripts/ssrg_presentation_art.gd").TEXTURES
var caption:Texture2D=preload("res://assets/ssrg/imported/hud/text_score.png")
var backing:Texture2D=preload("res://assets/ssrg/imported/hud/UI_max_combo.png")
var gauge:Texture2D=preload("res://assets/ssrg/imported/hud/Fever_G_BG.png")
func _ready() -> void:
	name="SSRGScoreHud"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 10:digits.append(load("res://assets/ssrg/imported/hud/UI_score_%d.png" % i))
	skd_tail_layer()
	visible=false
func _process(_delta:float) -> void:
	visible=game.uses_ssrg_gameplay() and game.mode in ["play","paused"]
	# The SBTS skin's HUD and judgement art, in place only while an SBTS song is on screen.
	# A skin with its own HUD art (SBTS, PLEDIS, and Old's PLEDIS-style HUD) has its sprites in place only while its
	# song is on screen. Loop skin spreads a change over a few frames (behind its dim); otherwise all at once.
	SsrgGameArt.use_skin(game.hud_skin() if visible else "",game.skin_swap_budget())
	if visible:
		if game.synk_mode():synk_play_hud().step(_delta)
		queue_redraw()
		if tail_layer:tail_layer.queue_redraw()
# Imported SSRG songs draw SKD's HUD (skd_hud); SYNK's own charts on SSRG rules keep this HUD's own look.
func uses_skd_hud() -> bool:
	var presentation=game.ssrg_presentation
	return presentation!=null and presentation.active and game.ssrg_imported_run() and presentation.skd_hud!=null and not game.synk_mode()
# The gauge frame: SYNK grows it 4 units in Ultra; SKD keeps every fill 282x16 (hud-8).
func gauge_rect_for(origin:Vector2,unit:float) -> Rect2:
	var presentation=game.ssrg_presentation
	var ultra=float(presentation.phase_weights[5]) if presentation and presentation.active and not uses_skd_hud() else 0.0
	return Rect2(origin+Vector2(85,42-2*ultra)*unit,Vector2(282,16+4*ultra)*unit)
func hud_layout() -> Dictionary:
	# Supplied 1564x720 reference: gauge starts at x176, score at x206.
	# Anchor to the full stage, then convert into this safe-area control.
	var unit=game.size.y/game.field.world.ssrg_canvas_height()
	var anchor=game.get_global_transform_with_canvas()*Vector2(game.size.x*.1125,0)
	var origin=get_global_transform_with_canvas().affine_inverse()*anchor-Vector2(85*unit,0)
	origin.x=maxf(0,origin.x);origin.y=maxf(0,origin.y)
	return {"unit":unit,"origin":origin}
func _draw() -> void:
	if not visible:return
	# Match the stage's logical canvas while keeping the HUD inside safe-area bounds.
	var layout=hud_layout()
	var unit:float=layout.unit
	var origin:Vector2=layout.origin
	var alpha=float(game.score_panel.modulate.a)
	var color=Color(1,1,1,alpha)
	# The SBTS skin draws SBTS's own HUD layout instead of SKD's.
	if newer_hud():
		draw_sbts_hud(unit,alpha);return
	var presentation=game.ssrg_presentation
	var active= presentation and presentation.active
	# SYNK mode has its own pause button, score, life bar and best score.
	if game.synk_mode():
		synk_play_hud().draw(presentation,active,origin,unit,alpha);return
	var score_origin=origin
	draw_texture_rect(backing,Rect2(origin+Vector2(-362,-8)*unit,Vector2(850,158)*unit),false,color)
	draw_texture_rect(caption,Rect2(score_origin+Vector2(68,62)*unit,Vector2(92,24)*unit),false,color)
	# Imported SSRG songs: SKD's own gauge, label, rave bonus and extras (skd_hud on the presentation).
	var skd=uses_skd_hud()
	var score_at=score_origin
	var gauge_rect=gauge_rect_for(origin,unit)
	var fraction=float(presentation.shown_gauge) if active else clampf(float(game.score_panel.shown_energy),0,1)
	draw_texture_rect(gauge,gauge_rect,false,Color(.22,.22,.22,alpha))
	if skd:draw_skd_gauge(presentation.skd_hud,origin,unit,alpha)
	for phase in (0 if skd else 6):
		var weight=float(presentation.phase_weights[phase]) if active else (1.0 if phase==0 else 0.0)
		if weight<.001:continue
		var phase_color=Color(1,1,1,alpha*weight)
		var fill_art:Texture2D=artwork.get("Fever_G_Energy",gauge)
		if phase==1:fill_art=artwork.get("Fever_G_Fever_0",gauge)
		elif phase>=2:
			var frame=1+clampi(int(fposmod(game.field.world.animation_time,1.0)*10),0,9)
			fill_art=artwork.get("Fever_G_Fever_%d-%d" % [phase-1,frame],artwork.get("Fever_G_Fever_5",gauge))
		var text_key="Fever_T_Energy" if phase<2 else "Fever_T_Fever_%d" % (phase-1)
		if artwork.has(text_key):draw_texture_rect(artwork[text_key],Rect2(origin+Vector2(88,16)*unit,Vector2(114,21)*unit),false,phase_color)
		if fraction>0:
			var region=Rect2(0,0,fill_art.get_width()*fraction,fill_art.get_height())
			var fill=Rect2(gauge_rect.position,Vector2(gauge_rect.size.x*fraction,gauge_rect.size.y))
			draw_texture_rect_region(fill_art,fill,region,phase_color)
	var value=str(maxi(0,roundi(game.displayed_score)))
	# hud-10: PlayRaveComplete's topscore_rave tints the score digits (TopScoreBase) for 2 s.
	if skd:color=Color(presentation.skd_hud.score_tint(),alpha)
	# Fixed, right-to-left authored slots; commas are independent widgets.
	for i in value.length():
		var right=SOURCE.SCORE_RIGHT_EDGES[i] if i<SOURCE.SCORE_RIGHT_EDGES.size() else 249.0-20*i-10*floori(i/3.0)
		var texture=digits[int(value[value.length()-1-i])]
		draw_texture_rect(texture,Rect2(score_at+Vector2(right-30,84)*unit,Vector2(30,38)*unit),false,color)
	if value.length()>3:draw_texture_rect(SOURCE.SCORE_COMMA,Rect2(score_at+Vector2(169,105)*unit,Vector2(16,19)*unit),false,color)
	if value.length()>6:draw_texture_rect(SOURCE.SCORE_COMMA,Rect2(score_at+Vector2(99,105)*unit,Vector2(16,19)*unit),false,color)
	origin=score_at

	color=Color(1,1,1,alpha)
	if skd:draw_skd_extras(presentation,origin,unit,color)
	if shows_bluetooth():draw_skd_bluetooth(unit,color)
	elif presentation and presentation.active:draw_source_extras(presentation,origin,unit,color)
# SYNK mode's HUD (synk_play_hud.gd): made the first time a song plays on SYNK's own stage.
var synk_hud:RefCounted
var best_anchor:=Vector2.ZERO   # the best score's right end and baseline, in canvas coordinates
var best_unit:=0.0
func synk_play_hud() -> RefCounted:
	if synk_hud==null:synk_hud=preload("res://scripts/synk_play_hud.gd").new(self)
	return synk_hud

func words(value:String,at:Vector2,font_size:int,tint:Color) -> void:
	draw_string(ThemeDB.fallback_font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,tint)
func draw_source_extras(presentation:Node,origin:Vector2,unit:float,color:Color) -> void:
	var rave_at=origin
	var right=size.x-origin.x-200*unit
	words("BEST  "+game.format_score(presentation.best_score),Vector2(right-80*unit,47*unit),maxi(12,roundi(17*unit)),color)
	# Album art is shown by play_cover.gd; the old portrait card box is gone.
	var mission=int(presentation.metadata.get("mission_score",0))
	if mission>0:
		if artwork.has("ui_mission"):draw_texture_rect(artwork.ui_mission,Rect2(origin+Vector2(84,132)*unit,Vector2(80,20)*unit),false,color)
		words("%s / %s" % [game.format_score(game.score),game.format_score(mission)],origin+Vector2(84,174)*unit,maxi(12,roundi(16*unit)),color)
	if presentation.collected>0:
		words("COLLECTED  %d" % presentation.collected,Vector2(right-20*unit,320*unit),maxi(12,roundi(18*unit)),color)
	var bonus=presentation.score_rules.current_pending_bonus()
	if bonus>0:
		draw_rave_bonus(bonus,int(presentation.state),rave_at,unit,color)
	if presentation.event_age<1.0:
		var key="text_bomb" if presentation.event_kind==2 else ("text_item_lv_up" if presentation.event_kind in [3,4] else "")
		if artwork.has(key):
			var texture:Texture2D=artwork[key];var dimensions=texture.get_size()*unit*.65
			draw_texture_rect(texture,Rect2(Vector2(size.x*.5,120*unit)-dimensions*.5,dimensions),false,Color(1,1,1,color.a*(1-presentation.event_age)))

# root/num_* describe SKD's ravebonus root (anchor units, y down) and its ravebonus_num child (x relative
# to the root, scale); the defaults are the rest pose that the static SYNK layout uses.
const RAVE_ROOT=Vector2(568,140)
func draw_rave_bonus(value:int,phase:int,origin:Vector2,unit:float,color:Color,root:Vector2=RAVE_ROOT,root_scale:float=1.0,num_x:float=-315.0,num_scale:float=.8,num_alpha:float=1.0) -> void:
	# level10 ravebonus + UINumber Fixed_LeftAlign, including its next-slot offset.
	var at=func(point:Vector2) -> Vector2: return origin+(root+(point-RAVE_ROOT)*root_scale)*unit
	if root_scale<=.0001:return
	draw_texture_rect(artwork.ui_rave_T,Rect2(at.call(Vector2(238,59)),Vector2(134,30)*root_scale*unit),false,color)
	var multiplier=clampi(phase-1,1,4)
	if SOURCE.RAVE_MULTIPLIERS.has(multiplier):
		draw_texture_rect(SOURCE.RAVE_MULTIPLIERS[multiplier],Rect2(at.call(Vector2(372,64)),Vector2(32,22)*root_scale*unit),false,color)
	var digit_color=Color(color,color.a*num_alpha)
	var left=RAVE_ROOT.x+num_x
	var size=Vector2(26,32)*num_scale
	var digits_value=str(maxi(0,value))
	var count=digits_value.length()
	var offset:float=SOURCE.RAVE_DIGIT_CENTERS[count] if count<SOURCE.RAVE_DIGIT_CENTERS.size() else 0.0
	var leading=0.0
	for i in count:
		var index=count-1-i
		var authored:float=SOURCE.RAVE_DIGIT_CENTERS[index] if index<SOURCE.RAVE_DIGIT_CENTERS.size() else 14.0-18*(index-6)
		var center=Vector2(left+num_scale*(9+authored-offset),100)
		if i==0:leading=center.x
		draw_texture_rect(artwork["ui_rave_T_"+digits_value[i]],Rect2(at.call(center-size*.5),size*root_scale*unit),false,digit_color)
	var plus_center=Vector2(leading-23*num_scale,100)
	draw_texture_rect(artwork.ui_rave_T_plus,Rect2(at.call(plus_center-size*.5),size*root_scale*unit),false,digit_color)
	for group in [1,2]:
		if count<=group*3:continue
		var center=Vector2(left+num_scale*((94 if group==1 else 33)-offset),100+9*num_scale)
		var comma=Vector2(12,22)*num_scale
		draw_texture_rect(artwork.ui_rave_T_com,Rect2(at.call(center-comma*.5),comma*root_scale*unit),false,digit_color)

# --- Imported SSRG songs: SKD's HUD (skd_hud = ssrg_skd_hud.gd on the presentation) -------------------
# Positions come from IngameScene.unity hud/Anchor, converted to this HUD's origin with y pointing down.
const SKD_GAUGE_ART=["Fever_G_Energy","Fever_G_Fever_0"]
const SKD_LABEL_RECT=Rect2(284.5-228*.9,25.8-42*.9*.5,228*.9,42*.9)
const SKD_TAIL_ART=["Fever_L_Energy","Fever_L_Fever_0","Fever_L_Fever_1","Fever_L_Fever_2","Fever_L_Fever_3","Fever_L_Fever_4"]
func skd_fill_art(index:int,frame:int) -> Texture2D:
	if index<2:return artwork.get(SKD_GAUGE_ART[index],gauge)
	return artwork.get("Fever_G_Fever_%d-%d" % [index-1,frame+1],artwork.get("Fever_G_Fever_5",gauge))
func draw_gauge_fill(art:Texture2D,origin:Vector2,unit:float,value:float,tint:Color) -> void:
	if value<=0.0:return
	value=minf(value,1.0)
	# fill: Fever_G_* 282x16, Left pivot at (85,-50) from the anchor (fever_gauge (568,-320) + gauge (-6,-6)
	# + fill (-477,276)); width = WidthFull*Value (UIFrameAnimationGauge.UpdateGauge 0x212D2E8).
	draw_texture_rect_region(art,Rect2(origin+Vector2(85,42)*unit,Vector2(282*value,16)*unit),Rect2(0,0,art.get_width()*value,art.get_height()),tint)
func draw_skd_gauge(skd:RefCounted,origin:Vector2,unit:float,alpha:float) -> void:
	# hud-7: gauge_energy_back (Fever_G_Fever 5, z -5) sits behind the energy fill (z -10).
	draw_gauge_fill(artwork.get("Fever_G_Fever_5",gauge),origin,unit,float(skd.back.value),Color(1,1,1,alpha))
	# hud-6: every shown tier from 0 to the current level, the higher one on top; a lower tier stays full.
	for index in int(skd.level)+1:
		if not skd.shown(index):continue
		draw_gauge_fill(skd_fill_art(index,skd.frame(index)),origin,unit,skd.gauge_value(index),Color(1,1,1,alpha))
	# hud-9: gauge_text_trans (-477,260) scale .9 / gauge_text (215,38) 228x42 Right pivot under fever_gauge:
	# right edge 284.5, centre 25.8 below the anchor, 205.2x37.8; alpha from rave_alpha at TextAnimSpeed.
	var level=int(skd.level)
	var text_key="Fever_T_Energy" if level<2 else "Fever_T_Fever_%d" % (level-1)
	if artwork.has(text_key):
		draw_texture_rect(artwork[text_key],Rect2(origin+SKD_LABEL_RECT.position*unit,SKD_LABEL_RECT.size*unit),false,Color(1,1,1,alpha*skd.text_alpha()))
	skd_tail_layer().queue_redraw()
# hud-8: Fever_L_* tails (43x109, alpha .502, additive ingame_6_eff_sa_one) at each partial fill's head:
# tail_trans.x = fill.x + width (0x212D2E8), shown only while 0 < Value < 1; tail (1,0) inside tail_trans (-80,271.5).
var tail_layer:Control
func skd_tail_layer() -> Control:
	if tail_layer==null:
		tail_layer=Control.new();tail_layer.name="SkdGaugeTails";tail_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
		tail_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var additive=CanvasItemMaterial.new();additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
		tail_layer.material=additive;add_child(tail_layer)
		tail_layer.draw.connect(draw_skd_tails)
	return tail_layer
func draw_skd_tails() -> void:
	var presentation=game.ssrg_presentation
	if not visible or presentation==null or not presentation.active or not game.ssrg_imported_run() or presentation.skd_hud==null:return
	var skd=presentation.skd_hud
	var layout=hud_layout();var unit:float=layout.unit;var origin:Vector2=layout.origin
	var alpha=float(game.score_panel.modulate.a)
	var sbts=newer_hud()
	for index in int(skd.level)+1:
		var value=skd.gauge_value(index)
		if not skd.shown(index) or value<=0.0 or value>=1.0 or not artwork.has(SKD_TAIL_ART[index]):continue
		var center=Vector2(86+282*value,54.5)
		# The SBTS gauge (draw_sbts_hud): 382 wide from 394 units left of the right edge, centred 60 down.
		if sbts:
			var tip=Vector2(size.x-394*unit+382*unit*value,60*unit)
			tail_layer.draw_texture_rect(artwork[SKD_TAIL_ART[index]],Rect2(tip-Vector2(43,109)*.5*unit,Vector2(43,109)*unit),false,Color(1,1,1,.5019608*alpha))
			continue
		tail_layer.draw_texture_rect(artwork[SKD_TAIL_ART[index]],Rect2(origin+(center-Vector2(43,109)*.5)*unit,Vector2(43,109)*unit),false,Color(1,1,1,.5019608*alpha))
func draw_skd_extras(presentation:Node,origin:Vector2,unit:float,color:Color) -> void:
	var rave_at=origin
	var skd=presentation.skd_hud
	# hud-17: no BEST readout. mission (568,-418): mission_back UI_max combo 550x64 TopRight at (-724,194),
	# mission_text ui_mission 80x20 Left at (-554,236), mission_num ui_mission_N 14x20 TopRight at (-408,222).
	var mission=int(presentation.metadata.get("mission_score",0))
	if mission>0:
		draw_texture_rect(backing,Rect2(origin+Vector2(-706,224)*unit,Vector2(550,64)*unit),false,color)
		if artwork.has("ui_mission"):draw_texture_rect(artwork.ui_mission,Rect2(origin+Vector2(14,172)*unit,Vector2(80,20)*unit),false,color)
		var text=str(mission)
		const MISSION_SLOTS=[0.0,-12.0,-24.0,-40.0,-52.0,-64.0,-80.0]
		for i in mini(text.length(),MISSION_SLOTS.size()):
			var right=160.0+float(MISSION_SLOTS[i])
			draw_texture_rect(artwork["ui_mission_"+text[text.length()-1-i]],Rect2(origin+Vector2(right-14,196)*unit,Vector2(14,20)*unit),false,color)
		for comma in [[3,119.0],[6,80.0]]:
			if text.length()>int(comma[0]):draw_texture_rect(artwork.ui_mission_com,Rect2(origin+Vector2(float(comma[1])-3,211)*unit,Vector2(6,8)*unit),false,color)
	if skd.collect_age>=0.0:draw_skd_collect(skd,origin,unit,color)
	# hud-10: the rave bonus readout with appear / disappear / per-update pulse.
	if skd.rave_visible():
		var root:Array=skd.rave_root();var number:Array=skd.rave_number()
		var tint=Color(color,color.a*float(root[2]))
		draw_rave_bonus(int(skd.rave_value),int(skd.rave_level),rave_at,unit,tint,Vector2(root[0].x,-root[0].y),float(root[1]),float(number[0]),float(number[1]),float(number[2]))
	if skd.rave_complete_age>=0.0 and skd.rave_complete_age<=CURVES.RAVE_ADDED_SECONDS:draw_rave_added(skd,rave_at,unit,color)
	if presentation.event_age<1.0:
		var key="text_bomb" if presentation.event_kind==2 else ("text_item_lv_up" if presentation.event_kind in [3,4] else "")
		if artwork.has(key):
			var texture:Texture2D=artwork[key];var dimensions=texture.get_size()*unit*.65
			draw_texture_rect(texture,Rect2(Vector2(size.x*.5,120*unit)-dimensions*.5,dimensions),false,Color(1,1,1,color.a*(1-presentation.event_age)))
const CURVES=preload("res://scripts/ssrg_runtime_curves.gd")
# extra-5 (imported SSRG songs): IngameView.Awake (0x144401C, 144419c-14441e0) sets the HUD 'bluetooth' object
# active from GameControl.get_IsBluetooth (0xE612D8), which is the player's saved Bluetooth setting
# (bool.Parse(PlayerPrefs.GetString(...))), not a detected output device. IngameScene.unity: 'bluetooth' at
# (32,-480) under the top-left Anchor (-568,320.5), child 'image' scale 42x42, pivot centre, sprite icon_bluetooth
# (ingame_5_hud rect 935,656,55,55). SYNK's Bluetooth mode setting is the same switch.
const BLUETOOTH_ICON=preload("res://assets/ssrg/imported/hud/icon_bluetooth.png")
func shows_bluetooth() -> bool:
	return uses_skd_hud() and bool(game.bluetooth_mode)
func draw_skd_bluetooth(unit:float,color:Color) -> void:
	var stage_top_left=get_global_transform_with_canvas().affine_inverse()*(game.get_global_transform_with_canvas()*Vector2.ZERO)
	var center=Vector2(maxf(0.0,stage_top_left.x)+32.0*unit,stage_top_left.y+480.0*unit)
	draw_texture_rect(BLUETOOTH_ICON,Rect2(center-Vector2(21,21)*unit,Vector2(42,42)*unit),false,color)
# topscore_rave_added: ravebonus_to_score (-223,294) under score_default (0,-6) under score (568,-320) = (345,-32);
# its trans moves (111,-27) -> (-3,-27) -> (-3,-1) -> (-3,6); ravebonus_num x.5 holds ui_rave_T digits
# (26x32) at (-214,-86) with slots 0,-18,-36,-66,-84,-102,-128 and commas at (-54,-9)/(-116,-9).
func draw_rave_added(skd:RefCounted,origin:Vector2,unit:float,color:Color) -> void:
	var age=float(skd.rave_complete_age)
	var trans=Vector2(CURVES.once(CURVES.RAVE_ADDED_X,age),CURVES.once(CURVES.RAVE_ADDED_Y,age))
	var tint=Color(color,color.a*CURVES.once(CURVES.RAVE_ADDED_ALPHA,age))
	var base=Vector2(345,-32)+trans+Vector2(-214,-86)*.5
	var text=str(maxi(0,int(skd.rave_complete_value)))
	const SLOTS=[0.0,-18.0,-36.0,-66.0,-84.0,-102.0,-128.0]
	var leading=0.0
	for i in mini(text.length(),SLOTS.size()):
		var unity=base+Vector2(float(SLOTS[i])*.5,0);leading=float(SLOTS[i])
		draw_texture_rect(artwork["ui_rave_T_"+text[text.length()-1-i]],Rect2(origin+(Vector2(unity.x,-unity.y)-Vector2(6.5,8))*unit,Vector2(13,16)*unit),false,tint)
	var plus=base+Vector2((leading-23)*.5,0)
	draw_texture_rect(artwork.ui_rave_T_plus,Rect2(origin+(Vector2(plus.x,-plus.y)-Vector2(6.5,8))*unit,Vector2(13,16)*unit),false,tint)
	for comma in [[3,-54.0],[6,-116.0]]:
		if text.length()<=int(comma[0]):continue
		var unity=base+Vector2(float(comma[1]),-9)*.5
		draw_texture_rect(artwork.ui_rave_T_com,Rect2(origin+(Vector2(unity.x,-unity.y)-Vector2(3,5.5))*unit,Vector2(6,11)*unit),false,tint)
# collect_event (568,-208), slid in by collect_appear: collect_back UI_max combo 550x64 Right pivot at
# (-724,-68), collect_icon 140x140 Right pivot at (-463,-71), collect_num (-457,-71) x.85 (collect_num_loop
# replays per collect) holding UI_max_N 20x26 at (-31,0)+(56,42,28,10) and UI_max_plus.
func draw_skd_collect(skd:RefCounted,origin:Vector2,unit:float,color:Color) -> void:
	var root_x=CURVES.once(CURVES.COLLECT_APPEAR_X,skd.collect_age)
	var tint=Color(color,color.a*CURVES.once(CURVES.COLLECT_APPEAR_ALPHA,skd.collect_age))
	draw_texture_rect(backing,Rect2(origin+Vector2(root_x-724-550,276-32)*unit,Vector2(550,64)*unit),false,tint)
	if artwork.has("collect_icon"):draw_texture_rect(artwork.collect_icon,Rect2(origin+Vector2(root_x-463-140,279-70)*unit,Vector2(140,140)*unit),false,tint)
	var loop=skd.collect_loop_age
	var num_x=CURVES.once(CURVES.COLLECT_LOOP_X,loop) if loop>=0.0 else -457.0
	var num_y=-72.0 if loop>=0.0 else -71.0
	var num_scale=CURVES.once(CURVES.COLLECT_LOOP_SCALE,loop) if loop>=0.0 else .85
	var num_tint=Color(tint,tint.a*(CURVES.once(CURVES.COLLECT_LOOP_ALPHA,loop) if loop>=0.0 else 1.0))
	var text=str(maxi(0,int(skd.collect_value)))
	const SLOTS=[56.0,42.0,28.0,10.0]
	var leading=56.0
	for i in mini(text.length(),SLOTS.size()):
		leading=float(SLOTS[i])
		var center=Vector2(root_x+num_x+num_scale*(-31+leading),208-num_y)
		draw_texture_rect(artwork["UI_max_"+text[text.length()-1-i]],Rect2(origin+(center-Vector2(10,13)*num_scale)*unit,Vector2(20,26)*num_scale*unit),false,num_tint)
	var plus=Vector2(root_x+num_x+num_scale*(-31+leading-18),208-num_y)
	draw_texture_rect(artwork.UI_max_plus,Rect2(origin+(plus-Vector2(13,13)*num_scale)*unit,Vector2(26,26)*num_scale*unit),false,num_tint)

# --- The SBTS skin's HUD ------------------------------------------------------------------------------------
# SBTS's IngameScene hud (positions in its 1136x640 UI, kept against the screen corners like its anchors) and its
# gameplay screenshot: across the top two outlined slanted panels (UI_max combo, mirrored on the left). Left: the
# pause button, a divider (UI_score_line), "SCORE" after its S icon and the score. Right: the rave level ("ULTRA
# RAVE") after its icon over the 382x29 rave gauge, and under the panel "RAVE BONUS X4" with the bonus in cyan.
# The newer SBTS in the screenshot writes all of these words and numbers in its font (NotoSansCJKsc-Regular,
# assets/ssrg/sbts/font); the icons come from 1.9.6's italic label sprites.
const SBTS_ICON_SCORE=preload("res://assets/ssrg/sbts/hud_native/icon_score.png")
const SBTS_ICON_RAVE=preload("res://assets/ssrg/sbts/hud_native/icon_rave.png")
const SBTS_ICON_ENERGY=preload("res://assets/ssrg/sbts/hud_native/icon_energy.png")
const SBTS_LEVEL_NAMES=["ENERGY","ENERGY","RAVE","SUPER RAVE","HYPER RAVE","ULTRA RAVE"]
const SBTS_DIVIDER=preload("res://assets/ssrg/sbts/hud_native/UI_score_line.png")
const SBTS_FONT_PATH="res://assets/ssrg/sbts/font/sbts_numbers.otf"
const SBTS_BONUS_CYAN=Color("7fe8ff")
var sbts_font:Font
func sbts_number_font() -> Font:
	if sbts_font==null:sbts_font=load(SBTS_FONT_PATH) if ResourceLoader.exists(SBTS_FONT_PATH) else ThemeDB.fallback_font
	return sbts_font
# Right-aligned text whose capital letters / digits span cap_height units, with its top at top units.
# Returns the text's left edge.
func sbts_text(text:String,right:float,top:float,cap_height:float,unit:float,color:Color) -> float:
	var font=sbts_number_font()
	var px=maxi(6,roundi(cap_height*unit/.735))
	var width=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string(font,Vector2(right-width,(top+cap_height)*unit),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)
	return right-width
func sbts_text_left(text:String,left:float,top:float,cap_height:float,unit:float,color:Color) -> void:
	var px=maxi(6,roundi(cap_height*unit/.735))
	draw_string(sbts_number_font(),Vector2(left,(top+cap_height)*unit),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)
# The old UI's slanted (italic) words: a sprite drawn leaning right, its bottom edge in place.
const OLD_SLANT=.22
const OLD_BONUS_CYAN=Color("5fe1ff")
const OLD_BONUS_SCALE=1.3
const OLD_RAVE_ICON_WIDTH=33.0  # ui_rave_T's lightning icon, left of "RAVE BONUS" (of 164)
func italic_texture(texture:Texture2D,rect:Rect2,color:Color,region:Rect2=Rect2()) -> void:
	var lean=OLD_SLANT*rect.size.y
	draw_set_transform_matrix(Transform2D(Vector2(1,0),Vector2(-OLD_SLANT,1),Vector2(rect.position.x-lean*.5,rect.end.y)))
	var local=Rect2(Vector2(0,-rect.size.y),rect.size)
	if region.has_area():draw_texture_rect_region(texture,local,region,color)
	else:draw_texture_rect(texture,local,false,color)
	draw_set_transform_matrix(Transform2D.IDENTITY)
# The pause button: the 80x85 UI_pause sprite centred at (36,45) from the top-left corner (SBTS hud/Anchor/pause).
func sbts_pause_rect(unit:float) -> Rect2:
	return Rect2(Vector2(36-40,45-42.5)*unit,Vector2(80,85)*unit)
# The newer SuperStar HUD (SBTS's screenshot, PLEDIS 1.11's score_back / combo_fever_back scene): SBTS writes
# its words and numbers in its font; PLEDIS has upright sprites for them, drawn here in the same places. The Old skin
# (STAYC) wears PLEDIS's.
func newer_hud() -> bool:
	return (game.sbts_ssrg_ui() or game.pledis_ssrg_ui() or game.smtown_ssrg_ui() or game.old_ssrg_ui()) and not game.synk_mode()
func draw_sbts_hud(unit:float,alpha:float) -> void:
	var color=Color(1,1,1,alpha)
	var smtown:bool=game.smtown_ssrg_ui()
	# SMTOWN pulls the whole right-side rave panel (label, gauge and bonus) in from the screen edge a touch.
	var right=size.x-(22.0*unit if smtown else 0.0)
	var sprites:bool=game.pledis_ssrg_ui() or smtown or game.old_ssrg_ui()
	# The old UI (its gameplay screenshot) slants its rave words and writes the bonus in cyan, without a box.
	var old_look:bool=game.old_ssrg_ui()
	# score_back (-110,317) scale (-452,85): x 6..458 from the left, 3..88 from the top, mirrored; its twin
	# combo_fever_back (563,317) 452x85 on the right. PLEDIS (its gameplay recording) keeps the pause button in its
	# own box and starts the score panel after it: x 83..454, 7..81 from the top.
	var panel=Rect2(83,7,371,74) if sprites else Rect2(6,3,452,85)
	draw_set_transform(Vector2(panel.end.x*unit,0),0.0,Vector2(-1,1))
	draw_texture_rect(backing,Rect2(Vector2(0,panel.position.y)*unit,panel.size*unit),false,color)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(backing,Rect2(Vector2(right-457*unit,3*unit),Vector2(452,85)*unit),false,color)
	# score/line (-495,317) 2x72, score_text (-489,307) 100x32, score_num right edge at x -187, 38 tall from y 284.
	var shown=maxi(0,roundi(game.displayed_score))
	if sprites:
		# PLEDIS: its "S SCORE" sprite (text_score, 92x24) and its upright 30x38 score digits in SKD's slots
		# (UINumber right edges 249,229,... and commas at 169 / 99), moved so the last digit ends 381 from the left.
		# SMTOWN centres the number in its panel, a touch toward the chevron (its screenshot); PLEDIS keeps
		# its own baseline and right edge.
		var caption_y:float=12.0 if smtown else 10.0
		var digit_y:float=24.0 if smtown else 36.0
		var comma_y:float=45.0 if smtown else 57.0
		var digit_x:float=16.0 if smtown else 0.0
		# SMTOWN's score reads bright white (its screenshot); PLEDIS keeps its silver digits.
		var num_color:Color=Color(1.35,1.35,1.35,alpha) if smtown else color
		draw_texture_rect(caption,Rect2(Vector2(92,caption_y)*unit,Vector2(92,24)*unit),false,color)
		var value=str(shown)
		for i in value.length():
			var edge=SOURCE.SCORE_RIGHT_EDGES[i] if i<SOURCE.SCORE_RIGHT_EDGES.size() else 249.0-20*i-10*floori(i/3.0)
			draw_texture_rect(digits[int(value[value.length()-1-i])],Rect2(Vector2(edge-249+381-30+digit_x,digit_y)*unit,Vector2(30,38)*unit),false,num_color)
		for comma in [[3,169.0],[6,99.0]]:
			if value.length()>int(comma[0]):draw_texture_rect(SOURCE.SCORE_COMMA,Rect2(Vector2(float(comma[1])-249+381+digit_x,comma_y)*unit,Vector2(16,19)*unit),false,num_color)
	else:
		draw_texture_rect(SBTS_DIVIDER,Rect2(Vector2(72,3)*unit,Vector2(2,72)*unit),false,color)
		# "SCORE" in the font (15-unit capitals from 23 down) after its round S icon (22 units, from x 81).
		draw_texture_rect(SBTS_ICON_SCORE,Rect2(Vector2(81,19)*unit,Vector2(22,22)*unit),false,color)
		sbts_text_left("SCORE",111*unit,23,15,unit,color)
		sbts_text(game.format_score(shown) if game.has_method("format_score") else str(shown),381*unit,38,32,unit,color)
	var presentation=game.ssrg_presentation
	if presentation==null or not presentation.active or presentation.skd_hud==null:return
	var skd=presentation.skd_hud
	# fever_gauge: every fill 382x29 at x 12..394 from the right, centred 60 from the top; its label (228x42,
	# the level's Fever_T sprite) at 4..232 from the right, 8 from the top.
	# SMTOWN insets the gauge's right end so the bar does not touch the panel border.
	var gauge_w:float=382.0-(26.0 if smtown else 0.0)
	var gauge_rect=Rect2(Vector2(right-394*unit,45.5*unit),Vector2(gauge_w,29)*unit)
	draw_texture_rect(gauge,gauge_rect,false,color)
	draw_texture_rect_region(artwork.get("Fever_G_Fever_5",gauge),Rect2(gauge_rect.position,Vector2(gauge_rect.size.x*clampf(float(skd.back.value),0,1),gauge_rect.size.y)),Rect2(0,0,382*clampf(float(skd.back.value),0,1),29),color)
	for index in int(skd.level)+1:
		if not skd.shown(index):continue
		var value=clampf(skd.gauge_value(index),0,1)
		if value<=0.0:continue
		var art:Texture2D=skd_fill_art(index,skd.frame(index))
		draw_texture_rect_region(art,Rect2(gauge_rect.position,Vector2(gauge_rect.size.x*value,gauge_rect.size.y)),Rect2(0,0,art.get_width()*value,art.get_height()),color)
	# The rave level in the font, right-aligned 13 units from the right edge, after its round icon.
	var level=clampi(int(skd.level),0,5)
	var label_color=Color(1,1,1,alpha*skd.text_alpha())
	if sprites:
		# PLEDIS: the level's upright Fever_T sprite (228x42) at 4..232 from the right, 8 from the top.
		var text_key="Fever_T_Energy" if level<2 else "Fever_T_Fever_%d" % (level-1)
		if artwork.has(text_key):
			if old_look:italic_texture(artwork[text_key],Rect2(Vector2(right-232*unit,8*unit),Vector2(228,42)*unit),label_color)
			else:draw_texture_rect(artwork[text_key],Rect2(Vector2(right-232*unit,8*unit),Vector2(228,42)*unit),false,label_color)
	else:
		var name:String=SBTS_LEVEL_NAMES[level]
		var text_left=sbts_text(name,right-13*unit,23,15,unit,label_color)
		draw_texture_rect(SBTS_ICON_ENERGY if level<2 else SBTS_ICON_RAVE,Rect2(Vector2(text_left-30*unit,19*unit),Vector2(22,22)*unit),false,label_color)
	# Ravebonus (the screenshot): "RAVE BONUS X4" 14 units tall from 139 down, and "+715,582" in cyan, 23
	# tall from 167 down, both right-aligned 25 units from the right edge.
	if skd.rave_visible():
		var root:Array=skd.rave_root()
		var fade=Color(1,1,1,alpha*float(root[2]))
		var multiplier=clampi(int(skd.rave_level)-1,1,4)
		if old_look:
			# The old UI: "RAVE BONUS" (ui_rave_T without its icon) slanted in cyan and the larger slanted white xN after
			# it, 104-138 down; under them the cyan bonus digits at 1.3x, right-aligned 12 units from the right edge.
			if SOURCE.RAVE_MULTIPLIERS.has(multiplier):italic_texture(SOURCE.RAVE_MULTIPLIERS[multiplier],Rect2(Vector2(right-50*unit,104*unit),Vector2(40,30)*unit),fade)
			var words:Texture2D=artwork.ui_rave_T
			var cut=OLD_RAVE_ICON_WIDTH*words.get_width()/164.0
			var words_size=Vector2((words.get_width()-cut)/words.get_width()*134.0,30)*unit
			italic_texture(words,Rect2(Vector2(right-58*unit-words_size.x,108*unit),words_size),Color(OLD_BONUS_CYAN,fade.a),Rect2(cut,0,words.get_width()-cut,words.get_height()))
			var bonus="+"+game.format_score(maxi(0,int(skd.rave_value)))
			var at=right-12*unit
			for i in range(bonus.length()-1,-1,-1):
				var c=bonus[i]
				var key="ui_rave_T_plus" if c=="+" else ("ui_rave_T_com" if c=="," else "ui_rave_T_"+c)
				var dims=(Vector2(10,18) if c=="," else Vector2(21,26))*OLD_BONUS_SCALE
				at-=dims.x*unit
				if artwork.has(key):draw_texture_rect(artwork[key],Rect2(Vector2(at,(140+26*OLD_BONUS_SCALE-dims.y)*unit),dims*unit),false,fade)
			return
		if sprites:
			# PLEDIS (its gameplay recording): a plain dark see-through box, 305 wide, from 97 to 180 down, running on
			# past the right edge; on it its "RAVE BONUS" and xN sprites (from 108) and its cyan bonus digits at .8
			# scale (with + and commas, from 137), right-aligned 12 units from the right edge.
			draw_rect(Rect2(Vector2(right-305*unit,97*unit),Vector2(345,83)*unit),Color(0,0,0,.42*fade.a))
			if SOURCE.RAVE_MULTIPLIERS.has(multiplier):draw_texture_rect(SOURCE.RAVE_MULTIPLIERS[multiplier],Rect2(Vector2(right-44*unit,112*unit),Vector2(32,22)*unit),false,fade)
			draw_texture_rect(artwork.ui_rave_T,Rect2(Vector2(right-182*unit,108*unit),Vector2(134,30)*unit),false,fade)
			var text="+"+game.format_score(maxi(0,int(skd.rave_value)))
			var x=right-12*unit
			for i in range(text.length()-1,-1,-1):
				var c=text[i]
				var key="ui_rave_T_plus" if c=="+" else ("ui_rave_T_com" if c=="," else "ui_rave_T_"+c)
				var dims=Vector2(10,18) if c=="," else Vector2(21,26)
				x-=dims.x*unit
				if artwork.has(key):draw_texture_rect(artwork[key],Rect2(Vector2(x,(137+26-dims.y)*unit),dims*unit),false,fade)
			return
		sbts_text("RAVE BONUS X%d" % multiplier,right-25*unit,139,14,unit,fade)
		var bonus=str(maxi(0,int(skd.rave_value)))
		var grouped=""
		for i in bonus.length():
			if i>0 and (bonus.length()-i)%3==0:grouped+=","
			grouped+=bonus[i]
		sbts_text("+"+grouped,right-25*unit,167,23,unit,Color(SBTS_BONUS_CYAN,alpha*float(root[2])))
