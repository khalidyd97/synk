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

# --- SYNK's flat result screen ------------------------------------------------------------------------------------
# The default look, with the song list's (the settings' "SYNK look"; off shows SKD's ResultScene above):
# tools/ui_source/result (hand-written SVGs and LAYOUT.md, rendered to assets/ssrg/result by
# tools/render_ui_svgs.gd). The song card, the judgement panel with its share bar, the score panel with rank,
# accuracy, max combo and the stamp, and RETRY / LOBBY / SONG LIST. Its sequence is LAYOUT.md's 1.13 s:
# panels 0-0.18, counts 0.18-0.68, the bar 0.4-0.68, stars 0.68-0.98 one by one, the stamp 0.98-1.13.
const FLAT_ART="res://assets/ssrg/result/"
const FLAT_TEXT=Color("fff1dc")
const FLAT_MUTED=Color(1.0,0.945,0.863,.55)
const FLAT_CORAL=Color("ff6b3d")
const FLAT_CORAL_DOWN=Color("e85a2e")
const FLAT_AMBER=Color("ffc36b")
const FLAT_DARK=Color("0e0c10")
const JUDGEMENT_NAMES=["SUPER PERFECT","PERFECT","GOOD","MISS"]
const JUDGEMENT_COLORS=[Color("ffc36b"),Color("ff6b3d"),Color("8fb8c9"),Color(1.0,0.945,0.863,.35)]
const FLAT_PANELS=0.18
const FLAT_COUNTS=[0.18,0.68]
const FLAT_BAR=[0.4,0.68]
const FLAT_STARS=[0.68,0.98]
const FLAT_STAMP=[0.98,1.13]
var flat_look:=false
var flat_panels:Array=[]
var flat_counts:Array=[]
var flat_stars:Array=[]
var flat_bar:Control
var flat_total:Label
var flat_stamp:Control
static func flat_default(game_node:Node) -> bool:
	return game_node!=null and str(game_node.prefs.get_value("ssrg","list_look","synk"))!="game"
func flat_tex(name:String) -> Texture2D:
	var key="flat/"+name
	if not texture_cache.has(key):texture_cache[key]=load(FLAT_ART+name+".png")
	return texture_cache[key]
func flat_pic(parent:Control,name:String,rect:Rect2,tint:Color=Color.WHITE) -> TextureRect:
	var node=TextureRect.new();node.texture=flat_tex(name);node.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode=TextureRect.STRETCH_SCALE;node.modulate=tint
	put(node,parent,rect);node.pivot_offset=rect.size*.5
	return node
# Inter Tight at a weight, with letter spacing in canvas px.
func inter(weight:int,spacing:float=0.0) -> Font:
	var key="inter|%d|%d" % [weight,roundi(spacing*u)]
	if not font_cache.has(key):
		var face=FontVariation.new();face.base_font=load("res://assets/fonts/InterTight-Variable.ttf")
		face.variation_opentype={TextServerManager.get_primary_interface().name_to_tag("wght"):weight}
		face.spacing_glyph=roundi(spacing*u)
		font_cache[key]=face
	return font_cache[key]
func flat_text(parent:Control,value:String,rect:Rect2,px:float,weight:int,color:Color,align:int=HORIZONTAL_ALIGNMENT_CENTER,spacing:float=0.0) -> Label:
	var node=Label.new();node.text=value
	node.add_theme_font_override("font",inter(weight,spacing));node.add_theme_font_size_override("font_size",maxi(6,roundi(px*u)))
	node.add_theme_color_override("font_color",color)
	node.horizontal_alignment=align;node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	node.autowrap_mode=TextServer.AUTOWRAP_OFF;node.clip_text=true;node.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	put(node,parent,rect);return node
# The largest size up to px (canvas) at which value fits width (canvas): long scores and combos shrink.
func fit_px(value:String,weight:int,px:float,width:float) -> float:
	var size_px=px
	while size_px>10.0 and inter(weight).get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(size_px*u)).x>width*u:size_px-=1.0
	return size_px
func rounded(parent:Control,rect:Rect2,radius:float) -> Panel:
	var holder=Panel.new();put(holder,parent,rect);holder.clip_children=CanvasItem.CLIP_CHILDREN_ONLY
	var style=StyleBoxFlat.new();style.bg_color=Color.WHITE;style.set_corner_radius_all(roundi(radius*u))
	holder.add_theme_stylebox_override("panel",style)
	return holder
func difficulty_name() -> String:
	return {4:"EASY",7:"NORMAL"}.get(int(info.get("ssrg_lane_count",13)),"HARD")
