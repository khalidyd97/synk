extends SceneTree
# SYNK's own hit styles (Prism Splash, Lotus Bloom, Black Hole, Equalizer): chosen in Settings and
# kept, drawn on SYNK songs only, with the same lanes and starts as the standard flash, steady
# while held and gone after it.
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: run.call_deferred()
func freeze(node: Node) -> void:
	node.set_process(false); node.set_physics_process(false)
	for child in node.get_children(): freeze(child)
func run() -> void:
	AudioServer.set_bus_mute(0, true)
	var game = load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	for i in 4: await process_frame
	game.open_lobby_settings(); await process_frame
	var picker: OptionButton = game.settings_panel.hit_style_input
	check(picker.item_count == 5 and picker.selected == game.HIT_STYLE_NAMES.keys().find(game.hit_style), "The picker shows the style in use")
	for i in range(1, 5):
		picker.item_selected.emit(i)
		check(game.hit_style == game.HIT_STYLE_NAMES.keys()[i] and picker.selected == i, "Picking %s uses it" % picker.get_item_text(i))
		check(str(saved_value("hit_look")) == game.hit_style, "%s is saved" % picker.get_item_text(i))
	freeze(game)
	game.highway_style = "synk"; game.ssrg_playable_run = true; game.ssrg_forced_run = true; game.ssrg_lane_count = 13
	game.set_mode("play"); game.countdown = 0; game.paused_mode = "play"; game.set_mode("paused"); game.visual_clock_ready = true
	var w = game.field.world; var fx = w.ssrg_theme
	check(fx.HIT_LOOKS.keys() == game.HIT_STYLE_NAMES.keys().slice(1), "Every style on offer is drawn")
	for style in fx.HIT_LOOKS:
		game.hit_style = style; game.auto_play = false
		w.refresh_highway_look(); fx.clear_hits(); fx.prefill()
		check(fx.hit_pool.all(func(h): return h.style == style), "%s: Splashes are ready before the first hit" % style)
		w.warm_scan()
		check(w.warm_seen.has(w.warm_program(fx.hit_pool[0].material)+":-"), "%s: The splash shader is prepared before play" % style)
		fx.spawn(6, "tap", {}, -999)
		var h: Dictionary = fx.hits.back()
		check(h.material.shader.resource_path == "res://scripts/%s_hit.gdshader" % style and is_equal_approx(h.x, w.note_x(6)), "%s: A hit splashes on its lane" % style)
		check(h.material.get_shader_parameter("state").x == 0.0 and h.material.get_shader_parameter("throw_way") == Vector2.ZERO, "%s: It opens on the touch frame" % style)
		var seed_one = h.material.get_shader_parameter("seed")
		fx.spawn(6, "flick", {}, -999, 1)
		check(fx.hits.size() == 1, "%s: A new hit restarts its lane's splash" % style)
		check(fx.hits[0].material.get_shader_parameter("throw_way").x > 0.0, "%s: A right flick throws the splash right" % style)
		check(fx.hits[0].material.get_shader_parameter("seed") != seed_one, "%s: No two splashes are alike" % style)
		for i in 30: fx.advance_hits(1.0/60.0, true)
		check(fx.hits.is_empty(), "%s: A splash is gone within half a second" % style)
		# Held: the lane keeps one splash whose clock never rewinds, and it sinks after the finger leaves.
		var t := 20.0; game.auto_play = true; game.visual_song_time = t
		var slide = SynkChart.note(t, 3, "slide"); slide.duration = 1.0; slide.end_lane = 9
		slide.path = [{"offset":0.0,"lane":3},{"offset":.5,"lane":3},{"offset":1.0,"lane":9}]
		var entry := {"note": slide, "done": false, "pointer": -999}
		fx.spawn(3, "slide", entry, -999)
		var before := -1.0; var steady := true
		for i in range(1, 28):
			game.visual_song_time = t+i/60.0; fx.advance_hits(1.0/60.0, true)
			var now: float = fx.hits[0].material.get_shader_parameter("state").z
			steady = steady and fx.hits.size() == 1 and now > before; before = now
		check(steady, "%s: A held note keeps one steady splash" % style)
		check(fx.hits[0].material.get_shader_parameter("state").y == 1.0, "%s: Its rim stays up while held" % style)
		var lit := {}
		for i in range(28, 60):
			game.visual_song_time = t+i/60.0; fx.advance_hits(1.0/60.0, true)
			for hit in fx.hits:
				lit[int(hit.channel)] = true
				if int(hit.channel) != 3: check(hit.touch_only and hit.material.get_shader_parameter("state").w < 1.0, "%s: A crossed lane splashes softer than a note" % style)
		check(lit.size() > 5, "%s: A slide splashes on every lane it enters" % style)
		entry.done = true; entry.ssrg_effect_until = t
		for i in 40: fx.advance_hits(1.0/60.0, true)
		check(fx.hits.is_empty(), "%s: Letting go ends every splash" % style)
	game.ssrg_forced_run = false
	fx.spawn(6, "tap", {}, -999)
	check(fx.hits.back().style == "ssrg" and not fx.hits.back().road, "Imported SSRG songs keep their own flash")
	game.change_hit_style("ssrg")
	print("Hit look failures: %d" % failures)
	game.queue_free(); await process_frame
	quit(failures)
func saved_value(key: String) -> Variant:
	var file := ConfigFile.new(); file.load("user://preferences.cfg")
	return file.get_value("effects", key, "")
