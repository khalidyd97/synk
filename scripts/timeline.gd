extends Control

var game: Control
var view_start=0.0
var window_start=0.0
var dragging=false
var note_drag=false
var drag_checkpoint=false
var shape_point=-1
var tail_drag=false
var pending_create=false
var pending_shape=false
var press_point=Vector2.ZERO
var grab_offset=0.0
var pan_origin=0.0
var touches: Dictionary={}
var multi_touch=false
var range_active=false
var range_anchor=0.0
var range_start=0.0
var range_end=0.0
var range_indices: Array[int]=[]
var last_pointer=Vector2.ZERO
var touch_range_snapshot: Dictionary={}
var group_mode=false
var group_drag=false
var group_sources: Array=[]
var group_start=0.0
var group_end=0.0
var selection_locked=false
var selection_count=0
var selection_gap=0.0
var selection_span=0.0
const HANDLE_RADIUS=36.0
const Glyphs=preload("res://scripts/editor_glyphs.gd")
const WAVE=100.0      # the waveform strip's width, left of the bar numbers
const HEAD=42.0       # the lane numbers' row
const DRAG_FROM=10.0  # a finger must travel this far before a note follows it
var wave: Node        # editor_wave.gd
# Picked notes (the BOX tool): any set of notes, not a stretch of time. range_active is on as well, so
# copy, paste, move, mirror and delete work on them just as on a passage.
var picked=false
var box_drag=false
var box_from=Vector2.ZERO    # x lane, y time
var box_to=Vector2.ZERO
var pending_pick=-1          # the note a tap in the BOX tool adds or drops
var pending_body=-1          # the hold or slide a tap on its body selects
var loupe: Loupe

func _ready() -> void:
    clip_contents=true
    mouse_filter=Control.MOUSE_FILTER_STOP
    loupe=Loupe.new(); loupe.timeline=self; add_child(loupe)
func grid() -> Rect2: return Rect2(WAVE+62,HEAD,maxf(10,size.x-WAVE-66),maxf(10,size.y-HEAD-4))
func lane_width() -> float: return grid().size.x/SynkChart.LANES
func head_size() -> Vector2:
    var beat_height=60.0/float(game.chart_bpm())/game.zoom_seconds*grid().size.y
    return Vector2(lane_width()*.86,clampf(minf(lane_width()*.25,beat_height*.3),12,28))
# The note whose head is under the finger, or -1. The whole lane's width counts.
func note_at(point: Vector2) -> int:
    var nearest=-1; var best=1.0; var reach=Vector2(lane_width()*.55,maxf(26,head_size().y))
    for i in game.document.notes.size():
        var n: Dictionary=game.document.notes[i]
        var away=(Vector2(lane_x(float(n.lane)),time_y(float(n.time)))-point).abs()/reach
        if away.x>1 or away.y>1: continue
        var distance=away.x*.5+away.y*.5
        if distance<best: best=distance; nearest=i
    return nearest
# The hold or slide whose body is under the finger, or -1.
func body_at(point: Vector2) -> int:
    var at=point_time(point)
    for i in range(game.document.notes.size()-1,-1,-1):
        var n: Dictionary=game.document.notes[i]
        if float(n.duration)<=0 or at<float(n.time) or at>float(n.time)+float(n.duration): continue
        if absf(point.x-lane_x(SynkChart.lane_at(n,at)))<=lane_width()*.4: return i
    return -1
func start_time() -> float: return view_start
func lane_x(value: float) -> float: return grid().position.x+(value+.5)*grid().size.x/SynkChart.LANES
func time_y(time: float) -> float: return grid().position.y+(time-view_start)/game.zoom_seconds*grid().size.y
func point_time(point: Vector2) -> float: return clampf(view_start+(point.y-grid().position.y)/grid().size.y*game.zoom_seconds,0,game.length())
func lane(x: float) -> int: return clampi(int((x-grid().position.x)/grid().size.x*SynkChart.LANES),0,SynkChart.MAX_LANE)
func free_lane(x: float) -> float:
    var value=clampf((x-grid().position.x)/grid().size.x*SynkChart.LANES-.5,0,SynkChart.MAX_LANE)
    return roundf(value) if absf(value-roundf(value))<.18 else value
func limit_view() -> void: view_start=clampf(view_start,0,maxf(0,game.length()-game.zoom_seconds*.6))
func reveal_time(time: float) -> void:
    if time<view_start or time>view_start+game.zoom_seconds: view_start=maxf(0,time-game.zoom_seconds*.3)
    limit_view()
func zoom_by(factor: float) -> void:
    var anchor=game.cursor
    var fraction=(anchor-view_start)/game.zoom_seconds
    game.zoom_seconds=clampf(game.zoom_seconds*factor,1,64)
    view_start=anchor-fraction*game.zoom_seconds; limit_view(); queue_redraw()
func selected_slide() -> Dictionary:
    var n: Dictionary=game.document.selection()
    return n if not n.is_empty() and n.kind=="slide" else {}