func stamp_kind() -> String:
	if prism:return "all_perfect"
	if int(counts[3])==0:return "full_combo"
	return "cleared"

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
	flat_look=flat_default(game)
	if flat_look:
		# LAYOUT.md's sequence, with SKD's sounds on its beats: the cheer as it opens, the count roll, a star
		# sound per star (rainbow_star once on an all-SUPER-PERFECT run), excellent as the stamp lands.
		t_note=FLAT_COUNTS[0];t_score=FLAT_COUNTS[0];t_stage=FLAT_STAMP[0];t_done=FLAT_STAMP[1]
		events=[[0.0,"resultcheer"],[FLAT_COUNTS[0],"resultscore2s"]]
		for index in stars:
			var at_time=star_time(index)
			if prism:
				if index==0:events.append([at_time,"rainbow_star"])
			else:events.append([at_time,"cardreceive"])
		events.append([t_stage,"excellent"])
		visible=true;built_for=Rect2()
		layout()
		if not quit_blocked and is_inside_tree():get_tree().set_quit_on_go_back(false);quit_blocked=true
		play_events()
		apply()
		return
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
	flat_panels=[];flat_counts=[];flat_stars=[];flat_bar=null;flat_total=null;flat_stamp=null
	if flat_look:build_flat()
	else:build()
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
	if flat_look:apply_flat();return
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

# When star index (0 = the first, from the left) lands: spread over FLAT_STARS.
func star_time(index:int) -> float:
	return FLAT_STARS[0]+(FLAT_STARS[1]-FLAT_STARS[0])*(float(index)/3.0)

func build_flat() -> void:
	var display=Rect2(Vector2.ZERO,size)
	var bleed=Rect2(display.position-Vector2(800,400),display.size+Vector2(1600,800))
	black=block(self,bleed,FLAT_DARK)
	backdrop=TextureRect.new();backdrop.name="Background";backdrop.texture=flat_tex("result_background");backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED;put(backdrop,self,display)
	var root=Control.new();root.name="SynkResultCanvas";put(root,self,Rect2(Vector2(0,origin.y),Vector2(display.size.x,CANVAS.y*u)))
	var groups=[]
	for x in [left_x,origin.x,right_x]:
		var group=Control.new();put(group,root,Rect2(Vector2(x,0),CANVAS*u));groups.append(group)
	canvas=groups[0];build_flat_song()
	canvas=groups[1];build_flat_judgements()
	canvas=groups[2];build_flat_score()
	canvas=root;build_flat_bottom()
	skip_button=Button.new();skip_button.name="Skip";skip_button.flat=true;skip_button.focus_mode=Control.FOCUS_NONE
	for state in ["normal","hover","pressed","focus","disabled"]:skip_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	put(skip_button,self,bleed)
	skip_button.pressed.connect(skip)

# result_song_card at (50,74): the cover (14,14,210,210, radius 14), the difficulty tag at (72,96), the title and
# artist, and three stars at (113 / 153 / 193, 372): outlines, then filled amber (coral on all SUPER PERFECT).
func build_flat_song() -> void:
	var card=Control.new();card.name="SongCard";put(card,canvas,at(50,74,238,350));flat_panels.append(card)
	flat_pic(card,"result_song_card",at(0,0,238,350))
	var window=rounded(card,at(14,14,210,210),14)
	var cover=TextureRect.new();cover.name="Cover";cover.texture=info.get("cover",null)
	cover.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;cover.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	put(cover,window,Rect2(Vector2.ZERO,window.size))
	flat_pic(card,"difficulty_tag",at(22,22,84,24))
	flat_text(card,difficulty_name(),at(28,22,72,24),12,800,FLAT_DARK,HORIZONTAL_ALIGNMENT_CENTER,1)
	flat_text(card,str(info.get("title","")),at(14,232,210,36),20,700,FLAT_TEXT).name="Title"
	flat_text(card,str(info.get("artist","")),at(14,268,210,24),13,500,FLAT_MUTED).name="Artist"
	var filled="result_star_perfect" if prism else "result_star_filled"
	for index in 3:
		flat_pic(card,"result_star",at(63+40*index,298,32,32))
		var star=flat_pic(card,filled,at(63+40*index,298,32,32));star.name="Star%d" % index
		flat_stars.append(star)
	# The AUTO PLAY / PRACTICE note, above the card.
	var note=""
	if info.get("auto_play",false):note="AUTO PLAY  ·  SCORE NOT SAVED"
	elif info.get("practice",false):note="PRACTICE  ·  SCORE NOT SAVED"
	context_label=flat_text(canvas,note,at(30,42,278,24),12,700,FLAT_AMBER,HORIZONTAL_ALIGNMENT_CENTER,1.5)
	context_label.name="Context";context_label.visible=not note.is_empty()

