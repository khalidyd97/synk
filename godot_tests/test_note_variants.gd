extends SceneTree
# The new note types, played through the real SSRG judge by simulated fingers: charge notes
# judge the release, pulse holds want a fresh press on each tick, directional flicks go their
# arrow's way, spins count circles, bonus notes never break a combo and a clean fever chain
# starts double score.
var game
var failures=0
const BEAT=60.0/128.0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func freeze(node:Node):
	node.set_process(false);node.set_physics_process(false)
	for child in node.get_children():freeze(child)
func lane_point(lane:float) -> Vector2:
	var world=game.field.world
	return world.camera.unproject_position(Vector3(world.note_x(lane),.035,0))/Vector2(game.field.viewport.size)
func _initialize():run.call_deferred()

# script: Array of {"at":time,"id":finger,"lane":lane,"kind":"down"/"move"/"up","offset":Vector2}
func play(notes:Array,script:Array) -> Dictionary:
	game.pointers.clear();game.ssrg_touch_router.reset();game.live_cursor=0;game.judged=0;game.combo=0;game.max_combo=0;game.score=0
	game.judgment_counts={"PERFECT":0,"GREAT":0,"GOOD":0,"MISS":0};game.field.world.clear_hit_effects();game.pending_end_hits.clear()
	game.variants.reset();game.judgement_total_size=-1
	game.live=[]
	for i in notes.size(): game.live.append({"note":notes[i],"key":"v%d"%i,"started":false,"done":false,"pointer":-999,"error":0.0})
	var events=script.duplicate(); events.sort_custom(func(a,b): return a.at<b.at)
	var t=float(notes[0].time)-.3; var dt=1.0/120.0
	var finish=0.0
	for n in notes: finish=maxf(finish,float(n.time)+float(n.duration))
	for e in events: finish=maxf(finish,float(e.at))
	var min_combo=INF
	while t<finish+.6:
		game.song_time=t
		while not events.is_empty() and float(events[0].at)<=t:
			var e=events.pop_front()
			# {"kind":"tilt","side":-1/0/1}: the phone turns that way (read_tilt's result).
			if e.kind=="tilt": game.variants.tilt_side=int(e.side);game.variants.tilt_since=float(e.at);continue
			var p=lane_point(float(e.lane))+e.get("offset",Vector2.ZERO)
			game.pointer_event(int(e.id),p,e.kind=="down",e.kind=="up",false)
		game.update_game()
		t+=dt
	var result=game.judgment_counts.duplicate(); result.judged=game.judged; result.combo=game.combo; result.score=game.score
	result.done=game.live.all(func(entry): return entry.done)
	return result

func tap_at(at:float,lane:float,id:int) -> Array:
	return [{"at":at,"id":id,"lane":lane,"kind":"down"},{"at":at+.05,"id":id,"lane":lane,"kind":"up"}]

