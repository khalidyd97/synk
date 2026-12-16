extends CanvasLayer
# SKD run flow for imported SSRG songs only (docs/ssrg-vs-skd-gameplay-differences.md flow-2, -3, -4, -5,
# -6, -9, -10 and -11). SYNK's own charts on SSRG rules ("forced" runs) never show any of this; they
# keep the shared SYNK pause card, countdown label, finish overlay and loading card.
#
# Layout units are SKD's NGUI/uGUI units (the 1136x640 reference, y up from the screen centre), scaled by
# the same unit the SSRG HUD uses. Every sprite is cropped unchanged from SKD's ingame_n_popup atlas
# (Resources/atlas/ingame_n_popup.png + .prefab) into assets/ssrg/imported/flow/.
const ART="res://assets/ssrg/imported/flow/"
const SkdLoading=preload("res://scripts/ssrg_skd_loading.gd")
const SkdAudio=preload("res://scripts/ssrg_skd_audio.gd")
# IngameScene.unity PopupPanel/paused/paused_black (UIDynamicSprite 'black', mColor a .5176471) and
# Paused/paused_bg ('pause', mColor a .9607843, 806x262, sliced L100 R100).
const PAUSED_BLACK_ALPHA=0.5176471
const PAUSED_BG_ALPHA=0.9607843
# Button symbols and captions: mColor (0.41568628, 0, 0.36078432); the lobby popup's CANCEL caption is grey.
const INK=Color(0.41568628,0.0,0.36078432)
const CANCEL_INK=Color(0.31764707,0.31764707,0.31764707)
# pause_continue.anim (legacy): 3_trans/2_trans/1_trans start 0/1/2 s; the indicator turns a constant 13.5
# degrees per 1/60 s key (810 deg/s) until 2.6667 s (2160 degrees), then holds to its last key (2.9833 s);
# OnClickResume waits 3.0 s (0x1445614) before Resume.
const RESUME_SECONDS=3.0
const RING_DEGREES=2160.0
const RING_SPIN_END=2.6666667
# IngameView.OnClose 0x1445684: Fade.Out(Color.black, 0.5) before the result scene.
const FINISH_FADE=0.5
# A black lift after the finish fade (not an SKD value). No longer used: SKD's result opens at once
# (ResultScene.OnOpen, Fade.Close() with no duration), so main.show_pending_results does not call it.
const RESULT_REVEAL=0.18
# PopupGameOver.AnimationPlayAndShow plays an unrecovered clip; a short fade stands in for it.
const GAMEOVER_FADE=0.25

var game:Control
var root:Control
var loading:Control
var black:ColorRect
var dim:ColorRect
var frame:Control
var pause_card:Control
var lobby_card:Control
var gameover:Control
var countdown:Control
var digits:Array=[]
var ring:TextureRect
var lobby_check:=false
var gameover_age:=0.0
var result_fade_age:=-1.0
var buttons:Dictionary={}
var loading_was_visible:=false

static func tex(name:String) -> Texture2D:return load(ART+name+".png")

func _ready() -> void:
	name="SSRGSkdFlow";layer=1001
	root=Control.new();root.name="SkdFlowRoot";add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	loading=SkdLoading.new();loading.game=game;root.add_child(loading);loading.visible=false
	# paused_black: drawn over the frozen stage; it ignores touches so fingers held through the pause still
	# deliver their release to the run (flow-14).
	dim=ColorRect.new();dim.name="PausedBlack";root.add_child(dim);dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color=Color(0,0,0,PAUSED_BLACK_ALPHA);dim.mouse_filter=Control.MOUSE_FILTER_IGNORE;dim.visible=false
	frame=Control.new();frame.name="SkdFrame";root.add_child(frame);frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	build_gameover();build_pause();build_lobby();build_countdown()
	black=ColorRect.new();black.name="SkdFade";root.add_child(black);black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.color=Color(0,0,0,0);black.mouse_filter=Control.MOUSE_FILTER_IGNORE;black.visible=false
	visible=true

# A node centred at Unity (cx, cy), y up, sized w x h, inside parent (whose origin is the screen centre).
func put(node:Control,parent:Control,cx:float,cy:float,w:float,h:float) -> Control:
	parent.add_child(node);node.position=Vector2(cx-w*.5,-cy-h*.5);node.size=Vector2(w,h)
	if node.mouse_filter!=Control.MOUSE_FILTER_STOP:node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return node