func begin_shape(point: Vector2, allow_insert: bool = true) -> bool:
    var n=selected_slide()
    if n.is_empty(): return false
    var path: Array=n.path if n.path.size()>=2 else [{"offset":0.0,"lane":float(n.lane)},{"offset":float(n.duration),"lane":float(n.end_lane)}]
    for i in path.size():
        var handle=Vector2(lane_x(float(path[i].lane)),time_y(float(n.time)+float(path[i].offset)))
        if handle.distance_to(point)<=HANDLE_RADIUS:
            if i==path.size()-1: tail_drag=true; return true
            if i==0: return false
            n.path=path; shape_point=i; return true
    if not allow_insert: return false
    var at=point_time(point)
    var offset=at-float(n.time)
    if offset<=.03 or offset>=float(n.duration)-.03: return false
    if absf(lane_x(SynkChart.lane_at(n,at))-point.x)>maxf(HANDLE_RADIUS,lane_width()*.4): return false
    game.document.checkpoint(); drag_checkpoint=true; n.path=path
    var insert_at=1
    while insert_at<n.path.size() and float(n.path[insert_at].offset)<offset: insert_at+=1
    n.path.insert(insert_at,{"offset":offset,"lane":SynkChart.lane_at(n,at)})
    SynkChart.sync_connectors(n)
    shape_point=insert_at
    return true
func move_shape(point: Vector2) -> void:
    var n=selected_slide()
    if n.is_empty() or shape_point<0 or shape_point>=n.path.size(): return
    if not drag_checkpoint: game.document.checkpoint(); drag_checkpoint=true
    var at=SynkChart.snap(point_time(point),game.chart_bpm(),game.snap_division,game.chart_offset())
    n.path[shape_point].offset=clampf(at-float(n.time),float(n.path[shape_point-1].offset)+.01,float(n.path[shape_point+1].offset)-.01)
    n.path[shape_point].lane=free_lane(point.x)
    SynkChart.sync_connectors(n)
    game.document.dirty=true; game.refresh_editor()
func _process(delta: float) -> void:
    if not is_visible_in_tree(): return
    if dragging and (box_drag or (game.editor_tool=="range" and not group_drag)):
        var edge_direction=-1.0 if last_pointer.y<grid().position.y+24 else (1.0 if last_pointer.y>grid().end.y-24 else 0.0)
        if edge_direction!=0:
            view_start+=edge_direction*delta*game.zoom_seconds*.6; limit_view()
            move_pointer(last_pointer)
    # While the song plays the grid runs along under a still playhead, a third of the way down.
    if game.audio.playing and not dragging and touches.is_empty():
        if game.cursor>view_start+game.zoom_seconds*.35 or game.cursor<view_start:
            view_start=maxf(0,game.cursor-game.zoom_seconds*.35); limit_view()
    loupe.follow()
    queue_redraw()
func _gui_input(event: InputEvent) -> void:
    if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device==-1: return
    if event is InputEventScreenTouch:
        if event.pressed:
            touches[event.index]=event.position
            if touches.size()==1:
                touch_range_snapshot={"active":range_active,"start":range_start,"end":range_end}
                begin(event.position)
            else:
                multi_touch=true; dragging=false; pending_create=false; pending_shape=false
                box_drag=false; pending_pick=-1; pending_body=-1
                if group_drag: finish_group_drag()
                if game.editor_tool=="range" and not touch_range_snapshot.is_empty():
                    range_active=touch_range_snapshot.active; range_start=touch_range_snapshot.start; range_end=touch_range_snapshot.end
                    update_range()
        else:
            if not multi_touch and dragging: finish(event.position)
            touches.erase(event.index)
            if touches.is_empty(): multi_touch=false
    elif event is InputEventScreenDrag:
        if multi_touch and touches.size()>=2:
            var before=touches.values()
            var center_before=(before[0]+before[1])*.5
            var distance_before=maxf(10,before[0].distance_to(before[1]))
            var anchor=point_time(center_before)
            touches[event.index]=event.position
            var after=touches.values()
            var center_after=(after[0]+after[1])*.5
            var distance_after=maxf(10,after[0].distance_to(after[1]))
            game.zoom_seconds=clampf(game.zoom_seconds*distance_before/distance_after,1,64)
            view_start=anchor-(center_after.y-grid().position.y)/grid().size.y*game.zoom_seconds
            limit_view()
        elif dragging:
            touches[event.index]=event.position; move_pointer(event.position)
    elif event is InputEventMouseButton:
        if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
            var direction=-1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1
            if event.ctrl_pressed: zoom_by(.8 if direction<0 else 1.25)
            else: view_start+=direction*game.zoom_seconds*.12; limit_view()
        elif event.button_index==MOUSE_BUTTON_LEFT:
            if event.pressed: begin(event.position)
            elif dragging: finish(event.position)
    elif event is InputEventMouseMotion and dragging: move_pointer(event.position)
    accept_event()
