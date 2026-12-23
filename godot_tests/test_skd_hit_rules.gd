extends SceneTree
# SKD's hit-effect rules as decompiled from SKD 4.0.1 (RenderCoolbomb 0xF56C10, RenderLongCoolbomb 0xF56D38,
# RenderLongCoolbombTouch 0xF56DB8, UpdateLongTouch 0x14437C4), in SYNK's look and in SSRG's.
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, text: String) -> void:
	if not ok: failures += 1; push_error(text)
func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)
func run() -> void:
	root.size = Vector2i(1440,640)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	freeze(game)
	for look in [["synk",true],["synk",false],["ssrg",false]]:
		var name := "%s %s" % [look[0], "own chart" if look[1] else "imported"]
		game.highway_style = look[0]; game.ssrg_playable_run = true; game.ssrg_forced_run = look[1]; game.ssrg_lane_count = 13
		game.set_mode("play"); game.countdown = 0
		var world = game.field.world; var fx = world.ssrg_theme
		world.refresh_highway_look(); fx.clear_hits(); fx.prefill()
		check(fx.skd_channel_hits(), name+": SKD's lane flashes")
		var step := 1.0/60.0
		var on = func(lane: int) -> Array: return fx.hits.filter(func(h): return int(h.channel) == lane)
		var slide = SynkChart.note(0,2,"slide"); slide.duration = 4.0; slide.end_lane = 9
		slide.path = [{"offset":0.0,"lane":2.0},{"offset":4.0,"lane":9.0}]
		var entry = {"done":false,"note":slide,"key":"s","pointer":7,"sustain_last_pointer":7,"sustain_last_identity":41,"ssrg_long_touch":7,"ssrg_long_identity":41}
		var touch = {"world":Vector3(world.note_x(2),.035,0),"ssrg_identity":41,"ssrg_channel":2}
		game.pointers = {7:touch}; game.song_time = 0.0; game.visual_song_time = 0.0
		fx.spawn(2,"slide",entry,7)
		check(on.call(2).size() == 1 and on.call(2)[0].age == 0.0, name+": the head lights its lane from the first frame")
		fx.advance_hits(step,true)
		# The finger's lane is lit in the very frame it gets there; the lane it left plays out.
		touch.ssrg_channel = 5; fx.advance_hits(step,true)
		check(on.call(5).size() == 1 and on.call(5)[0].age == 0.0 and on.call(2).size() == 1, name+": a new lane lights in the same frame, the old one plays on")
		check(is_equal_approx(on.call(5)[0].node.position.x, fx.flash_point(world.note_x(5)).x), name+": on the lane's centre")
		# Held on one lane: it restarts only past .3 of its run.
		var restarts := 0; var last := 0.0
		for i in 60:
			fx.advance_hits(step,true)
			var age: float = on.call(5)[0].age
			if age < last: restarts += 1; check(last+step > .1, name+": never before 0.1 s")
			last = age
		check(restarts >= 8 and restarts <= 10, name+": a held lane restarts every 0.1 s (%d in a second)" % restarts)
		# A connector scored restarts its own lane at once, however little it has played.
		on.call(5)[0].age = .05
		fx.node_hit(entry, 5.0)
		check(on.call(5).size() == 1 and on.call(5)[0].age == 0.0, name+": a scored connector restarts its lane at once")
		fx.node_hit(entry, 8.0)
		check(on.call(8).size() == 1, name+": a scored connector lights its own lane, wherever the finger is")
		# The finger lifts: nothing is driven, and every flash just plays out.
		game.pointers = {}
		for i in 6: fx.advance_hits(step,true)
		var ages: Array = fx.hits.map(func(h): return h.age)
		fx.advance_hits(step,true)
		check(fx.hits.size() == ages.size() and range(ages.size()).all(func(i): return fx.hits[i].age > ages[i]), name+": lifted, no flash restarts")
		for i in 20: fx.advance_hits(step,true)
		check(fx.hits.is_empty(), name+": and all of them end")
	var theme = game.field.world.ssrg_theme
	var peak: float = theme.skd_flash_phase(2.0/33.0)
	check(is_equal_approx(peak, theme.SKD_FLASH_PHASES[2]) and theme.skd_flash_phase(0.0) < .1 and is_equal_approx(theme.skd_flash_phase(1.0), 1.0), "SYNK's flash peaks on SKD's frame 2")
	print("SKD hit rule failures: ", failures)
	game.queue_free(); await process_frame
	quit(failures)
