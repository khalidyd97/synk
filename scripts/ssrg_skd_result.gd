extends Control
# SKD's result screen (ResultScene) for imported SSRG songs only. SYNK's own charts on SSRG rules ("forced"
# runs) never reach it: main.begin_finish sets results["ssrg"] only for an imported run, and only then does
# ssrg_screens.show_results open this screen (game.ssrg_imported_run() itself is already false here, since
# set_mode("results") ends the run, so result_info.ssrg is the gate).
#
# Layout: ResultScene.unity on its 1136x640 canvas (y down from the top here), scaled to the safe width and full
# height and spread across the whole screen (no paddingBG bars; see layout()). Every sprite is SKD's own
# (Texture2D, copied unchanged to assets/ssrg/imported/result/); the sequence is ResultScene.STATE with the
# ResultView timings (noteCountAnimTime 3, scoreAnimWaitTime 1, totalAnimTime 3) and the curves of
# result_star_0/1/2.anim, result_stage.anim and light.anim. Kept on purpose (user's choice): SYNK's rank
# letter, accuracy and max combo in the score panel's free space. Skipped: the CardScore flip (no cards).
const ART="res://assets/ssrg/imported/result/"
const FONTS="res://assets/fonts/skd/"
const SkdAudio=preload("res://scripts/ssrg_skd_audio.gd")
const Digits=preload("res://scripts/ssrg_skd_digits.gd")
const Sparkles=preload("res://scripts/ssrg_skd_sparkles.gd")
const CANVAS=Vector2(1136,640)
const PINK=Color(1,0.14509805,0.64705884)
const PLUM=Color(0.4433962,0.07529369,0.41303724)

# --- SKD rules ------------------------------------------------------------------------------------------------
# Results.StarCount (IngameScene.WriteResultData 0x1435F74): ratio = MissCount(0x18)/NoteCount(0x34) in float,
# times 100.0 (0x251B13C) at 0x1436E28-0x1436E48 (0 when there is no miss, cbz at 0x1436E2C); then 3 if
# ThreeStarMaxMiss >= ratio, 2 if TwoStarMaxMiss >= ratio, 1 if OneStarMaxMiss >= ratio (fcmp/b.ge at
# 0x1436E64-0x1436E90), stored at [x28,#0x78] (0x1436EA8); above them all StarCount stays 0. Every msd.json
# row has three=0, two=5, one=100. NoteCount (0x34) is IngameView+0x120, every judged note; the counts come
# from IngameView+0x320 [Miss, Good, Perfect, SPerfect] (0x14362C0-0x1436328).
const THREE_STAR_MAX_MISS=0.0
const TWO_STAR_MAX_MISS=5.0
const ONE_STAR_MAX_MISS=100.0
static func f32(value:float) -> float:
	var single=PackedFloat32Array([value]);return single[0]
## SKD's miss percentage, with the float (single precision) arithmetic of WriteResultData.
static func miss_percent(counts:Dictionary) -> float:
	var miss=int(counts.get("MISS",0))
	if miss==0:return 0.0
	var notes=int(counts.get("PERFECT",0))+int(counts.get("GREAT",0))+int(counts.get("GOOD",0))+miss
	return f32(f32(float(miss)/float(notes))*f32(100.0))
static func star_count(counts:Dictionary) -> int:
	var ratio=miss_percent(counts)
	if THREE_STAR_MAX_MISS>=ratio:return 3
	if TWO_STAR_MAX_MISS>=ratio:return 2
	if ONE_STAR_MAX_MISS>=ratio:return 1
	return 0
# Results.IsAllSuperPerfect (0x1437150-0x1437164): NoteCount - NoneCount == SPerfectCount, i.e. every judged
# note (long-note nodes included) was SUPER PERFECT. SYNK's count keys: PERFECT = SKD SUPER PERFECT,
# GREAT = PERFECT, GOOD = GOOD, MISS = MISS.
static func all_super_perfect(counts:Dictionary) -> bool:
	return int(counts.get("GREAT",0))+int(counts.get("GOOD",0))+int(counts.get("MISS",0))==0
# SpritesComponent star_0..3 (Easy bronze, Normal silver, Hard gold, rainbow). InitMusic (0xFCD9D4-0xFCDA04)
# forces difficulty 3 on an all-SUPER-PERFECT run, so every star is rainbow. 4/7/13 keys = Easy/Normal/Hard,
# as the song list maps them.
static func star_sprite(lane_count:int,prism:bool) -> String:
	if prism:return "star_3"
	return {4:"star_0",7:"star_1"}.get(lane_count,"star_2")

