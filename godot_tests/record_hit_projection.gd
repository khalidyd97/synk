extends SceneTree
# Desktop Movie Maker fixture for the hit projection preview.

const LANES = [0, 6, 12, 3, 9, 2, 10, 6]
const SWITCH_BEATS = [0, 18]
const CAPTIONS = ["Classic", "Horizon"]
var frame = 0

func _initialize() -> void:
	run.call_deferred()

func slide(at: float, beat: float, reverse: bool) -> Dictionary:
	var from = 12 if reverse else 0
	var to = 0 if reverse else 12
	var note = SynkChart.note(at, from, "slide")
	note.duration = beat * 2.75
	note.end_lane = to
	note.ssrg_path = true
	note.path = [{"offset": 0.0, "lane": from}, {"offset": note.duration, "lane": to}]
	return note

func run() -> void:
	root.unfocusable = true
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 14: await process_frame
	game.highway_style = "synk"
	game.stage_intro_enabled = false
	game.synk_note_design = "pill"
	game.synk_highway_design = "classic"
	game.synk_backdrop_style = "dust_only"
	game.hit_style = "ssrg"
	game.hit_size = 1.0
	game.hit_color = ""
	game.ssrg_playable_run = true
	game.ssrg_forced_run = true
	game.ssrg_lane_count = 13
	game.features.set_effect("Hit flashes", 1.0)
	game.features.set_effect("Particles", 1.0)
	var beat: float = 60.0 / game.chart_bpm()
	var notes = []
	for section in SWITCH_BEATS.size():
		var first = SWITCH_BEATS[section]
		for i in 3:
			notes.append(SynkChart.note((first + .8 + i * .65) * beat, LANES[i]))
		for lane in [0, 6, 12]:
			notes.append(SynkChart.note((first + 3.0) * beat, lane))
		if section == 0 or section == 2:
			var held = SynkChart.note((first + 4.1) * beat, 6, "hold")
			held.duration = beat * 1.2
			notes.append(held)
		else:
			notes.append(SynkChart.note((first + 4.5) * beat, 2, "flick"))
		notes.append(slide((first + 5.6) * beat, beat, section % 2 == 1))
		if section >= 2:
			for i in 4:
				notes.append(SynkChart.note((first + 9.0 + .65*i) * beat, LANES[(i + 4) % LANES.size()]))
	game.start_game(notes, true)
	game.countdown = 0
	game.gameplay_start_lead = .65
	game.song_time = -.65
	var world = game.field.world
	world.refresh_highway_look()
	var layer = CanvasLayer.new()
	layer.layer = 120
	root.add_child(layer)
	# Record the game field as in the still capture, with a stage caption.
	game.field.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var gameplay = TextureRect.new()
	gameplay.texture = game.field.viewport.get_texture()
	gameplay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gameplay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(gameplay)
	gameplay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title = Label.new()
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", Color("edf6ff"))
	title.add_theme_color_override("font_outline_color", Color("0c1222"))
	title.add_theme_constant_override("outline_size", 7)
	layer.add_child(title)
	title.position = Vector2(27, root.get_visible_rect().size.y - 57)
	title.text = CAPTIONS[0]
	var section = 0
	var reached_start = false
	for i in 2400:
		await process_frame
		frame += 1
		# Keep the offline autoplay moving if the capture window loses focus.
		if game.mode == "paused" and game.paused_mode == "play":
			game.set_mode("play", false)
			game.audio.stream_paused = false
		if not reached_start and game.song_time >= 0:
			reached_start = true
			print("CAPTURE_START ", frame, " time ", game.song_time)
		if section + 1 < SWITCH_BEATS.size() and game.song_time >= (SWITCH_BEATS[section+1]-.35)*beat:
			section += 1
			game.synk_highway_design = "horizon" if section == 1 else "classic"
			world.refresh_highway_look()
			title.text = CAPTIONS[section]
			print("CAPTURE_SECTION ", section, " frame ", frame, " song time ", game.song_time)
		if game.song_time >= 28.0 * beat:
			print("CAPTURE_END ", frame, " time ", game.song_time, " combo ", game.max_combo, " judged ",game.judged)
			quit(0)
			return
	push_error("Capture stopped at %s in %s mode" % [game.song_time, game.mode])
	quit(1)
