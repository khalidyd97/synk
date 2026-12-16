extends Control
# Source-art pause/result presentation; actions reuse SYNK's existing run controls.
var game:Control
var pause_root:Control
var result_root:Control
var pause_icon:TextureButton
var pause_title:Label
var result_title:Label
var result_score:Label
var result_cover:TextureRect
var result_context:Label
var result_artist:Label
var result_combo:Label
var result_rank:Label
var result_accuracy:Label
var result_gauge:Control
var result_content:Control
var result_backdrop:TextureRect
var result_badge:TextureRect
var result_rank_badge:TextureRect
var result_new_best:TextureRect
var result_star_icons:Array=[]
var result_bonus_tag:TextureRect
var result_bonus:Label
var result_rows:Array=[]
const RESULT_EDGE=Color(.2,.85,1,.45)
# Result rows: the judgement bar sprite and the count key it shows.
const JUDGEMENT_ROWS=[["judge_sperfect","PERFECT"],["judge_perfect","GREAT"],["judge_good","GOOD"],["judge_miss","MISS"]]
const RANK_BADGES={"SS":"rank_ss","S":"rank_s","A":"rank_a","B":"rank_b","C":"rank_c","D":"rank_d"}
const SkdAudio=preload("res://scripts/ssrg_skd_audio.gd")
const SkdResult=preload("res://scripts/ssrg_skd_result.gd")
var skd_result:Control
static func art(name:String) -> Texture2D:return load("res://assets/ssrg_ui/result/"+name+".png")
var speed_label:Label
var speed_controls:Array=[]
var result_info:Dictionary={}
var age=0.0
var old_mode=""
var score_hud:Control
func _ready() -> void:
	name="SSRGPresentationScreens";set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);mouse_filter=Control.MOUSE_FILTER_IGNORE
	pause_icon=TextureButton.new();add_child(pause_icon)
	pause_icon.texture_normal=preload("res://assets/ssrg/imported/presentation/UI_pause.png")
	pause_icon.ignore_texture_size=true;pause_icon.stretch_mode=TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	pause_icon.pressed.connect(game.toggle_pause);pause_icon.tooltip_text="Pause"
	pause_root=make_root();pause_root.hide()
	var card=Panel.new();pause_root.add_child(card);place(card,.17,.23,.66,.54)
	var style=StyleBoxFlat.new();style.bg_color=Color(.025,.025,.035,.97);style.border_color=Color(.2,.85,1,.7);style.set_border_width_all(1)
	card.add_theme_stylebox_override("panel",style)
	pause_title=label(card,"PAUSED",.1,.08,.8,.2,40)
	make_button(card,"SONG LIST",.05,.43,.27,.36,leave_pause)
	make_button(card,"RETRY",.365,.43,.27,.36,game.restart_from_pause)
	make_button(card,"RESUME",.68,.43,.27,.36,game.toggle_pause)
	speed_controls=[make_button(card,"−",.28,.83,.08,.14,func():pass)]
	game.ssrg_playables.hold_speed(speed_controls[0],-.1)
	speed_label=label(card,"",.37,.83,.26,.14,18)
	speed_controls.append_array([speed_label,make_button(card,"+",.64,.83,.08,.14,func():pass)])
	game.ssrg_playables.hold_speed(speed_controls[2],.1)
	# The result screen fills the whole display: the song's art, blurred and darkened, and a shade run
	# past the safe area to every edge; only the panels and buttons keep to the safe area.
	result_root=Control.new();add_child(result_root);result_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_root.mouse_filter=Control.MOUSE_FILTER_STOP;result_root.hide()
	result_backdrop=TextureRect.new();result_backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;result_backdrop.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	result_root.add_child(result_backdrop);bleed(result_backdrop);result_backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shade=ColorRect.new();result_root.add_child(shade);bleed(shade);shade.color=Color(.05,.035,.05,.62);shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	result_content=Control.new();result_root.add_child(result_content);result_content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	result_new_best=sprite(result_content,"new_best",.42,.005,.16,.085)
	result_context=label(result_content,"",.3,.02,.4,.05,16);result_context.add_theme_color_override("font_color",Color("ffd36a"))
	# Left: album card (cover in its gold frame), title, artist, stars, and a FULL COMBO / ALL PERFECT badge.
	var album=result_panel(.015,.09,.2,.77,"panel_left")
	var cover_box=AspectRatioContainer.new();album.add_child(cover_box);place(cover_box,.08,.04,.84,.5);cover_box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var cover_slot=Control.new();cover_box.add_child(cover_slot);cover_slot.mouse_filter=Control.MOUSE_FILTER_IGNORE
	result_cover=TextureRect.new();cover_slot.add_child(result_cover);place(result_cover,.06,.06,.88,.88)
	result_cover.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;result_cover.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED;result_cover.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var frame=sprite(cover_slot,"cover_frame",0,0,1,1);frame.stretch_mode=TextureRect.STRETCH_SCALE
	result_badge=sprite(album,"full_combo",.56,.4,.42,.2)
	result_title=label(album,"",.06,.57,.88,.1,22);result_title.autowrap_mode=TextServer.AUTOWRAP_OFF;result_title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	result_artist=label(album,"",.06,.67,.88,.07,15);result_artist.add_theme_color_override("font_color",Color(1,1,1,.6))
	result_artist.autowrap_mode=TextServer.AUTOWRAP_OFF;result_artist.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	result_star_icons=[]
	for i in 3:result_star_icons.append(sprite(album,"star_empty",.14+i*.25,.79,.22,.13))
	# Middle: MAX COMBO, then one judgement bar per row with its count on the dark side.
	var notes=result_panel(.23,.09,.54,.77,"panel_center")
	sprite(notes,"label_max_combo",.05,.06,.22,.075)
	result_combo=label(notes,"",.3,.03,.3,.13,36);result_combo.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	result_rows=[]
	for i in JUDGEMENT_ROWS.size():
		var top=.22+i*.185
		var bar=NinePatchRect.new();notes.add_child(bar);place(bar,.05,top,.9,.13);bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
		bar.texture=art(JUDGEMENT_ROWS[i][0]);bar.patch_margin_left=250;bar.patch_margin_right=34
		var count=label(notes,"0",.5,top,.42,.13,38);count.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		result_rows.append(count)
	# Right: RANK with its badge over a gold burst, ACCURACY with its gauge, SCORE with the BONUS.
	var side=result_panel(.785,.09,.2,.77,"panel_right")
	sprite(side,"label_rank",.2,.035,.6,.06)
	var burst=sprite(side,"burst",0,.07,1,.32);burst.modulate=Color(1,1,1,.75)
	result_rank_badge=sprite(side,"rank_s",.14,.1,.72,.26)
	sprite(side,"label_accuracy",.2,.4,.6,.06)
	result_accuracy=label(side,"",.05,.46,.9,.08,28)
	var track=NinePatchRect.new();side.add_child(track);place(track,.08,.555,.84,.03);track.texture=art("bar_track");track.patch_margin_left=14;track.patch_margin_right=14;track.mouse_filter=Control.MOUSE_FILTER_IGNORE
	result_gauge=NinePatchRect.new();side.add_child(result_gauge);place(result_gauge,.08,.555,.84,.03);(result_gauge as NinePatchRect).texture=art("bar_fill")
	(result_gauge as NinePatchRect).patch_margin_left=14;(result_gauge as NinePatchRect).patch_margin_right=14;result_gauge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sprite(side,"label_score",.2,.62,.6,.06)
	result_score=label(side,"0",.02,.68,.96,.09,30)
	result_bonus_tag=sprite(side,"bonus",.06,.8,.36,.07)
	result_bonus=label(side,"",.44,.79,.52,.09,18);result_bonus.add_theme_color_override("font_color",Color("ffd36a"));result_bonus.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	# Bottom: RETRY, LOBBY and SONG LIST (gold, the usual next step).
	sprite_action(result_content,"RETRY",.015,.885,.2,.1,"button_dark",Color.WHITE,retry)
	sprite_action(result_content,"LOBBY",.4,.885,.2,.1,"button_dark_alt",Color.WHITE,leave_to_lobby)
	sprite_action(result_content,"SONG LIST",.785,.885,.2,.1,"button_gold",Color(.16,.11,.06),leave_results)
	# An imported song's result is SKD's own ResultScene (ssrg_skd_result.gd); the panels above stay hidden then.
	skd_result=SkdResult.new();skd_result.game=game;skd_result.screens=self;result_root.add_child(skd_result)
