extends SceneTree
# Run with an isolated APPDATA and -- before or -- after. Cyan dashes sample the road independently.
func _initialize(): run.call_deferred()

func freeze(node):
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children(): freeze(child)

func run():
	root.size = Vector2i(1600,900)
	var errors = 0
	var folder = "res://.tools/hit-review/" + OS.get_cmdline_user_args()[0] + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for design in ["classic","horizon","slide","lumen"]:
		var game = load("res://scenes/main.tscn").instantiate()
		root.add_child(game)
		await process_frame
		await process_frame
		game.stage_intro_enabled = false
		game.highway_style = "synk"
		game.synk_highway_design = "horizon" if design == "horizon" else "classic"
		game.synk_note_design = "disc"
		game.synk_backdrop_style = "dust_only"
		game.ssrg_playable_run = true
		game.ssrg_forced_run = true
		game.ssrg_lane_count = 13
		game.start_game([SynkChart.note(60,6)],false)
		game.hit_style = "lumen" if design == "lumen" else "ssrg"
		game.hit_color = ""
		game.hit_size = 1.0
		game.features.set_effect("Hit flashes",1.0)
		game.features.set_effect("Particles",1.0)
		var w = game.field.world
		var fx = w.ssrg_theme
		w.refresh_highway_look()
		for i in 6: await process_frame
		game.paused_mode = "play"
		game.set_mode("paused")
		game.visual_clock_ready = true
		game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await process_frame
		freeze(game)
		var t = 20.0*60.0/game.chart_bpm()
		game.visual_song_time = t
		for i in 3:
			w._process(0.0)
			fx._process(0.0)
		fx.clear_hits()
		fx.prefill()
		seed(12345)
		var lanes = [0,6,12]
		if design == "slide":
			var note = SynkChart.note(t-.4,0,"slide")
			note.duration = .55
			note.end_lane = 12
			note.path = [{"offset":0.0,"lane":0},{"offset":.55,"lane":12}]
			fx.spawn(0,"slide",{"note":note,"done":false,"pointer":-999},-999)
			for i in 25:
				game.visual_song_time = t-.4+i/60.0
				w.update_ssrg_warp()
				fx.advance_hits(1.0/60.0,true)
			lanes = [6,7,8,SynkChart.lane_at(note,t)]
		else:
			for lane in lanes: fx.spawn(lane,"tap",{},-999)
			fx.advance_hits(.085,true)
		await process_frame
		await RenderingServer.frame_post_draw
		var img = game.field.viewport.get_texture().get_image()
		print(design," ",img.get_size()," ",w.road_spread," ",w.bend," ",fx.hits.size()," ",game.ssrg_imported_run())
		img.save_png(folder+design+".png")
		for lane in lanes:
			for i in range(-150,700):
				var q = 1.0-i*.0005
				var pos = Vector2i(w.camera.unproject_position(Vector3(w.note_x(lane)*w.width_at(q)+w.bend_at(q),0,w.SSRG_STAGE_DISTANCE*(q-1))))
				if posmod(i,32)<18 and Rect2i(Vector2i.ONE,img.get_size()-2*Vector2i.ONE).has_point(pos):
					img.set_pixelv(pos+Vector2i.LEFT,Color.BLACK)
					img.set_pixelv(pos,Color.CYAN)
					img.set_pixelv(pos+Vector2i.RIGHT,Color.CYAN)
		img.save_png(folder+design+"_lines.png")
		if OS.get_cmdline_user_args()[0]!="before":
			# Check the actual shader separately from the CPU projection test.
			# Sample the shaft above the dome, with the brighter shards hidden.
			game.features.set_effect("Particles",0.0)
			fx.advance_hits(0.0,false)
			await process_frame
			await RenderingServer.frame_post_draw
			var clean = game.field.viewport.get_texture().get_image()
			clean.save_png(folder+design+"_no_particles.png")
			for lane in ([lanes.back()] if design=="slide" else lanes):
				var centre = w.camera.unproject_position(w.warp_point(Vector3(w.note_x(lane),0,0)))
				var delta = 0.0
				var viewport_scale = clean.get_height()/900.0
				for height in range(roundi(132*viewport_scale),roundi(158*viewport_scale)):
					var y = roundi(centre.y)-height
					var q = 1.0+(y+.5-centre.y)*w.camera.size/(clean.get_height()*w.SSRG_STAGE_DISTANCE)
					var x = w.camera.unproject_position(Vector3(w.note_x(lane)*w.width_at(q)+w.bend_at(q),0,0)).x
					var samples: Array[float] = []
					for col in range(int(x)-12,int(x)+13):
						samples.append(clean.get_pixel(col,y).get_luminance())
					# Use the centre of the shaft's bright region to average pixel quantization.
					var threshold = lerpf(samples.min(),samples.max(),.55)
					var total = 0.0
					var moment = 0.0
					for i in samples.size():
						var weight = maxf(0.0,samples[i]-threshold)
						total += weight
						moment += (int(x)-12+i+.5)*weight
					if total > 0.0:
						delta = maxf(delta,absf(moment/total-x))
				print("   lane ",lane," max column error (px) ",delta)
				if delta > 2.0: errors += 1
		game.queue_free()
		for i in 3: await process_frame
	quit(errors)
