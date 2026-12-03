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
	visible=false
func _process(_delta:float) -> void:
	visible=game.uses_ssrg_gameplay() and game.mode in ["play","paused"]
	if visible:follow_lost_life(_delta);queue_redraw()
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
	if not game.synk_mode():
		draw_texture_rect(backing,Rect2(origin+Vector2(-362,-8)*unit,Vector2(850,158)*unit),false,color)
		draw_texture_rect(caption,Rect2(origin+Vector2(68,62)*unit,Vector2(92,24)*unit),false,color)
	var presentation=game.ssrg_presentation
	var active= presentation and presentation.active
	# SYNK mode draws its own life bar, score and best with the game's font.
	if game.synk_mode():
		draw_synk_life(presentation,active,origin,unit,alpha)
		draw_synk_score(presentation,active,origin,unit,alpha)
		return
	var ultra=float(presentation.phase_weights[5]) if active else 0.0
	var gauge_rect=Rect2(origin+Vector2(85,42-2*ultra)*unit,Vector2(282,16+4*ultra)*unit)
	var fraction=float(presentation.shown_gauge) if active else clampf(float(game.score_panel.shown_energy),0,1)
	if game.synk_mode():draw_synk_life(presentation,active,origin,unit,alpha)
	else:draw_texture_rect(gauge,gauge_rect,false,Color(.22,.22,.22,alpha))
	for phase in (0 if game.synk_mode() else 6):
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
	# Fixed, right-to-left authored slots; commas are independent widgets.
	for i in value.length():
		var right=SOURCE.SCORE_RIGHT_EDGES[i] if i<SOURCE.SCORE_RIGHT_EDGES.size() else 249.0-20*i-10*floori(i/3.0)
		var texture=digits[int(value[value.length()-1-i])]
		draw_texture_rect(texture,Rect2(origin+Vector2(right-30,84)*unit,Vector2(30,38)*unit),false,color)
	if value.length()>3:draw_texture_rect(SOURCE.SCORE_COMMA,Rect2(origin+Vector2(169,105)*unit,Vector2(16,19)*unit),false,color)
	if value.length()>6:draw_texture_rect(SOURCE.SCORE_COMMA,Rect2(origin+Vector2(99,105)*unit,Vector2(16,19)*unit),false,color)

	if presentation and presentation.active:draw_source_extras(presentation,origin,unit,color)
# SYNK mode's HUD, drawn to match the Horizon road: a round pause button ringed in light like
# the hit rings, and life as a line of light like the rails: a faint track with tick marks, the
# lit part warming from coral to cream toward a bright head, and a pale trail that shows life
# just lost before it drains away. LIFE and the percentage sit above it; low life turns it red.
const SYNK_CORAL=Color("ff6b3d")
const SYNK_AMBER=Color("ffc36b")
const SYNK_CREAM=Color("fff1dc")
const SYNK_DANGER=Color("ff2d4a")
var lost_life=-1.0     # the trail of life just lost, draining down to the life left
var screens:Control
# With adaptive colours the gold follows the song cover (the danger red stays).
func toned(gold:Color) -> Color:
	return game.field.world.synk_toned("stage",gold)
func synk_life_fraction(presentation:Node,active:bool) -> float:
	return clampf(float(presentation.life)/100.0,0,1) if active else clampf(float(game.score_panel.shown_energy),0,1)
func follow_lost_life(delta:float) -> void:
	if not game.synk_mode():return
	var presentation=game.ssrg_presentation
	var life=synk_life_fraction(presentation,presentation and presentation.active)
	if lost_life<life or game.mode!="play" and game.mode!="paused":lost_life=life
	elif game.mode=="play":lost_life=maxf(life,lost_life-delta*.35)
func draw_synk_pause(origin:Vector2,unit:float,alpha:float) -> void:
	if not is_instance_valid(screens):screens=game.ui.find_child("SSRGPresentationScreens",true,false)
	if screens==null or not screens.pause_icon.visible:return
	var pressed=screens.pause_icon.get_draw_mode()==BaseButton.DRAW_PRESSED
	var c=origin+Vector2(44,63)*unit
	var r=27.0*unit*(.92 if pressed else 1.0)
	var cream:Color=toned(SYNK_CREAM);var amber:Color=toned(SYNK_AMBER)
	draw_circle(c,r+6*unit,Color(amber,.07*alpha))
	draw_circle(c,r,Color(.05,.035,.04,.62*alpha))
	draw_arc(c,r,0,TAU,64,Color(amber,.22*alpha),6*unit,true)
	draw_arc(c,r,0,TAU,64,Color(cream,(1.0 if pressed else .85)*alpha),maxf(1.0,1.8*unit),true)
	# Two rounded bars.
	var w=5.0*unit;var h=16.0*unit
	for x in [-6.0,6.0]:
		var top=c+Vector2(x*unit,-h*.5+w*.5);var bottom=c+Vector2(x*unit,h*.5-w*.5)
		var tint=Color(cream,alpha)
		draw_rect(Rect2(top-Vector2(w*.5,0),Vector2(w,bottom.y-top.y)),tint)
		draw_circle(top,w*.5,tint);draw_circle(bottom,w*.5,tint)