# A shade or picture that runs past the safe area to every edge of the display.
func bleed(control:Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control.offset_left=-800;control.offset_right=800;control.offset_top=-400;control.offset_bottom=400
func sprite(parent:Control,sprite_name:String,x:float,y:float,w:float,h:float) -> TextureRect:
	var picture=TextureRect.new();picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	parent.add_child(picture);place(picture,x,y,w,h);picture.texture=art(sprite_name);picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return picture
func sprite_action(parent:Control,caption:String,x:float,y:float,w:float,h:float,sprite_name:String,ink:Color,action:Callable) -> Button:
	var button=Button.new();parent.add_child(button);place(button,x,y,w,h);button.text=caption;button.focus_mode=Control.FOCUS_NONE
	for state in ["normal","hover","pressed","focus"]:
		var style=StyleBoxTexture.new();style.texture=art(sprite_name)
		style.texture_margin_left=22;style.texture_margin_right=22;style.texture_margin_top=18;style.texture_margin_bottom=18
		style.modulate_color=Color(1.1,1.1,1.1) if state=="hover" else (Color(.85,.85,.85) if state=="pressed" else Color.WHITE)
		button.add_theme_stylebox_override(state,style)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:button.add_theme_color_override(state,ink)
	button.add_theme_font_size_override("font_size",22);button.pressed.connect(action)
	preload("res://scripts/ui_motion.gd").bind_button(button)
	return button
func result_panel(x:float,y:float,w:float,h:float,sprite_name:String) -> Panel:
	var box=Panel.new();result_content.add_child(box);place(box,x,y,w,h);box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style=StyleBoxTexture.new();style.texture=art(sprite_name)
	style.texture_margin_left=26;style.texture_margin_right=26;style.texture_margin_top=26;style.texture_margin_bottom=26
	box.add_theme_stylebox_override("panel",style);return box
func rule(parent:Control,x:float,y:float,w:float) -> void:
	var line=TextureRect.new();parent.add_child(line);place(line,x,y-.004,w,.008);line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	line.texture=preload("res://assets/ssrg_ui/judgement_rule.png");line.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;line.stretch_mode=TextureRect.STRETCH_SCALE
func make_root() -> Control:
	var root_control=Control.new();add_child(root_control);root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter=Control.MOUSE_FILTER_STOP
	var shade=ColorRect.new();root_control.add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color(.012,.012,.025,.92);shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return root_control
func place(control:Control,x:float,y:float,w:float,h:float) -> void:
	control.anchor_left=x;control.anchor_top=y;control.anchor_right=x+w;control.anchor_bottom=y+h
func label(parent:Control,value:String,x:float,y:float,w:float,h:float,font_size:int) -> Label:
	var node=Label.new();parent.add_child(node);place(node,x,y,w,h);node.text=value
	node.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size",font_size);node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;return node
func make_button(parent:Control,value:String,x:float,y:float,w:float,h:float,action:Callable) -> Button:
	var button=preload("res://scripts/ssrg_action.gd").new();parent.add_child(button);place(button,x,y,w,h);button.caption=value;button.tooltip_text=value
	button.add_theme_font_size_override("font_size",20);button.add_theme_color_override("font_color",Color.WHITE)
	button.pressed.connect(action);return button
func change_speed(step:float) -> void:
	game.ssrg_playables.change_speed(step)
const SSRG_PAUSE=preload("res://assets/ssrg/imported/presentation/UI_pause.png")
const SYNK_PAUSE=preload("res://assets/synk_mode/pause.png")
func pause_icon_rect() -> Rect2:
	if not is_instance_valid(score_hud):score_hud=game.ui.find_child("SSRGScoreHud",true,false)
	var layout=score_hud.hud_layout()
	if game.sbts_ssrg_ui() and not game.synk_mode():
		var rect:Rect2=score_hud.sbts_pause_rect(layout.unit)
		return Rect2(get_global_transform_with_canvas().affine_inverse()*(score_hud.get_global_transform_with_canvas()*rect.position),rect.size)
	var origin=get_global_transform_with_canvas().affine_inverse()*(score_hud.get_global_transform_with_canvas()*layout.origin)
	# Source pause183: centered80x85 sprite at(44,-63), sharing the score anchor.
	return Rect2(origin+Vector2(4,20.5)*layout.unit,Vector2(80,85)*layout.unit)
func _process(delta:float) -> void:
	if game.mode!="results":result_info.clear()
	var source=game.uses_ssrg_gameplay()
	var pausing=source and game.mode=="paused"
	# flow-4: SKD keeps the pause button on screen under the pause dim (p13.png; OnClickResume only resets its
	# press colour), so an imported song's button stays visible, but inert, behind the pause popup.
	var skd_paused=pausing and game.ssrg_imported_run() and game.paused_mode=="play"
	pause_icon.visible=source and (game.mode=="play" or skd_paused) and not game.finishing and game.stage_intro.stage_visible()
	# flow-10: an imported song's HUD (pause button included) is on the stage while GameReady fades it in and
	# during DelayTime; the button only works once the run is going.
	pause_icon.disabled=game.stage_intro.running() or skd_paused
	# SYNK mode has its own pause button: a dark glass tile with a coral-to-amber rim.
	var icon:Texture2D=SYNK_PAUSE if game.synk_mode() else SSRG_PAUSE
	if pause_icon.texture_normal!=icon:pause_icon.texture_normal=icon
	# SYNK mode's pause button is drawn by the score HUD (a ring of light); this stays as its touch area.
	pause_icon.self_modulate.a=0.0 if game.synk_mode() else 1.0
	# SYNK mode adaptive colours: the gold button follows the song cover.
	if pause_icon.material==null:
		pause_icon.material=ShaderMaterial.new();pause_icon.material.shader=preload("res://scripts/synk_tone_canvas.gdshader")
	pause_icon.material.set_shader_parameter("tone",game.field.world.synk_tone("stage") if game.synk_mode() else Vector3(0,1,1))
	var safe=game.safe_rect_for(self)
	var icon_rect=pause_icon_rect()
	pause_icon.position=icon_rect.position;pause_icon.size=icon_rect.size
	# Pausing uses the shared SYNK pause card (with its speed control) for every song.
	pause_root.visible=false
	if source:
		game.pause_button.hide()
	speed_label.text="SPEED %.1f" % game.ssrg_speed_setting()
	# The SSRG speed only drives SSRG rules; a SYNK song on the SSRG look keeps SYNK's speed.
	for control in speed_controls: control.visible=game.ssrg_playable_run
	result_root.visible=game.mode=="results" and result_info.get("ssrg",false)
	if game.mode!=old_mode:age=0;old_mode=game.mode
	if pausing or result_root.visible:
		age+=delta
		var panel=pause_root if pausing else result_root
		# SKD's result opens at once (Fade.Close() with no duration); SYNK's panels fade in over 0.18 s.
		panel.modulate.a=1.0 if skd_result_open() else clampf(age/.18,0,1)
		# Keep all controls inside the same safe area as the gameplay HUD; the result screen's
		# backdrop and shade still cover the whole display.
		if pausing:panel.position=safe.position;panel.size=safe.size
		else:result_content.position=safe.position;result_content.size=safe.size
func skd_result_open() -> bool:return result_root.visible and skd_result.visible
## Back key / Escape on the result screen: SKD's OnSelectMusic once unlocked, ignored while locked.
func handles_back() -> bool:return game.mode=="results" and skd_result_open()
func back() -> void:skd_result.back()
func show_results(info:Dictionary) -> void:
	result_info=info.duplicate(true);age=0
	game.results_screen.hide()
	var skd=bool(info.get("ssrg",false))
	result_backdrop.visible=not skd;result_content.visible=not skd
	for child in result_root.get_children():
		if child is ColorRect:child.visible=not skd
	if skd:
		# audio-11: ResultScene.OnOpen (0xFCD17C) starts BGM_RESULT (bgm_result, looped, volume 0.7); the
		# result screen then runs its own sequence and sounds (ssrg_skd_result.gd).
		result_root.show();result_root.modulate.a=1.0
		var skd_audio=SkdAudio.find(self)
		if skd_audio:skd_audio.start_result_bgm()
		skd_result.open(result_info)
		return
	skd_result.close()
	result_title.text=str(info.get("title",""))
	result_artist.text=str(info.get("artist",""))
	var new_best=bool(info.get("new_best",false)) and not info.get("auto_play",false) and not info.get("practice",false)
	result_new_best.visible=new_best
	result_context.text="AUTO PLAY PREVIEW · SCORE NOT SAVED" if info.get("auto_play",false) else ("PRACTICE · SCORE NOT SAVED" if info.get("practice",false) else "")
	result_score.text=game.format_score(int(info.get("score",0)))
	var bonus=int(info.get("rave_bonus",0))
	result_bonus.text="+%s" % game.format_score(bonus) if bonus>0 else "";result_bonus_tag.visible=bonus>0
	var rank=str(info.get("rank",""))
	result_rank_badge.texture=art(RANK_BADGES.get(rank,"rank_d"))
	var accuracy=clampf(float(info.get("accuracy",0)),0,100)
	result_accuracy.text="%.1f%%" % accuracy
	result_gauge.anchor_right=.08+.84*accuracy/100.0;result_gauge.visible=accuracy>0
	result_combo.text=str(int(info.get("max_combo",0)))
	var earned=3 if rank=="SS" else (2 if rank=="S" else 1)
	for i in 3:result_star_icons[i].texture=art("star_full" if i<earned else "star_empty")
	var counts:Dictionary=info.get("counts",{})
	for i in JUDGEMENT_ROWS.size():result_rows[i].text=str(int(counts.get(JUDGEMENT_ROWS[i][1],0)))
	# FULL COMBO with no misses; ALL PERFECT when every note was an S-PERFECT.
	var missed=int(counts.get("MISS",0));var lesser=int(counts.get("GREAT",0))+int(counts.get("GOOD",0))
	result_badge.visible=missed==0 and int(counts.get("PERFECT",0))>0
	result_badge.texture=art("all_perfect" if lesser==0 else "full_combo")
	result_cover.texture=info.get("cover",null)
	# The whole display behind the panels: the song's own background (or its cover), blurred and darkened.
	var song_id=str(info.get("song_id",""))
	var picture:Texture2D=game.stage_backdrop_for_id(song_id) if not song_id.is_empty() else null
	if picture==null:picture=info.get("cover",null)
	result_backdrop.texture=preload("res://scripts/gaussian_blur.gd").of(picture,48,4.0) if picture else null
	result_backdrop.modulate=Color(.55,.5,.55)
	result_root.show()
	# audio-11: ResultScene.OnOpen (0xFCD17C) starts BGM_RESULT (bgm_result, looped, volume 0.7) and SetStateStarAnim
	# (0xFCFFC8, as ResultMusicView.StartAnim runs) plays the Result_Clear voice with a member voice card, else
	# SOUND_RESULTCHEER (SoundFx.Play at 0xFD0284). This screen only ever shows an imported song's result.
	if info.get("ssrg",false):
		var skd_audio=SkdAudio.find(self)
		if skd_audio:skd_audio.start_result_bgm()
		SkdAudio.play(self,"resultcheer")
	# Stagger the panels and buttons only; the backdrop and shade stay put.
	var index=0
	for child in result_content.get_children():
		if child is Control:
			game.ssrg_playables.soft_reveal(child,minf(index*.025,.15))
			index+=1
func restore_run() -> void:
	game.ssrg_playable_run=true;game.ssrg_lane_count=int(result_info.get("ssrg_lane_count",13))
	game.ssrg_playable_previous_style=str(result_info.get("ssrg_style","gold"));game.highway_style="ssrg"
# ResultScene.OnRetry (0xFD45A0), OnLobby (0xFD446C) and OnSelectMusic (0xFCEA3C) play SOUND_SELECT (easy) on the
# press; a retry then reaches SetStateGoToIngame (0xFD3CE0), which plays the Game_Retry voice with a member voice
# card, else SOUND_START (start, SoundFx.Play at 0xFD3E3C).
func result_sound(clip:String) -> void:
	if result_info.get("ssrg",false):SkdAudio.play(self,clip)
func retry() -> void:
	result_sound("select");result_sound("start")
	restore_run();game.start_game(game.last_play_notes,game.auto_play,game.last_section)
func leave_pause() -> void:
	# SYNK songs on the SSRG look go back to the SYNK song list.
	var imported=game.ssrg_playable_run and not game.ssrg_forced_run
	game.return_home()
	if imported:game.open_ssrg_playables()
# The result screen's LOBBY goes straight to the lobby (SKD ResultScene.OnLobby). return_home() only
# serves the pause menu, so it is not used here.
func leave_to_lobby() -> void:
	result_sound("select")
	result_info={};game.ssrg_playables.return_game="";game.set_mode("menu");game.close_ssrg_playables()
func leave_results() -> void:
	result_sound("select")
	result_info={};game.set_mode("menu");game.open_ssrg_playables()