# --- Clips (Unity Hermite keys: [time, value, inSlope, outSlope]) ------------------------------------------
# result_star_{n-1}.anim: per star (Stars/0 is the rightmost) its scale and alpha keys, the clip length and
# the OnAnimationEvent times (ResultScene.OnStarSound 0xFD40CC: cardreceive per star; rainbow_star once).
const STAR_CLIPS={
	1:{"length":1.6666666,"events":[0.48333332],
		"scale":[[[0.1333333,20.0,0.0,0.0],[0.4666667,0.8,-13.474432,-13.474432],[0.5333334,1.0,0.0,0.0],[1.6666666,1.0,0.0,0.0]]],
		"alpha":[[[0.1333333,0.0,3.0,3.0],[0.4666667,1.0,3.0,0.0],[1.6666666,1.0,0.0,0.0]]]},
	2:{"length":2.1666667,"events":[0.48333332,0.75],
		"scale":[[[0.1333333,20.0,0.0,0.0],[0.4666667,0.8,-13.474432,-13.474432],[0.5333334,1.0,0.0,0.0],[2.0833333,1.0,0.0,0.0]],
			[[0.4,20.0,0.0,0.0],[0.7333333,0.8,-13.408874,-13.408874],[0.8,1.0,0.0,0.0],[2.0833333,1.0,0.0,0.0]]],
		"alpha":[[[0.1333333,0.0,3.0,3.0],[0.4666667,1.0,3.0,0.0],[2.0833333,1.0,0.0,0.0],[2.1666667,1.0,0.0,0.0]],
			[[0.4,0.0,3.0,3.0],[0.7333333,1.0,3.0,0.0],[2.0833333,1.0,0.0,0.0]]]},
	3:{"length":2.05,"events":[0.35,0.6166667,0.8833333],
		"scale":[[[0.0,20.0,0.0,0.0],[0.3333333,0.8,-13.474432,-13.474432],[0.4,1.0,0.0,0.0],[2.05,1.0,0.0,0.0]],
			[[0.2666667,20.0,0.0,0.0],[0.6,0.8,-13.408874,-13.408874],[0.6666667,1.0,0.0,0.0],[2.05,1.0,0.0,0.0]],
			[[0.5333334,20.0,0.0,0.0],[0.8666667,0.8,-13.476779,-13.476779],[0.9333333,1.0,1.5,1.5],[2.05,1.0,0.0,0.0]]],
		"alpha":[[[0.0,0.0,3.0,3.0],[0.3333333,1.0,3.0,0.0],[2.05,1.0,0.0,0.0]],
			[[0.2666667,0.0,3.0,3.0],[0.6,1.0,3.0,0.0],[2.05,1.0,0.0,0.0]],
			[[0.5333334,0.0,3.0,3.0],[0.8666667,1.0,3.0,0.0],[2.05,1.0,0.0,0.0]]]},
}
# result_stage.anim (Stage scale, Image alpha), 0.917 s.
const STAGE_SCALE=[[0.0833333,4.0,-9.150001,-1.2969735],[0.3666667,0.95,-3.6856177,-0.27920422],[0.4333333,1.0,1.5160818,0.0],[0.9166667,1.0,0.0,0.0]]
const STAGE_ALPHA=[[0.1668333,0.0,5.00417,5.00417],[0.3666667,1.0,5.00417,0.0],[0.9166667,1.0,0.0,0.0]]
const STAGE_LENGTH=0.9166667
# light.anim (looping 1 s): the two light_0 sparkles on SUPER PERFECT.
const LIGHT_ALPHA=[[0.0,1.0,-2.0,-2.0],[0.5,0.0,0.0,0.0],[1.0,1.0,2.0,2.0]]
const NOTE_COUNT_TIME=3.0
const SCORE_WAIT_TIME=1.0
const TOTAL_TIME=3.0
# The kept SYNK values (rank, accuracy, max combo) appear with the total, over this long (not an SKD value).
const KEEP_FADE=0.25

