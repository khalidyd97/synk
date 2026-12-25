extends SceneTree
# The chart editor on a phone: big buttons that never overlap, picking notes with a box or by tapping them,
# the actions beside a selection, triplet and 1/32 snap, the magnifier, the fine waveform, and a tick that
# sounds exactly on each note (the mixed sound is recorded and measured).
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func _initialize() -> void: run.call_deferred()
var game
var t
func spot(i:int) -> Vector2:
	var n=game.document.notes[i]; return Vector2(t.lane_x(float(n.lane)),t.time_y(float(n.time)))
func tap(p:Vector2) -> void: t.begin(p); t.finish(p)
func drag(a:Vector2,b:Vector2) -> void: t.begin(a); t.move_pointer(b); t.finish(b)
func beats(n:Dictionary) -> float: return float(n.time)*2.0
func load_notes() -> void:
	game.document.load_notes([SynkChart.note(1,2),SynkChart.note(1.5,5),SynkChart.note(2,8,"flick"),SynkChart.note(2.5,11)])
	var h=SynkChart.note(3,4,"hold"); h.duration=1.0; game.document.notes.append(h)
	t.clear_range(); t.view_start=0; game.refresh_editor()
func buttons_in(node:Node) -> Array:
	return node.find_children("*","Button",true,false).filter(func(b): return b.is_visible_in_tree())
func check_buttons(kind:String,buttons:Array,smallest:float) -> void:
	var screen=game.studio.safe_content.get_global_rect()
	for i in buttons.size():
		var a=buttons[i].get_global_rect()
		check(a.size.y>=smallest and a.size.x>=smallest and screen.grow(1).encloses(a),"%s: \"%s\" %s is big enough and on screen"%[kind,buttons[i].text if buttons[i].text!="" else buttons[i].icon_kind,a])
		for j in range(i+1,buttons.size()): check(not a.grow(-1).intersects(buttons[j].get_global_rect().grow(-1)),kind+": buttons do not overlap")