func begin(point: Vector2) -> void:
    if not grid().has_point(point): return
    game.stop_audition()
    dragging=true; note_drag=false; tail_drag=false; pending_create=false; pending_shape=false; shape_point=-1; drag_checkpoint=false
    press_point=point; pan_origin=view_start; window_start=view_start
    last_pointer=point
    if game.editor_tool=="range" and range_active and group_mode:
        collect_range()
        if not range_indices.is_empty():
            group_drag=true; group_sources=[]; group_start=range_start; group_end=range_end
            for index in range_indices: group_sources.append(game.document.notes[index].duplicate(true))
            return
    pending_pick=-1; pending_body=-1; box_drag=false
    if game.editor_tool=="box":
        pending_pick=note_at(point)
        if pending_pick<0:
            box_drag=true; box_from=Vector2(box_lane(point.x),point_time(point)); box_to=box_from
        game.document.selected=-1; game.refresh_editor(); return
    if game.editor_tool=="range":
        selection_locked=false
        range_active=true
        range_anchor=SynkChart.snap(point_time(point),game.chart_bpm(),game.snap_division,game.chart_offset())
        range_start=range_anchor; range_end=range_anchor
        game.document.selected=-1
        update_range(); return
    range_active=false; picked=false; range_indices.clear()
    if game.editor_tool=="select":
        var selected: Dictionary=game.document.selection()
        if not selected.is_empty() and selected.kind in ["hold","slide"]:
            var tail=Vector2(lane_x(float(selected.end_lane)),time_y(float(selected.time)+float(selected.duration)))
            var start=Vector2(lane_x(float(selected.lane)),time_y(float(selected.time)))
            if tail.distance_to(point)<=HANDLE_RADIUS and tail.distance_to(point)<start.distance_to(point): tail_drag=true; return
        if begin_shape(point,false): game.refresh_editor(); return
    var nearest=note_at(point)
    if nearest>=0:
        game.document.selected=nearest; note_drag=true
        grab_offset=point_time(point)-float(game.document.selection().time)
    elif game.editor_tool!="select": pending_create=true
    else:
        var selected=selected_slide()
        var at=point_time(point)
        pending_shape=not selected.is_empty() and at>float(selected.time)+.03 and at<float(selected.time)+float(selected.duration)-.03 and absf(point.x-lane_x(SynkChart.lane_at(selected,at)))<=maxf(HANDLE_RADIUS,lane_width()*.4)
        # A hold's or slide's body selects it on a tap; a drag that starts there still scrolls.
        if not pending_shape:
            pending_body=body_at(point)
            if pending_body<0: game.document.selected=-1
    game.refresh_editor()
func create_note(point: Vector2) -> void:
    var time=SynkChart.snap(point_time(point),game.chart_bpm(),game.snap_division,game.chart_offset())
    var n=SynkChart.note(minf(time,game.length()-.01),lane(point.x),game.editor_tool)
    if n.kind in ["hold","slide"]: n.duration=minf(60.0/game.chart_bpm(),game.length()-float(n.time))
    game.document.checkpoint(); drag_checkpoint=true
    game.space_authored_notes([n],game.document.notes)
    game.document.notes.append(n); game.document.selected=game.document.notes.size()-1
    # Held on after placing: a hold or slide is drawn out, a tap or flick keeps following the finger.
    pending_create=false; tail_drag=n.kind in ["hold","slide"]; note_drag=not tail_drag; grab_offset=0
    game.refresh_editor()
func move_pointer(point: Vector2) -> void:
    last_pointer=point
    if group_drag:
        move_group(point); return
    if box_drag:
        box_to=Vector2(box_lane(point.x),point_time(point)); queue_redraw(); return
    if pending_pick>=0:
        if point.distance_to(press_point)<DRAG_FROM: return
        # Dragging a picked note takes all of them along; dragging another one picks just that.
        if not (picked and range_indices.has(pending_pick)): set_picks([pending_pick])
        pending_pick=-1; group_drag=true; group_sources=[]; group_start=range_start; group_end=range_end
        for index in range_indices: group_sources.append(game.document.notes[index].duplicate(true))
        move_group(point); return
    if game.editor_tool=="range" and range_active:
        var at=SynkChart.snap(point_time(point),game.chart_bpm(),game.snap_division,game.chart_offset())
        range_start=minf(at,range_anchor); range_end=maxf(at,range_anchor)
        update_range(); return
    if pending_shape:
        if point.distance_to(press_point)<8: return
        pending_shape=false
        if begin_shape(press_point): move_shape(point); return
    if shape_point>=0: move_shape(point); return
    if pending_create:
        if press_point.distance_to(point)<8: return
        create_note(press_point)
    if note_drag or tail_drag:
        if not drag_checkpoint and point.distance_to(press_point)<DRAG_FROM: return
        if not drag_checkpoint: game.document.checkpoint(); drag_checkpoint=true
        var n: Dictionary=game.document.selection()
        if n.is_empty(): return
        var time=SynkChart.snap(point_time(point),game.chart_bpm(),game.snap_division,game.chart_offset())
        if tail_drag:
            var duration=clampf(time-float(n.time),.05,maxf(.05,game.length()-float(n.time)))
            var old_duration=maxf(.001,float(n.duration))
            if n.has("checkpoints"):
                for i in n.checkpoints.size(): n.checkpoints[i]=float(n.checkpoints[i])*duration/old_duration
            if n.kind=="slide" and n.path.size()>=2:
                var old=maxf(.001,float(n.duration))
                for p in n.path: p.offset=float(p.offset)*duration/old
                n.path[-1].lane=float(lane(point.x))
            n.duration=duration
            n.end_lane=lane(point.x) if n.kind=="slide" else int(n.lane)
        else: game.document.move_note(SynkChart.snap(point_time(point)-grab_offset,game.chart_bpm(),game.snap_division,game.chart_offset()),lane(point.x),game.length())
        game.refresh_editor()
    else:
        view_start=pan_origin-(point.y-press_point.y)/grid().size.y*game.zoom_seconds; limit_view()