static func curve(keys:Array,t:float) -> float:
	if t<=float(keys[0][0]):return float(keys[0][1])
	for index in range(1,keys.size()):
		var b:Array=keys[index]
		if t<=float(b[0]):
			var a:Array=keys[index-1]
			var span=float(b[0])-float(a[0])
			if span<=0.0:return float(b[1])
			var s=(t-float(a[0]))/span;var s2=s*s;var s3=s2*s
			return (2*s3-3*s2+1)*float(a[1])+(s3-2*s2+s)*span*float(a[3])+(-2*s3+3*s2)*float(b[1])+(s3-s2)*span*float(b[2])
	return float(keys[-1][1])

# --- State ------------------------------------------------------------------------------------------------------
var game:Control
var screens:Control
var info:Dictionary={}
var counts:Array=[0,0,0,0]
var total:=0
var stars:=0
var prism:=false
var star_name:="star_2"
var t:=0.0
var skipped:=false
var complete:=false
var fired:Dictionary={}
var events:Array=[]
var t_note:=0.0
var t_score:=0.0
var t_stage:=0.0
var t_done:=0.0
var built_for:=Rect2()
var u:=1.0
var origin:=Vector2.ZERO
var texture_cache:Dictionary={}
var font_cache:Dictionary={}
var light_time:=0.0
var title_time:=0.0
var quit_blocked:=false

# Nodes (rebuilt whenever the safe area or scale changes).
var black:ColorRect
var backdrop:TextureRect
var bars:Array=[]
var canvas:Control
var built_size:=Vector2.ZERO
# Where the left and right column groups start (screen x); the middle group starts at origin.x.
var left_x:=0.0
var right_x:=0.0
var star_nodes:Array=[]
var star_layer:Control
var prism_fx:Control
var note_numbers:Array=[]
var lights:Array=[]
var total_label:Label
var stage:Control
var keep_nodes:Array=[]
var title_strip:Control
var title_travel:=0.0
var buttons:Dictionary={}
var overlays:Array=[]
var skip_button:Button
var context_label:Label

func _ready() -> void:
	name="SkdResult";set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);mouse_filter=Control.MOUSE_FILTER_STOP
	visible=false

func tex(name:String) -> Texture2D:
	if not texture_cache.has(name):texture_cache[name]=load(ART+name+".png")
	return texture_cache[name]
func font(name:String) -> Font:
	var unified=SsrgGameArt.font(name)
	if unified!=null:return unified
	if not font_cache.has(name):font_cache[name]=load(FONTS+name)
	return font_cache[name]

## Opens the screen for one result: everything starts in ShowFirstState and the sequence runs from t = 0.
func open(result:Dictionary) -> void:
	info=result
	var source:Dictionary=result.get("counts",{})
	counts=[int(source.get("PERFECT",0)),int(source.get("GREAT",0)),int(source.get("GOOD",0)),int(source.get("MISS",0))]
	total=int(result.get("score",0))
	stars=star_count(source);prism=all_super_perfect(source)
	star_name=star_sprite(int(result.get("ssrg_lane_count",13)),prism)
	t=0.0;skipped=false;complete=false;fired={};light_time=0.0;title_time=0.0
	var clip:Dictionary=STAR_CLIPS.get(stars,{})
	t_note=float(clip.get("length",0.0))
	t_score=t_note+(NOTE_COUNT_TIME if counts.max()>0 else 0.0)+SCORE_WAIT_TIME
	t_stage=t_score+TOTAL_TIME
	t_done=t_stage+STAGE_LENGTH
	# SetStateStarAnim: resultcheer as the stars start, a star sound per OnAnimationEvent (rainbow_star once,
	# at the first, on an all-SUPER-PERFECT run). NoteCountAnim: resultscore2s. ScoreAnim: resultcheer, then
	# resultscore2s. StageAnim: excellent.
	events=[[0.0,"resultcheer"]]
	var clip_events:Array=clip.get("events",[])
	for index in clip_events.size():
		if prism:
			if index==0:events.append([float(clip_events[index]),"rainbow_star"])
		else:events.append([float(clip_events[index]),"cardreceive"])
	events.append([t_note,"resultscore2s"])
	events.append([t_score,"resultcheer"]);events.append([t_score,"resultscore2s"])
	events.append([t_stage,"excellent"])
	visible=true;built_for=Rect2()
	layout()
	# Android Back belongs to this screen while it is up (Music Select once unlocked).
	if not quit_blocked and is_inside_tree():get_tree().set_quit_on_go_back(false);quit_blocked=true
	play_events()
	apply()

