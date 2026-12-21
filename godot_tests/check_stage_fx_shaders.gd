extends SceneTree
# Draws the SYNK stage (and the Horizon road) with each Stage FX scene held still, once with the
# shaders holding every scene and once with the copy that has just that scene built in
# (wild_scenes.gd shader_with), and compares the pictures: they must match. Windowed (it renders).
#   godot --path . -s godot_tests/check_stage_fx_shaders.gd -- <chart.json> [--design horizon|classic]
#       [--only scene,scene] [--save dir]
var game
var world
var failures = 0

func _initialize(): run.call_deferred()

func shot() -> Image:
	await process_frame; await process_frame; await process_frame
	return root.get_texture().get_image()

# Pixels differing by more than 3/255 in any channel, and the largest difference; brightness (the
# picture's mean, x255) in z and w.
func compare(a: Image, b: Image) -> Vector4:
	var count = 0; var worst = 0.0; var sum_a = 0.0; var sum_b = 0.0; var n = 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca = a.get_pixel(x, y); var cb = b.get_pixel(x, y)
			var d = maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
			worst = maxf(worst, d)
			if d > 3.0 / 255.0: count += 1
			sum_a += ca.r + ca.g + ca.b; sum_b += cb.r + cb.g + cb.b; n += 3
	return Vector4(count, worst * 255.0, sum_a / n * 255.0, sum_b / n * 255.0)

func hold(scene: String, use_copies: bool) -> void:
	world.stage_fx_ready.clear()
	if use_copies:
		for shader in [world.STAGE_FX_STAGE, world.STAGE_FX_ROAD]:
			for i in [-1, SynkWildScenes.index(scene)]:
				SynkWildScenes.shader_with(shader, i)
				world.stage_fx_ready["%s|%d" % [shader.resource_path, i]] = true
	if scene == "":
		world.wild_age = -1.0
	else:
		if world.wild_scene != scene or world.wild_age < 0.0:
			world.go_wild(scene, 6.0, {}); world.wild_bursts.clear()   # no hit bursts: they animate on their own
			world.miss_shake_remaining = 0.0   # nor a shake (it would never settle with no time passing)
		world.wild_age = .6; world.wild_fade_from = -1.0; world.wild_time = 99.0
	# Uniforms and shaders set for this state, with no time passing.
	world._process(0.0); world.ssrg_theme._process(0.0)
	if OS.get_cmdline_user_args().has("--debug"): print("   %s copies=%s cam=%s shake=%s wild_lane=%s pos=%s" % [scene, use_copies, world.camera.global_transform.origin, world.get("ssrg_shake_x"), world.wild_lane, world.position])

func run():
	var args = OS.get_cmdline_user_args()
	var path = args[0]
	var design = "horizon"; var only: Array = []; var save = ""
	for i in args.size():
		if args[i] == "--design": design = args[i + 1]
		if args[i] == "--only": only = Array(args[i + 1].split(","))
		if args[i] == "--save": save = args[i + 1]
	root.size = Vector2i(1280, 592)
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	for k in 10: await process_frame
	AudioServer.set_bus_volume_db(0, -80)
	game.highway_style = "synk"; game.synk_highway_design = design
	game.stage_intro_enabled = false
	game.start_game(JSON.parse_string(FileAccess.get_file_as_string(path)).notes, true)
	world = game.field.world
	var waited = 0
	while (game.countdown > 0 or game.gameplay_start_lead > 0 or world.prebuilding) and waited < 2000:
		await process_frame; waited += 1
	for k in 90: await process_frame
	# Everything held still from here: only hold() moves the stage on (by no time at all).
	game.set_process(false); world.set_process(false); world.ssrg_theme.set_process(false)
	var scenes: Array = [""] + SynkWildScenes.ORDER
	if not only.is_empty(): scenes = only
	print("design=%s stage=%s" % [design, game.synk_stage()])
	for scene in scenes:
		hold(scene, false); var a = await shot()
		hold(scene, true); var b = await shot()
		var copy_used = world.cover_backdrop.material_override.shader != world.STAGE_FX_STAGE
		hold(scene, false); var a2 = await shot()
		var noise = compare(a, a2); var diff = compare(a, b)
		# The same picture, give or take: the scenes' random pieces (a sin() hash) can land elsewhere in
		# a smaller program, as they do on another GPU, so allow a few changed pixels (3% of the frame)
		# and the same overall brightness (within 4%, or 0.5/255 on a dark frame).
		var samples = (a.get_width() / 2) * (a.get_height() / 2)
		var ok = copy_used and diff.x <= noise.x + samples * .03 and absf(diff.w - diff.z) <= maxf(.5, diff.z * .04)
		if not ok: failures += 1
		print("%s %-11s differs %6d px (max %3.0f/255)  brightness %5.2f / %5.2f  same shader twice %6d px%s" % ["ok  " if ok else "FAIL", scene if scene != "" else "(none)", int(diff.x), diff.y, diff.z, diff.w, int(noise.x), "" if copy_used else "  (copy not used)"])
		if save != "" and (not ok or scene in ["confetti", "prism"]):
			a.save_png("%s/%s_all.png" % [save, scene]); b.save_png("%s/%s_copy.png" % [save, scene])
	print("FAILURES: %d" % failures)
	game.queue_free(); await process_frame; quit(failures)
