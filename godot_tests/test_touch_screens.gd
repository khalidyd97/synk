extends SceneTree
# Every screen outside gameplay is made for a phone held sideways: at an iPhone's size buttons are at least a
# finger tall and text is readable, lists follow the finger, glide and spring back at their ends, sliders
# leave an up-and-down drag to the page, and a drop-down opens a sheet of big rows.
const FINGER = 80.0   # units at 1950x900 (2.31 to a point): 35 pt, the least height of a button
const READABLE = 20.0
var failures = 0
var game
func check(ok: bool, label: String):
	if not ok: failures += 1; push_error(label)
	else: print("  ok: ", label)
func _initialize(): run.call_deferred()

func small(root_node: Node) -> Array:
	var found = []
	for n in root_node.find_children("*", "Control", true, false):
		if not n.is_visible_in_tree() or n.get_viewport() != game.get_viewport(): continue
		var r: Rect2 = n.get_global_rect()
		if r.size.x < 4 or r.size.y < 4 or not Rect2(0, 0, 1950, 900).intersects(r) or n.modulate.a < .05: continue
		var scale: float = n.get_global_transform_with_canvas().get_scale().y
		if (n is BaseButton or n is LineEdit) and r.size.y < FINGER: found.append("%s %s \"%s\" %d high" % [n.get_class(), n.name, str(n.get("text")), r.size.y])
		if n is Label and n.text.strip_edges() != "":
			var px = (n.label_settings.font_size if n.label_settings else n.get_theme_font_size("font_size")) * scale
			if px < READABLE: found.append("text \"%s\" %d" % [n.text.left(24), px])
	return found
func settle(frames = 12):
	for i in frames: await process_frame
func roomy(node: Node, label: String):
	await settle()
	var found = small(node)
	check(found.is_empty(), "%s: buttons fit a finger and text is readable %s" % [label, str(found.slice(0, 5)) if not found.is_empty() else ""])

func press(at: Vector2, down: bool):
	var e = InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = at; e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0; root.push_input(e, true)
func move(at: Vector2, by: Vector2):
	var e = InputEventMouseMotion.new(); e.position = at; e.global_position = at; e.relative = by; e.button_mask = MOUSE_BUTTON_MASK_LEFT; root.push_input(e, true)
func drag(from: Vector2, by: Vector2, steps = 10, release = true):
	press(from, true); await process_frame
	for i in steps: move(from + by * (i + 1) / steps, by / steps); await process_frame
	if release: press(from + by, false); await process_frame