func sprite(parent:Control,name:String,cx:float,cy:float,w:float,h:float,tint:Color=Color.WHITE) -> TextureRect:
	var node=TextureRect.new();node.texture=tex(name);node.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode=TextureRect.STRETCH_SCALE;node.modulate=tint
	put(node,parent,cx,cy,w,h);return node
func sliced(parent:Control,name:String,cx:float,cy:float,w:float,h:float,margins:Array,alpha:float=1.0) -> NinePatchRect:
	var node=NinePatchRect.new();node.texture=tex(name)
	node.patch_margin_left=margins[0];node.patch_margin_right=margins[1];node.patch_margin_top=margins[2];node.patch_margin_bottom=margins[3]
	node.modulate.a=alpha;put(node,parent,cx,cy,w,h);return node
# A sprite inside a button, centred at (lx, ly) in the button's own top-left, y-down space.
func inner(parent:Control,name:String,lx:float,ly:float,w:float,h:float,tint:Color=Color.WHITE) -> TextureRect:
	var node=TextureRect.new();node.texture=tex(name);node.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode=TextureRect.STRETCH_SCALE;node.modulate=tint;node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if tint!=Color.WHITE:tinted.append([node,tint])
	parent.add_child(node);node.position=Vector2(lx-w*.5,ly-h*.5);node.size=Vector2(w,h);return node
# Captions and symbols tinted SKD's plum (or grey for Cancel); a game pack can bring its own colours
# (flow_text, flow_cancel_text), applied again whenever the art in place changes.
var tinted:Array=[]
var tinted_look="-"
func retint() -> void:
	if tinted_look==SsrgGameArt.current:return
	tinted_look=SsrgGameArt.current
	for pair in tinted:
		if is_instance_valid(pair[0]):pair[0].modulate=SsrgGameArt.color("flow_text" if pair[1]==INK else "flow_cancel_text",pair[1])
# A pressable sprite: the background is the button (sliced like the NGUI sprite), pressing darkens it
# (UIButtonColor), and its symbol/caption sprites are drawn on top.
func sprite_button(key:String,parent:Control,cx:float,cy:float,w:float,h:float,bg:String,margins:Array,action:Callable) -> Button:
	var button=Button.new();button.name=key;button.mouse_filter=Control.MOUSE_FILTER_STOP;button.focus_mode=Control.FOCUS_NONE
	for state in ["normal","hover","pressed","disabled"]:
		var style=StyleBoxTexture.new();style.texture=tex(bg)
		style.texture_margin_left=margins[0];style.texture_margin_right=margins[1];style.texture_margin_top=margins[2];style.texture_margin_bottom=margins[3]
		if state=="pressed":style.modulate_color=Color(.78,.78,.78)
		button.add_theme_stylebox_override(state,style)
	button.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	put(button,parent,cx,cy,w,h);button.pressed.connect(action);buttons[key]=button
	return button

# The pause popup in SYNK's flat design (tools/ui_source/pause, rendered to assets/ssrg/pause by
# tools/render_ui_svgs.gd): an 806x380 card with a coral accent mark, "PAUSED", SONG LIST (SKD's LOBBY:
# OnClickLobbyCheck), RETRY and the coral RESUME, each 232x142 with its own pressed picture, and a speed row
# (- SPEED 3.0 +, held to repeat) for the song's note speed. Labels are drawn here in Inter Tight (the SVGs'
# Inter), at the sizes, weights and letter spacing the SVGs give.
const PAUSE_ART="res://assets/ssrg/pause/"
const PAUSE_TEXT=Color("fff1dc")
const PAUSE_DARK=Color("121014")
var pause_speed:Label
var pause_fonts:Dictionary={}
func pause_font(weight:int,size:int,spacing_em:float) -> FontVariation:
	var key="%d|%d|%s" % [weight,size,spacing_em]
	if not pause_fonts.has(key):
		var font=FontVariation.new();font.base_font=load("res://assets/fonts/InterTight-Variable.ttf")
		font.variation_opentype={TextServerManager.get_primary_interface().name_to_tag("wght"):weight};font.spacing_glyph=roundi(size*spacing_em)
		pause_fonts[key]=font
	return pause_fonts[key]