# judgement_panel at (312,74): JUDGEMENTS, the share bar (judgement_bar at 30,76: one segment per judgement in
# its colour, clipped round), and four rows: the tinted marker, the label and the count.
func build_flat_judgements() -> void:
	var panel=Control.new();panel.name="Judgements";put(panel,canvas,at(312,74,420,420));flat_panels.append(panel)
	flat_pic(panel,"judgement_panel",at(0,0,420,420))
	flat_text(panel,"JUDGEMENTS",at(30,20,360,28),13,700,FLAT_MUTED,HORIZONTAL_ALIGNMENT_LEFT,1.5)
	flat_pic(panel,"judgement_bar",at(30,76,360,8))
	var track=rounded(panel,at(30,76,360,8),4)
	flat_bar=Control.new();flat_bar.name="ShareBar";put(flat_bar,track,Rect2(Vector2.ZERO,track.size))
	flat_bar.draw.connect(func():
		var all=0
		for count in counts:all+=int(count)
		if all<=0:return
		var fill=flat_bar.get_meta("fill",1.0);var x=0.0
		for index in 4:
			var width=flat_bar.size.x*float(counts[index])/float(all)*fill
			if width>0.0:flat_bar.draw_rect(Rect2(x,0,width,flat_bar.size.y),JUDGEMENT_COLORS[index])
			x+=width)
	for index in 4:
		var y=100.0+75.0*index
		var marker=flat_pic(panel,"judgement_marker",at(30,y+23.5,4,28),JUDGEMENT_COLORS[index])
		marker.name="Marker%d" % index
		flat_text(panel,JUDGEMENT_NAMES[index],at(48,y,192,75),16,600,FLAT_MUTED if index==3 else FLAT_TEXT,HORIZONTAL_ALIGNMENT_LEFT,.5)
		var count=flat_text(panel,"0",at(252,y,138,75),fit_px(format(int(counts[index])),800,34,138),800,FLAT_TEXT,HORIZONTAL_ALIGNMENT_RIGHT)
		count.name="Count%d" % index;flat_counts.append(count)

# score_panel at (756,74): SCORE and NEW BEST, the total, RANK / ACCURACY / MAX COMBO, and the stamp
# (all_perfect, full_combo or cleared).
func build_flat_score() -> void:
	var panel=Control.new();panel.name="ScorePanel";put(panel,canvas,at(756,74,330,420));flat_panels.append(panel)
	flat_pic(panel,"score_panel",at(0,0,330,420))
	flat_text(panel,"SCORE",at(24,18,180,28),13,700,FLAT_MUTED,HORIZONTAL_ALIGNMENT_LEFT,1.5)
	if info.get("new_best",false):
		flat_pic(panel,"new_best_tag",at(210,20,96,24)).name="NewBest"
		flat_text(panel,"NEW BEST",at(216,20,84,24),11,800,FLAT_DARK,HORIZONTAL_ALIGNMENT_CENTER,1)
	flat_total=flat_text(panel,"0",at(24,62,282,84),fit_px(format(total),800,52,282),800,FLAT_TEXT);flat_total.name="Total"
	total_label=flat_total  # the shown total, whichever look
	var heads=["RANK","ACCURACY","MAX COMBO"]
	for index in 3:flat_text(panel,heads[index],at(24+94*index,174,94,24),11,700,FLAT_MUTED,HORIZONTAL_ALIGNMENT_CENTER,1)
	flat_pic(panel,"rank_badge",at(35,207,72,72))
	flat_text(panel,str(info.get("rank","")),at(39,207,64,72),42,800,FLAT_CORAL).name="Rank"
	var accuracy="%.1f%%" % clampf(float(info.get("accuracy",0.0)),0.0,100.0)
	flat_text(panel,accuracy,at(118,207,94,72),fit_px(accuracy,800,24,90),800,FLAT_TEXT).name="Accuracy"
	var combo=format(int(info.get("max_combo",0)))
	flat_text(panel,combo,at(212,207,94,72),fit_px(combo,800,26,90),800,FLAT_TEXT).name="MaxCombo"
	var kind=stamp_kind()
	flat_stamp=Control.new();flat_stamp.name="Stamp";put(flat_stamp,panel,at(55,328,220,56));flat_stamp.pivot_offset=flat_stamp.size*.5
	flat_pic(flat_stamp,kind+"_stamp",at(0,0,220,56))
	var words={"all_perfect":["ALL PERFECT",20,FLAT_DARK],"full_combo":["FULL COMBO",20,FLAT_CORAL],"cleared":["CLEARED",23,FLAT_AMBER]}[kind]
	flat_text(flat_stamp,words[0],at(10,0,200,56),words[1],800,words[2],HORIZONTAL_ALIGNMENT_CENTER,2).name="StampText"

