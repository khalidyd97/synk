extends SceneTree
## SKD judgement and input batch (docs/ssrg-vs-skd-gameplay-differences.md judgement-2..9).
## Imported SSRG songs follow SKD. SYNK's own charts ("forced" runs) share SSRG's timing windows and
## hold/slide release rules; they keep their nearest-note pickup and plain Bomb handling.
const Rules=preload("res://scripts/ssrg_input_rules.gd")
const Router=preload("res://scripts/ssrg_touch_router.gd")
const State=preload("res://scripts/ssrg_sustain_rules.gd").TrackState
var failures=0
var game
var point:Vector2
var lane9:Vector2
var outside:Vector2

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func freeze(node:Node) -> void:
	node.set_process(false);node.set_physics_process(false)
	for child in node.get_children():freeze(child)

func use_run(forced:bool) -> void:
	game.ssrg_forced_run=forced
	Rules.use_skd_config(true)

func start(notes:Array,at:float) -> Array:
	game.pointers.clear();game.ssrg_touch_router.reset();game.ssrg_long_chains.clear();game.field.world.clear_hit_effects()
	game.song_time=at;game.live_cursor=0;game.judged=0;game.earned=0;game.combo=0;game.max_combo=0
	game.judgment_counts={"PERFECT":0,"GREAT":0,"GOOD":0,"MISS":0}
	game.pending_end_hits.clear();game.judgement_total_size=-1;game.timing_samples.clear()
	var entries:Array=[]
	for note in notes:entries.append({"note":note,"key":"batch%d"%entries.size(),"started":false,"done":false,"pointer":-999,"error":0.0})
	game.live=entries
	return entries

func tap(at:float,special:int=-1) -> Dictionary:
	var note=SynkChart.note(at,6);note.lane=6.0
	if special>=0:note.ssrg_special=special;note.ssrg_item=0
	return note

func sustain(kind:String,checkpoints:Array=[]) -> Dictionary:
	var note=SynkChart.note(1.0,6,kind)
	note.lane=6.0;note.end_lane=6.0;note.duration=2.0;note.checkpoints=checkpoints
	if kind=="slide":note.path=[{"offset":0.0,"lane":6.0},{"offset":2.0,"lane":6.0}];note.ssrg_path=true
	return note

func press(id:int,at:float,where:Vector2=point) -> void:
	game.song_time=at;game.pointer_event(id,where,true,false,false);game.update_game()

func lift(id:int,at:float,canceled:bool=false) -> void:
	game.song_time=at;game.pointer_event(id,point,false,true,canceled);game.update_game()

func frame(at:float) -> void:
	game.song_time=at;game.update_game()

func _initialize() -> void:run.call_deferred()

