extends Panel
# Chart Studio's editor, laid out for a phone held sideways: the grid takes nearly the whole screen, every
# button is at least about 40 pt tall, and what belongs to a selection shows only while there is one: a small
# bar of actions beside it, and Details (exact values) as a card over the side of the grid the note is not on.
# Sizes are canvas units; the canvas is at least 1600 x 900, where an iPhone's 44 pt is about 100.
const Action=preload("res://scripts/editor_button.gd")
const Arcade=preload("res://scripts/arcade_style.gd")
const Glyphs=preload("res://scripts/editor_glyphs.gd")
const MUTED=Color("bcb7ad")
const TEXT=Color("f4f1ea")
const BAR=88.0          # height of the top and bottom rows
const GAP=10.0
const EDGE=14.0
const RAIL=150.0
const DETAILS_WIDTH=500.0
# Divisions of a beat, as the snap button names them. 3 and 6 are triplets.
const SNAPS=[[1,"1/4"],[2,"1/8"],[3,"1/8 triplet"],[4,"1/16"],[6,"1/16 triplet"],[8,"1/32"],[0,"Off"]]
const SPEEDS=[1.0,.75,.5,.25]
const TOOLS=[["select","Select"],["box","Pick"],["range","Passage"],["tap","Tap"],["hold","Hold"],["slide","Slide"],["flick","Flick"]]
var game: Control
var safe_content: Control
var inspector: Control
var details: Panel
var details_wanted=false
var note_title: Label
var type_buttons: Dictionary={}
var time_input: SpinBox
var lane_input: SpinBox
var duration_input: SpinBox
var end_lane_input: SpinBox
var duration_group: Control
var end_lane_group: Control
var direction_group: Control
var selected_actions: Control
var updating=false
var tool_buttons: Dictionary={}
var range_panel: Control
var range_info: Label
var inspected_song_id=""
var range_clipboard: Array=[]
var clipboard_span=0.0
var clipboard_picked=false
var paste_button: Button
var range_paste_button: Button
var record_button: Button
var save_button: Button   # lit while there is something to save
var undo_button: Button
var redo_button: Button
var setup_button: Button
var ticks_button: Button
var metronome_button: Button
var overview: Control
var group_move_button: Button
var wild_button: Button
var top_row: Array=[]
var bottom_row: Array=[]
var rail: Panel
var quick: Panel          # the actions beside a selection
var quick_row: Array=[]
var more: Panel
var menu: Panel           # the open snap, speed or loop list
var shade: Control        # behind an open menu: a tap anywhere else closes it
var ticks: Node
var wave: Node

func place(node: Control,parent: Node,l: float,t: float,r: float,b: float) -> void: game.rect(node,safe_content if parent==self else parent,l,t,r,b)
func at(node: Control,x: float,y: float,w: float,h: float) -> void:
    node.set_anchors_preset(Control.PRESET_TOP_LEFT); node.position=Vector2(x,y); node.size=Vector2(w,h)
func words(parent: Node,value: String,font_size: int,color: Color=TEXT,weight: int=600) -> Label:
    var n=Label.new(); parent.add_child(n); n.text=value; n.mouse_filter=Control.MOUSE_FILTER_IGNORE
    n.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; n.clip_text=true; n.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
    n.add_theme_font_size_override("font_size",font_size); n.add_theme_color_override("font_color",color)
    n.add_theme_font_override("font",Arcade.sans(weight))
    return n
func action(parent: Node,value: String,callback: Callable,icon: String="",primary: bool=false) -> Button:
    var n=Action.new(); n.text=value; n.primary=primary; n.icon_kind=icon; n.caption_size=24
    parent.add_child(n); n.pressed.connect(callback)
    return n
func card(parent: Node,color: Color=Color(1,1,1,.05),radius: int=24) -> Panel:
    var n=Panel.new(); parent.add_child(n)
    var box=StyleBoxFlat.new(); box.bg_color=color; box.set_corner_radius_all(radius); box.corner_detail=10
    if color.a>.5:
        box.border_color=Color(1,1,1,.12); box.set_border_width_all(2)
        box.shadow_color=Color(0,0,0,.5); box.shadow_size=28; box.shadow_offset=Vector2(0,8)
    n.add_theme_stylebox_override("panel",box)
    return n

