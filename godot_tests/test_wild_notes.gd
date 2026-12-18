extends SceneTree
# "Go wild" notes (wild_scenes.gd): the editor marks any note type with any of the five scenes (and
# unmarks it), Correct mode steps through them, the mark survives a chart file round trip (an older
# `true` mark is Prism), and in play a marked note sets its scene off once when hit, never on a miss.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func run():
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	game.open_editor();game.open_chart(0)
	for i in 5: await process_frame
	var original=game.document.notes.duplicate(true)

	# The editor's toggle, on every note type.
	for kind in SynkChart.TYPES:
		var n=SynkChart.note(5.0,6,kind)
		if kind in ["hold","slide"]: n.duration=.6
		game.document.notes=[n]; game.document.selected=0; game.refresh_editor()
		for scene in SynkWildScenes.ORDER:
			game.studio.set_wild(scene)
			if SynkWildScenes.of(game.document.notes[0])!=scene: check(false,"The editor marks a %s note %s" % [kind,scene])
		check(SynkWildScenes.of(game.document.notes[0])==SynkWildScenes.ORDER[-1],"The editor marks a %s note with each scene" % kind)
		check(game.studio.wild_input.selected==SynkWildScenes.ORDER.size(),"The picker shows a %s note's scene" % kind)
		game.studio.set_wild("")
		check(not game.document.notes[0].has("wild"),"The editor unmarks a %s note" % kind)

	# The recorder's Correct mode: the same toggle for a note of the take and a note of the chart.
	game.document.notes=[SynkChart.note(4.0,3)]
	game.record_here(); game.countdown=0
	game.capture.notes=[SynkChart.note(4.5,8)]
	game.commit_take_history()   # as a captured note does
	game.arranging=true
	game.arrange_selection={"note":game.capture.notes[0],"document":false,"index":0}
	game.toggle_arrange_wild()
	check(SynkWildScenes.of(game.capture.notes[0])=="glow","Correct mode marks a note of the take (Glow first)")
	for i in SynkWildScenes.ORDER.size()-1: game.toggle_arrange_wild()
	check(SynkWildScenes.of(game.capture.notes[0])==SynkWildScenes.ORDER[-1],"Correct mode steps through every scene in turn")
	game.toggle_arrange_wild()
	check(not game.capture.notes[0].has("wild"),"After the last scene, the next press unmarks it")
	game.toggle_arrange_wild()
	game.undo_record_note()
	check(not game.capture.notes.is_empty() and not game.capture.notes[0].has("wild"),"Undo takes the mark off again")
	game.arrange_selection={"note":game.document.notes[0],"document":true,"index":0}
	game.toggle_arrange_wild()
	check(SynkWildScenes.of(game.document.notes[0])!="" and game.document.dirty,"Correct mode marks a note of the chart")
	for i in SynkWildScenes.ORDER.size()-1: game.toggle_arrange_wild()
	game.toggle_arrange_wild()
	check(not game.document.notes[0].has("wild"),"And unmarks it")
	game.arranging=false; game.set_mode("editor")

	# The mark survives saving and loading a chart file.
	var marked=SynkChart.note(5.0,6,"tap"); marked.wild="dust"
	var saved=JSON.parse_string(JSON.stringify({"version":3,"notes":[marked]}))
	var loaded=SynkChart.notes_from_file(saved)
	check(loaded!=null and SynkWildScenes.of(loaded[0])=="dust","The scene survives a chart file round trip")
	check(SynkWildScenes.of({"wild":true})=="prism","An older true mark plays as Prism")

	# In play: hit -> the stage goes wild, once; a miss does not.
	var notes=[SynkChart.note(10.0,6),SynkChart.note(11.0,4)]
	notes[0].wild="ripple"; notes[1].wild="glow"
	game.start_game(notes,false,"full")
	var world=game.field.world
	check(world.wild_age<0.0,"Nothing goes wild before a marked note is hit")
	var hit_entry=game.live.filter(func(e): return is_equal_approx(float(e.note.time),10.0))[0]
	var miss_entry=game.live.filter(func(e): return is_equal_approx(float(e.note.time),11.0))[0]
	game.judge(miss_entry,-1)
	check(world.wild_age<0.0,"A missed marked note does not set the stage off")
	game.judge(hit_entry,0.0)
	check(world.wild_age>=0.0 and world.wild_level()>0.99 and world.wild_scene=="ripple","Hitting a marked note sets its scene off")
	check(is_equal_approx(world.wild_lane,6.0),"Ripple spreads from the hit note's lane")
	world.wild_age=1.0
	game.judge(hit_entry,0.0)
	check(is_equal_approx(world.wild_age,1.0),"A marked note sets it off only once")
	world.update_wild(world.wild_time)
	check(world.wild_age<0.0 and is_zero_approx(world.wild_level()),"It ends after its scene's time")
	for scene in SynkWildScenes.ORDER:
		world.go_wild(scene)
		check(is_equal_approx(world.wild_time,float(SynkWildScenes.TIMES[scene])) and world.wild_scene==scene,"%s runs for its own time" % SynkWildScenes.NAMES[scene])
	world.wild_age=-1.0

	game.set_mode("editor"); game.document.notes=original
	print("Wild notes: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