func finish(point: Vector2) -> void:
    if group_drag:
        move_group(point); finish_group_drag(); dragging=false; game.refresh_editor(); return
    if pending_pick>=0 or box_drag:
        finish_box(point); return
    if game.editor_tool=="range" and range_active:
        move_pointer(point)
        if range_end-range_start<.01:
            range_end=minf(game.length(),range_start+(60.0/game.chart_bpm()/maxi(1,game.snap_division)))
        dragging=false; update_range(); return
    if pending_shape: begin_shape(press_point)
    elif pending_create: create_note(press_point)
    elif not note_drag and not tail_drag and shape_point<0 and point.distance_to(press_point)<DRAG_FROM:
        if pending_body>=0: game.document.selected=pending_body
        else: game.seek_to(point_time(point))
    pending_body=-1
    dragging=false; pending_create=false; pending_shape=false; shape_point=-1; tail_drag=false
    game.refresh_editor()

func box_lane(x: float) -> float: return clampf((x-grid().position.x)/lane_width()-.5,-.5,SynkChart.MAX_LANE+.5)
func finish_box(point: Vector2) -> void:
    dragging=false
    if box_drag:
        box_drag=false; box_to=Vector2(box_lane(point.x),point_time(point))
        var found: Array[int]=[]
        if point.distance_to(press_point)>=DRAG_FROM:
            var low=box_from.min(box_to); var high=box_from.max(box_to)
            for i in game.document.notes.size():
                var n: Dictionary=game.document.notes[i]
                if float(n.lane)>=low.x-.3 and float(n.lane)<=high.x+.3 and float(n.time)>=low.y and float(n.time)<=high.y: found.append(i)
        set_picks(found)
    else:
        var now: Array=range_indices.duplicate() if picked else []
        if now.has(pending_pick): now.erase(pending_pick)
        else: now.append(pending_pick)
        pending_pick=-1; set_picks(now)
    game.refresh_editor()
# Selects exactly these notes. A copy placed after them starts on the next whole beat.
func set_picks(indices: Array) -> void:
    var kept: Array[int]=[]
    for i in indices: if i>=0 and i<game.document.notes.size(): kept.append(int(i))
    kept.sort()
    if kept.is_empty(): clear_range(); return
    group_mode=false; selection_locked=false; picked=true; range_active=true; range_indices=kept
    var first=INF; var last=0.0
    for i in kept:
        var n: Dictionary=game.document.notes[i]
        first=minf(first,float(n.time)); last=maxf(last,float(n.time)+float(n.duration))
    var beat=60.0/float(game.chart_bpm())
    range_start=first; range_end=minf(game.length(),first+maxf(1.0,ceilf((last-first+.001)/beat))*beat)
    game.document.selected=-1; queue_redraw()
# What the selection covers on the grid, or an empty rectangle.
func selection_rect() -> Rect2:
    var chosen: Array=range_indices if range_active else ([game.document.selected] if not game.document.selection().is_empty() else [])
    var found=Rect2()
    for i in chosen:
        if i>=game.document.notes.size(): continue
        var n: Dictionary=game.document.notes[i]; var half=head_size()*.5
        var top=Vector2(lane_x(float(n.lane)),time_y(float(n.time)))
        var area=Rect2(top-half,half*2)
        if float(n.duration)>0: area=area.expand(Vector2(lane_x(float(n.end_lane)),time_y(float(n.time)+float(n.duration))))
        found=area if not found.has_area() else found.merge(area)
    return found

func collect_range() -> void:
    if group_drag: return
    if picked:
        var kept: Array[int]=[]; var earliest=INF
        for index in range_indices:
            if index<game.document.notes.size(): kept.append(index); earliest=minf(earliest,float(game.document.notes[index].time))
        if kept.is_empty(): clear_range(); return
        var span=range_end-range_start
        range_indices=kept; range_start=earliest; range_end=minf(game.length(),earliest+span); return
    if selection_locked and selection_count==game.document.notes.size() and not range_indices.is_empty():
        var first=INF
        for index in range_indices: first=minf(first,float(game.document.notes[index].time))
        range_start=maxf(0,first-selection_gap); range_end=minf(game.length(),range_start+selection_span)
        return
    selection_locked=false
    range_indices.clear()
    for i in game.document.notes.size():
        var time=float(game.document.notes[i].time)
        if time>=range_start-.001 and time<range_end-.001: range_indices.append(i)

