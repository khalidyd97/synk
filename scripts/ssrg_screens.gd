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
var result_bonus:Label
var result_stars:Label
var result_rows:Array=[]
const RESULT_EDGE=Color(.2,.85,1,.45)
const JUDGEMENT_ROWS=[["S-PERFECT","PERFECT",Color("ffd36a")],["PERFECT","GREAT",Color("7fe3ff")],["GOOD","GOOD",Color("9dffa8")],["MISS","MISS",Color("ff7a8a")]]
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
	result_root=make_root();result_root.hide()
	# The source result layout: the album card on the left, the judgement counts in the middle,
	# rank, accuracy, total score and the stage stamp on the right, and the actions along the bottom.
	result_context=label(result_root,"",.3,.012,.4,.05,16);result_context.add_theme_color_override("font_color",Color("ffd36a"))
	# Left: album card with title and artist, the stars under it.
	var album=result_panel(.015,.07,.17,.7)
	result_cover=TextureRect.new();album.add_child(result_cover);place(result_cover,.07,.04,.86,.6)
	result_cover.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;result_cover.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result_title=label(album,"",.05,.66,.9,.14,20);result_title.autowrap_mode=TextServer.AUTOWRAP_OFF;result_title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	result_artist=label(album,"",.05,.8,.9,.12,15);result_artist.add_theme_color_override("font_color",Color(1,1,1,.6))
	result_artist.autowrap_mode=TextServer.AUTOWRAP_OFF;result_artist.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	result_stars=label(result_root,"",.015,.78,.17,.08,34);result_stars.add_theme_color_override("font_color",Color("ffd36a"))
	# Middle: NOTE header with max combo, then one row per judgement.
	var notes=result_panel(.2,.07,.59,.79)
	var note_title=label(notes,"NOTE",.04,.02,.4,.12,24);note_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	result_combo=label(notes,"",.5,.02,.46,.12,18);result_combo.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	result_rows=[]
	for i in JUDGEMENT_ROWS.size():
		var top=.16+i*.205
		var rule=ColorRect.new();notes.add_child(rule);place(rule,.04,top,.92,.003);rule.color=Color(1,1,1,.12);rule.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var caption=label(notes,JUDGEMENT_ROWS[i][0],.05,top+.02,.45,.17,26);caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
		caption.add_theme_color_override("font_color",JUDGEMENT_ROWS[i][2])
		var count=label(notes,"0",.5,top+.02,.45,.17,44);count.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		result_rows.append(count)
	# Right: rank, accuracy with its gauge, total score with the rave bonus, and the stage stamp.
	var side=result_panel(.805,.07,.18,.79)
	label(side,"RANK",.05,.02,.9,.07,17).add_theme_color_override("font_color",Color(1,1,1,.6))
	result_rank=label(side,"",.05,.08,.9,.14,52);result_rank.add_theme_color_override("font_color",Color("ffd36a"))
	var rule_a=ColorRect.new();side.add_child(rule_a);place(rule_a,.06,.245,.88,.003);rule_a.color=Color(1,1,1,.12)
	label(side,"ACCURACY",.05,.27,.9,.07,17).add_theme_color_override("font_color",Color(1,1,1,.6))
	result_accuracy=label(side,"",.05,.33,.9,.09,32)
	result_gauge=Control.new();side.add_child(result_gauge);place(result_gauge,.08,.44,.84,.02);result_gauge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	result_gauge.draw.connect(func():
		var full=Rect2(Vector2.ZERO,result_gauge.size)
		result_gauge.draw_rect(full,Color(1,1,1,.12))
		result_gauge.draw_rect(Rect2(Vector2.ZERO,Vector2(full.size.x*clampf(float(result_info.get("accuracy",0))/100.0,0,1),full.size.y)),Color(.2,.85,1)))
	var rule_b=ColorRect.new();side.add_child(rule_b);place(rule_b,.06,.5,.88,.003);rule_b.color=Color(1,1,1,.12)
	label(side,"TOTAL SCORE",.05,.52,.9,.07,17).add_theme_color_override("font_color",Color(1,1,1,.6))
	result_score=label(side,"0",.02,.58,.96,.1,30)
	result_bonus=label(side,"",.05,.68,.9,.06,15);result_bonus.add_theme_color_override("font_color",Color("ffd36a"))
	var banner=TextureRect.new();side.add_child(banner);place(banner,.08,.8,.84,.15)
	banner.texture=preload("res://assets/ssrg/imported/presentation/stage_cleared.png");banner.mouse_filter=Control.MOUSE_FILTER_IGNORE
	banner.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;banner.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# Bottom: RETRY, LOBBY and SONG LIST, as the source's RETRY / LOBBY / MUSIC SELECT.
	# SSRG runs end on this screen alone; SYNK's own results screen never opens on top of it.
	make_button(result_root,"RETRY",.015,.88,.17,.105,retry)
	make_button(result_root,"LOBBY",.405,.88,.19,.105,leave_to_lobby)
	make_button(result_root,"SONG LIST",.805,.88,.18,.105,leave_results)