func _ready() -> void:
    set_meta("keep_caption_size",true)
    safe_content=game.safe_parent("SafeEditorControls",self)
    var style=StyleBoxFlat.new(); style.bg_color=Color("0b0c0e"); add_theme_stylebox_override("panel",style)
    wave=load("res://scripts/editor_wave.gd").new(); wave.game=game; add_child(wave)
    ticks=load("res://scripts/editor_ticks.gd").new(); ticks.game=game; add_child(ticks)
    build_top(); build_rail()
    game.timeline=Control.new(); game.timeline.set_script(load("res://scripts/timeline.gd")); game.timeline.game=game; game.timeline.wave=wave
    safe_content.add_child(game.timeline)
    build_bottom(); build_quick(); build_details(); build_more()
    game.status=words(safe_content,"",12); game.status.visible=false
    safe_content.resized.connect(arrange); arrange()
    set_tool("select")
    move_child(safe_content,get_child_count()-1)

func build_top() -> void:
    var back=action(safe_content,"",game.close_editor,"back"); back.tooltip_text="Library"
    game.title_label=words(safe_content,"",32,TEXT,700)
    game.info=words(safe_content,"",22,MUTED,500)
    undo_button=action(safe_content,"",func(): step_back(false),"undo"); undo_button.tooltip_text="Undo"
    redo_button=action(safe_content,"",func(): step_back(true),"redo"); redo_button.tooltip_text="Redo"
    paste_button=action(safe_content,"PASTE",paste_range,"paste"); paste_button.tooltip_text="Paste copied notes at the playhead"
    record_button=action(safe_content,"● RECORD",game.record_here,"",true)
    var test=action(safe_content,"TEST",game.test_editor_here,"play"); test.tooltip_text="Play the chart from the playhead"
    save_button=action(safe_content,"SAVE",game.save_editor); var save=save_button
    var dots=action(safe_content,"",func(): show_popup(more),"more"); dots.tooltip_text="More"
    top_row=[[back,92.0],[undo_button,92.0],[redo_button,92.0],[paste_button,170.0],[record_button,190.0],[test,150.0],[save,130.0],[dots,92.0]]

func build_rail() -> void:
    rail=card(safe_content)
    for tool in TOOLS:
        var kind: String=tool[0]
        var b=action(rail,tool[1],func(): set_tool(kind),kind)
        b.stacked=true; b.bare=true; b.caption_size=20; b.icon_size=34
        if Glyphs.COLORS.has(kind): b.icon_color=Glyphs.COLORS[kind]
        tool_buttons[kind]=b

func build_bottom() -> void:
    game.play_button=action(safe_content,"PLAY",game.toggle_audition,"play")
    var earlier=action(safe_content,"",func(): game.seek_to(game.cursor-60.0/game.chart_bpm()),"back"); earlier.tooltip_text="One beat back"
    var later=action(safe_content,"",func(): game.seek_to(game.cursor+60.0/game.chart_bpm()),"forward"); later.tooltip_text="One beat on"
    overview=load("res://scripts/song_overview.gd").new(); overview.game=game; overview.horizontal=true
    safe_content.add_child(overview)
    game.snap_button=action(safe_content,"SNAP",func(): show_popup(snap_menu(),game.snap_button))
    game.speed_button=action(safe_content,"1×",func(): show_popup(speed_menu(),game.speed_button))
    game.loop_button=action(safe_content,"LOOP",func(): show_popup(loop_menu(),game.loop_button),"loop")
    bottom_row=[[game.play_button,160.0],[earlier,92.0],[later,92.0],[overview,0.0],[game.snap_button,250.0],[game.speed_button,130.0],[game.loop_button,150.0]]

# What can be done to the selected note or notes, right beside them.
func build_quick() -> void:
    quick=card(safe_content,Color("1d1f24"),26); quick.visible=false
    for item in [["left","Left",func(): nudge(0,-1)],["right","Right",func(): nudge(0,1)],["up","Earlier",func(): nudge(-1,0)],["down","Later",func(): nudge(1,0)],
        ["copy","Copy",copy_selection],["duplicate","Repeat",duplicate_selection],["mirror","Mirror",func(): transform_selection("mirror")],["delete","Delete",delete_selection],["details","Details",func(): show_details(true)]]:
        var b=action(quick,item[1],item[2],item[0]); b.stacked=true; b.bare=true; b.caption_size=18; b.icon_size=32
        if item[0]=="delete": b.icon_color=Color("ff7d6b")
        quick_row.append(b)