func run():
	root.size=Vector2i(1600,740)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame;freeze(game)
	game.ssrg_playable_run=true;game.ssrg_lane_count=13;game.auto_play=false;game.set_mode("play");game.countdown=0
	game.field.sync_projection_style();game.field.world.apply_camera()
	var S=SynkVariantSamples
	var good=preload("res://scripts/ssrg_input_rules.gd").good_window()

	# Charge: the release is the hit.
	var c=S.hold(2.0,6,3.0,"charge"); var end=2.0+3*BEAT
	var r=play([c],[{"at":2.0,"id":1,"lane":6,"kind":"down"},{"at":end,"id":1,"lane":6,"kind":"up"}])
	check(r.MISS==0 and r.done,"Charge let go on the line is a hit (%s)"%r)
	r=play([S.hold(2.0,6,3.0,"charge")],[{"at":2.0,"id":1,"lane":6,"kind":"down"},{"at":end-.3,"id":1,"lane":6,"kind":"up"}])
	check(r.MISS==1,"Charge let go early is a miss (%s)"%r)
	r=play([S.hold(2.0,6,3.0,"charge")],[{"at":2.0,"id":1,"lane":6,"kind":"down"},{"at":end+.5,"id":1,"lane":6,"kind":"up"}])
	check(r.MISS==1,"Charge held past the line is a miss (%s)"%r)

	# Pulse: a fresh press on each tick.
	var ticks=[BEAT,2*BEAT,3*BEAT]
	var pulse=S.hold(2.0,6,4.0,"pulse"); pulse.checkpoints=ticks.duplicate()
	var script=[{"at":2.0,"id":1,"lane":6,"kind":"down"},{"at":2.0+.1,"id":1,"lane":6,"kind":"up"}]
	for i in ticks.size(): script.append_array(tap_at(2.0+float(ticks[i]),6,2+i))
	r=play([pulse],script)
	check(r.MISS==0 and r.done and r.judged==5,"Pulse hold re-pressed on every tick: head, 3 ticks and end (%s)"%r)
	pulse=S.hold(2.0,6,4.0,"pulse"); pulse.checkpoints=ticks.duplicate()
	r=play([pulse],[{"at":2.0,"id":1,"lane":6,"kind":"down"},{"at":2.0+4*BEAT,"id":1,"lane":6,"kind":"up"}])
	check(r.MISS==3 and r.done,"Pulse hold just held down misses its 3 ticks (%s)"%r)

	# Directional flick: the arrow's way hits, the wrong way misses.
	var f=S.flick(2.0,6,"left")
	r=play([f],[{"at":2.0,"id":1,"lane":6,"kind":"down"},{"at":2.03,"id":1,"lane":6,"kind":"move","offset":Vector2(-.03,0)},{"at":2.06,"id":1,"lane":6,"kind":"move","offset":Vector2(-.07,0)},{"at":2.09,"id":1,"lane":6,"kind":"up","offset":Vector2(-.07,0)}])
	check(r.PERFECT==1,"Left flick swiped left is a hit (%s)"%r)
	r=play([S.flick(2.0,6,"left")],[{"at":2.0,"id":1,"lane":6,"kind":"down"},{"at":2.03,"id":1,"lane":6,"kind":"move","offset":Vector2(.03,0)},{"at":2.06,"id":1,"lane":6,"kind":"move","offset":Vector2(.07,0)},{"at":2.09,"id":1,"lane":6,"kind":"up","offset":Vector2(.07,0)}])
	check(r.MISS==1,"Left flick swiped right is a miss (%s)"%r)
	r=play([S.flick(2.0,6,"down")],[{"at":2.0,"id":1,"lane":6,"kind":"down"},{"at":2.03,"id":1,"lane":6,"kind":"move","offset":Vector2(0,.03)},{"at":2.06,"id":1,"lane":6,"kind":"move","offset":Vector2(0,.06)},{"at":2.09,"id":1,"lane":6,"kind":"up","offset":Vector2(0,.06)}])
	check(r.PERFECT==1,"Down flick swiped down is a hit (%s)"%r)

	# Spin: circles fill it; a still finger does not.
	var spin=S.hold(2.0,6,6.0,"spin"); spin.turns=3.0
	script=[{"at":2.0,"id":1,"lane":6,"kind":"down"}]
	var t=2.0
	while t<2.0+6*BEAT:
		t+=1.0/60.0
		var a=(t-2.0)*TAU*2.5
		script.append({"at":t,"id":1,"lane":6,"kind":"move","offset":Vector2(cos(a),sin(a))*.06})
	script.append({"at":t+.05,"id":1,"lane":6,"kind":"up"})
	r=play([spin],script)
	check(r.MISS==0 and r.PERFECT>=2,"Spin circled fast enough is a perfect (%s)"%r)
	spin=S.hold(2.0,6,6.0,"spin"); spin.turns=3.0
	r=play([spin],[{"at":2.0,"id":1,"lane":6,"kind":"down"},{"at":2.0+6*BEAT+.1,"id":1,"lane":6,"kind":"up"}])
	check(r.MISS==1,"Spin held still is a miss (%s)"%r)

	# Bonus: optional.
	var notes=[S.tap(2.0,3),S.tap(2.0+BEAT*.5,6,"bonus"),S.tap(2.0+BEAT,9)]
	r=play(notes,tap_at(2.0,3,1)+tap_at(2.0+BEAT,9,2))
	check(r.MISS==0 and r.combo==2,"A skipped bonus note costs no combo (%s)"%r)
	var skipped=r.score
	notes=[S.tap(2.0,3),S.tap(2.0+BEAT*.5,6,"bonus"),S.tap(2.0+BEAT,9)]
	r=play(notes,tap_at(2.0,3,1)+tap_at(2.0+BEAT*.5,6,3)+tap_at(2.0+BEAT,9,2))
	check(r.combo==2 and r.score>skipped,"A hit bonus note adds score but no combo (%d > %d, %s)"%[r.score,skipped,r])

	# Fever: a clean chain starts double score.
	notes=[]
	script=[]
	for k in 4:
		var n=S.tap(2.0+k*BEAT,[3,5,7,9][k],"fever"); n.chain="a"
		if k==3: n.chain_end=true
		notes.append(n); script.append_array(tap_at(2.0+k*BEAT,[3,5,7,9][k],10+k))
	r=play(notes,script)
	check(game.variants.fever_active(),"A clean fever chain starts fever (%s)"%r)

	# Tilt: the phone tilted toward the note's side hits it; touches never do.
	r=play([S.tilt(2.0,false)],[{"at":1.99,"kind":"tilt","side":-1,"id":0,"lane":0},{"at":2.3,"kind":"tilt","side":0,"id":0,"lane":0}])
	check(r.PERFECT==1,"Left tilt note, tilted left on time, is a perfect (%s)"%r)
	r=play([S.tilt(2.0,true)],[{"at":1.2,"kind":"tilt","side":1,"id":0,"lane":0}])
	check(r.PERFECT==1,"Right tilt note, already tilted right, is a perfect (%s)"%r)
	var late_tilt=2.0+SynkVariants.TILT_GRACE+preload("res://scripts/ssrg_input_rules.gd").perfect_window()+.03
	r=play([S.tilt(2.0,true)],[{"at":late_tilt,"kind":"tilt","side":1,"id":0,"lane":0},{"at":2.4,"kind":"tilt","side":0,"id":0,"lane":0}])
	check(r.MISS==0 and r.PERFECT==0 and r.judged==1,"A late tilt still hits, below perfect (%s)"%r)
	r=play([S.tilt(2.0,false)],[{"at":1.95,"kind":"tilt","side":1,"id":0,"lane":0},{"at":2.5,"kind":"tilt","side":0,"id":0,"lane":0}])
	check(r.MISS==1,"Tilted the wrong way is a miss (%s)"%r)
	r=play([S.tilt(2.0,false),S.tap(2.0,0)],tap_at(2.0,0,1))
	check(r.MISS==1 and r.PERFECT==1,"A touch on the edge lane takes the tap beside a tilt note, never the tilt note (%s)"%r)
	check(SynkVariants.tilt_dir(S.tilt(2.0,false))==-1 and SynkVariants.tilt_dir(S.tilt(2.0,true))==1,"Edge lane 0 is the left side, 12 the right")
	check(game.ui.get_node_or_null("TiltNotes")!=null,"The side overlay that draws tilt notes is in the HUD")
	check(game.variants.tilt_flashes.size()==1,"A judged tilt note leaves a burst or a drop for the overlay (%d)"%game.variants.tilt_flashes.size())
	# The sensor: gravity turned 20 degrees to the right of how the phone was held is a right tilt.
	game.variants.reset(); game.extras.settings.tilt_reverse=false
	Input.set_gravity(Vector3(0,-9.8,0)); game.variants.read_tilt(1.0/60.0)
	Input.set_gravity(Vector3(sin(deg_to_rad(20.0)),-cos(deg_to_rad(20.0)),0)*9.8); game.variants.read_tilt(1.0/60.0)
	check(game.variants.tilt_side==1,"Gravity turned right reads as a right tilt (%.1f deg)"%game.variants.tilt_roll)
	Input.set_gravity(Vector3(sin(deg_to_rad(-3.0)),-cos(deg_to_rad(-3.0)),0)*9.8); game.variants.read_tilt(1.0/60.0)
	check(game.variants.tilt_side==0,"Back near level reads as level")
	game.extras.settings.tilt_reverse=true
	Input.set_gravity(Vector3(sin(deg_to_rad(20.0)),-cos(deg_to_rad(20.0)),0)*9.8); game.variants.read_tilt(1.0/60.0)
	check(game.variants.tilt_side==-1,"Reverse tilt notes flips it")
	game.extras.settings.tilt_reverse=false; Input.set_gravity(Vector3.ZERO)
	print("Note variants: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
