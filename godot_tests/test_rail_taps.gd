extends SceneTree
# SYNK's own charts: a finger between the rail and the outer lane plays the outer lane or, with no note due
# there, the lane beside it; a thumb above the bar beside the road still counts. Imported songs keep SKD's lanes.
var failures=0
var g
func check(ok: bool,label: String) -> void:
	if not ok: failures+=1; push_error(label)
func _initialize() -> void: run.call_deferred()
func at(x: float,z: float=0.0) -> Vector2:   # a canvas x (the rail is 512) at the bar, as a share of the screen
	var w=g.field.world
	return w.camera.unproject_position(w.warp_point(Vector3(x*w.SSRG_UNIT*(1.0+w.road_spread),.035,z)))/Vector2(g.field.viewport.size)
func begin(notes: Array) -> void:
	g.start_game(notes,false); g.countdown=0; g.song_time=9.0; g.pointers.clear(); g.ssrg_contact_ids.clear()
func step(time: float) -> void: g.song_time=time; g.update_game()
func long_note(lane: int,kind: String,end: int=-1) -> Dictionary:
	var n=SynkChart.note(10,lane,kind); n.duration=1.0
	if kind=="slide": n.end_lane=end; n.path=[{"offset":0.0,"lane":float(lane)},{"offset":1.0,"lane":float(end)}]
	return n
func entry(lane: int) -> Dictionary:
	for e in g.live: if int(e.note.lane)==lane: return e
	return {}
func hit(lane: int) -> bool: return bool(entry(lane).get("note_hit",false)) and not entry(lane).has("missed_at")

func run() -> void:
	AudioServer.set_bus_mute(0,true); root.size=Vector2i(1950,900)
	g=load("res://scenes/main.tscn").instantiate(); root.add_child(g)
	for i in 4: await process_frame
	g.set_process(false); g.stage_intro_enabled=false; g.highway_style="synk"
	for design in ["horizon","classic"]:
		g.synk_highway_design=design
		for side in [-1.0,1.0]:
			var outer=0 if side<0 else 12; var inner=1 if side<0 else 11; var third=2 if side<0 else 10
			var name="%s, %s rail: " % [design,"left" if side<0 else "right"]
			var rail=side*500.0
			for lane in [outer,inner]:
				for spot in [at(rail),at(side*450.0),Vector2(.01 if side<0 else .99,.74)]:
					begin([SynkChart.note(10,lane)]); step(10)
					g.pointer_event(1,spot,true,false,false); step(10)
					check(hit(lane),name+"a tap at %s plays lane %d" % [spot,lane+1])
			begin([SynkChart.note(10,third)]); step(10); g.pointer_event(1,at(rail),true,false,false); step(10)
			check(not hit(third),name+"the third lane in is not reached from the rail")
			# Both outer lanes due: the rail plays the outer one, a finger on the next lane plays its own.
			begin([SynkChart.note(10,outer),SynkChart.note(10,inner)]); step(10)
			g.pointer_event(1,at(rail),true,false,false); step(10)
			check(hit(outer) and not hit(inner),name+"the outer lane's note comes first")
			g.pointer_event(2,at(rail),true,false,false); step(10.02)
			check(hit(inner),name+"a second finger at the rail plays the lane beside it")
			# A hold beside the rail, held and lifted at the rail.
			begin([long_note(inner,"hold")]); step(10); g.pointer_event(1,at(rail),true,false,false)
			for i in 11: step(10+i*.1)
			check(hit(inner),name+"a hold starts from the rail")
			g.pointer_event(1,at(rail),false,true,false); step(11.0)
			var e=entry(inner)
			check(g.judgment_counts.MISS==0 and (e.is_empty() or e.done),name+"a hold kept and lifted at the rail is completed")
			# Slides that end beside the rail, with the finger carried right out to it.
			for ending in [inner,outer]:
				begin([long_note(4 if side<0 else 8,"slide",ending)]); step(10)
				var from=side*125.4
				g.pointer_event(1,at(from),true,false,false); step(10)
				for i in range(1,11):
					g.pointer_event(1,at(lerpf(from,rail,i/10.0)),false,false,false); step(10+i*.1)
				g.pointer_event(1,at(rail),false,true,false); step(11.01)
				check(g.judgment_counts.MISS==0,name+"a slide to lane %d finishes with the finger at the rail" % (ending+1))
			# A finger that strays off the road keeps the middle lane it holds.
			begin([long_note(6,"hold")]); step(10); g.pointer_event(1,at(0.0),true,false,false); step(10)
			g.pointer_event(1,Vector2(.005 if side<0 else .995,.7),false,false,false)
			for i in range(1,11): step(10+i*.1)
			check(int(g.pointers[1].get("ssrg_channel",-1)) not in [outer,inner],name+"a hold on a middle lane is not dragged to the rail")
			# The press spent on the inner lane never slips on to a hold on the outer lane.
			var next=long_note(outer,"hold"); next.time=10.15
			begin([SynkChart.note(9.9,inner),next]); step(9.92)
			g.pointer_event(1,at(rail),true,false,false)
			for t in [9.92,9.96,10.0,10.1]: step(t)
			check(hit(inner) and not bool(entry(outer).get("started",false)),name+"a finger resting at the rail does not start the next hold by itself")
	# Imported songs: SKD's own lanes.
	g.ssrg_forced_run=false; g.ssrg_playable_run=true
	var router=g.ssrg_touch_router
	router.reset(); router.rail_reach=false
	var touch={"ssrg_ui":Vector2(-500,-234),"ssrg_phase":0}
	router.route({1:touch},[{"channel":1,"sustain":false,"owner":-999,"eligible":true,"center":Vector2(-313,-234),"rect":Rect2(-430,-300,233,130),"q":1.0,"token":"a:head"}],13,1)
	check(int(touch.ssrg_channel)==0,"Imported songs keep SKD's lane for a touch at the rail")
	check(g.ssrg_ui_point(Vector3(-900*g.field.world.SSRG_UNIT,0,0)).x< -899.0,"Imported songs keep SKD's touch area")
	print("Rail taps: ","PASS" if failures==0 else str(failures)+" FAILED")
	quit(1 if failures else 0)