func number(parent: Control,title: String,step: Callable,maximum: float,precision: float,callback: Callable) -> SpinBox:
    var name_label=words(parent,title,24,MUTED,500); at(name_label,4,0,112,84)
    var input=SpinBox.new(); input.set_meta("touch_ready",true); parent.add_child(input); at(input,208,6,160,72)
    input.min_value=0; input.max_value=maximum; input.step=precision
    var field=input.get_line_edit(); field.add_theme_font_size_override("font_size",28); field.alignment=HORIZONTAL_ALIGNMENT_CENTER
    for state in ["normal","read_only","focus"]:
        var box=StyleBoxFlat.new(); box.bg_color=Color(1,1,1,.07); box.set_corner_radius_all(16); box.set_content_margin_all(6)
        if state=="focus": box.border_color=TEXT; box.set_border_width_all(2)
        field.add_theme_stylebox_override(state,box)
    # Its own tiny arrows give way to the big buttons beside it.
    var blank=ImageTexture.create_from_image(Image.create(1,1,false,Image.FORMAT_RGBA8))
    for part in ["updown","up","up_hover","up_pressed","up_disabled","down","down_hover","down_pressed","down_disabled"]: input.add_theme_icon_override(part,blank)
    input.add_theme_constant_override("buttons_width",0); input.add_theme_constant_override("field_and_buttons_separation",0)
    input.value_changed.connect(callback)
    for way in [-1,1]:
        var b=action(parent,"",func(): input.value+=way*float(step.call()),"minus" if way<0 else "add")
        at(b,118.0 if way<0 else 374.0,0,84,84); b.icon_size=28
    return input

func build_details() -> void:
    details=card(safe_content,Color("1d1f24"),30); details.visible=false
    inspector=Control.new(); details.add_child(inspector); inspector.mouse_filter=Control.MOUSE_FILTER_PASS
    at(inspector,20,14,DETAILS_WIDTH-40,650)
    var inner=DETAILS_WIDTH-40
    note_title=words(inspector,"",30,TEXT,700); at(note_title,4,0,inner-100,72)
    var close=action(inspector,"",func(): show_details(false),"close"); at(close,inner-80,0,80,72)
    selected_actions=Control.new(); inspector.add_child(selected_actions); at(selected_actions,0,82,inner,570)
    for i in SynkChart.TYPES.size():
        var kind: String=SynkChart.TYPES[i]
        var b=action(selected_actions,kind.capitalize(),func():
            if not updating and not game.document.selection().is_empty() and game.document.selection().kind!=kind:
                game.document.convert(kind,60.0/game.chart_bpm(),game.length()); game.refresh_editor(),kind)
        b.stacked=true; b.caption_size=20; b.icon_color=Glyphs.COLORS[kind]
        at(b,i*(inner+8)/4,0,(inner+8)/4-8,92); type_buttons[kind]=b
    var time_group=Control.new(); selected_actions.add_child(time_group); at(time_group,0,104,inner,84)
    time_input=number(time_group,"Time",snap_step,9999,.001,func(value): change_note("time",value))
    var lane_group=Control.new(); selected_actions.add_child(lane_group); at(lane_group,0,196,inner,84)
    lane_input=number(lane_group,"Lane",func(): return 1,SynkChart.LANES,1,func(value): change_note("lane",value-1)); lane_input.min_value=1
    duration_group=Control.new(); selected_actions.add_child(duration_group); at(duration_group,0,288,inner,84)
    duration_input=number(duration_group,"Length",snap_step,9999,.001,func(value): change_note("duration",value))
    end_lane_group=Control.new(); selected_actions.add_child(end_lane_group); at(end_lane_group,0,380,inner,84)
    end_lane_input=number(end_lane_group,"End lane",func(): return 1,SynkChart.LANES,1,func(value): change_note("end_lane",value-1)); end_lane_input.min_value=1
    direction_group=Control.new(); selected_actions.add_child(direction_group); direction_group.visible=false   # flicks only go up
    # Stage FX: any note can be marked to set off a light show when it is hit, one of the scenes
    # (wild_scenes.gd: Glow, Pulse, Prism, Supernova, Storm).
    wild_button=action(selected_actions,"Stage FX",func():
        var n: Dictionary=game.document.selection()
        if not n.is_empty(): game.open_stage_fx_picker(SynkWildScenes.of(n),set_wild))
    wild_button.tooltip_text="Stage FX: pick the light show this note sets off when it is hit."
    game.slide_tools=Control.new(); selected_actions.add_child(game.slide_tools); at(game.slide_tools,0,476,300,84)
    at(action(game.slide_tools,"SMOOTH",func(): game.reshape_slide("smooth")),0,0,146,84)
    at(action(game.slide_tools,"RESET",func(): game.reshape_slide("reset")),154,0,146,84)
    range_panel=Control.new(); inspector.add_child(range_panel); at(range_panel,0,82,inner,570)
    range_info=words(range_panel,"",24,MUTED,500); at(range_info,4,0,inner-8,40)
    var half=(inner-10)*.5
    at(action(range_panel,"REPEAT AFTER",func(): duplicate_range(false),"duplicate"),0,52,half,92)
    range_paste_button=action(range_panel,"PASTE HERE",paste_range,"paste"); at(range_paste_button,half+10,52,half,92)
    group_move_button=action(range_panel,"MOVE GROUP",func(): game.timeline.toggle_group_move()); at(group_move_button,0,154,half,92)
    at(action(range_panel,"TRANSFORM",func(): show_details(false); game.features.open_tools("Arrange"),"details"),half+10,154,half,92)
    at(action(range_panel,"CLEAR SELECTION",func(): show_details(false); game.timeline.clear_range(); set_tool("select"),"close"),0,256,inner,92)

