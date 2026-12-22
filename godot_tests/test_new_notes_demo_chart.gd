extends SceneTree
# The all-in-one demo chart of the new note types: a valid chart that keeps every note's type
# through a save and load, fits Eclipse's 96 s demo track, and plays all perfect on autoplay.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func run():
	var demo=SynkVariantSamples.all_in_one()
	var notes:Array=demo.notes
	check(SynkChart.valid(notes),"The demo chart is a valid chart")
	var payload={"version":SynkChart.FORMAT_VERSION,"song_id":"eclipse","notes":notes}
	var loaded=SynkChart.notes_from_file(JSON.parse_string(JSON.stringify(payload)))
	check(loaded is Array and loaded.size()==notes.size(),"It loads back with all %d notes"%notes.size())
	var kinds={}
	for n in loaded: if n.has("variant"): kinds[n.variant]=true
	var wanted=["double","charge","ghost","echo","dir","spin","pinch","swap","pulse","wobble","burst","burst_tap","bonus","fever","shift","tilt"]
	check(wanted.all(func(k): return kinds.has(k)),"Every new note type survives the round trip (%s)"%str(kinds.keys()))
	var last=0.0
	for n in notes: last=maxf(last,float(n.time)+float(n.duration))
	check(last<93.0,"It ends before Eclipse's 96 s track does (%.1f s)"%last)
	check(notes.all(func(n): return absf(fposmod(float(n.time)/SynkVariantSamples.BEAT*4.0+.0001,1.0))<.002),"Every note sits on Eclipse's 16th-note grid")
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	game.start_game(loaded,true); game.countdown=0
	var counted=game.total_judgements() if game.has_method("total_judgements") else -1
	var t=0.0
	while game.mode=="play" and t<last+3.0:
		game.song_time=t; game.update_autoplay(); t+=1.0/120.0
	var c=game.judgment_counts
	check(c.MISS==0 and c.GOOD==0,"Autoplay plays it clean (%s)"%c)
	print("New notes demo chart: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