# result_bottom_bar (568, to the screen's edges): RETRY (24,576) and LOBBY (296,576) from the left column, and
# SONG LIST (coral, from 806 to the right edge; SKD's Music Select).
func build_flat_bottom() -> void:
	var top=568.0*u
	# To the screen's sides and bottom (not past them: its 1.5 px top edge would stretch with it).
	var bar=flat_pic(canvas,"result_bottom_bar",Rect2(Vector2(0,top),Vector2(size.x,size.y-origin.y-top)))
	bar.name="BottomBar"
	for spec in [["Retry","btn_retry",24.0,"RETRY",screens.retry],["Lobby","btn_lobby",296.0,"LOBBY",screens.leave_to_lobby]]:
		var button=Button.new();button.name=spec[0];button.focus_mode=Control.FOCUS_NONE
		for state in ["normal","hover","pressed","focus","disabled"]:
			var style=StyleBoxTexture.new();style.texture=flat_tex(spec[1]+("_pressed" if state=="pressed" else ""))
			button.add_theme_stylebox_override(state,style)
		put(button,canvas,Rect2(Vector2(left_x+float(spec[2])*u,top+8.0*u),Vector2(260,56)*u))
		var action:Callable=spec[4];button.pressed.connect(func():press(action))
		flat_text(button,spec[3],at(64,0,160,56),18,700,FLAT_TEXT,HORIZONTAL_ALIGNMENT_CENTER,1).mouse_filter=Control.MOUSE_FILTER_IGNORE
		buttons[spec[0]]=button
	var music_x=right_x+806.0*u
	var music=Button.new();music.name="MusicSelect";music.focus_mode=Control.FOCUS_NONE
	for state in ["normal","hover","pressed","focus","disabled"]:
		var plate=StyleBoxFlat.new();plate.bg_color=FLAT_CORAL_DOWN if state=="pressed" else FLAT_CORAL
		plate.corner_radius_top_left=roundi(20*u);plate.corner_radius_bottom_left=roundi(20*u)
		music.add_theme_stylebox_override(state,plate)
	put(music,canvas,Rect2(Vector2(music_x,top),Vector2(size.x-music_x,size.y-origin.y-top)))
	music.pressed.connect(func():press(screens.leave_results))
	# btn_song_list's "list" icon (dots and lines on a 24 grid, x1.33 from 28,20), drawn so the plate can stretch.
	var icon=Control.new();put(icon,music,at(28,20,32,32))
	icon.draw.connect(func():
		var k=1.333333*u
		for y in [6.0,12.0,18.0]:
			icon.draw_line(Vector2(8,y)*k,Vector2(21,y)*k,FLAT_DARK,2.0*k,true)
			icon.draw_circle(Vector2(3.05,y)*k,1.0*k,FLAT_DARK))
	flat_text(music,"SONG LIST",at(72,0,216,72),28,800,FLAT_DARK,HORIZONTAL_ALIGNMENT_CENTER,1).mouse_filter=Control.MOUSE_FILTER_IGNORE
	buttons["MusicSelect"]=music

# LAYOUT.md's sequence at time t (skipping jumps to the end).
func apply_flat() -> void:
	var enter=clampf(t/FLAT_PANELS,0.0,1.0)
	var ease_in=ease(enter,0.4)
	for index in flat_panels.size():
		var panel:Control=flat_panels[index]
		panel.modulate.a=ease_in;panel.position.y=(74.0+(1.0-ease_in)*16.0)*u
	var roll=ease(clampf((t-FLAT_COUNTS[0])/(FLAT_COUNTS[1]-FLAT_COUNTS[0]),0.0,1.0),0.4)
	for index in flat_counts.size():(flat_counts[index] as Label).text=format(int(round(float(counts[index])*roll)))
	flat_total.text=format(int(round(float(total)*roll)))
	if flat_bar:
		flat_bar.set_meta("fill",ease(clampf((t-FLAT_BAR[0])/(FLAT_BAR[1]-FLAT_BAR[0]),0.0,1.0),0.4));flat_bar.queue_redraw()
	for index in flat_stars.size():
		var star:TextureRect=flat_stars[index]
		if index>=stars:star.visible=false;continue
		var local=clampf((t-star_time(index))/.1,0.0,1.0)
		star.visible=local>0.0;star.modulate.a=local;star.scale=Vector2.ONE*lerpf(.85,1.0,ease(local,0.4))
	var settle=clampf((t-FLAT_STAMP[0])/(FLAT_STAMP[1]-FLAT_STAMP[0]),0.0,1.0)
	flat_stamp.visible=t>=FLAT_STAMP[0];flat_stamp.modulate.a=settle;flat_stamp.scale=Vector2.ONE*lerpf(1.05,1.0,ease(settle,0.4))
	for key in buttons:(buttons[key] as Button).disabled=not complete
	skip_button.visible=not complete