func build_more() -> void:
    shade=Control.new(); safe_content.add_child(shade); shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); shade.visible=false
    shade.gui_input.connect(func(event): if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed: close_popups())
    more=card(safe_content,Color("1d1f24"),30); more.visible=false
    var items: Array=[
        action(more,"CHART TOOLS",func(): close_popups(); game.features.open_tools(),"edit"),
        action(more,"SETTINGS",func(): close_popups(); game.open_lobby_settings(),"settings"),
        action(more,"RECORDING SETUP",func(): close_popups(); game.recorder.show_setup(),"record"),
        action(more,"Vocals: on",game.mr.toggle),
        action(more,"Note sounds: on",func(): ticks.toggle(); refresh_more()),
        action(more,"Beat clicks: off",func(): game.beat_clock.toggle(); refresh_more()),
        action(more,"ZOOM OUT",func(): game.timeline.zoom_by(1.25),"minus"),
        action(more,"ZOOM IN",func(): game.timeline.zoom_by(.8),"add")]
    game.mr.register_button(items[3]); setup_button=items[2]; ticks_button=items[4]; metronome_button=items[5]
    setup_button.subtitle_text=" "
    for i in items.size(): at(items[i],20+(i%2)*380,20+(i/2)*102,370,92)
    at(more,0,0,790,20*2+4*102-10)
func refresh_more() -> void:
    ticks_button.text="Note sounds: on" if ticks.enabled else "Note sounds: off"; ticks_button.set_selected(ticks.enabled)
    metronome_button.text="Beat clicks: on" if game.beat_clock.enabled else "Beat clicks: off"; metronome_button.set_selected(game.beat_clock.enabled)
    setup_button.subtitle_text=game.recorder.setup_summary() if game.recorder else ""

# --- Layout ------------------------------------------------------------------------------------
func arrange() -> void:
    if more==null: return
    var area=safe_content.size
    var right=area.x-EDGE; var row_y=EDGE
    for i in range(top_row.size()-1,0,-1):
        right-=top_row[i][1]; at(top_row[i][0],right,row_y,top_row[i][1],BAR); right-=GAP
    at(top_row[0][0],EDGE,row_y,top_row[0][1],BAR)
    var left=EDGE+top_row[0][1]+18
    at(game.title_label,left,row_y+4,right-left-8,46); at(game.info,left,row_y+50,right-left-8,32)
    var low=area.y-EDGE-BAR; var fixed=0.0
    for item in bottom_row: fixed+=item[1]+GAP
    var x=EDGE
    for item in bottom_row:
        var w=item[1] if item[1]>0 else area.x-EDGE*2-fixed+GAP
        at(item[0],x,low,w,BAR); x+=w+GAP
    var top=EDGE+BAR+GAP; var tall=low-GAP-top
    at(rail,EDGE,top,RAIL,tall)
    var each=(tall-12)/TOOLS.size()
    for i in TOOLS.size(): at(tool_buttons[TOOLS[i][0]],8,6+i*each,RAIL-16,each-2)
    at(game.timeline,EDGE+RAIL+GAP,top,area.x-EDGE*2-RAIL-GAP,tall)
    for i in quick_row.size(): at(quick_row[i],8+i*92,8,90,92)
    quick.size=Vector2(16+quick_row.size()*92-2,108)
    more.position=Vector2(area.x-EDGE-more.size.x,top)