func close() -> void:
	visible=false;info={}
	# A retry is already an imported run again, which keeps Back for its pause (main.start_game).
	if quit_blocked and is_inside_tree() and not (game and game.ssrg_imported_run()):get_tree().set_quit_on_go_back(true)
	quit_blocked=false

func sequence_running() -> bool:return visible and not complete

## Tap anywhere (BtnSkip, OnSkip 0xFD47E0): every step completes at once and SoundFx.StopAll silences the
## effects; the result BGM keeps playing.
func skip() -> void:
	if not visible or complete:return
	skipped=true;t=t_done
	for event in events:fired[event_key(event)]=true
	var audio=SkdAudio.find(self)
	if audio:audio.stop_sfx()
	finish()
	apply()

func finish() -> void:
	complete=true
	# Complete (0xFD2540): HideSkipBtn, HideTouchLock, the three buttons interactable.
	apply()

## Back key: OnSelectMusic once the touch lock is off; ignored while the sequence runs.
func back() -> bool:
	if not visible:return false
	if complete:screens.leave_results()
	return true

func event_key(event:Array) -> String:return "%s@%.4f" % [event[1],float(event[0])]
func play_events() -> void:
	for event in events:
		var key=event_key(event)
		if fired.has(key) or t<float(event[0]):continue
		fired[key]=true;SkdAudio.play(self,str(event[1]))

func advance(delta:float) -> void:
	if not visible:return
	light_time+=delta;title_time+=delta
	if not complete:
		t+=delta
		play_events()
		if t>=t_done:finish()
	apply()

func _process(delta:float) -> void:
	if not visible:return
	if game.mode!="results":close();return
	layout()
	advance(delta)
	for index in overlays.size():
		var pair:Array=overlays[index]
		var button:Button=pair[0]
		(pair[1] as ColorRect).visible=button.get_draw_mode()==BaseButton.DRAW_PRESSED

func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and visible and game and game.mode=="results":back()

# --- Layout -----------------------------------------------------------------------------------------------------
func layout() -> void:
	var safe:Rect2=game.safe_rect_for(self) if game else Rect2(Vector2.ZERO,size)
	if safe.size.x<=0 or safe.size.y<=0:safe=Rect2(Vector2.ZERO,size)
	if safe==built_for and canvas!=null and size==built_size:return
	built_for=safe;built_size=size
	# Full screen (SYNK's choice, not SKD's paddingBG box): the scale fits the canvas into the safe width and the
	# full height; the left and right columns keep to the safe area, the middle stays centred, and the
	# backgrounds and the bottom bar run to the screen edges.
	u=minf(safe.size.x/CANVAS.x,size.y/CANVAS.y)
	origin=Vector2(maxf(0.0,(size.x-CANVAS.x*u)*.5),(size.y-CANVAS.y*u)*.5)
	left_x=clampf(safe.position.x,0.0,origin.x)
	right_x=clampf(safe.end.x-CANVAS.x*u,origin.x,maxf(origin.x,size.x-CANVAS.x*u))
	for child in get_children():remove_child(child);child.queue_free()
	star_nodes=[];note_numbers=[];lights=[];keep_nodes=[];buttons={};overlays=[];bars=[]
	build()
	apply()

func at(x:float,y:float,w:float,h:float) -> Rect2:return Rect2(Vector2(x,y)*u,Vector2(w,h)*u)
func put(node:Control,parent:Control,rect:Rect2) -> Control:
	parent.add_child(node);node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	node.position=rect.position;node.size=rect.size
	if not node is BaseButton:node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return node
func sprite(parent:Control,name:String,rect:Rect2,tint:Color=Color.WHITE) -> TextureRect:
	var node=TextureRect.new();node.texture=tex(name);node.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode=TextureRect.STRETCH_SCALE;node.modulate=tint
	put(node,parent,rect);node.pivot_offset=rect.size*.5
	return node
# A sliced Image: its borders keep their canvas size, scaled with the canvas like Unity's.
func nine(parent:Control,name:String,rect:Rect2,margin:int,tint:Color=Color.WHITE) -> NinePatchRect:
	var node=NinePatchRect.new();node.texture=tex(name);node.modulate=tint
	node.patch_margin_left=margin;node.patch_margin_right=margin;node.patch_margin_top=margin;node.patch_margin_bottom=margin
	put(node,parent,Rect2(rect.position,rect.size/u));node.scale=Vector2(u,u)
	return node