func update_range() -> void:
    collect_range()
    game.refresh_editor(); queue_redraw()

func clear_range() -> void:
    range_active=false; picked=false; box_drag=false; pending_pick=-1; range_indices.clear(); group_mode=false; group_drag=false; selection_locked=false; group_sources.clear(); queue_redraw()

func toggle_group_move() -> void:
    if not range_active or range_indices.is_empty(): return
    group_mode=not group_mode; game.refresh_editor()

func move_group(point: Vector2) -> void:
    if group_sources.is_empty() or point.distance_to(press_point)<8: return
    var seconds=(point.y-press_point.y)/grid().size.y*game.zoom_seconds
    if game.snap_division>0: seconds=snappedf(seconds,60.0/float(game.chart_bpm())/game.snap_division)
    var lanes=roundi((point.x-press_point.x)/(grid().size.x/SynkChart.LANES))
    var earliest=group_start; var latest=group_end; var left=INF; var right=-INF
    for n in group_sources:
        earliest=minf(earliest,float(n.time)); latest=maxf(latest,float(n.time)+float(n.duration))
        left=minf(left,minf(float(n.lane),float(n.end_lane))); right=maxf(right,maxf(float(n.lane),float(n.end_lane)))
        for p in n.path: left=minf(left,float(p.lane)); right=maxf(right,float(p.lane))
    seconds=clampf(seconds,-earliest,maxf(-earliest,game.length()-latest))
    lanes=clampi(lanes,ceili(-left),floori(SynkChart.MAX_LANE-right))
    if is_zero_approx(seconds) and lanes==0 and not drag_checkpoint: return
    if not drag_checkpoint: game.document.checkpoint(); drag_checkpoint=true
    for i in range_indices.size():
        var n: Dictionary=group_sources[i].duplicate(true)
        n.time+=seconds; n.lane+=lanes; n.end_lane+=lanes
        for p in n.path: p.lane+=lanes
        game.document.notes[range_indices[i]]=n
    range_start=group_start+seconds; range_end=group_end+seconds
    game.document.dirty=true; game.refresh_editor()

func finish_group_drag() -> void:
    group_drag=false; selection_locked=true; selection_count=game.document.notes.size()
    var first=INF
    for index in range_indices: first=minf(first,float(game.document.notes[index].time))
    selection_gap=first-range_start; selection_span=range_end-range_start
    group_sources.clear()

# Where the grid's times and lanes fall on a canvas: the timeline itself, or the magnifier over it.
class View:
    var area: Rect2
    var start=0.0        # the time at the area's top
    var scale=100.0      # pixels a second
    var first_lane=0.0   # the lane at the area's left edge
    var lane_w=80.0
    var head=Vector2(70,20)
    func x(lane: float) -> float: return area.position.x+(lane-first_lane+.5)*lane_w
    func y(time: float) -> float: return area.position.y+(time-start)*scale
    func end() -> float: return start+area.size.y/scale

func _draw() -> void:
    draw_rect(Rect2(Vector2.ZERO,size),Color("111215"))
    if game==null: return
    var view=View.new(); view.area=grid(); view.start=view_start; view.scale=view.area.size.y/game.zoom_seconds
    view.lane_w=lane_width(); view.head=head_size()
    var font=preload("res://scripts/arcade_style.gd").sans(600)
    for i in SynkChart.LANES:
        draw_string(font,Vector2(lane_x(i)-30,30),str(i+1),HORIZONTAL_ALIGNMENT_CENTER,60,22,Color("f4f1ea") if i==6 else Color("a5a19a"))
    draw_wave(self,view,Rect2(4,view.area.position.y,WAVE-8,view.area.size.y))
    draw_grid(self,view,true)
    draw_notes(self,view,true)
    if box_drag:
        var a=Vector2(view.x(box_from.x),view.y(box_from.y)); var b=Vector2(view.x(box_to.x),view.y(box_to.y))
        var box=Rect2(a.min(b),(a-b).abs())
        draw_rect(box,Color(1,1,1,.08)); draw_rect(box,Color("f4f1ea"),false,2)
    draw_marks(view,font)
    var playhead=time_y(game.cursor)
    if playhead>=view.area.position.y and playhead<=view.area.end.y:
        draw_line(Vector2(4,playhead),Vector2(view.area.end.x,playhead),Color("ffe699"),3,true)
        draw_colored_polygon(PackedVector2Array([Vector2(view.area.position.x-14,playhead-9),Vector2(view.area.position.x,playhead),Vector2(view.area.position.x-14,playhead+9)]),Color("ffe699"))
    if game.document.notes.is_empty() and not game.audio.playing:
        var middle=view.area.get_center()
        draw_string(font,Vector2(view.area.position.x,middle.y-12),"No notes yet",HORIZONTAL_ALIGNMENT_CENTER,view.area.size.x,34,Color("f4f1ea"))
        draw_string(font,Vector2(view.area.position.x,middle.y+30),"Pick a note type on the left and tap a lane, or press Record and play along.",HORIZONTAL_ALIGNMENT_CENTER,view.area.size.x,24,Color("a5a19a"))