func popup_open() -> bool: return shade!=null and shade.visible
func show_popup(panel: Panel,above: Control=null) -> void:
    if popup_open(): close_popups()
    if panel==more: refresh_more()
    else:
        menu=panel
        panel.position=Vector2(clampf(above.position.x+above.size.x*.5-panel.size.x*.5,EDGE,safe_content.size.x-EDGE-panel.size.x),above.position.y-GAP-panel.size.y)
    shade.visible=true; panel.visible=true
    panel.modulate.a=0; create_tween().tween_property(panel,"modulate:a",1.0,.12)
func close_popups() -> void:
    shade.visible=false; more.visible=false
    if menu: menu.queue_free(); menu=null
# The phone's Back closes what is open over the grid first.
func handles_back() -> bool:
    if popup_open(): close_popups(); return true
    if details.visible: show_details(false); return true
    return false

func list_menu(rows: Array,width: float=320.0) -> Panel:
    var panel=card(safe_content,Color("1d1f24"),28); var tall=84.0
    for i in rows.size():
        var row: Array=rows[i]
        var b=action(panel,row[0],func(): close_popups(); row[2].call()); b.set_selected(row[1]); b.amount=1.0 if row[1] else 0.0; b.bare=true; b.caption_size=26
        at(b,14,12+i*tall,width-28,tall-6)
    at(panel,0,0,width,24+rows.size()*tall-6)
    return panel
static func snap_label(division: int) -> String:
    for option in SNAPS: if option[0]==division: return option[1]
    return "1/%d"%(division*4)
func snap_menu() -> Panel:
    return list_menu(SNAPS.map(func(option): return [option[1],game.snap_division==option[0],func(): game.snap_division=option[0]; game.refresh_editor()]))
func speed_menu() -> Panel:
    return list_menu(SPEEDS.map(func(value): return ["%s× speed"%str(value).trim_suffix(".0"),is_equal_approx(game.audition_speed,value),func(): game.audition_speed=value; game.audio.pitch_scale=value; game.refresh_editor()]))
func loop_menu() -> Panel:
    var rows: Array=[["Loop on" if not game.loop_enabled else "Loop off",false,func(): game.loop_enabled=not game.loop_enabled; game.refresh_editor()],
        ["Start here",false,func(): game.loop_a=game.cursor; game.loop_b=maxf(game.loop_b,minf(game.length(),game.loop_a+4)); game.loop_enabled=true; game.refresh_editor()],
        ["End here",false,func():
            if game.cursor<=game.loop_a+.1: game.tell("Move the playhead past the loop's start first."); return
            game.loop_b=game.cursor; game.loop_enabled=true; game.refresh_editor()]]
    if game.timeline.range_active: rows.append(["Loop the selection",false,func(): game.loop_a=game.timeline.range_start; game.loop_b=maxf(game.timeline.range_end,game.loop_a+.2); game.loop_enabled=true; game.seek_to(game.loop_a)])
    return list_menu(rows,360)

# --- The selection -----------------------------------------------------------------------------
func has_selection() -> bool: return not game.document.selection().is_empty() or (game.timeline.range_active and not game.timeline.range_indices.is_empty())
func show_details(on: bool) -> void: details_wanted=on; place_beside()
func _process(_delta: float) -> void:
    if is_visible_in_tree() and quick: place_beside()
func place_beside() -> void:
    var timeline=game.timeline
    if not has_selection(): details_wanted=false
    var settled=has_selection() and not timeline.dragging and not game.audio.playing
    var area: Rect2=timeline.selection_rect() if settled else Rect2()
    var grid: Rect2=timeline.grid()
    # Scrolled out of sight, a selection keeps its details but not its bar.
    var seen=settled and area.end.y>grid.position.y and area.position.y<grid.end.y
    var was=details.visible
    details.visible=settled and details_wanted
    if details.visible:
        var tall=690.0 if not timeline.range_active else 460.0
        tall=minf(tall,timeline.size.y)
        # On the side the note is not on; it stays put while the note is nudged.
        var on_left=details.position.x<timeline.position.x+timeline.size.x*.4 if was else area.get_center().x>grid.get_center().x
        at(details,timeline.position.x+grid.position.x+8 if on_left else timeline.position.x+timeline.size.x-DETAILS_WIDTH-8,timeline.position.y+4,DETAILS_WIDTH,tall)
    quick.visible=seen and not details.visible and not popup_open()
    if not quick.visible: return
    var space=16.0; var spot=Vector2(area.get_center().x-quick.size.x*.5,area.position.y-quick.size.y-space-14)
    if spot.y<grid.position.y: spot.y=area.end.y+space
    if spot.y+quick.size.y>timeline.size.y: spot.y=clampf(area.get_center().y+40,grid.position.y,timeline.size.y-quick.size.y)
    spot.x=clampf(spot.x,grid.position.x,maxf(grid.position.x,timeline.size.x-quick.size.x-6))
    quick.position=timeline.position+spot

