extends SceneTree
# Recording: a thumb on either rail, or just outside it, records the edge lane: taps, holds and slides. The
# areas are the ones a player marked on an iPhone. A palm at the very side or bottom of the screen records nothing.
const LEFT=[Vector2(163,597),Vector2(360,713),Vector2(245,910),Vector2(47,797)]
const RIGHT=[Vector2(1870,590),Vector2(1938,845),Vector2(1687,911),Vector2(1617,658)]
var failures=0
var g
func check(ok: bool,label: String) -> void:
	if not ok: failures+=1; push_error(label)
func _initialize() -> void: run.call_deferred()
func send(p: Vector2,down: bool) -> void:
	var e=InputEventScreenTouch.new(); e.index=1; e.position=p*Vector2(root.size); e.pressed=down; root.push_input(e,true)
func drag(p: Vector2) -> void:
	var e=InputEventScreenDrag.new(); e.index=1; e.position=p*Vector2(root.size); root.push_input(e,true)
func fresh() -> void:
	g.capture.gestures.clear(); g.capture.notes.clear(); g.capture.chord_starts.clear(); g.capture.onsets.clear(); g.song_time=5.0
func run() -> void:
	AudioServer.set_bus_mute(0,true); root.size=Vector2i(1950,900)
	g=load("res://scenes/main.tscn").instantiate(); root.add_child(g)
	await create_timer(2.0).timeout
	g.stage_intro_enabled=false
	if g.app_login: g.app_login.hide()
	# The start-up intro covers the screen and takes every touch until it has played.
	for n in g.find_children("*","Control",true,false):
		if n.get_script() and n.get_script().resource_path.ends_with("app_intro.gd"): n.queue_free()
	g.recorder.set_process(false); g.highway_style="synk"
	g.open_editor(); g.open_chart(0); g.document.load_notes([]); g.record_here(); g.countdown=0
	for safe in [Rect2(108,0,1734,852),Rect2(0,0,1950,900)]:
		g.set_process(true); g.set_safe_area_pixels(safe,Vector2(1950,900)); g.countdown=0
		for i in 30: await process_frame
		g.set_process(false); g.countdown=0
		check(g.mode=="record","The recorder is recording")
		check(g.correct_bar.buttons.mode.get_global_rect().end.y<=.64*900,"The recorder's buttons end above the tapping place")
		for design in ["horizon","classic"]:
			g.synk_highway_design=design
			for side in 2:
				var name="%s, %s rail: " % [design,"right" if side else "left"]
				var box=PackedVector2Array((RIGHT if side else LEFT).map(func(p): return p/Vector2(2000,921)))
				var edge=SynkChart.MAX_LANE if side else 0
				var missed=[]
				for y in range(60,96,3):
					for x in range(2,99,2):
						var p=Vector2(x,y)/100.0
						if not Geometry2D.is_point_in_polygon(p,box): continue
						fresh(); send(p,true)
						if not g.capture.gestures.has(1) or int(g.capture.gestures[1].note.lane)!=edge: missed.append(p)
						send(p,false)
				check(missed.is_empty(),name+"every tap in the marked area records the edge lane, not at %s" % str(missed.slice(0,6)))
				var rail=Vector2(.93 if side else .07,.84)
				fresh(); send(rail,true); g.song_time=6.0; drag(rail+Vector2(.002,0)); send(rail,false)
				check(g.capture.notes.size()==1 and g.capture.notes[0].kind=="hold" and int(g.capture.notes[0].lane)==edge and is_equal_approx(float(g.capture.notes[0].duration),1.0),name+"a hold on the rail is recorded")
				fresh(); send(Vector2(.5,.84),true)
				for i in range(1,11): g.song_time=5.0+i*.1; drag(Vector2(.5,.84).lerp(rail,i/10.0))
				send(rail,false)
				check(g.capture.notes.size()==1 and g.capture.notes[0].kind=="slide" and int(g.capture.notes[0].end_lane)==edge,name+"a slide out to the rail ends on the edge lane")
				for palm in [Vector2(.992 if side else .008,.75),Vector2(.85 if side else .15,.985)]:
					fresh(); send(palm,true); check(g.capture.gestures.is_empty(),name+"a palm at %s records nothing" % palm); send(palm,false)
	print("Recorder rail taps: ","PASS" if failures==0 else str(failures)+" FAILED")
	quit(1 if failures else 0)
