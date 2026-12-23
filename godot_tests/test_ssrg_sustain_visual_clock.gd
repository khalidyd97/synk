extends SceneTree
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok: failures+=1;push_error(label)
func _initialize() -> void:run.call_deferred()
func freeze(node:Node) -> void:
	node.set_process(false)
	for child in node.get_children():freeze(child)
func run() -> void:
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	freeze(game)
	game.ssrg_playable_run=true;game.set_mode("play");game.countdown=0
	game.auto_play=true   # no finger here: SKD lights a held lane only for a touch, autoplay goes by the note
	var world=game.field.world;var effect=world.ssrg_theme
	var slide=SynkChart.note(0,0,"slide");slide.duration=2.0;slide.end_lane=9
	slide.ssrg_path=true;slide.path=[{"offset":0.0,"lane":0.0},{"offset":2.0,"lane":9.0}]
	var entry={"done":false,"note":slide}
	game.song_time=.8;game.visual_song_time=1.0;game.visual_clock_ready=true
	game.paused_mode="play";game.set_mode("paused")
	effect.spawn(0,"slide",entry,-999)
	effect._process(0)
	# Imported SSRG songs (SKD coolbomb rules): the slide's flash is the one on the lane under the
	# displayed note, reached at once (no glide), while paused too.
	var expected=effect.flash_point(effect.lane_flash_x(world.note_x(SynkChart.lane_at(slide,world.render_time()))))
	var held=effect.hits.filter(func(h):return h.sustain_entry==entry)
	check(held.size()==1 and held[0].node.position.is_equal_approx(expected),"Imported: slide flash sits on the displayed note's nearest lane, including pause")
	game.set_mode("play");game.countdown=0;game.resume_countdown=0.0 # leaving pause starts a count; skip it
	# Play shows the note at the play clock: its lane's flash takes over there at once.
	effect._process(0.0)
	held=effect.hits.filter(func(h):return h.sustain_entry==entry)
	var hit=held[0] if held.size()==1 else effect.hits[0]
	for fps in [30,60,120]:
		hit.age=0.0
		var rewinds=0;var longest=0.0
		for frame in fps-1:
			var before=float(hit.age)
			effect._process(1.0/float(fps))
			if float(hit.age)<before:rewinds+=1
			longest=maxf(longest,float(hit.age))
		# SKD RenderLongCoolbombTouch: the held lane's flash restarts from its first frame each time it passes .3 of its run.
		check(rewinds>=7 and longest<=effect.HOLD_RETRIGGER+.0001,"Imported: held flash rewinds to its start every 0.1 s at %d FPS (%d rewinds)" % [fps,rewinds])
	game.paused_mode="play";game.set_mode("paused")
	var age=float(hit.age);effect._process(.2)
	check(is_equal_approx(hit.age,age),"Pause freezes sustain pulse")
	# SYNK's own charts on SSRG rules (forced runs) follow the same SKD coolbomb rules.
	effect.clear_hits()
	game.ssrg_forced_run=true;game.highway_style="ssrg"
	game.paused_mode="play";game.set_mode("paused")
	entry={"done":false,"note":slide}
	effect.spawn(0,"slide",entry,-999)
	effect._process(0)
	held=effect.hits.filter(func(h):return h.sustain_entry==entry)
	check(held.size()==1 and held[0].node.position.is_equal_approx(expected),"Forced: slide flash sits on the displayed note's nearest lane, including pause")
	game.set_mode("play");game.countdown=0;game.resume_countdown=0.0 # leaving pause starts a count; skip it
	effect._process(0.0)
	held=effect.hits.filter(func(h):return h.sustain_entry==entry)
	hit=held[0] if held.size()==1 else effect.hits[0]
	for fps in [30,60,120]:
		hit.age=0.0
		var rewinds=0;var longest=0.0
		for frame in fps-1:
			var before=float(hit.age)
			effect._process(1.0/float(fps))
			if float(hit.age)<before:rewinds+=1
			longest=maxf(longest,float(hit.age))
		check(rewinds>=7 and longest<=effect.HOLD_RETRIGGER+.0001,"Forced: held flash rewinds to its start every 0.1 s at %d FPS (%d rewinds)" % [fps,rewinds])
	game.paused_mode="play";game.set_mode("paused")
	age=float(hit.age);effect._process(.2)
	check(is_equal_approx(hit.age,age),"Forced: pause freezes sustain pulse")
	game.ssrg_forced_run=false
	game.queue_free();await process_frame
	print("SSRG sustain visual clock failures: ",failures);quit(failures)