# How loud the song is, growing towards the grid; sharp rises (drums, new words) light up.
func draw_wave(canvas: CanvasItem,view: View,strip: Rect2) -> void:
    canvas.draw_rect(strip,Color(1,1,1,.035))
    var fine=wave!=null and not wave.level.is_empty()
    if not fine and game.waveform.is_empty(): return
    var loudest=.001
    if not fine: for peak in game.waveform: loudest=maxf(loudest,peak)
    var row=3.0; var y=0.0
    while y<strip.size.y:
        var at=view.start+(strip.position.y+y-view.area.position.y)/view.scale
        var found=Vector2.ZERO
        if at>=0 and at<game.length():
            if fine: found=wave.between(at,at+row/view.scale)
            else: found.x=sqrt(game.waveform[clampi(int(at/game.length()*game.waveform.size()),0,game.waveform.size()-1)]/loudest)
        var strong=clampf((found.y-.3)*2.0,0,1)
        var wide=maxf(1.0,found.x*strip.size.x)
        canvas.draw_rect(Rect2(strip.end.x-wide,strip.position.y+y,wide,row-.6),Color(.33,.62,.72,.6).lerp(Color("ffffff"),strong))
        y+=row

func draw_grid(canvas: CanvasItem,view: View,labels: bool) -> void:
    var area=view.area; var font=preload("res://scripts/arcade_style.gd").sans(500)
    for i in SynkChart.LANES:
        var left=maxf(area.position.x,view.x(i-.5)); var right=minf(area.end.x,view.x(i+.5))
        if right<=left: continue
        if i%2==0: canvas.draw_rect(Rect2(left,area.position.y,right-left,area.size.y),Color(1,1,1,.028))
        canvas.draw_line(Vector2(left,area.position.y),Vector2(left,area.end.y),Color(1,1,1,.07),1)
    if game.loop_enabled:
        var a=clampf(view.y(game.loop_a),area.position.y,area.end.y); var b=clampf(view.y(game.loop_b),area.position.y,area.end.y)
        canvas.draw_rect(Rect2(area.position.x,a,area.size.x,maxf(0,b-a)),Color(.37,.89,.63,.07))
        for y in [a,b]: canvas.draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color(.37,.89,.63,.55),2)
    if range_active and not picked:
        var a=clampf(view.y(range_start),area.position.y,area.end.y); var b=clampf(view.y(range_end),area.position.y,area.end.y)
        canvas.draw_rect(Rect2(area.position.x,a,area.size.x,maxf(0,b-a)),Color(1,1,1,.09))
        for y in [a,b]: canvas.draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color("f4f1ea"),2,true)
    var beat=60.0/float(game.chart_bpm()); var step=beat/maxi(1,game.snap_division)
    if step*view.scale<9: step=beat
    while step*view.scale<9: step*=4
    var offset=game.chart_offset()
    var index=ceili((view.start-offset)/step)
    var last=minf(game.length(),view.end())
    while offset+index*step<=last:
        var at=offset+index*step; index+=1
        var y=view.y(at); var beats=(at-offset)/beat
        var is_beat=absf(beats-roundf(beats))<.001
        var measure=is_beat and posmod(roundi(beats),4)==0
        canvas.draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color(1,1,1,.42 if measure else (.2 if is_beat else .075)),2 if measure else 1)
        if not labels or not is_beat: continue
        var bar=floori(roundf(beats)/4)+1
        if measure: canvas.draw_string(font,Vector2(area.position.x-60,y+8),str(bar),HORIZONTAL_ALIGNMENT_RIGHT,44,24,Color("f4f1ea"))
        elif beat*view.scale>34: canvas.draw_string(font,Vector2(area.position.x-60,y+6),"%d.%d"%[bar,posmod(roundi(beats),4)+1],HORIZONTAL_ALIGNMENT_RIGHT,44,18,Color("8a867f"))