func block(parent:Control,rect:Rect2,color:Color) -> ColorRect:
	var node=ColorRect.new();node.color=color;put(node,parent,rect);return node
func text(parent:Control,value:String,rect:Rect2,font_name:String,px:float,color:Color,align:int=HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var node=Label.new();node.text=value
	node.add_theme_font_override("font",font(font_name));node.add_theme_font_size_override("font_size",maxi(6,roundi(px*u)))
	node.add_theme_color_override("font_color",color)
	node.horizontal_alignment=align;node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	node.autowrap_mode=TextServer.AUTOWRAP_OFF;node.clip_text=false
	put(node,parent,rect);return node

func build() -> void:
	var display=Rect2(Vector2.ZERO,size)
	# The camera's black, SKD's dark bg_vn behind everything (Bg, stretched), full screen (SYNK: no paddingBG bars).
	black=block(self,Rect2(display.position-Vector2(800,400),display.size+Vector2(1600,800)),Color.BLACK)
	backdrop=TextureRect.new();backdrop.texture=tex("bg_vn");backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED;put(backdrop,self,display)
	# The canvas spans the screen's width; each column group is its own 1136-wide layer inside it.
	var root=Control.new();root.name="SkdResultCanvas";put(root,self,Rect2(Vector2(0,origin.y),Vector2(display.size.x,CANVAS.y*u)))
	var groups=[]
	for x in [left_x,origin.x,right_x]:
		var group=Control.new();put(group,root,Rect2(Vector2(x,0),CANVAS*u));groups.append(group)
	canvas=groups[0];build_album()
	canvas=groups[1];build_notes()
	canvas=groups[2];build_score()
	canvas=root;build_bottom()
	# BtnSkip: a transparent button over everything while the sequence runs (TouchLock under it).
	skip_button=Button.new();skip_button.name="Skip";skip_button.flat=true;skip_button.focus_mode=Control.FOCUS_NONE
	for state in ["normal","hover","pressed","focus","disabled"]:skip_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	put(skip_button,self,Rect2(display.position-Vector2(800,400),display.size+Vector2(1600,800)))
	skip_button.pressed.connect(skip)

# ResultMusic (167, 285) with AlbumItem 214x312 at (0,-5): Box, Fill, Line, the cover (256 x 0.73), the
# reflection overlay, the black FlowTitle; no artist (AlbumName is inactive); album_reflection below and the
# StarAni overlay at (40,-136). The item's own stars are hidden by ResultMusicView.Refresh.
func build_album() -> void:
	block(canvas,at(60,134,214,312),Color(0,0,0,.5019608))
	block(canvas,at(60,134,214,262),Color.WHITE)
	nine(canvas,"line_1",at(57.5,131.5,219,317),10,Color(1,1,1,.627451))
	var side=256.0*.73
	var cover=TextureRect.new();cover.name="Cover";cover.texture=info.get("cover",null)
	cover.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;cover.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED;cover.clip_contents=true
	put(cover,canvas,at(167-side*.5,238-side*.5,side,side))
	sprite(canvas,"reflection_0",at(60,134,216,172))
	build_title(str(info.get("title","")))
	sprite(canvas,"album_reflection",at(58.5,456,217,36))
	# The AUTO PLAY / PRACTICE note (SYNK's; small, above the card where SKD puts image_rehearsalMode).
	var note=""
	if info.get("auto_play",false):note="AUTO PLAY  ·  SCORE NOT SAVED"
	elif info.get("practice",false):note="PRACTICE  ·  SCORE NOT SAVED"
	context_label=text(canvas,note,at(20,96,294,26),"NotoSansCJKsc-DemiLight.otf",15,SsrgGameArt.tint("result_context",Color(1,.7529412,.9372549,.85)))
	context_label.name="Context";context_label.visible=not note.is_empty()
	# StarAni: star_empty 116x38 and Stars/0..2 at +39 / 0 / -39, filled right to left.
	star_layer=Control.new();star_layer.name="StarAni";put(star_layer,canvas,at(149,402,116,38))
	sprite(star_layer,"star_empty",at(0,0,116,38))
	# +AllPerfectLight (difficulty 3 only): IconEf_light particles over the strip.
	prism_fx=Sparkles.new()
	prism_fx.setup(tex("IconEf_light"),Vector2(116,38)*u,7.0,Vector2(2,3),Vector2(24,80)*u,0.0,true,[[0.0,0.0],[0.15,1.0],[0.6,0.8],[1.0,0.0]],7)
	put(prism_fx,star_layer,Rect2(Vector2(-3,5)*u,Vector2(116,38)*u))
	prism_fx.name="AllPerfectLight"
	for index in 3:
		var star=sprite(star_layer,star_name,at(58+39-39*index-19,0,38,38))
		star.name="Star%d" % index;star_nodes.append(star)

func build_title(value:String) -> void:
	var clip=Control.new();clip.name="MusicName";clip.clip_contents=true;put(clip,canvas,at(75,345,184,38))
	var font_px=maxi(6,roundi(20*u));var face=font("NotoSansCJKsc-DemiLight.otf")
	var width=face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_px).x
	title_strip=Control.new();put(title_strip,clip,Rect2(Vector2.ZERO,clip.size))
	var fits=width<=clip.size.x
	title_travel=0.0 if fits else width+20*u
	for index in (1 if fits else 2):
		var label=Label.new();label.text=value;label.add_theme_font_override("font",face);label.add_theme_font_size_override("font_size",font_px)
		label.add_theme_color_override("font_color",Color.BLACK);label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		if fits:put(label,title_strip,Rect2(Vector2.ZERO,clip.size));label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		else:put(label,title_strip,Rect2(Vector2(index*title_travel,0),Vector2(width+2,clip.size.y)))

