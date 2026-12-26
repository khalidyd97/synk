extends SceneTree
# The HUD of SYNK's own stage (synk_play_hud.gd): one plate with pause, score and life.
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	for node in root.find_children("*","",true,false):
		if node.get_script() and str(node.get_script().resource_path).ends_with("app_intro.gd"):node.queue_free()
	game.app_login.hide()
	game.highway_style="synk";game.stage_intro_enabled=false
	game.ssrg_playable_run=true;game.ssrg_forced_run=true;game.ssrg_lane_count=13
	game.start_game([SynkChart.note(90.0,3)],false)
	var hud=game.ssrg_score_hud
	for dimensions in [Vector2i(1950,900),Vector2i(1280,720),Vector2i(1024,768)]:
		root.size=dimensions;await process_frame;await process_frame;await process_frame
		check(game.synk_mode() and hud.visible,"SYNK's stage shows its HUD at %s" % dimensions)
		var look=hud.synk_play_hud();var layout=hud.hud_layout();var unit:float=layout.unit
		var plate=Rect2(layout.origin+look.PLATE.position*unit,look.PLATE.size*unit)
		check(Rect2(Vector2.ZERO,hud.size).grow(1).encloses(plate),"The plate is inside the safe area at %s" % dimensions)
		var cover=game.ui.find_child("PlayCover",true,false)
		var plate_right=(hud.get_global_transform_with_canvas()*plate.end).x
		check(plate_right<(cover.get_global_transform_with_canvas()*cover.target_rect().position).x,"The plate stays clear of the cover at %s" % dimensions)
		var touch=game.ssrg_screens.pause_icon.get_global_rect()
		var middle=hud.get_global_transform_with_canvas()*(layout.origin+look.PAUSE_CENTER*unit)
		check(touch.has_point(middle) and touch.get_center().distance_to(middle)<2.0*unit,"The pause button is drawn where it is tapped at %s" % dimensions)
		check(touch.size.x>=look.PAUSE_RADIUS*2*unit,"The whole pause button can be tapped at %s" % dimensions)
		for value in ["0","9,999,999","999,999,999"]:
			var width=look.digits.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,look.score_px(value,unit)).x
			check(width<=(look.RIGHT-look.TEXT_LEFT)*unit+1,"A score of %s fits the plate at %s" % [value,dimensions])
	var look=hud.synk_play_hud();var life=game.ssrg_presentation
	check(look.digits.get_string_size("1111",HORIZONTAL_ALIGNMENT_LEFT,-1,60).x==look.digits.get_string_size("8888",HORIZONTAL_ALIGNMENT_LEFT,-1,60).x,"Every figure of the score has one width")
	# Lost life stays as a pale piece, then drains down to the life left.
	life.life=100.0;look.lost_life=1.0;life.life=60.0;look.step(.1)
	check(look.lost_life<1.0 and look.lost_life>.6,"Life just lost drains away slowly")
	for i in 40:look.step(.1)
	check(is_equal_approx(look.lost_life,.6),"It stops at the life left")
	# Every state draws: low life, a beaten best score, no best score yet.
	for state in [[10.0,0,500],[100.0,1000,500],[100.0,1000,2000]]:
		life.life=state[0];life.best_score=state[1];game.displayed_score=state[2];hud.queue_redraw();await process_frame
	check(hud.best_unit>0.0,"The combo still knows where to hang")
	game.set_mode("paused");await process_frame
	check(hud.visible,"The HUD stays behind the pause card")
	game.queue_free();await process_frame
	print("SYNK play HUD: ","PASS" if failures==0 else str(failures)+" FAILED");quit(0 if failures==0 else 1)