func draw_synk_life(presentation:Node,active:bool,origin:Vector2,unit:float,alpha:float) -> void:
	draw_synk_pause(origin,unit,alpha)
	var life=synk_life_fraction(presentation,active)
	var lost=maxf(life,lost_life)
	var low=life<.25
	var time:float=game.field.world.animation_time
	var pulse=(.5+.5*sin(time*9.0)) if low else 0.0
	var left=origin.x+96*unit;var right=origin.x+374*unit;var y=origin.y+66*unit
	var length=right-left
	var cream:Color=toned(SYNK_CREAM);var amber:Color=toned(SYNK_AMBER);var coral:Color=toned(SYNK_CORAL)
	# The track, with a tick every tenth.
	draw_line(Vector2(left,y),Vector2(right,y),Color(cream,.13*alpha),maxf(1.0,3*unit),true)
	for i in range(1,10):
		var x=left+length*i/10.0
		draw_line(Vector2(x,y-4*unit),Vector2(x,y+4*unit),Color(cream,(.28 if i==5 else .14)*alpha),maxf(1.0,1.2*unit),true)
	# Life just lost: a pale trail draining away.
	if lost>life+.002:
		draw_line(Vector2(left+length*life,y),Vector2(left+length*lost,y),Color(1,.92,.85,.5*alpha),maxf(1.0,3*unit),true)
	# The lit part: a glow under a fine line, coral at the start warming to cream at its head.
	var head=Vector2(left+length*life,y)
	if life>.002:
		var start:Color=SYNK_DANGER if low else coral
		var end:Color=SYNK_DANGER.lerp(cream,.35*pulse) if low else amber.lerp(cream,.5)
		for layer in [[11.0,.10],[6.0,.22],[3.0,1.0]]:
			var a:Color=start;var e:Color=end;a.a=alpha*layer[1]*.7;e.a=alpha*layer[1]
			draw_polyline_colors(PackedVector2Array([Vector2(left,y),head]),PackedColorArray([a,e]),maxf(1.0,layer[0]*unit),true)
		var glow=.8+.2*sin(time*3.0)
		draw_circle(head,9*unit,Color(SYNK_DANGER if low else amber,.22*glow*alpha))
		draw_circle(head,3.6*unit,Color(1,.97,.92,alpha))
	# LIFE and the percentage, above the line.
	var font:Font=game.GAME_FONT
	var size_px=maxi(10,roundi(13*unit))
	spaced(font,Vector2(left,y-13*unit),"LIFE",size_px,4*unit,Color(cream,.85*alpha))
	draw_string(font,Vector2(right-60*unit,y-13*unit),"%d%%" % roundi(life*100),HORIZONTAL_ALIGNMENT_RIGHT,60*unit,size_px,Color(SYNK_DANGER if low else amber,alpha))

# Text with extra space between its letters, drawn from its left end.
func spaced(font:Font,at:Vector2,text:String,px:int,gap:float,tint:Color) -> float:
	var x=at.x
	for i in text.length():
		draw_string(font,Vector2(x,at.y),text[i],HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)
		x+=font.get_string_size(text[i],HORIZONTAL_ALIGNMENT_LEFT,-1,px).x+gap
	return x-at.x-gap