func step_back(forward: bool) -> void:
    if forward: game.document.redo()
    else: game.document.undo()
    if game.timeline.picked: game.timeline.clear_range()   # the notes behind the picks have changed
    game.timeline.selection_locked=false; game.refresh_editor()
func snap_step() -> float: return .01 if game.snap_division==0 else 60.0/float(game.chart_bpm())/game.snap_division
func nudge(steps: int,lanes: int) -> void:
    if steps!=0: transform_selection("time",steps*snap_step())
    if lanes!=0: transform_selection("lane",lanes)
func transform_selection(operation: String,amount: float=0) -> void:
    if game.timeline.range_active: transform_range(operation,amount,true)
    elif not game.document.selection().is_empty():
        if transform_notes([game.document.selected],operation,amount,0): game.refresh_editor()
func duplicate_selection() -> void:
    if game.timeline.range_active: duplicate_range(false)
    elif not game.document.selection().is_empty(): game.duplicate_note()
func copy_selection() -> void:
    if game.timeline.range_active and not game.timeline.picked: copy_range(); return
    var picks: Array=game.timeline.range_indices.duplicate() if game.timeline.picked else [game.document.selected]
    if picks.is_empty() or game.document.notes.is_empty() or picks[0]<0: return
    var first=INF
    for i in picks: first=minf(first,float(game.document.notes[i].time))
    range_clipboard=[]; clipboard_picked=true; clipboard_span=0
    for i in picks:
        var note: Dictionary=game.document.notes[i].duplicate(true); note.time=float(note.time)-first; range_clipboard.append(note)
    refresh_inspector()
    game.tell("Copied %d note%s. Move the playhead and press Paste."%[range_clipboard.size(),"" if range_clipboard.size()==1 else "s"])

func set_tool(kind: String) -> void:
    var timeline=game.timeline
    game.editor_tool=kind
    if timeline and kind=="box":
        # A passage becomes picked notes, so single ones can be dropped from it or added.
        if timeline.range_active and not timeline.picked: timeline.collect_range(); timeline.set_picks(timeline.range_indices)
        elif game.document.selected>=0: timeline.set_picks([game.document.selected])
    elif timeline and (kind!="range" or timeline.picked): timeline.clear_range()
    if timeline: timeline.group_mode=false
    for key in tool_buttons: tool_buttons[key].set_selected(key==kind)
    refresh_inspector()

func refresh_inspector() -> void:
    if overview: overview.rebuild()
    if selected_actions==null: return
    save_button.primary=game.document.dirty; undo_button.disabled=game.document.undo_stack.is_empty(); redo_button.disabled=game.document.redo_stack.is_empty()
    paste_button.disabled=range_clipboard.is_empty()
    paste_button.text="PASTE %d"%range_clipboard.size() if not range_clipboard.is_empty() else "PASTE"
    range_paste_button.disabled=range_clipboard.is_empty()
    if inspected_song_id!=str(game.song.id):
        inspected_song_id=str(game.song.id)
        game.timeline.clear_range(); game.timeline.view_start=0
    var n: Dictionary=game.document.selection()
    var is_range: bool=game.timeline.range_active
    if is_range: game.timeline.collect_range(); is_range=game.timeline.range_active
    updating=true
    selected_actions.visible=not n.is_empty() and not is_range
    range_panel.visible=is_range
    if is_range:
        var count=game.timeline.range_indices.size()
        note_title.text="%d note%s"%[count,"" if count==1 else "s"]
        range_info.text="%s to %s"%[game.timeline.place_text(game.timeline.range_start),game.timeline.place_text(game.timeline.range_end)]
        group_move_button.set_selected(game.timeline.group_mode)
        group_move_button.disabled=game.timeline.range_indices.is_empty() or game.timeline.picked   # picked notes just drag
    elif not n.is_empty():
        note_title.text=str(n.kind).capitalize()+" at "+game.timeline.place_text(float(n.time))
        for key in type_buttons: type_buttons[key].set_selected(key==n.kind)
        time_input.max_value=game.length(); time_input.set_value_no_signal(float(n.time))
        lane_input.set_value_no_signal(float(n.lane)+1)
        duration_input.max_value=maxf(.05,game.length()-float(n.time)); duration_input.set_value_no_signal(float(n.duration))
        end_lane_input.set_value_no_signal(float(n.end_lane)+1)
        duration_group.visible=n.kind in ["hold","slide"]
        end_lane_group.visible=n.kind=="slide"
        game.slide_tools.visible=n.kind=="slide"
        var inner=DETAILS_WIDTH-40; var y={"slide":476.0,"hold":384.0}.get(str(n.kind),292.0)
        at(wild_button,308.0 if n.kind=="slide" else 0.0,y,inner-308 if n.kind=="slide" else inner,84)
        var scene=SynkWildScenes.of(n)
        wild_button.text="✦ "+SynkWildScenes.NAMES[scene] if scene!="" else "Stage FX"
        wild_button.set_selected(scene!="")
    updating=false
