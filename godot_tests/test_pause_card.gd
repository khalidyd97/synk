extends SceneTree
# SYNK's pause is a compact card over the dimmed stage (scripts/pause_card.gd), not a full screen: everything
# on it stays inside it, nothing overlaps, and each kind of pause shows its own actions.
# Also: the touch light of the two outermost lanes runs on to the rail beside them.
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func _initialize() -> void: run.call_deferred()
var game
func frames(n:int) -> void:
	for i in n: await process_frame
func check_card(kind:String,shown:Array,labels:Array) -> void:
	await create_timer(.35).timeout
	var card=game.modal; var area=card.get_global_rect(); var screen=game.get_global_rect()
	check(card.visible and game.pause_backdrop.visible and game.pause_backdrop.color.a<.8,kind+": the stage stays in sight behind the card")
	check(area.size.x<screen.size.x*.62 and area.size.y<screen.size.y*.75,kind+": the card is not full screen (%s of %s)"%[area.size,screen.size])
	check(area.get_center().distance_to(screen.get_center())<2.0,kind+": the card is centred")
	var seen=[]
	for button in [game.primary,game.pause_restart,game.pause_home,game.pause_editor_here]:
		if button.visible: seen.append(button)
	check(seen==shown,kind+": the right actions show")
	check(shown.map(func(b): return b.caption.text)==labels,kind+": labels %s"%[shown.map(func(b): return b.caption.text)])
	var parts=seen+[game.pause_settings]
	if game.pause_speed.visible: parts+=[game.pause_speed.minus,game.pause_speed.plus]
	for part in parts:
		var box=part.get_global_rect()
		check(area.encloses(box) and box.size.y>=90 and box.size.x>=90,kind+": %s is inside the card and big enough to tap (%s)"%[part.name,box.size])
		for other in parts: check(other==part or not box.grow(-1).intersects(other.get_global_rect().grow(-1)),kind+": buttons do not overlap")
	for button in seen:
		var font=button.caption.get_theme_font("font"); var wide=font.get_string_size(button.caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.caption.get_theme_font_size("font_size")).x
		check(button.caption.position.x+wide<=button.size.x and button.caption.get_theme_font_size("font_size")>=24,kind+": \"%s\" fits its button"%button.caption.text)
func run() -> void:
	AudioServer.set_bus_mute(0,true); root.size=Vector2i(1950,900)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game); await frames(2)
	game.highway_style="synk";game.stage_intro_enabled=false
	var notes=[SynkChart.note(4.0,3),SynkChart.note(4.5,9)]
	game.start_game(notes,true); await frames(5)
	var beams=game.field.world.finger_beams; var world=game.field.world
	for design in ["horizon","classic"]:
		game.synk_highway_design=design; world.update_finger_beams(.016)
		var sides=beams.map(func(b): return b.material_override.get_shader_parameter("rail_side"))
		check(sides[0]==-1.0 and sides[-1]==1.0 and sides.slice(1,-1).all(func(v): return v==0.0),design+": only the outermost beams reach for a rail")
		var beam=beams[-1].material_override
		check(beam.get_shader_parameter("rail_reach")>(376+88)*world.SSRG_UNIT,design+": the rail lies past the outer beam's own edge")
	game.toggle_pause()
	await check_card("Run",[game.primary,game.pause_restart,game.pause_home],["Resume","Restart","Home"])
	check(game.pause_speed.visible,"Run: note speed can be changed")
	game.pause_backdrop.get_global_rect()
	check(game.pause_backdrop.mouse_filter==Control.MOUSE_FILTER_STOP,"Touches beside the card do not reach the pause button behind it")
	game.set_mode("play"); game.ssrg_game_over(); await frames(2)
	await check_card("Failed",[game.pause_restart,game.pause_home],["Retry","Song list"])
	check(game.modal_title.text=="Failed" and game.pause_info.text.begins_with("Life reached zero") and game.pause_restart.soft_role()=="primary","Failed: says why, and Retry is the main button")
	game.restart_from_pause(); await frames(3)
	game.toggle_pause()
	await check_card("After a retry",[game.primary,game.pause_restart,game.pause_home],["Resume","Restart","Home"])
	check(game.modal_title.text=="Paused" and game.pause_restart.soft_role()!="primary","After a retry the card is the normal one again")
	game.return_home(); game.open_editor(); game.open_chart(0); await frames(2)
	game.document.notes=notes; game.cursor=1.0; game.test_editor_here(); await frames(2); game.toggle_pause()
	await check_card("Test from here",[game.primary,game.pause_restart,game.pause_home,game.pause_editor_here],["Resume","Restart","Back to editor","Editor at this point"])
	game.return_home(); await frames(2); game.record_here(); await frames(2); game.toggle_pause()
	await check_card("Recording",[game.primary,game.pause_restart,game.pause_home],["Resume recording","Retry take","Review take"])
	check(not game.pause_speed.visible,"Recording: no note speed")
	print("Pause card: ","PASS" if failures==0 else str(failures)+" FAILED");quit(0 if failures==0 else 1)
