extends SceneTree
# The pause of an imported SSRG song: SYNK's pause look in its own code (ssrg_pause_card.gd), with a skin switch
# that changes the stage behind it at once and is kept for the next song.
var failures:=0
var g
func check(ok:bool,what:String) -> void:
	if not ok:failures+=1;push_error(what)
func _initialize() -> void:run.call_deferred()
func frames(n:int) -> void:
	for i in n:await process_frame
func shot(name:String) -> void:
	var to:=OS.get_environment("SHOTS")
	if to=="":return
	await create_timer(.4).timeout;await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(to+name+".png")
func press(button:Button) -> void:
	# Through the window, as a finger does: nothing may lie over the button.
	for down in [true,false]:
		var e:=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.position=button.get_global_rect().get_center();e.global_position=e.position
		root.push_input(e,true);await process_frame
	await frames(2)
func start(imported:bool) -> void:
	var notes:=[];for i in 40:notes.append(SynkChart.note(2.0+i*.2,[1,4,8,11][i%4],["tap","flick"][int(i%5==0)]))
	g.ssrg_playable_previous_style="synk";g.ssrg_playable_run=imported;g.ssrg_forced_run=not imported;g.ssrg_lane_count=13;g.highway_style="ssrg" if imported else "synk"
	g.field.world.refresh_highway_look();g.start_game(notes,false)
	while g.field.world.prebuilding:g.field.world.step_prebuild()
	g.countdown=0;g.song_time=3.0;g.visual_song_time=3.0;await frames(3)
func run() -> void:
	root.size=Vector2i(1950,900);AudioServer.set_bus_mute(0,true)
	g=load("res://scenes/main.tscn").instantiate();root.add_child(g);await frames(3)
	g.app_login.hide()
	for node in g.find_children("*","Control",true,false):
		if node.get_script() and node.get_script().resource_path.ends_with("app_intro.gd"):node.queue_free()
	g.stage_intro_enabled=false;g.change_ssrg_look("");await frames(2)
	var source:=FileAccess.get_file_as_string("res://scripts/ssrg_pause_card.gd")
	check(not "pause_card.gd\")" in source.replace("ssrg_pause_card","") and not "pause_action" in source and not "neon_action" in source,"The SSRG card shares no code with SYNK's pause")
	if OS.get_environment("SHOTS")!="":
		await start(false);g.toggle_pause(false);await shot("synk");g.set_mode("menu");await frames(2)
	await start(true);g.toggle_pause(false);await create_timer(.4).timeout
	var card=g.skd_flow.card
	check(card.menu.visible and not card.ask.visible and not g.modal.visible,"An SSRG song shows its own pause card")
	# Everything is on the card, on screen, a finger's size, and nothing overlaps.
	var seen:Array=card.menu.find_children("*","Button",true,false)
	var screen:=Rect2(Vector2.ZERO,card.size)
	for i in seen.size():
		var a:Rect2=seen[i].get_global_rect()
		check(card.menu.get_global_rect().encloses(a) and screen.encloses(a) and a.size.y>=95 and a.size.x>=95,"%s fits and is big enough (%s)" % [seen[i].name,a])
		for j in range(i+1,seen.size()):check(not a.grow(-1).intersects(seen[j].get_global_rect().grow(-1)),"%s and %s do not overlap" % [seen[i].name,seen[j].name])
	check((card.menu.get_global_rect().get_center()-g.safe_rect_for(card).get_center()).length()<1.5,"The card is centred")
	check(card.skin_buttons.keys()==g.SSRG_LOOKS and card.skin_buttons[""].chosen,"Every skin is on it, the worn one chosen")
	await shot("current")
	# Each skin: worn at once, on the stage behind too, and the run stays where it was.
	var stamp=g.song_time
	for look in ["smtown","pledis","sbts","loop",""]:
		var t0:=Time.get_ticks_usec();await press(card.skin_buttons[look]);var ms:=(Time.get_ticks_usec()-t0)/1000.0
		print("skin '%s' on in %.0f ms" % [look,ms])
		check(g.ssrg_look_setting()==look and card.skin_buttons[look].chosen and card.skin_buttons.values().filter(func(b):return b.chosen).size()==1,"Skin '%s' is chosen by one tap" % look)
		check(g.ssrg_skin()==("sbts" if look=="loop" else look),"Skin '%s' is on the stage (%s)" % [look,g.ssrg_skin()])
		check(g.mode=="paused" and card.menu.visible and is_equal_approx(g.song_time,stamp),"Skin '%s': still paused at the same place" % look)
		await shot(look if look!="" else "again")
	# Speed.
	var before=g.ssrg_speed_setting();var synk_before=g.synk_speed_setting()
	await press(card.buttons.pause_speed_up);check(is_equal_approx(g.ssrg_speed_setting(),before+.1) and card.speed.text=="%.1f" % (before+.1),"+ raises the SSRG speed (%s)" % card.speed.text)
	await press(card.buttons.pause_speed_down);check(is_equal_approx(g.ssrg_speed_setting(),before) and is_equal_approx(g.synk_speed_setting(),synk_before),"- lowers it, SYNK's stays")
	# Song list asks; Cancel comes back; Resume goes on in the new skin.
	await press(card.skin_buttons["pledis"])
	await press(card.buttons.pause_lobby);check(card.ask.visible and not card.menu.visible,"Song list asks first");await shot("leave")
	await press(card.buttons.lobby_cancel);check(card.menu.visible and not card.ask.visible and g.mode=="paused","Cancel comes back to the pause")
	await press(card.buttons.pause_resume);check(g.mode=="play" and not card.menu.visible and g.ssrg_skin()=="pledis","Resume goes on in the skin just picked")
	g.toggle_pause(false);await frames(2);await press(card.buttons.pause_retry);check(g.mode=="play" and g.song_time<1.0 and g.ssrg_skin()=="pledis","Restart starts over in it")
	g.toggle_pause(false);await frames(2);await press(card.buttons.pause_lobby);await press(card.buttons.lobby_ok)
	check(g.mode=="menu" and g.ssrg_playables.song_page.visible and not g.lobby.visible,"Leave goes to the song list")
	g.set_mode("menu");await start(false);g.toggle_pause(false);await frames(2)
	check(g.modal.visible and not card.menu.visible,"SYNK's songs keep SYNK's pause")
	print("SSRG pause card: ","PASS" if failures==0 else str(failures)+" FAILED");quit(1 if failures else 0)