func draw_notes(canvas: CanvasItem,view: View,full: bool) -> void:
    var chosen: Dictionary={}
    if range_active: for i in range_indices: chosen[i]=true
    if game.document.selected>=0: chosen[game.document.selected]=true
    var marked=game.recorder!=null and not game.recorder.highlights.is_empty()
    var playing=game.audio.playing; var last=view.end()+30/view.scale; var first=view.start-20/view.scale
    var i=-1
    for n: Dictionary in game.document.notes:
        i+=1
        var time: float=n.time
        if time>last: continue
        var finish_at: float=time+n.duration
        if finish_at<first: continue
        var selected=chosen.has(i)
        var color=Glyphs.color_of(n)
        if marked and game.recorder.highlights.has(JSON.stringify(n)): color=Color("ffe699")
        var at=Vector2(view.x(float(n.lane)),view.y(time))
        # A note lights up as the playhead crosses it, and a hold or slide stays lit until it ends.
        var flash=0.0
        if playing and game.cursor>=time: flash=clampf(1.0-(game.cursor-time)/.28,0,1)
        var sounding=playing and game.cursor>=time and game.cursor<finish_at
        if float(n.duration)>0: draw_body(canvas,view,n,color,selected,sounding)
        if at.y<view.area.position.y-2: continue
        if selected: Glyphs.bar(canvas,Rect2(at-view.head*.5-Vector2(6,6),view.head+Vector2(12,12)),Color.WHITE,view.head.y*.5+6)
        if selected: Glyphs.bar(canvas,Rect2(at-view.head*.5-Vector2(3,3),view.head+Vector2(6,6)),Color("111215"),view.head.y*.5+3)
        Glyphs.head(canvas,str(n.kind),at,view.head,color,flash)
        var wild_mark=SynkWildScenes.of(n)
        if full and wild_mark!="": draw_wild_star(at+Vector2(view.head.x*.5-6,-view.head.y*.5-4),10.0,SynkWildScenes.TINTS[wild_mark])

# A slide's drawn line as (lane, 0..1 of its length), kept until the slide changes and without the points
# that lie on a straight stretch: every slide's full curve on every frame made a busy chart slow.
var slide_cache: Dictionary={}
func slide_line(n: Dictionary,parts: int) -> PackedVector2Array:
    var key=[n.lane,n.end_lane,n.duration,n.path,parts].hash()
    if slide_cache.has(key): return slide_cache[key]
    if slide_cache.size()>600: slide_cache.clear()
    var steps: Array=range(parts+1).map(func(part): return float(part)/parts)
    for point in n.path: steps.append(clampf(float(point.offset)/float(n.duration),0,1))   # corners stay exact
    steps.sort()
    var line=PackedVector2Array()
    for along in steps:
        var spot=Vector2(SynkChart.lane_at(n,float(n.time)+float(n.duration)*along),along)
        if not line.is_empty() and spot.y-line[-1].y<.0001: continue
        if line.size()>1:
            var a=line[-2]; var b=line[-1]
            if absf(lerpf(a.x,spot.x,(b.y-a.y)/(spot.y-a.y))-b.x)<.002: line[-1]=spot; continue
        line.append(spot)
    slide_cache[key]=line
    return line

func draw_body(canvas: CanvasItem,view: View,n: Dictionary,color: Color,selected: bool,sounding: bool) -> void:
    var time=float(n.time); var finish_at=time+float(n.duration)
    var fill=Color(color,.62 if sounding else (.42 if selected else .28)); var low=view.area.position.y; var high=view.area.end.y
    var end=Vector2(view.x(float(n.end_lane) if n.kind=="slide" else float(n.lane)),view.y(finish_at))
    if n.kind!="slide":
        var half=view.head.x*.3; var top=clampf(view.y(time),low,high); var bottom=clampf(end.y,low,high)
        canvas.draw_rect(Rect2(end.x-half,top,half*2,bottom-top),fill)
        for side in [-half,half]: canvas.draw_line(Vector2(end.x+side,top),Vector2(end.x+side,bottom),Color(color,.8),2)
        if end.y>=low and end.y<=high+4: Glyphs.bar(canvas,Rect2(end-Vector2(half+6,view.head.y*.25),Vector2(half*2+12,view.head.y*.5)),color,view.head.y*.2)
    else:
        var parts=clampi(int(float(n.duration)*view.scale/9),4,60); var line=PackedVector2Array()
        var left=view.x(0); var top=view.y(time); var tall=float(n.duration)*view.scale
        for spot in slide_line(n,parts): line.append(Vector2(left+spot.x*view.lane_w,top+spot.y*tall))
        canvas.draw_polyline(line,fill,view.head.x*.24)
        canvas.draw_polyline(line,Color(color,.9),3,true)
        for p in n.path.slice(1,-1) if n.path.size()>2 else []:
            var at=Vector2(view.x(float(p.lane)),view.y(time+float(p.offset)))
            if at.y<low or at.y>high: continue
            canvas.draw_circle(at,view.head.y*(.62 if selected else .42),Color.WHITE)
            canvas.draw_circle(at,view.head.y*(.36 if selected else .24),color)
        if end.y>=low: Glyphs.bar(canvas,Rect2(end-Vector2(view.head.x*.3,view.head.y*.3),Vector2(view.head.x*.6,view.head.y*.6)),color,view.head.y*.3)
    if selected and end.y>=low: canvas.draw_arc(end,view.head.y*.95+4,0,TAU,36,Color.WHITE,2.5,true)