func pause_label(parent:Control,text:String,cx:float,cy:float,w:float,h:float,weight:int,size:int,spacing_em:float,color:Color) -> Label:
	var node=Label.new();node.text=text;put(node,parent,cx,cy,w,h)
	node.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font",pause_font(weight,size,spacing_em));node.add_theme_font_size_override("font_size",size)
	node.add_theme_color_override("font_color",color)
	return node
func picture(parent:Control,name:String,cx:float,cy:float,w:float,h:float) -> TextureRect:
	var node=TextureRect.new();node.texture=load(PAUSE_ART+name+".png");node.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode=TextureRect.STRETCH_SCALE;put(node,parent,cx,cy,w,h);return node
func art_button(key:String,parent:Control,cx:float,cy:float,w:float,h:float,picture_name:String,label_text:String,label_color:Color,action:Callable,label_y:float=110.0) -> Button:
	var button=Button.new();button.name=key;button.mouse_filter=Control.MOUSE_FILTER_STOP;button.focus_mode=Control.FOCUS_NONE
	for state in ["normal","hover","pressed","disabled"]:
		var style=StyleBoxTexture.new();style.texture=load(PAUSE_ART+picture_name+("_pressed" if state=="pressed" else "")+".png")
		button.add_theme_stylebox_override(state,style)
	button.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	put(button,parent,cx,cy,w,h);if action.is_valid():button.pressed.connect(action)
	# The label sits centred label_y down the button (110 on the 142-tall pause buttons, under the icon).
	if label_text!="":
		var caption=pause_label(button,label_text,w*.5,-label_y,w,24,600,18,.08,label_color)
		caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
	buttons[key]=button
	return button
# The speed buttons step and repeat through the SSRG screen's own speed control, once it exists.
func hook_speed(minus:Button,plus:Button) -> void:
	if game.get("ssrg_playables")==null:return
	game.ssrg_playables.hold_speed(minus,-.1);game.ssrg_playables.hold_speed(plus,.1)
func build_pause() -> void:
	pause_card=Control.new();pause_card.name="SkdPausePopup";put(pause_card,frame,0,0,0,0)
	picture(pause_card,"pause_card",0,0,806,380)
	# Top to bottom (380 tall, y up from the card's centre): accent mark 24 down, "PAUSED" centred 72 down, the
	# button row centred 195 down (20 apart), the speed row centred 319 down.
	pause_label(pause_card,"PAUSED",0,118,400,56,800,40,.3,PAUSE_TEXT)
	art_button("pause_lobby",pause_card,-252,-5,232,142,"btn_song_list","SONG LIST",PAUSE_TEXT,with_cancel(open_lobby_check))
	art_button("pause_retry",pause_card,0,-5,232,142,"btn_retry","RETRY",PAUSE_TEXT,with_cancel(func():game.restart_from_pause()))
	art_button("pause_resume",pause_card,252,-5,232,142,"btn_resume","RESUME",PAUSE_DARK,func():game.toggle_pause())
	var minus=art_button("pause_speed_down",pause_card,-153,-129,72,58,"btn_minus","",PAUSE_TEXT,Callable())
	var plus=art_button("pause_speed_up",pause_card,153,-129,72,58,"btn_plus","",PAUSE_TEXT,Callable())
	hook_speed.call_deferred(minus,plus)
	picture(pause_card,"speed_pill",0,-129,210,58)
	pause_speed=pause_label(pause_card,"",0,-129,210,58,600,18,.08,PAUSE_TEXT)

# The leave check (SKD's PopupPanel/paused/End, opened by SONG LIST) in the pause menu's flat design
# (tools/ui_source/pause): a 540x256 card with the coral accent mark, "LEAVE SONG?" and a line saying what
# happens, then CANCEL (back to the pause menu) and the coral LEAVE (SKD's OK: back to the song list).
func build_lobby() -> void:
	lobby_card=Control.new();lobby_card.name="SkdLobbyPopup";put(lobby_card,frame,0,0,0,0)
	picture(lobby_card,"leave_card",0,0,540,256)
	# Top to bottom (256 tall, y up from the card's centre): accent mark 24 down, the title centred 70 down, the
	# line 108 down, the buttons centred 194 down, 16 apart.
	pause_label(lobby_card,"LEAVE SONG?",0,58,480,40,800,28,.2,PAUSE_TEXT)
	pause_label(lobby_card,"Stop playing and go back to the song list.",0,20,480,28,500,17,.02,Color(PAUSE_TEXT,.6))
	art_button("lobby_cancel",lobby_card,-124,-66,232,76,"btn_cancel","CANCEL",PAUSE_TEXT,close_lobby_check,38.0)
	art_button("lobby_ok",lobby_card,124,-66,232,76,"btn_leave","LEAVE",PAUSE_DARK,with_cancel(func():game.return_home(true)),38.0)

