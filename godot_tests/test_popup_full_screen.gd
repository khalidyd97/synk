extends SceneTree
## Every popup's shade covers the whole display, safe-area insets included (iPhone landscape: notch sides
## and the home bar): the SSRG song list's sort menu and settings, in-game dialog windows ("Add a game"),
## and the SSRG pause popup. user://preferences.cfg is restored at the end.
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func covers(node:Control,screen:Rect2) -> bool:
	return node!=null and node.is_visible_in_tree() and node.get_global_rect().grow(1.0).encloses(screen)

func _initialize() -> void: run.call_deferred()
func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size=Vector2i(1600,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.app_login.hide()
	for child in game.get_children():
		if child is CanvasLayer and child.layer>=90:child.hide()
	game.prefs.set_value("ssrg","preview",false)
	# Each game's own look (not Unified UI), whatever this machine's saved preference is: headless, the
	# unified page settles its layout later than this test measures it.
	game.prefs.set_value("ssrg","unified_ui",false);SsrgGameArt.unified=false
	game.library.songs.append({"id":"popup_fixture","title":"Popup","artist":"A","album":"B","ssrg":[13],"ssrg_game":"POPUPTEST","length":120.0,"file":"x.ogg","added":0.0,"ssrg_charts":[{"keys":13,"variant":"lv13","notes":100,"density":2.0}]})
	var browser=game.ssrg_playables
	game.set_mode("menu");game.open_ssrg_playables()
	browser.open_game("POPUPTEST")
	for i in 60:await process_frame
	var full=game.size
	# Set every frame: a window resize (some saved display settings cause one) re-reads the real
	# display's safe area, which in a test is the whole window.
	for i in 30:
		game.set_safe_area_pixels(Rect2(full.x*.0556,0,full.x*(1.0-.1112),full.y*.946),full);await process_frame
	var screen=browser.get_global_rect()
	var page=browser.song_page.get_global_rect()
	check(page.position.x-screen.position.x>30.0 and screen.end.y-page.end.y>30.0,"The test insets leave room around the page")
	browser.open_sort_menu()
	await process_frame
	check(covers(browser.menu_layer.get_child(0),screen),"The sort menu's shade covers the whole display")
	browser.close_menu()
	browser.open_ssrg_settings()
	await process_frame
	check(covers(browser.ssrg_settings.get_child(0),screen),"SSRG settings' shade covers the whole display")
	# A rotation (a new safe area) while it is open: the shade follows.
	game.set_safe_area_pixels(Rect2(full.x*.03,full.y*.04,full.x*.94,full.y*.9),full)
	for i in 10:await process_frame
	check(covers(browser.ssrg_settings.get_child(0),browser.get_global_rect()),"The settings' shade still covers the display after the safe area changes")
	browser.close_ssrg_settings()
	# An in-game dialog window dims the whole display behind it.
	var dialog=browser.games_page.add_dialog
	dialog.popup_centered()
	await process_frame
	var layer:CanvasLayer=dialog.get_meta("synk_dim_layer") if dialog.has_meta("synk_dim_layer") else null
	var shade:ColorRect=layer.get_node("Shade") if layer else null
	check(layer!=null and layer.visible and shade!=null and shade.get_global_rect().grow(1.0).encloses(Rect2(Vector2.ZERO,Vector2(root.size))),"'Add a game' dims the whole display")
	dialog.hide()
	await process_frame
	check(layer!=null and not layer.visible,"The dim goes with the dialog")
	# Create charts (chart library): every popup is full screen. Its shade covers the whole display and
	# its card fills the safe area (less a small margin).
	browser.hide()
	game.set_mode("library")
	var safe_px=Rect2(full.x*.05,0,full.x*.9,full.y*.95)
	for i in 10:
		game.set_safe_area_pixels(safe_px,full);await process_frame
	var lib=game.chart_library
	var display=Rect2(Vector2.ZERO,game.size)
	var fills_safe=func(card:Control) -> bool:
		var r=card.get_global_rect()
		return card.is_visible_in_tree() and r.size.x>=safe_px.size.x*.95 and r.size.y>=safe_px.size.y*.93 and safe_px.grow(1.0).encloses(r)
	lib.ask_level("editor");await process_frame
	check(covers(lib.level_popup.get_node("Shade"),display),"The new chart level picker's shade covers the whole display")
	check(fills_safe.call(lib.level_popup.get_child(1).get_child(0)),"The level picker fills the safe area")
	lib.level_popup.visible=false
	lib.ask_delete(lib.selected_entry());await process_frame
	check(covers(lib.confirm.get_node("Shade"),display),"Manage's delete prompt shade covers the whole display")
	check(fills_safe.call(lib.confirm.get_child(1).get_child(0)),"The delete prompt fills the safe area")
	lib.confirm.visible=false
	game.open_chart_history(lib.selected_id,lib.selected_variant);await process_frame;await process_frame
	var history:Control=null
	for child in game.ui.get_children():if child.has_method("close_view"):history=child
	check(history!=null and covers(history.get_child(0),display),"Version history's shade covers the whole display")
	check(history!=null and fills_safe.call(history.canvas.get_child(0)),"Version history fills the safe area")
	if history:history.close_view()
	# Everywhere else: each popup's shade covers the whole display and its card fills the safe area.
	var fit_checks=func(label:String,shade:Control,card:Control) -> void:
		# Past each popup's entrance animation. The game re-reads the real display's safe area every frame,
		# so the test's insets are set again and every popup refitted right before checking.
		for i in 3:
			game.set_safe_area_pixels(safe_px,full);await create_timer(.25).timeout
		game.set_safe_area_pixels(safe_px,full)
		for fit in root.find_children("PopupFit","",true,false):fit.fit()
		for picker in root.find_children("*","Control",true,false):if picker.has_method("card_area"):picker.layout()
		check(shade!=null and covers(shade,display),label+": the shade covers the whole display")
		check(card!=null and fills_safe.call(card),label+": the card fills the safe area")
	game.set_mode("editor")
	game.features.open_tools()
	var tools:Control=game.features.overlay
	await fit_checks.call("Chart tools",tools.get_child(0),tools.find_child("PopupFit",true,false).get_parent())
	tools.queue_free();game.features.overlay=null
	game.build_shape_picker();game.shape_picker.visible=true;game.record_tools.visible=true
	await fit_checks.call("Letter shapes",game.shape_picker.get_child(0),game.shape_picker.get_child(1))
	game.shape_picker.visible=false;game.record_tools.visible=false
	game.open_stage_fx_picker("",func(_s):pass)
	await fit_checks.call("Stage FX picker",game.stage_fx_picker.get_child(0),game.stage_fx_picker.get_child(1))
	game.stage_fx_picker.get_parent().queue_free();game.stage_fx_picker=null
	var fx_list=game.correct_bar.fx_list
	fx_list.card.visible=true
	game.correct_bar.popup_layer.visible=true
	await fit_checks.call("Stage FX notes list",fx_list.card.get_child(0),fx_list.card.get_child(1))
	fx_list.card.visible=false
	var sheet=preload("res://scripts/color_picker_sheet.gd").open(game.ui,"Colour",Color.RED,func(_c):pass,Callable(),Callable(),game)
	await fit_checks.call("Colour picker",sheet.shade,sheet.card)
	sheet.queue_free()
	game.start_game([SynkChart.note(5.0,6)],false,"full");game.toggle_pause()
	for i in 4: await process_frame
	# SYNK's pause is a compact card (test_pause_card.gd), but its dimming still covers the whole display.
	check(covers(game.pause_backdrop,Rect2(Vector2.ZERO,game.size)),"Pause menu: the shade covers the whole screen")
	check(game.safe_area_rect.encloses(game.modal.get_global_rect()),"Pause menu: the card stays inside the safe area")
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("popup full screen: ","PASS" if failures==0 else "FAIL %d" % failures)
	quit(1 if failures>0 else 0)
