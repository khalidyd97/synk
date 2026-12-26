extends SceneTree
# From the last note to the results: one move, with the cover carried through and nothing left behind.
var failures=0
var game
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func _initialize() -> void: run.call_deferred()
func play(misses:int) -> void:
	game.highway_style="synk";game.start_game([SynkChart.note(4.0,3)],false)
	for i in 4:await process_frame
	game.set_process(false);game.countdown=0;game.live[0].done=true;game.live[0].note_hit=true
	game.combo=8;game.max_combo=20;game.judgment_counts={"PERFECT":18,"GREAT":2,"GOOD":0,"MISS":misses}
	game._audio_finished()
func step(seconds:float) -> void:
	game.advance_finish(seconds);game.stage_intro.play_cover._process(0)
func run() -> void:
	AudioServer.set_bus_mute(0,true);root.size=Vector2i(1950,900)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game);await create_timer(.6).timeout
	for node in root.find_children("*","",true,false):
		if node.get_script() and str(node.get_script().resource_path).ends_with("app_intro.gd"):node.queue_free()
	game.app_login.hide();game.stage_intro_enabled=false
	var over=game.finish_overlay;var results=game.results_screen
	await play(2);results.set_process(false)
	check(game.finishing and over.visible and over.banner.text=="Song complete" and not over.praise,"A run with misses ends with Song complete")
	check(over.cover_rect().get_center().distance_to(over.start_rect.get_center())<2.0 and over.start_rect.size.x>20,"The cover starts exactly where the stage had it")
	check(not game.stage_intro.play_cover.wanted(),"The stage's own cover steps aside")
	var before=-1.0
	for i in 7:
		step(.1);check(results.modulate.a>=before and not results.canvas.visible,"Only the background comes in, steadily");before=results.modulate.a
	check(results.visible and results.modulate.a>.99 and game.field.modulate.a>=.49,"The background covers the stage before the stage could go dark")
	step(.4);check(over.combo_line.text=="19 max combo" or over.combo_line.text=="20 max combo","The best combo counts up")
	check(Rect2(Vector2.ZERO,over.size).encloses(over.cover_rect()) and over.cover_rect().end.y<over.banner.position.y+over.banner.size.y*.35,"The words stand clear of the cover")
	step(.4)
	check(game.mode=="results" and results.canvas.visible and not over.visible and over.mouse_filter==Control.MOUSE_FILTER_IGNORE,"The results take over and the finish lets go of the screen")
	check(root.get_node_or_null("ScreenTransition")==null and results.modulate.a==1.0,"No dark flash between them")
	await create_timer(.8).timeout
	check(results.card.modulate.a==1.0,"The cover lands in its place")
	results.elapsed=3.0;results.animate()
	for part in [results.ring,results.detail_panel,results.score_label,results.song_title,results.gear]+results.buttons:check(part.modulate.a==1.0,"Everything has come in")
	check(results.detail_panel.offset_top==0.0 and results.buttons[0].offset_top==0.0 and results.ring.scale==Vector2.ONE,"Everything stands where it belongs")
	# A full combo is praised a little longer; a tap moves it along.
	await play(0);check(over.praise and over.banner.text=="Full combo" and over.results_at>over.RESULTS_AT and over.sparks.size()>0,"A full combo is praised")
	step(.3);over.elapsed=1.0;over.hurry();step(over.WORDS_OUT+.02);check(game.mode=="results","A tap moves it along")
	# Leaving in the middle leaves nothing behind.
	await play(1);step(.4);game.set_mode("menu")
	check(not over.visible and not results.visible and game.lobby.visible,"Leaving during the finish clears it")
	results._process(0);results.show_results({"title":"x","counts":{"PERFECT":1},"score":1});check(results.canvas.visible and results.visible,"The results screen still opens on its own")
	game.queue_free();await process_frame
	print("Song finish: ","PASS" if failures==0 else str(failures)+" FAILED");quit(0 if failures==0 else 1)