func draw_marks(view: View,font: Font) -> void:
    var marks: Array=[]
    for mark in [["verse2","Verse 2"],["bridge","Bridge"]]:
        var time=float(game.song.get(mark[0],-1))
        if time>=0: marks.append([time,mark[1],Color("52dfff")])
    for bookmark in game.features.bookmarks(): marks.append([float(bookmark.start),str(bookmark.name).left(24),Color("ffcd73")])
    for mark in marks:
        var y=view.y(mark[0])
        if y<view.area.position.y or y>view.area.end.y: continue
        draw_line(Vector2(view.area.position.x,y),Vector2(view.area.end.x,y),Color(mark[2],.7),2)
        draw_string(font,Vector2(view.area.position.x+8,y-8),mark[1],HORIZONTAL_ALIGNMENT_LEFT,-1,20,mark[2])

# "9.3 + 1/2" for a time: its bar and beat, and how far past the beat.
func place_text(time: float) -> String:
    var beats=(time-game.chart_offset())*float(game.chart_bpm())/60.0
    var whole=floori(beats+.001); var past=beats-whole
    var text="%d.%d"%[floori(whole/4.0)+1,posmod(whole,4)+1]
    if past<.01: return text
    for part in [2,3,4,6,8]:
        var steps=past*part
        if absf(steps-roundf(steps))<.02: return text+" + %d/%d"%[roundi(steps),part]
    return text+" + %.2f"%past

# The magnifier: while a note, its end or a slide's point is dragged, a close-up of the spot sits clear of
# the finger that hides it, with the lane, bar and beat it will land on.
class Loupe extends Control:
    const ZOOM=2.0
    const SIZE=Vector2(430,250)
    var timeline: Control
    var focus=Vector2.ZERO       # lane, time
    func _ready() -> void:
        mouse_filter=Control.MOUSE_FILTER_IGNORE; clip_contents=true; visible=false; size=SIZE; z_index=5
    func wanted() -> bool:
        var t=timeline
        return t.dragging and t.drag_checkpoint and not t.group_drag and (t.note_drag or t.tail_drag or t.shape_point>=0) and not t.game.document.selection().is_empty()
    func follow() -> void:
        visible=wanted()
        if not visible: return
        var n: Dictionary=timeline.game.document.selection()
        focus=Vector2(float(n.lane),float(n.time))
        if timeline.shape_point>=0 and timeline.shape_point<n.path.size(): focus=Vector2(float(n.path[timeline.shape_point].lane),float(n.time)+float(n.path[timeline.shape_point].offset))
        elif timeline.tail_drag: focus=Vector2(float(n.end_lane),float(n.time)+float(n.duration))
        var finger: Vector2=timeline.last_pointer
        var spot=finger-Vector2(SIZE.x*.5,SIZE.y+90)
        if spot.y<0: spot=Vector2(finger.x-SIZE.x-110 if finger.x>timeline.size.x*.5 else finger.x+110,maxf(4,finger.y-SIZE.y*.5))
        position=Vector2(clampf(spot.x,4,timeline.size.x-SIZE.x-4),clampf(spot.y,4,timeline.size.y-SIZE.y-4))
        queue_redraw()
    func _draw() -> void:
        if not visible: return
        draw_rect(Rect2(Vector2.ZERO,size),Color("1b1d22"))
        var view=View.new(); view.area=Rect2(66,46,size.x-68,size.y-48); view.lane_w=timeline.lane_width()*1.35
        view.scale=timeline.grid().size.y/timeline.game.zoom_seconds*ZOOM
        view.start=focus.y-view.area.size.y*.5/view.scale; view.first_lane=focus.x+.5-view.area.size.x*.5/view.lane_w
        view.head=timeline.head_size()*Vector2(1.35,1.35)
        timeline.draw_grid(self,view,false); timeline.draw_notes(self,view,false)
        draw_rect(Rect2(0,0,size.x,46),Color("1b1d22")); draw_rect(Rect2(0,46,66,size.y),Color("1b1d22"))
        timeline.draw_wave(self,view,Rect2(6,46,56,size.y-48))
        draw_line(Vector2(6,view.y(focus.y)),Vector2(size.x-4,view.y(focus.y)),Color(1,1,1,.55),1.5,true)
        draw_rect(Rect2(Vector2.ONE,size-Vector2(2,2)),Color("f4f1ea"),false,3)
        var font=preload("res://scripts/arcade_style.gd").sans(600)
        var lane=str(snappedf(focus.x+1,.1)) if absf(focus.x-roundf(focus.x))>.01 else str(roundi(focus.x)+1)
        draw_string(font,Vector2(16,33),"Lane "+lane+"   ·   "+timeline.place_text(focus.y),HORIZONTAL_ALIGNMENT_LEFT,size.x-32,26,Color("f4f1ea"))

func draw_wild_star(at: Vector2, radius: float, tint: Color = Color("ffd257")) -> void:
    var points=PackedVector2Array()
    for i in 10:
        var r=radius if i%2==0 else radius*.45
        var a=-PI*.5+i*PI/5.0
        points.append(at+Vector2(cos(a),sin(a))*r)
    draw_circle(at,radius*1.5,Color(tint,.22))
    draw_colored_polygon(points,tint)