# SYNK mode's score: a small spaced label, a clean number with a soft amber glow, and a
# thin amber rule under it that fades out to the left, and the best score in the top right.
const SYNK_SCORE_AMBER=Color("ff9a3c")
func draw_synk_score(presentation:Node,active:bool,origin:Vector2,unit:float,alpha:float) -> void:
	var font:Font=game.GAME_FONT
	var left=origin.x+85*unit
	var right=left+289*unit
	var baseline=origin.y+112*unit
	spaced(font,Vector2(left+7*unit,baseline-2*unit),"SCORE",maxi(10,roundi(13*unit)),5*unit,Color(toned(SYNK_SCORE_AMBER),.9*alpha))
	var value:String=game.format_score(maxi(0,roundi(game.displayed_score)))
	var px=maxi(14,roundi(40*unit))
	var width=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var at=Vector2(right-width,baseline)
	draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,maxi(2,roundi(9*unit)),Color(toned(SYNK_SCORE_AMBER),.14*alpha))
	draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,maxi(1,roundi(4*unit)),Color(toned(SYNK_SCORE_AMBER),.22*alpha))
	draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(1,.98,.94,alpha))
	var rule_y=baseline+10*unit
	draw_polyline_colors(PackedVector2Array([Vector2(left,rule_y),Vector2(right,rule_y)]),PackedColorArray([Color(toned(SYNK_SCORE_AMBER),0),Color(toned(SYNK_SCORE_AMBER),.95*alpha)]),maxf(1.0,1.6*unit),true)
	draw_circle(Vector2(right,rule_y),maxf(1.5,2.4*unit),Color(1,.95,.85,alpha))
	if not active:return
	# Best score, top right.
	var edge=size.x-origin.x-120*unit
	var best:String=game.format_score(presentation.best_score)
	var best_px=maxi(12,roundi(20*unit))
	var best_width=font.get_string_size(best,HORIZONTAL_ALIGNMENT_LEFT,-1,best_px).x
	draw_string(font,Vector2(edge-best_width,47*unit),best,HORIZONTAL_ALIGNMENT_LEFT,-1,best_px,Color(1,.98,.94,alpha))
	var label_px=maxi(10,roundi(13*unit))
	var label_width=font.get_string_size("BEST",HORIZONTAL_ALIGNMENT_LEFT,-1,label_px).x+3*5*unit
	spaced(font,Vector2(edge-best_width-label_width-14*unit,46*unit),"BEST",label_px,5*unit,Color(toned(SYNK_SCORE_AMBER),.9*alpha))

func words(value:String,at:Vector2,font_size:int,tint:Color) -> void:
	draw_string(ThemeDB.fallback_font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,tint)
func draw_source_extras(presentation:Node,origin:Vector2,unit:float,color:Color) -> void:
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
		draw_rave_bonus(bonus,int(presentation.state),origin,unit,color)
	if presentation.event_age<1.0:
		var key="text_bomb" if presentation.event_kind==2 else ("text_item_lv_up" if presentation.event_kind in [3,4] else "")
		if artwork.has(key):
			var texture:Texture2D=artwork[key];var dimensions=texture.get_size()*unit*.65
			draw_texture_rect(texture,Rect2(Vector2(size.x*.5,120*unit)-dimensions*.5,dimensions),false,Color(1,1,1,color.a*(1-presentation.event_age)))

func draw_rave_bonus(value:int,phase:int,origin:Vector2,unit:float,color:Color) -> void:
	# level10 ravebonus + UINumber Fixed_LeftAlign, including its next-slot offset.
	draw_texture_rect(artwork.ui_rave_T,Rect2(origin+Vector2(238,59)*unit,Vector2(134,30)*unit),false,color)
	var multiplier=clampi(phase-1,1,4)
	if SOURCE.RAVE_MULTIPLIERS.has(multiplier):
		draw_texture_rect(SOURCE.RAVE_MULTIPLIERS[multiplier],Rect2(origin+Vector2(372,64)*unit,Vector2(32,22)*unit),false,color)
	var digits_value=str(maxi(0,value))
	var count=digits_value.length()
	var offset:float=SOURCE.RAVE_DIGIT_CENTERS[count] if count<SOURCE.RAVE_DIGIT_CENTERS.size() else 0.0
	var leading=0.0
	for i in count:
		var index=count-1-i
		var authored:float=SOURCE.RAVE_DIGIT_CENTERS[index] if index<SOURCE.RAVE_DIGIT_CENTERS.size() else 14.0-18*(index-6)
		var center=Vector2(253+.8*(9+authored-offset),100)
		if i==0:leading=center.x
		draw_texture_rect(artwork["ui_rave_T_"+digits_value[i]],Rect2(origin+(center-Vector2(13,16)*.8)*unit,Vector2(26,32)*.8*unit),false,color)
	var plus_center=Vector2(leading-23*.8,100)
	draw_texture_rect(artwork.ui_rave_T_plus,Rect2(origin+(plus_center-Vector2(13,16)*.8)*unit,Vector2(26,32)*.8*unit),false,color)
	for group in [1,2]:
		if count<=group*3:continue
		var center=Vector2(253+.8*((94 if group==1 else 33)-offset),107.2)
		draw_texture_rect(artwork.ui_rave_T_com,Rect2(origin+(center-Vector2(6,11)*.8)*unit,Vector2(12,22)*.8*unit),false,color)