func run() -> void:
	root.size=Vector2i(1950,900)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game);await process_frame;await process_frame
	game.stage_intro_enabled=false;game.set_mode("editor");game.document.settings.bpm=120.0;game.document.settings["beat_offset"]=0.0;game.zoom_seconds=6;game.snap_division=4;game.studio.ticks.enabled=true
	t=game.timeline;var studio=game.studio
	load_notes();for i in 3: await process_frame
	# Layout.
	check_buttons("Editor",buttons_in(studio),80)
	check(t.size.x>game.size.x*.85,"The grid takes nearly the whole width")
	for area in [Rect2(0,0,1600,900),Rect2(0,0,1600,1200)]:
		studio.safe_content.size=area.size;studio.arrange()
		var row=studio.top_row.map(func(item): return item[0].get_rect());var fits=true
		for i in range(1,row.size()): fits=fits and row[i].end.x<=area.size.x and row[i].position.x>=game.title_label.position.x+200
		check(fits,"The top row leaves room for the title at %s"%area.size)
	studio.safe_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);game.refresh_safe_controls();studio.arrange()
	# One note: tap it, see its actions, use them.
	studio.set_tool("select");tap(spot(1));await process_frame
	check(game.document.selected==1 and studio.quick.visible and not studio.details.visible,"Tapping a note shows its actions beside it, not a panel over the grid")
	check_buttons("Selection",buttons_in(studio.quick),88)
	check(not studio.quick.get_global_rect().intersects(Rect2(t.get_global_transform()*(spot(1)-Vector2(20,8)),Vector2(40,16))),"The actions do not cover the note")
	studio.nudge(1,0);check(is_equal_approx(game.document.notes[1].time,1.625),"Later moves a note one snap step")
	studio.nudge(0,1);check(game.document.notes[1].lane==6,"Right moves it one lane")
	studio.transform_selection("mirror");check(game.document.notes[1].lane==6,"Mirror of the middle lane stays")
	studio.step_back(false);studio.step_back(false);studio.step_back(false);check(is_equal_approx(game.document.notes[1].time,1.5) and game.document.notes[1].lane==5,"Undo takes the steps back")
	tap(spot(1));studio.show_details(true);await process_frame
	check(studio.details.visible and not studio.quick.visible and studio.selected_actions.visible,"Details opens the exact values")
	check_buttons("Details",buttons_in(studio.details),72)
	check(not studio.details.get_global_rect().has_point(t.get_global_transform()*spot(1)),"Details opens on the side the note is not on")
	check(studio.handles_back() and not studio.details.visible and game.mode=="editor","Back closes Details before the editor")
	# A finger that trembles does not move a note; a hold's body selects it.
	t.begin(spot(0));t.move_pointer(spot(0)+Vector2(6,5));t.finish(spot(0)+Vector2(6,5))
	check(is_equal_approx(game.document.notes[0].time,1.0) and game.document.notes[0].lane==2,"A tiny movement leaves the note where it is")
	tap(Vector2(t.lane_x(4),t.time_y(3.6)));check(game.document.selected==4,"Tapping a hold's body selects it")
	# Drawing a note out keeps it under the finger, with the magnifier.
	studio.set_tool("tap");var from=Vector2(t.lane_x(0),t.time_y(4.5))
	t.begin(from);t.move_pointer(Vector2(t.lane_x(3),t.time_y(5.0)));t._process(.016)
	check(t.loupe.visible and not Rect2(t.loupe.position,t.loupe.size).has_point(t.last_pointer),"The magnifier shows while dragging, clear of the finger")
	t.finish(t.last_pointer);t._process(.016)
	check(game.document.notes.size()==6 and game.document.notes[5].lane==3 and is_equal_approx(game.document.notes[5].time,5.0) and not t.loupe.visible,"A new tap follows the finger until it lifts")
	# Picking.
	load_notes();studio.set_tool("box")
	drag(Vector2(t.lane_x(1),t.time_y(.8)),Vector2(t.lane_x(9),t.time_y(2.2)))
	check(t.range_indices==[0,1,2] and t.picked,"A box picks the notes inside it, not the rest of their time span")
	tap(spot(1));check(t.range_indices==[0,2],"Tapping a picked note drops it")
	tap(spot(4));check(t.range_indices==[0,2,4],"Tapping another adds it")
	await process_frame;check(studio.quick.visible,"Picked notes show the same actions")
	drag(spot(0),spot(0)+Vector2(t.lane_width()*2,t.time_y(.5)-t.time_y(0)))
	check(game.document.notes[0].lane==4 and is_equal_approx(game.document.notes[0].time,1.5) and game.document.notes[2].lane==10 and game.document.notes[4].lane==6 and is_equal_approx(game.document.notes[1].time,1.5) and game.document.notes[1].lane==5,"Dragging a picked note moves all picked notes and no others")
	check(t.range_indices==[0,2,4],"They stay picked")
	studio.nudge(0,-2);studio.transform_selection("mirror");check(game.document.notes[0].lane==10 and game.document.notes[2].lane==4,"Lane steps and Mirror work on picked notes")
	var before=game.document.notes.size();studio.duplicate_selection()
	check(game.document.notes.size()==before+3 and t.range_indices==[before,before+1,before+2],"Repeat adds copies and picks them")
	check(is_equal_approx(fmod(float(game.document.notes[before].time)-float(game.document.notes[0].time),.5),0.0),"Repeat lands on whole beats later")
	studio.copy_selection();game.seek_to(8.0);studio.paste_range()
	check(game.document.notes.size()==before+6 and is_equal_approx(game.document.notes[before+3].time,8.0) and t.range_indices.size()==3,"Copied notes paste at the playhead, picked")
	studio.delete_selection();check(game.document.notes.size()==before+3 and not t.range_active,"Delete removes only picked notes")
	studio.step_back(false);check(game.document.notes.size()==before+6,"One undo brings them back")
	check(SynkChart.valid(game.document.notes),"The chart stays valid")
	# A passage can be thinned out by hand.
	load_notes();studio.set_tool("range");drag(Vector2(t.lane_x(0),t.time_y(1)),Vector2(t.lane_x(3),t.time_y(2.5)))
	check(t.range_indices==[0,1,2] and not t.picked,"Passage takes every lane")
	studio.set_tool("box");check(t.picked and t.range_indices==[0,1,2],"Pick keeps a passage's notes to choose from")
	studio.set_tool("select");check(not t.range_active,"Another tool lets go of the selection")
	# Snap.
	for option in [[3,1.0/6],[6,1.0/12],[8,1.0/16],[4,.125]]:
		game.snap_division=option[0];check(is_equal_approx(studio.snap_step(),option[1]),"Snap %s steps %.4f s"%[studio.snap_label(option[0]),option[1]])
	game.snap_division=3;studio.set_tool("tap");tap(Vector2(t.lane_x(1),t.time_y(4.16)));check(absf(float(game.document.notes[-1].time)-(4.0+1.0/6))<.0001,"A note can sit on a triplet")
	check(t.place_text(4.0+1.0/6)=="3.1 + 1/3","Its place reads as a triplet (%s)"%t.place_text(4.0+1.0/6));game.refresh_editor()
	check(game.snap_button.text=="Snap 1/8 triplet","The snap button names it");game.snap_division=4
	studio.show_popup(studio.snap_menu(),game.snap_button);await create_timer(.2).timeout
	check_buttons("Snap menu",buttons_in(studio.menu),76);check(studio.handles_back() and studio.menu==null,"Back closes a menu")
	studio.show_popup(studio.more);await process_frame;check_buttons("More",buttons_in(studio.more),88);studio.close_popups()
	# The waveform.
	var waited=0
	while studio.wave.level.is_empty() and waited<600: waited+=1;await process_frame
	check(absf(studio.wave.level.size()-game.length()*200)<3,"The waveform has a point every 5 ms (%d)"%studio.wave.level.size())
	await hear_ticks()
	print("Editor on a phone: ","PASS" if failures==0 else str(failures)+" FAILED");quit(0 if failures==0 else 1)

