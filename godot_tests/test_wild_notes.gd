extends SceneTree
# "Go wild" notes: the editor's GO WILD marks any note type (and unmarks it), the mark survives a
# chart file round trip, and in play a marked note sets the stage off once when hit, never on a miss.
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
		game.studio.toggle_wild()
		check(bool(game.document.notes[0].get("wild",false)),"GO WILD marks a %s note" % kind)
		check(game.studio.wild_button.text.begins_with("WILD"),"The button shows a %s note is marked" % kind)
		game.studio.toggle_wild()
		check(not game.document.notes[0].has("wild"),"GO WILD again unmarks a %s note" % kind)

	# The mark survives saving and loading a chart file.
	var marked=SynkChart.note(5.0,6,"tap"); marked.wild=true
	var saved=JSON.parse_string(JSON.stringify({"version":3,"notes":[marked]}))
	var loaded=SynkChart.notes_from_file(saved)
	check(loaded!=null and bool(loaded[0].get("wild",false)),"The mark survives a chart file round trip")

	# In play: hit -> the stage goes wild, once; a miss does not.
	var notes=[SynkChart.note(10.0,6),SynkChart.note(11.0,4)]
	notes[0].wild=true; notes[1].wild=true
	game.start_game(notes,false,"full")
	var world=game.field.world
	check(world.wild_age<0.0,"Nothing goes wild before a marked note is hit")
	var hit_entry=game.live.filter(func(e): return is_equal_approx(float(e.note.time),10.0))[0]
	var miss_entry=game.live.filter(func(e): return is_equal_approx(float(e.note.time),11.0))[0]
	game.judge(miss_entry,-1)
	check(world.wild_age<0.0,"A missed marked note does not set the stage off")
	game.judge(hit_entry,0.0)
	check(world.wild_age>=0.0 and world.wild_level()>0.99,"Hitting a marked note sets the stage off")
	world.wild_age=1.0
	game.judge(hit_entry,0.0)
	check(is_equal_approx(world.wild_age,1.0),"A marked note sets it off only once")
	world.update_wild(world.WILD_TIME)
	check(world.wild_age<0.0 and is_zero_approx(world.wild_level()),"It ends after WILD_TIME")

	game.set_mode("editor"); game.document.notes=original
	print("Wild notes: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