func run() -> void:
	root.size=Vector2i(1440,640)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	freeze(game);game.ssrg_playable_run=true;game.ssrg_lane_count=13
	game.set_mode("play");game.countdown=0;game.resume_countdown=0;game.resume_grace=0;game.auto_play=false
	game.ssrg_touch_sync_ms=0.0
	game.audio.stop()
	var world=game.field.world
	game.field.sync_projection_style();world.apply_camera();world.update_ssrg_warp()
	var size=Vector2(game.field.viewport.size)
	point=world.camera.unproject_position(Vector3(0,.035,0))/size
	lane9=world.camera.unproject_position(Vector3(world.SSRG_STEP*3,.035,0))/size
	outside=world.camera.unproject_position(Vector3(900.0*world.SSRG_UNIT,.035,0))/size

	# --- judgement-2: release and grab again mid-chain ------------------------------------------
	use_run(false)
	var chain=start([sustain("slide",[1.0])],1.0)[0]
	press(1,1.0)
	check(chain.started and game.judgment_counts.PERFECT==1,"j2 fixture: imported slide head is PERFECT")
	lift(1,1.3)
	check(not chain.done and bool(chain.get("sustain_penalty",false)) and bool(chain.get("sustain_released",false)),"j2: lifting the owning finger sets IsReleased and IsReleasedEvenOnce")
	press(2,2.1);frame(2.1)
	check(int(chain.get("checks_done",0))==1 and game.judgment_counts.GOOD==1 and game.judgment_counts.PERFECT==1,"j2: the regrabbed node is forced to GOOD")
	check(not bool(chain.get("sustain_released",true)) and bool(chain.get("sustain_penalty",false)),"j2: a forced node clears IsReleased but keeps IsReleasedEvenOnce")
	frame(3.0)
	check(chain.done and game.judgment_counts.GOOD==2 and game.judgment_counts.PERFECT==1 and game.judgment_counts.MISS==0,"j2: every later node, the end included, stays GOOD")
	chain=start([sustain("hold",[1.0])],1.0)[0]
	press(1,1.0);frame(2.0);frame(3.0)
	check(chain.done and game.judgment_counts.PERFECT==3 and not chain.has("sustain_penalty"),"j2: an unbroken imported hold keeps its grade")
	chain=start([sustain("hold",[1.0])],1.0)[0]
	press(1,1.0);frame(2.0);lift(1,2.86)
	check(chain.done and game.judgment_counts.PERFECT==3 and game.judgment_counts.GOOD==0,"j2: an in-window release at the end still inherits the chain grade")
	use_run(true)
	chain=start([sustain("slide",[1.0])],1.0)[0]
	press(1,1.0);lift(1,1.3);press(2,2.1);frame(2.1);frame(3.0)
	check(chain.done and game.judgment_counts.GOOD==2 and game.judgment_counts.PERFECT==1 and bool(chain.get("sustain_penalty",false)),"j2: SYNK charts, like SSRG, turn the rest of a released chain GOOD")

	# --- judgement-3: which note a press takes ---------------------------------------------------
	use_run(false)
	var dense=start([tap(.85),tap(1.0)],1.0)
	press(1,1.0);frame(1.04)
	check(dense[0].done and not dense[1].started and game.judgment_counts.GOOD==1,"j3: imported press goes to the first note in chart order with rate > 0")
	use_run(true)
	dense=start([tap(.85),tap(1.0)],1.0)
	press(1,1.0);frame(1.04)
	check(dense[1].done and not dense[0].started and game.judgment_counts.PERFECT==1,"j3: SYNK charts keep the nearest note")

	# --- judgement-4: Bomb / ItemLv1 / ItemLv2 ----------------------------------------------------
	use_run(false)
	var specials=start([tap(1.0,2),tap(1.01)],.815)
	press(1,.815)
	check(not specials[0].started and specials[1].done and game.judgment_counts.GOOD==1,"j4: a Bomb ignores a touch below rate 0.1 and leaves the channel to the next note")
	var samples=game.timing_samples.size()
	frame(1.019)
	check(not specials[0].done,"j4: a Bomb is not auto-judged before SecCali + 0.1 x window")
	frame(1.021)
	check(specials[0].done and game.judgment_counts.PERFECT==1 and game.judgment_counts.MISS==0 and game.combo==2,"j4: an untouched Bomb is auto-judged S-PERFECT 20 ms after its time and counts a combo")
	check(game.timing_samples.size()==samples,"j4: an auto-judged special records no touch timing")
	specials=start([tap(2.0,3)],2.0)
	press(1,2.0)
	check(specials[0].done and game.judgment_counts.PERFECT==1,"j4: an item touched at rate >= 0.1 is judged normally")
	specials=start([tap(3.0,4)],2.81)
	press(1,2.81)
	check(not specials[0].started,"j4: an ItemLv2 ignores an early touch below rate 0.1")
	frame(3.021)
	check(specials[0].done and game.judgment_counts.PERFECT==1,"j4: an untouched ItemLv2 becomes S-PERFECT")
	specials=start([tap(4.0,1),tap(4.5,0)],4.0)
	frame(4.021)
	check(not specials[0].done,"j4: Superstar is not auto-judged")
	frame(4.0+Rules.good_window()+.001)
	check(specials[0].done and game.judgment_counts.MISS==1,"j4: an untouched Superstar misses like an ordinary note")
	frame(4.5+Rules.good_window()+.001)
	check(specials[1].done and game.judgment_counts.MISS==2,"j4: an untouched CollectEvent misses like an ordinary note")
	use_run(true)
	specials=start([tap(5.0,2)],5.0)
	frame(5.021)
	check(not specials[0].done,"j4: SYNK charts do not auto-judge Bombs")
	frame(5.0+Rules.good_window()+.001)
	check(specials[0].done and game.judgment_counts.MISS==1,"j4: SYNK charts still miss an untouched Bomb")

	# --- judgement-5: leaving the lane band or touch area (router) -----------------------------
	var router=Router.new();router.skd_rules=true
	var finger={"ssrg_ui":Vector2(Rules.channel_center(6),-234.0),"ssrg_phase":0}
	var fingers={7:finger}
	router.route(fingers,[],13,1);finger.ssrg_phase=2;router.route(fingers,[],13,2)
	check(router.track(6).state==State.HELD,"j5 fixture: lane 6 is held")
	finger.ssrg_ui=Vector2(700,-234);router.route(fingers,[],13,3)
	check(router.track(6).state==State.HELD and router.track(6).pointer==7 and finger.ssrg_channel==-1,"j5: outside TouchTrackArea the lane keeps HELD (no UpdateInputParse)")
	finger.ssrg_ui=Vector2(0,50);router.route(fingers,[],13,4)
	check(Router.GLOBAL_AREA.has_point(finger.ssrg_ui) and Router.raw_channel(finger.ssrg_ui,13)==-1 and router.track(6).state==State.HELD,"j5: above the lane band inside the area the lane keeps HELD")
	finger.ssrg_ui=Vector2(Rules.channel_center(6),-234.0);router.route(fingers,[],13,5)
	check(router.track(6).state==State.MOVED,"j5: returning with no old channel refreshes a still-HELD lane as MOVED")
	router.route(fingers,[],13,6)
	check(router.track(6).state==State.HELD,"j5: and HELD on the next frame")
	finger.ssrg_ui=Vector2(700,-234);router.route(fingers,[],13,7)
	finger.ssrg_ui=Vector2(Rules.channel_center(7),-234.0);finger.ssrg_sustain_active=true;router.route(fingers,[],13,8)
	check(router.track(7).state==State.IDLE and router.track(6).state==State.HELD,"j5: no SYNK sustain re-entry on a lane that is not HELD")
	finger.ssrg_ui=Vector2(700,-234);finger.ssrg_phase=3;router.route(fingers,[],13,9)
	check(router.track(6).state==State.HELD,"j5: a lift outside the area does not end the lane")
	router.skd_rules=false;router.reset()
	finger={"ssrg_ui":Vector2(Rules.channel_center(6),-234.0),"ssrg_phase":0};fingers={7:finger}
	router.route(fingers,[],13,1);finger.ssrg_phase=2;finger.ssrg_ui=Vector2(700,-234);router.route(fingers,[],13,2)
	check(router.track(6).state==State.LOST,"j5: SYNK charts still lose the lane outside the area")

	# --- judgement-5: in the game ---------------------------------------------------------------
	use_run(false)
	chain=start([sustain("hold",[1.0])],1.0)[0]
	press(1,1.0);frame(1.2)
	game.song_time=1.5;game.pointer_event(1,outside,false,false,false);game.update_game()
	check(not Router.GLOBAL_AREA.has_point(game.pointers[1].ssrg_ui),"j5 fixture: the finger is outside TouchTrackArea")
	check(game.ssrg_touch_router.track(6).state==State.HELD and not chain.done,"j5: an imported hold keeps its lane HELD while the finger is outside")
	frame(2.0)
	check(int(chain.get("checks_done",0))==1 and game.judgment_counts.PERFECT==2 and game.judgment_counts.MISS==0,"j5: the next node is still judged with the chain grade")
	use_run(true)
	chain=start([sustain("hold",[1.0])],1.0)[0]
	press(1,1.0);frame(1.2)
	game.song_time=1.5;game.pointer_event(1,outside,false,false,false);game.update_game()
	check(game.ssrg_touch_router.track(6).state==State.HELD and not chain.done,"j5: a SYNK hold, like SSRG, keeps its lane HELD while the finger is outside")
	frame(2.0)
	check(int(chain.get("checks_done",0))==1 and game.judgment_counts.PERFECT==2 and game.judgment_counts.MISS==0,"j5: SYNK charts judge the next node with the chain grade, as SSRG does")

	# --- judgement-6: cancelled touches ---------------------------------------------------------
	router=Router.new();router.skd_rules=true
	finger={"ssrg_ui":Vector2(Rules.channel_center(6),-234.0),"ssrg_phase":0};fingers={3:finger}
	router.route(fingers,[],13,1);finger.ssrg_phase=4;router.route(fingers,[],13,2)
	check(router.track(6).state==State.ENDED,"j6: a cancelled touch ends the track like a lift")
	use_run(false)
	chain=start([sustain("hold")],1.0)[0]
	press(1,1.0);lift(1,2.855,true)
	check(chain.done and game.judgment_counts.PERFECT==2,"j6: an imported cancel in the end window completes the hold")
	use_run(true)
	chain=start([sustain("hold")],1.0)[0]
	press(1,1.0);lift(1,2.855,true)
	check(chain.done and game.judgment_counts.PERFECT==2,"j6: a SYNK cancel in the end window completes the hold, as in SSRG")

	# --- judgement-7: tick credit ---------------------------------------------------------------
	for forced in [false,true]:
		use_run(forced)
		var held=start([sustain("hold",[1.0])],1.5)[0]
		held.started=true;held.note.ssrg_special=1
		game.pointers={2:{"ssrg_channel":9,"ssrg_identity":5,"world":Vector3.ZERO}}
		game.ssrg_touch_router.track(9).state=State.HELD
		held.ssrg_tick_at=1.499;held.ssrg_tick_credit=0.0
		game.update_ssrg_held_ticks(held)
		check(float(held.ssrg_tick_credit)>0 and game.combo==0,("j7: SYNK" if forced else "j7: imported")+" chains gain tick credit from any touch on an active track, specials included, awarding nothing")

	# --- judgement-9: no EARLY/LATE label -------------------------------------------------------
	for forced in [false,true]:
		use_run(forced)
		start([],50.0)
		game.flash=1.0;game.finishing=false;game.countdown=0;game.resume_countdown=0
		game._process(0.0)
		check(game.timing_label.visible==forced,"j9: the timing label shows only on SYNK charts" if forced else "j9: imported songs hide the timing label")

	use_run(false);game.ssrg_forced_run=false
	print("SSRG SKD input batch: %d failures"%failures)
	game.queue_free();await process_frame
	quit(1 if failures else 0)