# PopupPanel/gameover: the full-screen 'try again_bg' (1514.667x852, opaque art with TRY AGAIN / YOU NEED
# MORE PRACTICE) and normal_mode RETRY (-263), LOBBY (0), MUSIC SELECT (263) at y -119, each box 240x74.
# The headphone/microphone cost icons beside RETRY are left out (no costs in SYNK), so its caption is centred.
func build_gameover() -> void:
	gameover=Control.new();gameover.name="SkdGameOver";put(gameover,frame,0,0,0,0)
	var bg=sprite(gameover,"try_again_bg",0,0,1514.6666,852);bg.mouse_filter=Control.MOUSE_FILTER_STOP
	var retry=sprite_button("gameover_retry",gameover,-263,-119,240,74,"blue_btn_bg",[46,50,0,0],with_cancel(func():game.restart_from_pause()))
	inner(retry,"try_again_retry_text",120,37+2,86,24,INK)
	var lobby=sprite_button("gameover_lobby",gameover,0,-119,240,74,"blue_btn_bg",[46,50,0,0],with_cancel(func():game.return_home(true)))
	inner(lobby,"try_again_lobby_text",120-3,37+2,86,24,INK)
	var music=sprite_button("gameover_music_select",gameover,263,-119,240,74,"blue_btn_bg",[46,50,0,0],with_cancel(func():game.return_home(false)))
	inner(music,"try_again_musicselect_text",120,37+2,188,24,INK)

# PopupPanel/resume_321: 'pause 3/2/1' (88x100) and the 'pause circle' indicator (130x130), screen centre.
func build_countdown() -> void:
	countdown=Control.new();countdown.name="SkdResume321";put(countdown,frame,0,0,0,0)
	ring=sprite(countdown,"pause_circle",0,0,130,130);ring.pivot_offset=Vector2(65,65)
	for number in [1,2,3]:
		var digit=sprite(countdown,"pause_"+str(number),0,0,88,100);digit.pivot_offset=Vector2(44,50);digits.append(digit)

# flow-12/audio-7: SKD's pause and game-over actions play INGAME_SFX.CANCEL (PlaySfx(8)): OnClickGameRestart
# (0x1445878/0x14458a0), OnClickLobbyCheck (0x1445914), OnClickLobby (0x1445954), OnClickRetry (0x14459fc) and
# OnClickSelectMusic (0x1445650). Restart/Retry try a member Game_Retry voice first (IsVoiceUse 2300), which SYNK
# never has. The lobby popup's CANCEL and the pause RESUME (RESUMEBEEP, main.toggle_pause) are not CANCEL callers.
func with_cancel(action:Callable) -> Callable:
	return func():
		SkdAudio.play(self,"cancel")
		action.call()

func open_lobby_check() -> void:lobby_check=true
func close_lobby_check() -> void:lobby_check=false

# --- pause_continue.anim, sampled ------------------------------------------------------------------------
static func key_lerp(keys:Array,t:float) -> float:
	if t<=float(keys[0][0]):return float(keys[0][1])
	for index in range(1,keys.size()):
		if t<=float(keys[index][0]):
			var a=keys[index-1];var b=keys[index]
			var k=(t-float(a[0]))/maxf(.0001,float(b[0])-float(a[0]))
			# Every pause_continue segment is linear (the 1 -> 0.95 settle has matching -0.1 slopes).
			return lerpf(float(a[1]),float(b[1]),k)
	return float(keys[-1][1])
## [scale, alpha] of digit n (3, 2 or 1) at t seconds into pause_continue.
static func digit_pose(number:int,t:float) -> Array:
	var start=float(3-number)
	var local=t-start
	if local<0.0:return [3.0,0.0]
	var scale=key_lerp([[0.0,3.0],[.16666667,1.0],[.6666667,.95]],local)
	var alpha=key_lerp([[0.0,0.0],[.16666667,1.0],[.5,1.0],[.6666667,0.0]],local)
	return [scale,alpha]