# Contents (330..806 x 56..568): the dark purple box and the Note page: HIT SCORE, the lines, four rows of
# text sprites and sprite digits, and the two pulsing lights on SUPER PERFECT.
func build_notes() -> void:
	block(canvas,at(330,56,476,512),SsrgGameArt.tint("result_panel",Color(0.103773594,0.008810968,0.095941626,0.69803923)))
	sprite(canvas,"note_title",at(343,81,134,88))
	for line in [[82.9,0.4],[199.4,0.8],[315.7,0.8],[430.8,0.8],[546.0,0.4]]:
		var shade=float(line[1])
		block(canvas,at(495,float(line[0])-1,286,2),Color(shade,shade,shade,.29803923))
	var rows=[["text_superpf",495,94,202,40],["text_pf",503,220.5,104,21],["text_gd",503,338.5,72,21],["text_ms",503,456,57,21]]
	var centres=[140.0,260.5,378.5,496.0]
	var digit_tints=[Color.WHITE,Color.WHITE,Color(.78431374,.78431374,.78431374),Color(.6415094,.6415094,.6415094)]
	var comma_tints=[Color.WHITE,Color.WHITE,Color(.78431374,.78431374,.78431374),Color(1,1,1,.5019608)]
	for index in 4:
		var row:Array=rows[index]
		sprite(canvas,row[0],at(row[1],row[2],row[3],row[4]))
		var number=Digits.new();number.name="Count%d" % index
		var names:Array=[]
		for digit in 10:names.append(tex(("s_number_%d" % digit) if index==0 else ("number_0" if digit==0 else "number_%d_0" % digit)))
		number.setup(names,tex("s_number_comma" if index==0 else "number_comma"),digit_tints[index],comma_tints[index],u)
		# NumberBox: right-aligned at x 780, its digits centred 18 below the row centre.
		put(number,canvas,at(494,float(centres[index])+18-30,286,60))
		note_numbers.append(number)
	# Light/0 and Light/1 (scales 0.6 and 0.4 of the 114 px light_0).
	for light in [[497.6,103.8,68.4],[548.9,128.3,45.6]]:
		var size_px=float(light[2])
		lights.append(sprite(canvas,"light_0",at(float(light[0])-size_px*.5,float(light[1])-size_px*.5,size_px,size_px)))

