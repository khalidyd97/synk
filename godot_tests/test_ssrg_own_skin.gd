extends SceneTree
# An imported SSRG song wears its own skin whatever SYNK's settings say: the same song is played with SYNK's
# settings as they come and with every one of them changed, and everything drawn has to be the same.
var failures := 0
var g
func check(ok: bool, what: String) -> void:
	if not ok: failures += 1; push_error(what)
func _initialize() -> void: run.call_deferred()
func frames(n: int) -> void:
	for i in n: await process_frame

func params(material: Variant, prefix: String, into: Dictionary) -> void:
	if not material is ShaderMaterial or material.shader == null: return
	for uniform in material.shader.get_shader_uniform_list():
		var value = material.get_shader_parameter(uniform.name)
		into[prefix+":"+uniform.name] = str(value.get_instance_id()) if value is Object and not value is Texture2D else (str(value.get_size()) if value is Texture2D else str(value))
	into[prefix+":shader"] = material.shader.resource_path

# Everything on screen: where it is, how big, and what its materials and labels are set to. Pooled effects are
# drawn in any order, so the nodes are counted by what they look like, not by their place in the tree.
func picture() -> Dictionary:
	var seen := {}
	var stack: Array = [g]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node.is_queued_for_deletion() or ((node is Node3D or node is CanvasItem) and not node.visible): continue
		var look := {"node": node.get_class()}
		if node is GeometryInstance3D:
			look.at = str(node.global_transform)
			params(node.material_override, "", look)
			if node is MeshInstance3D and node.mesh: look.box = str(node.mesh.get_aabb())
		elif node is CanvasItem:
			look.tint = str(node.modulate*node.self_modulate)
			params(node.material, "", look)
			if node is Label: look.ink = str(node.get_theme_color("font_color"))
		if look.size() > 1:
			var text := "\n".join(look.keys().map(func(k): return "%s %s" % [k, look[k]]))
			seen[text] = int(seen.get(text, 0))+1
		stack.append_array(node.get_children())
	return seen

func song() -> Array:
	var hold = SynkChart.note(5.3, 3, "hold"); hold.duration = 1.0
	var slide = SynkChart.note(5.3, 8, "slide"); slide.duration = 1.0; slide.end_lane = 10; slide.ssrg_path = true
	slide.path = [{"offset":0.0,"lane":8.0},{"offset":.5,"lane":10.0},{"offset":1.0,"lane":10.0}]
	return [SynkChart.note(5.2, 1), hold, slide, SynkChart.note(5.4, 6, "flick"), SynkChart.note(5.02, 5)]

# The song as the SSRG list starts it, stopped at 5 s with a hit of every kind just landed.
func play(shot: String = "") -> Dictionary:
	seed(7)
	g.set_process(true); g.field.world.set_process(true); g.field.set_process(true)
	g.ssrg_playable_previous_style = g.highway_style; g.ssrg_playable_run = true; g.ssrg_forced_run = false; g.ssrg_lane_count = 13; g.highway_style = "ssrg"
	g.field.world.refresh_highway_look()
	g.start_game(song(), false)
	while g.field.world.prebuilding: g.field.world.step_prebuild()
	g.set_process(false); g.field.world.set_process(false); g.field.set_process(false)
	g.countdown = 0; g.audio.stop(); g.hud_motion_time = 3.0
	if g.stage_intro: g.stage_intro.visible = false
	g.field.world.clear_hit_effects()
	g.song_time = 5.0; g.visual_song_time = 5.0
	g.field.world._process(0.0)
	for kind in [["tap", 2], ["hold", 4], ["flick", 9]]: g.field.world.spawn_hit(kind[1], kind[0])
	g.field.world._process(1.0/60.0)
	var result = picture()
	if shot != "":
		g.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		g.field.set_process(true); await frames(4); g.field.set_process(false)
		await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(shot)
	return result