# Every frame of playback: only what moves.
func refresh_playing() -> void: game.info.text=summary()
func summary() -> String:
    var tool="" if game.editor_tool in ["select","range","box"] else "   ·   placing "+game.editor_tool.to_upper()
    return "%d notes   ·   bar %s   ·   %d:%05.2f   ·   %d BPM%s"%[game.document.notes.size(),game.timeline.place_text(game.cursor).get_slice(" ",0),int(game.cursor)/60,fmod(game.cursor,60.0),roundi(game.chart_bpm()),tool]
# Marks the selected note (any type) with a go-wild scene, or "" to unmark it.
func set_wild(scene: String) -> void:
    var n: Dictionary=game.document.selection()
    if n.is_empty() or SynkWildScenes.of(n)==scene: return
    game.document.checkpoint()
    SynkWildScenes.apply(n,scene)
    game.document.dirty=true
    game.refresh_editor()

func change_note(field: String,value: float) -> void:
    if updating: return
    var n: Dictionary=game.document.selection()
    if n.is_empty(): return
    game.stop_audition()
    if field!="duration": game.document.checkpoint()
    match field:
        "time": game.document.move_note(value,int(n.lane),game.length())
        "lane": game.document.move_note(float(n.time),int(value),game.length())
        "duration": game.document.resize(maxf(.05,value),game.length())
        "end_lane":
            n.end_lane=clampi(int(value),0,SynkChart.MAX_LANE)
            if n.path.size()>=2: n.path[-1].lane=float(n.end_lane)
        "direction": n.direction=int(value)
    game.refresh_editor()

func duplicate_range(at_playhead: bool = false) -> void:
    var timeline=game.timeline
    if not timeline.range_active or timeline.range_indices.is_empty(): game.tell("Select a range containing notes first."); return
    var span=float(timeline.range_end)-float(timeline.range_start)
    if span<=.001: return
    var destination=SynkChart.snap(game.cursor,game.chart_bpm(),game.snap_division,game.chart_offset()) if at_playhead else float(timeline.range_end)
    var offset=destination-float(timeline.range_start)
    var copies: Array=[]
    for i in timeline.range_indices:
        var n: Dictionary=game.document.notes[i].duplicate(true)
        n.time=float(n.time)+offset
        if n.time<0 or float(n.time)+float(n.duration)>game.length()+.001:
            game.tell("This passage does not fit before the end of the song."); return
        copies.append(n)
    game.stop_audition(); game.document.checkpoint()
    game.space_authored_notes(copies,game.document.notes)
    game.document.notes.append_array(copies)
    game.document.selected=-1
    if timeline.picked: timeline.set_picks(range(game.document.notes.size()-copies.size(),game.document.notes.size()))
    else: timeline.range_start=destination; timeline.range_end=destination+span
    timeline.reveal_time(destination); timeline.update_range()
    game.tell("Duplicated %d notes." % copies.size())

# quiet: the quick bar's one-tap steps say nothing when they work.
func transform_range(operation: String,amount: float=0,quiet: bool=false) -> bool:
    var timeline=game.timeline; timeline.collect_range()
    if not timeline.range_active or timeline.range_indices.is_empty(): game.tell("Select a range containing notes first."); return false
    if not transform_notes(timeline.range_indices,operation,amount,float(timeline.range_end)-float(timeline.range_start)): return false
    if operation=="time" and not timeline.picked: timeline.range_start+=amount; timeline.range_end+=amount
    timeline.update_range(); game.refresh_editor()
    if not quiet: game.tell("Range transformed.")
    return true