# Score (806..1136): No Mission, the two lines, Total Score with its count-up, then the kept SYNK rank,
# accuracy and max combo, and the CLEARED stage stamp (BottomArea, centre y 450).
func build_score() -> void:
	# InitScore (0xFCE418-0xFCE47C): GetGoalsValue -1 (no unlock or challenge mission) -> header "" and
	# LocaleControl 100703004 ("No Mission").
	text(canvas,"No Mission",at(817,107.5,300,65),"NotoSansCJKsc-DemiLight.otf",44,Color.WHITE).name="Mission"
	for y in [200.0,334.0]:block(canvas,at(824,y-1,292,2),Color(.8,.8,.8,.29803923))
	var header=text(canvas,"Total Score",at(820,212.5,300,37),"NotoSansCJKsc-DemiLight.otf",25,SsrgGameArt.color("accent",PINK))
	var spaced=FontVariation.new();spaced.base_font=font("NotoSansCJKsc-DemiLight.otf");spaced.spacing_glyph=roundi(-1*u)
	header.add_theme_font_override("font",spaced);header.name="TotalHeader"
	total_label=text(canvas,"0",at(820,266.5,300,46),"IF_Std_Lt.ttf",43,Color.WHITE);total_label.name="Total"
	# Kept (user's choice): rank, accuracy and max combo, in SKD's header pink and record font.
	var columns=[["Rank",str(info.get("rank",""))],["Accuracy","%.1f%%" % clampf(float(info.get("accuracy",0.0)),0.0,100.0)],["Max Combo",str(int(info.get("max_combo",0)))]]
	for index in 3:
		var x=824.0+index*97.33
		var head=text(canvas,columns[index][0],at(x,342,97.33,24),"NotoSansCJKsc-DemiLight.otf",17,SsrgGameArt.color("accent",PINK))
		var value=text(canvas,columns[index][1],at(x,364,97.33,36),"IF_Std_Lt.ttf",28,Color.WHITE)
		head.name="Keep%sHeader" % ["Rank","Accuracy","Combo"][index];value.name="Keep%s" % ["Rank","Accuracy","Combo"][index]
		keep_nodes.append(head);keep_nodes.append(value)
	stage=Control.new();stage.name="Stage";put(stage,canvas,at(812,376,318,148));stage.pivot_offset=stage.size*.5
	sprite(stage,"stage_cleared",at(39,40.5,240,67)).name="Cleared"

# The bottom bar: four flush 72 px segments.
func build_bottom() -> void:
	# Stretched to the screen edges: Retry from the left edge, Lobby up to Music Select, Music Select to the
	# right edge; each label keeps its place in the middle of its segment.
	var top=568.0*u;var height=72.0*u
	var slot_x=origin.x+330.0*u;var lobby_x=origin.x+476.0*u;var music_x=right_x+806.0*u
	var retry=segment("Retry",Rect2(0,top,slot_x,height),SsrgGameArt.color("result_retry",Color(0.13725491,0.13333334,0.20392157)),0.29803923,func():press(screens.retry))
	var pad=(slot_x-330.0*u)*.5
	text(retry,"Retry",Rect2(Vector2(pad,0)+Vector2(40,0)*u,Vector2(139,72)*u),"ChakraPetch-Bold.ttf",36,Color.WHITE,HORIZONTAL_ALIGNMENT_RIGHT)
	sprite(retry,"headphone",Rect2(Vector2(pad,0)+Vector2(182,6)*u,Vector2(60,60)*u))
	# BtnNote: the page toggle; SYNK has no member cards, so it only shows its icon.
	var slot=block(canvas,Rect2(slot_x,top,146.0*u,height),SsrgGameArt.color("result_slot",Color(0.09803922,0.08627451,0.16078432)));slot.name="NoteSlot"
	sprite(slot,"icon_note",at(48,11,50,50))
	var lobby=segment("Lobby",Rect2(lobby_x,top,music_x-lobby_x,height),SsrgGameArt.color("result_lobby",Color(0.03137255,0.03529412,0.08235294)),0.29803923,func():press(screens.leave_to_lobby))
	text(lobby,"Lobby",Rect2(Vector2(10.0*u,0),lobby.size-Vector2(20.0*u,0)),"ChakraPetch-Bold.ttf",36,Color.WHITE)
	var music=segment("MusicSelect",Rect2(music_x,top,size.x-music_x,height),Color.WHITE,0.5019608,func():press(screens.leave_results))
	var full=Rect2(Vector2.ZERO,music.size)
	var plate=nine(music,"btn_bg06",full,1)
	music.move_child(plate,0)
	var sparkle_clip=Control.new();sparkle_clip.clip_contents=true;put(sparkle_clip,music,full);music.move_child(sparkle_clip,1)
	var big=Sparkles.new()
	big.setup(tex("btn_circle"),music.size,10.0,Vector2(2,5),Vector2(20,40)*u,0.11*u,false,[[0.0,0.0],[0.0382,0.6627451],[0.4235,0.2431373],[1.0,0.0]],31)
	put(big,sparkle_clip,full)
	var fine=Sparkles.new()
	fine.setup(tex("btn_circle"),music.size,200.0,Vector2(1,3),Vector2(2,6)*u,0.2*u,false,[[0.0,0.0],[0.0382,0.6627451],[0.4235,0.2431373],[1.0,0.0]],57)
	put(fine,sparkle_clip,full)
	var caption=text(music,"Music Select",Rect2(Vector2(10.0*u,0),music.size-Vector2(20.0*u,0)),"ChakraPetch-Bold.ttf",36,SsrgGameArt.color("start_text",PLUM))
	caption.add_theme_color_override("font_outline_color",Color(1,1,1,.1882353));caption.add_theme_constant_override("outline_size",maxi(1,roundi(2*u)))