# A song that is silent but for a click in the left channel at each note's time. The ticks play in both
# channels, so the right one holds only them: their distance is how far off the ticks are.
func hear_ticks() -> void:
	var rate=44100;var times=[.503,.871,1.2345,1.61];var data=PackedByteArray();data.resize(rate*3*4)
	for at in times: for i in 12: data.encode_s16((int(at*rate)+i)*4,30000)
	var song=AudioStreamWAV.new();song.format=AudioStreamWAV.FORMAT_16_BITS;song.stereo=true;song.mix_rate=rate;song.data=data
	var capture=AudioEffectCapture.new();capture.buffer_length=4.0;AudioServer.add_bus_effect(0,capture)
	game.audio.stop();game.mr.set_source(song);game.audio.stream=song;game.document.settings["offset_ms"]=0
	game.document.load_notes(times.map(func(at): return SynkChart.note(at,5)));game.cursor=0.0
	var start=game.studio.ticks.played;var frames=PackedVector2Array();capture.clear_buffer()
	game.toggle_audition();var began=Time.get_ticks_msec()
	while Time.get_ticks_msec()-began<2400:
		await process_frame;frames.append_array(capture.get_buffer(capture.get_frames_available()))
	game.stop_audition();AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	check(game.studio.ticks.played-start==times.size(),"Every note ticks once (%d)"%(game.studio.ticks.played-start))
	var loud=.001
	for f in frames: loud=maxf(loud,f.x-f.y)
	var clicks=[];var heard=[];var mix=AudioServer.get_mix_rate();var quiet=0
	for i in frames.size():
		if frames[i].x-frames[i].y>loud*.5 and (clicks.is_empty() or i-clicks[-1]>mix*.1): clicks.append(i)
		if absf(frames[i].y)>.01:
			if quiet>mix*.03 or heard.is_empty(): heard.append(i)
			quiet=0
		else: quiet+=1
	check(clicks.size()==times.size() and heard.size()==times.size(),"The recording has every click and tick (%d, %d)"%[clicks.size(),heard.size()])
	var off=[]
	for i in mini(clicks.size(),heard.size()): off.append(snappedf((heard[i]-clicks[i])*1000.0/mix,.01))
	print("ticks are off by ms: ",off)
	check(off.all(func(ms): return absf(ms)<=1.0),"Ticks sound within 1 ms of the notes: %s"%[off])