func change_everything() -> void:
	g.change_highway_look("colors", "theme")
	for group in SynkGameplayColors.GROUPS.values():
		for key in group: g.change_gameplay_color(key, "33ff22")
	g.change_highway_look("rail_color", "ff00ff"); g.change_highway_look("band_color", "00ff00")
	g.change_hit_look("size", 1.6); g.change_hit_look("color", "ff0000"); g.change_hit_style("hole")
	g.change_note_sizing("note_size", .7); g.change_note_sizing("trail_width", 2.0); g.change_note_brightness(.4)
	g.change_trail_style("solid"); g.change_note_thickness(3); g.change_lane_rings(false)
	g.change_synk_highway_design("horizon")
	for key in g.features.EFFECT_NAMES: g.features.set_effect(key, .3)
	for key in ["mirror", "hidden", "window_preview"]: g.extras.set_setting(key, true)
	g.change_highway_look("style", "synk")

func run() -> void:
	root.size = Vector2i(1950, 900); AudioServer.set_bus_mute(0, true)
	g = load("res://scenes/main.tscn").instantiate(); root.add_child(g); await frames(3)
	if g.app_login: g.app_login.hide()
	for node in g.find_children("*", "Control", true, false):
		if node.get_script() and node.get_script().resource_path.ends_with("app_intro.gd"): node.queue_free()
	g.stage_intro_enabled = false; await frames(2)
	# SHOTS=<file.png> [CHANGED=1]: only draws the song, with SYNK's settings as they come or all changed.
	var shot = OS.get_environment("SHOTS")
	if shot != "":
		if OS.get_environment("CHANGED") != "": change_everything()
		await play(shot); quit(); return
	for look in ["", "smtown", "pledis", "sbts"]:
		if look == "": g.change_highway_look("style", "ssrg")
		g.change_ssrg_look(look)
		if look == "": await play(); g.set_mode("menu"); await frames(2)   # the first run also builds what later ones reuse
		var plain: Dictionary = await play(); g.set_mode("menu"); await frames(2)
		change_everything()
		var changed: Dictionary = await play()
		check(g.live[0].note.lane == 1 or g.live.any(func(e): return int(e.note.lane) == 1), "Skin '%s': Mirror leaves an SSRG song alone" % look)
		g.set_mode("menu"); await frames(2)
		check(g.highway_style == "synk" and g.hit_color == "ff0000" and is_equal_approx(g.trail_width, 2.0) and g.gameplay_colors.size() > 5 and is_equal_approx(g.features.effect("Hit flashes"), .3), "Skin '%s': SYNK's own settings are untouched after the song" % look)
		var different: Array = changed.keys().filter(func(key): return changed[key] != plain.get(key, 0))
		var gone: Array = plain.keys().filter(func(key): return plain[key] != changed.get(key, 0))
		check(plain.size() > 30, "Skin '%s': the picture was read (%d nodes)" % [look, plain.size()])
		if not different.is_empty() or not gone.is_empty():
			check(false, "Skin '%s': %d things drawn follow SYNK's settings" % [look, maxi(different.size(), gone.size())])
			for i in mini(3, different.size()):
				var near: PackedStringArray = gone[mini(i, gone.size()-1)].split("\n") if not gone.is_empty() else PackedStringArray()
				print("  now ", " | ".join(Array(different[i].split("\n")).filter(func(line): return not line in near)).left(500))
				print("  was ", " | ".join(Array(near).filter(func(line): return not line in different[i].split("\n"))).left(500))
		# Back as they were, for the next skin.
		g.reset_gameplay_colors(); g.reset_highway_look(); g.change_hit_look("size", 1.0); g.change_hit_look("color", ""); g.change_hit_style("ssrg")
		g.change_note_sizing("note_size", 1.0); g.change_note_sizing("trail_width", 1.0); g.change_note_brightness(g.DEFAULT_NOTE_BRIGHTNESS)
		g.change_trail_style("neon"); g.change_note_thickness(0); g.change_lane_rings(true); g.change_synk_highway_design("classic")
		for key in g.features.EFFECT_NAMES: g.features.set_effect(key, g.features.effect_default(key))
		for key in ["mirror", "hidden", "window_preview"]: g.extras.set_setting(key, false)
	print("SSRG own skin: ", "PASS" if failures == 0 else str(failures)+" FAILED")
	quit(1 if failures else 0)