# A flush bottom segment: its colour (or sprite), the pressed tint (ColorTint, white at the given alpha) and the
# SELECT sound on press.
func segment(key:String,rect:Rect2,color:Color,pressed_alpha:float,action:Callable) -> Button:
	var button=Button.new();button.name=key;button.focus_mode=Control.FOCUS_NONE;button.clip_contents=true
	for state in ["normal","hover","pressed","focus","disabled"]:
		var style=StyleBoxFlat.new();style.bg_color=color if key!="MusicSelect" else Color(0,0,0,0)
		button.add_theme_stylebox_override(state,style)
	put(button,canvas,rect);button.pressed.connect(action)
	var tint=ColorRect.new();tint.color=Color(1,1,1,pressed_alpha);tint.visible=false;put(tint,button,Rect2(Vector2.ZERO,rect.size))
	tint.z_index=1
	overlays.append([button,tint]);buttons[key]=button
	return button

func press(action:Callable) -> void:
	if not complete:return
	action.call()

# --- Per-frame state --------------------------------------------------------------------------------------------
func apply() -> void:
	if canvas==null:return
	# Stars: off until StarAnim, then the clip; Stars beyond the count stay inactive.
	var clip:Dictionary=STAR_CLIPS.get(stars,{})
	star_layer.visible=stars>0
	var local=minf(t,float(clip.get("length",0.0)))
	for index in 3:
		var star:TextureRect=star_nodes[index]
		if index>=stars:star.visible=false;continue
		var scale_value=curve(clip["scale"][index],local);var alpha=curve(clip["alpha"][index],local)
		star.visible=alpha>0.0;star.scale=Vector2.ONE*scale_value;star.modulate.a=clampf(alpha,0.0,1.0)
	prism_fx.visible=prism and stars>0
	# NoteCountAnim: AnimTime = count/max x 3 s, value (int)(clamp01(t/AnimTime) x count).
	var maximum=counts.max()
	for index in 4:
		var count=int(counts[index]);var shown=0
		if count>0 and t>=t_note:
			var anim_time=float(count)/float(maximum)*NOTE_COUNT_TIME
			shown=int(clampf((t-t_note)/anim_time,0.0,1.0)*count)
		note_numbers[index].set_value(shown)
	var pulse=curve(LIGHT_ALPHA,fmod(light_time,1.0))
	for light in lights:light.modulate.a=pulse
	# ScoreAnim: the total shows and counts up linearly over 3 s.
	total_label.visible=t>=t_score
	var progress=clampf((t-t_score)/TOTAL_TIME,0.0,1.0)
	total_label.text=format(int(float(total)*progress))
	var keep_alpha=clampf((t-t_score)/KEEP_FADE,0.0,1.0) if t>=t_score else 0.0
	for node in keep_nodes:node.modulate.a=keep_alpha;node.visible=keep_alpha>0.0
	# StageAnim: CLEARED with result_stage.
	stage.visible=t>=t_stage
	if stage.visible:
		var stage_t=minf(t-t_stage,STAGE_LENGTH)
		stage.scale=Vector2.ONE*curve(STAGE_SCALE,stage_t);stage.modulate.a=clampf(curve(STAGE_ALPHA,stage_t),0.0,1.0)
	for key in buttons:(buttons[key] as Button).disabled=not complete
	skip_button.visible=not complete
	# FlowTitle: waits 3 s, then scrolls at 40 px/s (one full loop, then waits again).
	if title_travel>0.0:
		var speed=40.0*u;var loop=3.0+title_travel/speed
		var phase=fmod(title_time,loop)
		title_strip.position.x=-maxf(0.0,phase-3.0)*speed

static func format(value:int) -> String:return Digits.format(value)
