extends SceneTree
# The built-in tilt chart for Eclipse: a valid chart that is mostly tilt notes, never asks for
# both sides at once or a side swap faster than two beats, fits the 96 s track, plays all
# perfect on autoplay, and is seeded beside the new notes demo without replacing it.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func run():
	var S=SynkVariantSamples
	var notes:Array=S.tilt_chart().notes
	check(SynkChart.valid(notes),"The tilt chart is a valid chart")
	var loaded=SynkChart.notes_from_file(JSON.parse_string(JSON.stringify({"version":SynkChart.FORMAT_VERSION,"song_id":"eclipse","notes":notes})))
	check(loaded is Array and loaded.size()==notes.size(),"It loads back with all %d notes"%notes.size())
	var tilts=loaded.filter(func(n): return SynkVariants.of(n)=="tilt")
	check(tilts.size()>=60 and tilts.size()*3>=loaded.size(),"It is about tilt notes: %d of %d notes"%[tilts.size(),loaded.size()])
	var lefts=tilts.filter(func(n): return SynkVariants.tilt_dir(n)<0).size()
	check(absi(lefts*2-tilts.size())<=2,"Both sides get the same share (%d left of %d)"%[lefts,tilts.size()])
	var closest=INF
	for i in range(1,tilts.size()):
		if SynkVariants.tilt_dir(tilts[i])!=SynkVariants.tilt_dir(tilts[i-1]): closest=minf(closest,float(tilts[i].time)-float(tilts[i-1].time))
	check(closest>=2.0*S.BEAT-.001,"Sides never swap in under two beats (closest %.2f beats)"%(closest/S.BEAT))
	var last=0.0
	for n in notes: last=maxf(last,float(n.time)+float(n.duration))
	check(last<93.0,"It ends before Eclipse's 96 s track does (%.1f s)"%last)
	check(notes.all(func(n): return absf(fposmod(float(n.time)/S.BEAT*4.0+.0001,1.0))<.002),"Every note sits on Eclipse's 16th-note grid")
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	# Seeding: beside the demo, each in its own level, and not again once done.
	var Levels=preload("res://scripts/chart_levels.gd")
	game.prefs.set_value("debug","new_notes_demo_version",0);game.prefs.set_value("debug","tilt_chart_version",0)
	game.ensure_new_notes_demo_chart(true)
	var demo_slot=str(game.prefs.get_value("debug","new_notes_demo_slot",""))
	var tilt_slot=str(game.prefs.get_value("debug","tilt_chart_slot",""))
	check(demo_slot!="" and tilt_slot!="" and demo_slot!=tilt_slot,"The demo and the tilt chart are seeded into different levels (%s, %s)"%[demo_slot,tilt_slot])
	var saved=JSON.parse_string(FileAccess.get_file_as_string(Levels.chart_path("eclipse",tilt_slot))) if tilt_slot!="" else null
	check(saved is Dictionary and str(saved.get("title",""))==game.TILT_CHART_TITLE and SynkChart.notes_from_file(saved) is Array,"The seeded file is the tilt chart and loads")
	check(str(game.prefs.get_value("charts","eclipse",""))==tilt_slot,"Eclipse opens on the tilt chart")
	var demo=JSON.parse_string(FileAccess.get_file_as_string(Levels.chart_path("eclipse",demo_slot))) if demo_slot!="" else null
	check(demo is Dictionary and str(demo.get("title",""))==game.NEW_NOTES_DEMO_TITLE,"The new notes demo is still in its own level")
	game.prefs.set_value("charts","eclipse","lv1");game.ensure_new_notes_demo_chart(true)
	check(str(game.prefs.get_value("charts","eclipse",""))=="lv1","Seeding runs once: a later start leaves the player's choice alone")
	# Autoplay.
	game.stage_intro_enabled=false
	game.start_game(loaded,true); game.countdown=0
	var t=0.0
	while game.mode=="play" and t<last+3.0:
		game.song_time=t; game.update_autoplay(); t+=1.0/120.0
	var c=game.judgment_counts
	check(c.MISS==0 and c.GOOD==0 and c.GREAT==0,"Autoplay plays it clean (%s)"%c)
	print("Tilt chart: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