func run():
	root.size = Vector2i(1950, 900); AudioServer.set_bus_mute(0, true)
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game); await settle(6)
	game.stage_intro_enabled = false
	if game.app_login: game.app_login.hide()
	# --- Sizes
	await roomy(game.lobby, "Home")
	game.lobby.show_play_browser(false); await roomy(game.lobby, "Song browser")
	game.lobby.show_gateway(); game.set_mode("library"); await roomy(game.chart_library, "Chart library")
	game.set_mode("menu"); game.open_lobby_settings()
	var settings = game.settings_panel
	for key in settings.nav_buttons: settings.show_page(key, false); await roomy(settings, "Settings, " + key)
	# --- A page of settings: lists, sliders and drop-downs
	settings.show_page("visuals", false); settings.show_section("hits", false); await settle()
	var option: OptionButton = settings.hit_style_input
	check(option.has_node("TouchOpener"), "Drop-downs open by touch")
	var before = option.selected
	option.get_node("TouchOpener").pressed.emit(); await settle()
	var sheet = game.find_child("TouchSheet", true, false)
	check(sheet != null, "A drop-down opens the touch sheet")
	if sheet:
		await roomy(sheet, "The touch sheet")
		sheet.close(); await settle()
	check(option.selected == before, "Closing the sheet changes nothing")
	game.close_lobby_settings(); await settle()
	# --- A list and a slider of our own, prepared by touch_ui.gd like every other
	var holder = Control.new(); game.ui.add_child(holder); holder.position = Vector2(300, 100); holder.size = Vector2(600, 600); holder.z_index = 100
	var layer = CanvasLayer.new(); layer.layer = 2000; game.add_child(layer); holder.reparent(layer)
	var scroll = ScrollContainer.new(); holder.add_child(scroll); scroll.size = holder.size
	var box = VBoxContainer.new(); scroll.add_child(box); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var taps = [0]
	var slider = HSlider.new(); box.add_child(slider); slider.max_value = 100; slider.step = 1; slider.value = 50
	for i in 30:
		var b = Button.new(); b.text = "Row %d" % i; b.custom_minimum_size.y = 90; box.add_child(b); b.pressed.connect(func(): taps[0] += 1)
	var spin = SpinBox.new(); box.add_child(spin); spin.max_value = 10; spin.step = .5; spin.value = 5
	await settle()
	var list = scroll.get_node_or_null("DragScroll")
	check(list != null, "A plain list becomes a touch list")
	check(slider.size.y >= FINGER and spin.size.y >= FINGER, "Sliders and number boxes grow to a finger")
	spin.get_node("More").pressed.emit(); check(is_equal_approx(spin.value, 5.5), "The + button steps a number box")
	spin.get_node("Less").pressed.emit(); check(is_equal_approx(spin.value, 5.0), "The - button steps it back")
	# Drag: follows the finger without a jump, and presses nothing.
	press(Vector2(600, 500), true); await process_frame
	move(Vector2(600, 484), Vector2(0, -16)); await process_frame
	check(scroll.scroll_vertical < 10, "A list does not jump when a drag starts (%d)" % scroll.scroll_vertical)
	for i in 10: move(Vector2(600, 474 - i * 10), Vector2(0, -10)); await process_frame
	check(absf(scroll.scroll_vertical - 104) < 8, "A list follows the finger (%d)" % scroll.scroll_vertical)
	press(Vector2(600, 384), false)
	var released = scroll.scroll_vertical
	await settle(30)
	check(scroll.scroll_vertical > released + 20, "A flicked list glides on (%d to %d)" % [released, scroll.scroll_vertical])
	check(taps[0] == 0, "A drag presses no row")
	# Touching a gliding list only stops it.
	await drag(Vector2(600, 600), Vector2(0, -300), 6)
	press(Vector2(600, 400), true); await process_frame; press(Vector2(600, 400), false); await settle(3)
	var held = scroll.scroll_vertical; await settle(10)
	check(taps[0] == 0 and absf(scroll.scroll_vertical - held) <= 1, "Touching a gliding list stops it and presses nothing")
	press(Vector2(600, 400), true); await process_frame; press(Vector2(600, 400), false); await settle(3)
	check(taps[0] == 1, "A tap on a resting list presses the row")
	# A strip of cards that is still gliding leaves an up-and-down drag to the page around it.
	var strip = ScrollContainer.new(); strip.custom_minimum_size.y = 120; strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var cards = HBoxContainer.new(); strip.add_child(cards); box.add_child(strip); box.move_child(strip, 0)
	for i in 12: var c = Button.new(); c.custom_minimum_size = Vector2(200, 110); cards.add_child(c); c.pressed.connect(func(): taps[0] += 1)
	list.stop(); scroll.scroll_vertical = 0; await settle()
	await drag(Vector2(800, 160), Vector2(-250, 0), 5)
	var across = strip.scroll_horizontal
	await drag(Vector2(600, 160), Vector2(0, -60), 6)
	check(across > 100 and scroll.scroll_vertical > 30, "A page scrolls from a strip that is still gliding (%d, %d)" % [across, scroll.scroll_vertical])
	check(taps[0] == 1, "Neither drag presses a card")
	strip.queue_free()
	# The end stretches and springs back.
	list.stop(); scroll.scroll_vertical = 0; await settle(3)
	var rest = box.position.y
	await drag(Vector2(600, 300), Vector2(0, 200), 10, false)
	check(box.position.y > rest + 20, "Past its end a list stretches (%d)" % (box.position.y - rest))
	press(Vector2(600, 500), false); await create_timer(1.2).timeout
	check(absf(box.position.y - rest) < 1.5, "Let go, it springs back")
	# The slider: up and down is the page's, sideways is its own.
	await drag(Vector2(600, 140), Vector2(0, -60), 8, false)
	check(slider.value == 50, "An up-and-down drag on a slider leaves its value alone")
	press(Vector2(600, 80), false); list.stop(); scroll.scroll_vertical = 0; await settle(3)
	await drag(Vector2(600, 140), Vector2(140, 0), 8)
	check(slider.value > 65, "A sideways drag moves a slider (%d)" % slider.value)
	layer.queue_free()
	# --- The recorder
	game.recorder.set_process(false); game.set_mode("editor"); game.document.load_notes([]); game.record_here(); game.countdown = 0
	var hold = SynkChart.note(9.7, 6, "hold"); hold.duration = .6
	game.capture.notes = [hold]; game.song_time = 10.0; game.recorder_skd_view = true
	await settle(30)
	var bar = game.correct_bar
	await roomy(bar, "Recorder, recording")
	game.toggle_arrange(); game.arrange_selection = {"note": hold, "document": false, "index": 0}; game.refresh_arrange_controls(); await settle(30)
	await roomy(bar, "Recorder, a hold selected")
	bar.buttons.more.pressed.emit(); await settle(6)
	check(bar.buttons.more.text == "Back" and not bar.buttons.delete.visible and game.note_arranger.preset_buttons.zigzag.is_visible_in_tree(), "More swaps the right side for the reshaping tools")
	bar.buttons.more.pressed.emit(); await settle(6)
	check(bar.buttons.more.text == "More" and bar.buttons.delete.visible, "Back brings the note's tools back")
	print("Touch screens: ", "PASS" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures else 0)