# mirror, time (seconds), lane (lanes) or repeat (times, `span` seconds apart) on these notes, all or nothing.
func transform_notes(indices: Array,operation: String,amount: float,span: float) -> bool:
    var changes: Array=[]
    var repeats=roundi(amount) if operation=="repeat" else 1
    if operation not in ["mirror","time","lane","repeat"] or repeats<1 or repeats>16: return false
    if operation in ["time","lane"] and is_zero_approx(amount): return false
    for repeat in repeats:
        for index in indices:
            var n: Dictionary=game.document.notes[index].duplicate(true)
            if operation=="mirror":
                n.lane=SynkChart.MAX_LANE-int(n.lane); n.end_lane=SynkChart.MAX_LANE-int(n.end_lane)
                for p in n.path: p.lane=SynkChart.MAX_LANE-float(p.lane)
                if n.kind=="flick" and int(n.direction) in [1,3]: n.direction=4-int(n.direction)
            elif operation=="lane":
                n.lane+=roundi(amount); n.end_lane+=roundi(amount)
                for p in n.path: p.lane+=roundi(amount)
            elif operation=="time": n.time+=amount
            else: n.time+=span*(repeat+1)
            if float(n.time)<0 or float(n.time)+float(n.duration)>game.length()+.001 or int(n.lane)<0 or int(n.lane)>SynkChart.MAX_LANE or int(n.end_lane)<0 or int(n.end_lane)>SynkChart.MAX_LANE:
                game.tell("Transform would move notes outside the song or lanes. Nothing changed."); return false
            for p in n.path:
                if float(p.lane)<0 or float(p.lane)>SynkChart.MAX_LANE: game.tell("Slide path would leave the highway. Nothing changed."); return false
            changes.append(n)
    game.stop_audition(); game.document.checkpoint()
    if operation=="repeat":
        game.space_authored_notes(changes,game.document.notes)
        game.document.notes.append_array(changes)
    else:
        for i in indices.size(): game.document.notes[indices[i]]=changes[i]
    return true

func delete_selection() -> void:
    if game.timeline.range_active:
        game.timeline.collect_range()
        if game.timeline.range_indices.is_empty(): return
        game.document.checkpoint()
        for i in range(game.timeline.range_indices.size()-1,-1,-1):
            game.document.notes.remove_at(game.timeline.range_indices[i])
        if game.timeline.picked: game.timeline.clear_range()
        game.timeline.update_range()
    else:
        game.document.delete(); game.refresh_editor()

func copy_range() -> void:
    var timeline=game.timeline
    timeline.collect_range()
    if not timeline.range_active or timeline.range_indices.is_empty():
        game.tell("Select a range containing notes first."); return
    range_clipboard=[]; clipboard_picked=false
    clipboard_span=float(timeline.range_end)-float(timeline.range_start)
    for i in timeline.range_indices:
        var note: Dictionary=game.document.notes[i].duplicate(true)
        note.time=float(note.time)-float(timeline.range_start)
        range_clipboard.append(note)
    set_tool("select")
    game.refresh_editor()
    game.tell("Copied %d notes." % range_clipboard.size())

func paste_range() -> void:
    if range_clipboard.is_empty(): game.tell("Copy a range first."); return
    var destination=SynkChart.snap(game.cursor,game.chart_bpm(),game.snap_division,game.chart_offset())
    var copies: Array=[]
    for source in range_clipboard:
        var note: Dictionary=source.duplicate(true)
        note.time=float(note.time)+destination
        if float(note.time)<0 or float(note.time)+float(note.duration)>game.length()+.001:
            game.tell("Copied notes do not fit before the end of the song."); return
        copies.append(note)
    game.stop_audition(); game.document.checkpoint()
    game.space_authored_notes(copies,game.document.notes)
    game.document.notes.append_array(copies); game.document.selected=-1
    if clipboard_picked:
        game.timeline.clear_range(); set_tool("box")
        game.timeline.set_picks(range(game.document.notes.size()-copies.size(),game.document.notes.size()))
        game.timeline.reveal_time(destination); game.refresh_editor()
        game.tell("Pasted %d notes." % copies.size()); return
    if game.timeline.picked: game.timeline.clear_range()
    game.timeline.range_active=true
    game.timeline.range_start=destination; game.timeline.range_end=destination+clipboard_span
    game.timeline.reveal_time(destination)
    set_tool("range"); game.timeline.update_range()
    game.tell("Pasted %d notes." % copies.size())
