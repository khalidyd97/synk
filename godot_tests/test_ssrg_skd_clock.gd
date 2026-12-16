extends SceneTree
# Imported SSRG songs run on SKD's clock (main.gd step_skd_clock): one steady frame clock moves the
# notes and times the touches; the music is only moved after 21 frames 0.05 s or more off.
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func _initialize() -> void: run.call_deferred()
func freeze(node:Node) -> void:
	node.set_process(false);node.set_physics_process(false)
	for child in node.get_children():freeze(child)
func run() -> void:
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	freeze(game)
	game.song_time=10.0;game.visual_clock_ready=false
	# Music just (re)started and not heard yet: the notes hold.
	game.step_skd_clock(9.9,1.0/60.0)
	check(is_equal_approx(game.song_time,10.0) and not game.visual_clock_ready,"The clock holds until the music is heard")
	game.step_skd_clock(10.02,1.0/60.0)
	check(is_equal_approx(game.song_time,10.02) and game.visual_clock_ready,"Once heard, the clock starts from the music")
	# Running: a constant step per frame, whatever the (jittery) music position says.
	var steps:Array=[]
	for i in 30:
		var before=float(game.song_time)
		game.step_skd_clock(10.02+float(i)/60.0+(.012 if i%2==0 else -.012),1.0/60.0)
		steps.append(float(game.song_time)-before)
	check(steps.all(func(s):return absf(s-1.0/60.0)<.000001),"Notes move by exactly one frame of time each frame (no chasing the music)")
	# A touch between frames is timed past the last step, never more than 50 ms.
	var now=game.skd_clock_now()
	check(now>=game.song_time and now<=game.song_time+.05,"A touch is timed on the same clock as the notes")
	print("SKD clock failures: %d" % failures)
	game.queue_free();await process_frame
	quit(failures)