## [rotation degrees (Unity z, counter-clockwise), alpha] of the 'pause circle' indicator.
static func ring_pose(t:float) -> Array:
	var degrees=RING_DEGREES*clampf(t,0.0,RING_SPIN_END)/RING_SPIN_END
	return [degrees,key_lerp([[0.0,0.0],[.16666667,1.0],[2.5,1.0],[2.6666667,0.0]],t)]

func unit() -> float:
	if game==null or game.field==null or game.field.world==null:return root.size.y/640.0
	return root.size.y/maxf(1.0,float(game.field.world.ssrg_canvas_height()))

func paused_popup() -> bool:
	return game.ssrg_imported_run() and game.mode=="paused" and game.paused_mode=="play"
func countdown_time() -> float:
	if not game.ssrg_imported_run() or game.mode!="play" or game.resume_countdown<=0.0:return -1.0
	if game.stage_intro and game.stage_intro.running():return -1.0
	return RESUME_SECONDS-float(game.resume_countdown)

# The 0.5 s black lifting as the results arrive (unused since the SKD result screen opens at once).
func begin_result_reveal() -> void:result_fade_age=0.0

func black_alpha(delta:float) -> float:
	var alpha=0.0
	# The start fade is frozen while paused; it is dropped then so the pause popups are never covered.
	if game.ssrg_imported_run() and game.stage_intro and game.stage_intro.visible and game.stage_intro.skd and game.mode!="paused":
		alpha=game.stage_intro.skd_black_alpha()
	if game.finishing and game.ssrg_imported_run():
		alpha=maxf(alpha,clampf(float(game.finish_elapsed)/FINISH_FADE,0.0,1.0))
	if result_fade_age>=0.0:
		if game.mode!="results":result_fade_age=-1.0
		else:
			alpha=maxf(alpha,1.0-clampf(result_fade_age/RESULT_REVEAL,0.0,1.0))
			result_fade_age+=delta
			if result_fade_age>RESULT_REVEAL:result_fade_age=-1.0
	return alpha

func _process(delta:float) -> void:
	if game==null:return
	var u=unit()
	frame.position=root.size*.5;frame.scale=Vector2.ONE*u
	var intro=game.stage_intro
	loading.visible=game.ssrg_imported_run() and intro!=null and intro.visible and intro.skd and intro.skd_loading_visible()
	# flow-9: IngameLoadingScene.<SetStateWaiting>b__9_0 (0xF4D480) plays SOUND_LOADINGCHEER (SoundFx.Play at
	# 0xF4D6CC) once the loading view is up (View.IsDoneHierarchy, or after 5 s), as loading begins.
	if loading.visible and not loading_was_visible:SkdAudio.play(self,"loadingcheer")
	loading_was_visible=loading.visible
	if loading.visible:loading.progress=intro.load_progress()
	var paused=paused_popup()
	var failed=paused and game.ssrg_failed
	if paused:retint()
	if not paused:lobby_check=false
	dim.visible=paused and not failed
	pause_card.visible=paused and not failed and not lobby_check
	if pause_card.visible and pause_speed:pause_speed.text="SPEED %.1f" % game.ssrg_speed_setting()
	lobby_card.visible=paused and not failed and lobby_check
	if failed:gameover_age+=delta
	else:gameover_age=0.0
	gameover.visible=failed
	gameover.modulate.a=clampf(gameover_age/GAMEOVER_FADE,0.0,1.0)
	var t=countdown_time()
	countdown.visible=t>=0.0
	if countdown.visible:
		for index in 3:
			var pose=digit_pose(index+1,t)
			digits[index].scale=Vector2.ONE*float(pose[0]);digits[index].modulate.a=float(pose[1])
			digits[index].visible=float(pose[1])>0.0
		var spin=ring_pose(t)
		# Unity z rotation is counter-clockwise on screen; Godot's rotation is clockwise.
		ring.rotation=-deg_to_rad(float(spin[0]));ring.modulate.a=float(spin[1])
	var shade=black_alpha(delta)
	black.visible=shade>0.0;black.color.a=shade