func result_panel(x:float,y:float,w:float,h:float) -> Panel:
	var box=Panel.new();result_root.add_child(box);place(box,x,y,w,h);box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style=StyleBoxFlat.new();style.bg_color=Color(.03,.03,.045,.92);style.border_color=RESULT_EDGE;style.set_border_width_all(1);style.set_corner_radius_all(14)
	box.add_theme_stylebox_override("panel",style);return box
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
	var origin=get_global_transform_with_canvas().affine_inverse()*(score_hud.get_global_transform_with_canvas()*layout.origin)
	# Source pause183: centered80x85 sprite at(44,-63), sharing the score anchor.
	return Rect2(origin+Vector2(4,20.5)*layout.unit,Vector2(80,85)*layout.unit)
func _process(delta:float) -> void:
	if game.mode!="results":result_info.clear()
	var source=game.uses_ssrg_gameplay()
	var pausing=source and game.mode=="paused"
	pause_icon.visible=source and game.mode=="play" and not game.finishing and not game.stage_intro.running()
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
		panel.modulate.a=clampf(age/.18,0,1)
		# Keep all controls inside the same safe area as the gameplay HUD.
		panel.position=safe.position;panel.size=safe.size
func show_results(info:Dictionary) -> void:
	result_info=info.duplicate(true);age=0
	game.results_screen.hide()
	result_title.text=str(info.get("title",""))
	result_artist.text=str(info.get("artist",""))
	result_context.text="AUTO PLAY PREVIEW · SCORE NOT SAVED" if info.get("auto_play",false) else ("PRACTICE · SCORE NOT SAVED" if info.get("practice",false) else ("NEW BEST" if info.get("new_best",false) else ""))
	result_score.text=game.format_score(int(info.get("score",0)))
	var bonus=int(info.get("rave_bonus",0))
	result_bonus.text="BONUS +%s" % game.format_score(bonus) if bonus>0 else ""
	var rank=str(info.get("rank",""))
	result_rank.text=rank
	result_accuracy.text="%.1f%%" % float(info.get("accuracy",0));result_gauge.queue_redraw()
	result_combo.text="MAX COMBO  %d" % int(info.get("max_combo",0))
	var earned=3 if rank=="SS" else (2 if rank=="S" else 1)
	result_stars.text="★".repeat(earned)+"☆".repeat(3-earned)
	var counts:Dictionary=info.get("counts",{})
	for i in JUDGEMENT_ROWS.size():result_rows[i].text=str(int(counts.get(JUDGEMENT_ROWS[i][1],0)))
	result_cover.texture=info.get("cover",null)
	result_root.show()
	# Stagger content only. The screen shade and shared top-layer pause remain opaque.
	var index=0
	for child in result_root.get_children():
		if child is Control and not child is ColorRect:
			game.ssrg_playables.soft_reveal(child,minf(index*.025,.15))
			index+=1
func restore_run() -> void:
	game.ssrg_playable_run=true;game.ssrg_lane_count=int(result_info.get("ssrg_lane_count",13))
	game.ssrg_playable_previous_style=str(result_info.get("ssrg_style","gold"));game.highway_style="ssrg"
func retry() -> void:
	restore_run();game.start_game(game.last_play_notes,game.auto_play,game.last_section)
func leave_pause() -> void:
	# SYNK songs on the SSRG look go back to the SYNK song list.
	var imported=game.ssrg_playable_run and not game.ssrg_forced_run
	game.return_home()
	if imported:game.open_ssrg_playables()
func leave_to_lobby() -> void:
	result_info={};game.return_home()
func leave_results() -> void:
	result_info={};game.set_mode("menu");game.open_ssrg_playables()
