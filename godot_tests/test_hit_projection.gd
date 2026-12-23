extends SceneTree
# Project actual strip row midpoints from the pooled mesh and its shader parameters.
var failures = 0
var worst_angle = 0.0
var worst_offset = 0.0

func _initialize(): run.call_deferred()

func check(ok, message):
	if not ok:
		failures += 1
		push_error(message)

func freeze(node):
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func check_hit(w, h, lane):
	var cam = w.camera
	var x = w.note_x(lane)
	var note = cam.unproject_position(w.warp_point(Vector3(x,0,0)))
	var q = .999
	var ahead = cam.unproject_position(Vector3(x*w.width_at(q)+w.bend_at(q),0,w.SSRG_STAGE_DISTANCE*(q-1)))
	var params = h.material.get_shader_parameter("lane")
	var vertices = h.node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var rows = [[],[]]
	for i in range(0,vertices.size(),2):
		if vertices[i].y > 1: break
		var v = (vertices[i]+vertices[i+1])*.5
		if v.z < 0: continue
		var size = params.z*h.node.scale.x
		var point = w.warp_point(Vector3(params.x+v.x*size,0,-v.z*size*params.w))
		var local = (point - Vector3(h.node.global_position.x,0,0))/h.node.scale.x
		rows[int(v.y)].append(cam.unproject_position(h.node.to_global(local)))
	for row in rows:
		var offset = note.distance_to(row[0])
		var angle = absf(rad_to_deg((ahead-note).angle_to(row[1]-row[0])))
		worst_angle = maxf(worst_angle,angle)
		worst_offset = maxf(worst_offset,offset)
		check(offset < .25,"Lane %s centre off by %s px" % [lane,offset])
		check(angle < 2.0,"Lane %s axis off by %s degrees" % [lane,angle])

func run():
	root.size = Vector2i(1600,900)
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	freeze(game)
	game.highway_style = "synk"
	game.ssrg_playable_run = true
	game.ssrg_forced_run = true
	game.ssrg_lane_count = 13
	game.set_mode("play")
	game.paused_mode = "play"
	game.set_mode("paused")
	game.visual_clock_ready = true
	var w = game.field.world
	var fx = w.ssrg_theme
	w.refresh_highway_look()
	fx.prefill()
	await process_frame
	var beat = 60.0/game.chart_bpm()
	for design in ["classic","horizon"]:
		game.synk_highway_design = design
		game.visual_song_time = 20.0*beat
		w.apply_camera()
		w.update_ssrg_warp()
		check(design!="horizon" or w.road_spread>0,"Spread is active")
		for style in ["ssrg","lumen"]:
			game.hit_style = style
			game.hit_size = 1.6 if style=="lumen" else .6
			for lane in 13:
				fx.spawn(lane,"tap",{},-999)
				var h = fx.hits.back()
				check(h.road and h.style==style,"Road hit uses selected style")
				check_hit(w,h,lane)
			fx.advance_hits(1.0,true)
	w.warm_scan()
	check(w.warm_seen.has(w.warm_program(fx.hit_pool[0].material)+":-"),"Pooled road shader prepared")
	var t = game.visual_song_time
	var slide = SynkChart.note(t,0,"slide")
	slide.duration = 1.0
	slide.end_lane = 12
	slide.path = [{"offset":0.0,"lane":0},{"offset":1.0,"lane":12}]
	# SYNK mode: a light rides on the slide itself, at full strength, and each lane it reaches bursts
	# once on its centre (no touch here).
	var entry = {"note":slide,"done":false,"pointer":-999}
	fx.spawn(0,"slide",entry,-999)
	check(fx.hits.back().road and fx.hits.back().age>=fx.QUICK_OPEN,"Slide head opens at its brightest")
	var lit := {}
	for i in range(1,55):
		game.visual_song_time = t+i/60.0
		w.update_ssrg_warp()
		fx.advance_hits(1.0/60.0,true)
		var riders = fx.hits.filter(func(h): return h.riding)
		check(riders.size()==1,"One light rides the slide")
		var lane = SynkChart.lane_at(slide,game.visual_song_time)
		check(is_equal_approx(riders[0].x,w.note_x(lane)),"The light is exactly on the slide")
		check_hit(w,riders[0],lane)
		var clock = riders[0].material.get_shader_parameter("clocks").x*fx.HIT_LIFE
		check(clock>=fx.QUICK_OPEN-.0001 and clock<=fx.HOLD_RETRIGGER+.0001,"The held light never fades")
		for h in fx.hits:
			if h.riding: continue
			lit[int(h.channel)] = true
			check_hit(w,h,fx.flash_lane_value(int(h.channel)))
	check(lit.keys().size()==10,"Every lane the slide has reached burst (got %s)" % [lit.keys()])
	# Let go for good: the light plays out where it is.
	entry.done = true
	fx.advance_hits(1.0/60.0,true)
	check(fx.hits.all(func(h): return not h.riding),"The light stops riding when the slide ends")
	fx.advance_hits(1.0,true)
	check(fx.hits.is_empty() and fx.driven.is_empty(),"and fades out")
	var before = fx.hits.size()
	fx.spawn(6,"tap",{},-999); fx.spawn(6,"tap",{},-999)
	check(fx.hits.filter(func(h): return int(h.channel)==6).size()==1 and fx.hits.size()<=before+1,"A new hit restarts its lane's flash instead of adding one")
	fx.advance_hits(1.0,true)
	game.ssrg_forced_run = false
	fx.spawn(12,"tap",{},-999)
	var imported = fx.hits.back()
	check(not imported.road and imported.node.rotation.is_equal_approx(w.camera.rotation),"Imported flash remains upright")
	print("Hit projection failures: ",failures,", max degrees ",worst_angle,", max pixels ",worst_offset)
	game.queue_free()
	await process_frame
	quit(failures)
