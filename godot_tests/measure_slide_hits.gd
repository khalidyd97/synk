extends SceneTree
# How closely SYNK mode's hit light follows what the player sees, stepped at 60 frames a second:
# how soon a hit is bright, how steady the light under a held slide is, and how far it sits from
# the slide. The finger trails the slide by a phone's touch delay. Headless; a few seconds.
#   godot --headless --path . --script res://godot_tests/measure_slide_hits.gd
const STEP = 1.0/60.0
const TOUCH_DELAY = .05
func _initialize(): run.call_deferred()

func freeze(node):
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

# road_hit.gdshader bloom_heat and its fade: how lit a road flash is, 0 to 1.
func light(h: Dictionary) -> float:
	var t: float = h.material.get_shader_parameter("clocks").x
	return smoothstep(.01,.19,t)*(1.0-smoothstep(.24,.66,t))*(1.0-smoothstep(.30,1.0,t))/.93

func run():
	root.size = Vector2i(1600,900)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	freeze(game)
	game.highway_style = "synk"; game.ssrg_playable_run = true; game.ssrg_forced_run = true; game.ssrg_lane_count = 13
	game.set_mode("play"); game.countdown = 0; game.visual_clock_ready = true
	var w = game.field.world; var fx = w.ssrg_theme
	w.refresh_highway_look(); fx.prefill()
	await process_frame
	# A tap: frames until it is 90% lit.
	fx.spawn(6,"tap",{},-999)
	var frames := 0
	for i in 30:
		fx.advance_hits(STEP,true); frames += 1
		if fx.hits.is_empty() or light(fx.hits.back()) >= .9: break
	print("tap: 90%% lit after %d ms" % roundi(frames*STEP*1000.0))
	for lanes_per_second in [6.0,12.0,24.0]:
		fx.clear_hits(); fx.prefill()
		var length = 10.0/lanes_per_second
		var slide = SynkChart.note(20.0,1,"slide"); slide.duration = length; slide.end_lane = 11
		slide.path = [{"offset":0.0,"lane":1.0},{"offset":length,"lane":11.0}]
		var entry = {"note":slide,"done":false,"key":"s","pointer":7,"sustain_last_pointer":7,"sustain_last_identity":41,"ssrg_long_touch":7,"ssrg_long_identity":41}
		var finger = func(at: float) -> void:
			var lane = SynkChart.lane_at(slide,maxf(20.0,at-TOUCH_DELAY))
			game.pointers = {7:{"world":Vector3(w.note_x(lane),.035,0),"ssrg_identity":41,"ssrg_channel":roundi(lane)}}
		game.song_time = 20.0; game.visual_song_time = 20.0; finger.call(20.0)
		fx.spawn(1,"slide",entry,7)
		var gap := 0.0; var worst := 0.0; var lit := 0.0; var dimmest := 1.0; var dark := 0; var n := 0
		var at := 20.0
		while at+STEP < 20.0+length:
			at += STEP; game.song_time = at; game.visual_song_time = at; finger.call(at)
			fx.advance_hits(STEP,true)
			# What the eye sees on the slide: the light at its position, from every flash near it.
			var x = w.note_x(SynkChart.lane_at(slide,at)); var lane_size = absf(w.note_x(1)-w.note_x(0))
			var here := 0.0; var weight := 0.0; var where := 0.0
			for h in fx.hits:
				var off = (float(h.x)-x)/lane_size
				var l = light(h)
				here = maxf(here,l*exp(-off*off))
				weight += l; where += l*off
			if at-20.0 < .1: continue   # past the head's own flash
			var d = absf(where/maxf(weight,.001)) if weight > .02 else 1.5
			gap += d; worst = maxf(worst,d); lit += here; dimmest = minf(dimmest,here); n += 1
			if here < .35: dark += 1
		print("slide %2d lanes/s: light sits %.2f lanes off (worst %.2f), light on the slide %.0f%% average, %.0f%% at its dimmest, %d of %d frames nearly dark" % [lanes_per_second,gap/n,worst,lit/n*100.0,dimmest*100.0,dark,n])
	game.queue_free(); await process_frame
	quit(0)
