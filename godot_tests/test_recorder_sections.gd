extends SceneTree
# Recorder sections: tap a first and a last note, name the part, then paste it at any selected
# note. The first note lands on the selected note's time, the rest keep their beat spacing (also
# in a chart with another BPM), and the buttons keep their places with or without a selection.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func select(game,note:Dictionary):
	game.arrange_selection={"note":note,"index":game.capture.notes.find(note),"document":false}
func run():
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	var saved_sections=game.prefs.get_value("recorder","sections",[])
	game.prefs.set_value("recorder","sections",[])
	game.mode="record";game.arranging=true;game.document.notes=[]
	var bar=game.correct_bar;var sections=bar.sections
	var beat=60.0/game.chart_bpm()
	# A small riff: tap, hold (1 beat), slide, tap; then a lone tap later to paste at.
	var a=SynkChart.note(10.0,3,"tap")
	var b=SynkChart.note(10.0+beat,5,"hold");b.duration=beat
	var c=SynkChart.note(10.0+2*beat,7,"slide");c.duration=beat;c.end_lane=9;c.path=[{"offset":0.0,"lane":7.0},{"offset":beat,"lane":9.0}]
	var d=SynkChart.note(10.0+3*beat,9,"tap")
	var target=SynkChart.note(30.0,3,"tap")
	game.capture.notes=[a,b,c,d,target]
	game.arrange_selection={}
	bar._process(0)
	check("section" in bar.wanted() and "paste_section" in bar.wanted(),"Save and Paste section show with nothing selected")
	check(bar.buttons.paste_section.disabled,"Paste section is off until there is a section and a selected note")
	select(game,a);bar._process(0)
	check("section" in bar.wanted() and "paste_section" in bar.wanted(),"... and stay in place with a note selected")
	game.arrange_selection={}
	# Save: Save section, tap the first note, tap the last note, name it.
	sections.begin();check(sections.stage=="first" and bar.wanted().has("cancel") and not bar.wanted().has("earlier"),"Save section waits for the first note")
	select(game,a);bar._process(0)
	check(sections.stage=="last" and game.arrange_selection.is_empty(),"Tapping a note marks the first note")
	select(game,d);bar._process(0)
	check(sections.stage=="name" and sections.picked.size()==4,"Tapping the last note takes every note from first to last (%d)"%sections.picked.size())
	sections.save_named("Riff")
	var list=game.prefs.get_value("recorder","sections",[])
	check(list.size()==1 and list[0].name=="Riff" and list[0].notes.size()==4 and sections.stage=="","The named section is saved")
	# Paste: select a note, Paste section, choose it.
	select(game,target);bar._process(0)
	check(not bar.buttons.paste_section.disabled,"Paste section is on with a note selected")
	# A neighbour on the next lane at the paste time: the pasted notes must not be pushed aside.
	var neighbour=SynkChart.note(30.0,4,"tap");game.capture.notes.append(neighbour)
	var before=game.capture.notes.size()
	var added=sections.paste(0)
	check(added==4 and game.capture.notes.size()==before-1+4,"Pasting replaces the selected note with the whole section (%d)"%added)
	check(not game.capture.notes.any(func(n): return is_same(n,target)),"The selected note is removed")
	check(game.capture.notes.any(func(n): return is_same(n,neighbour)) and int(neighbour.lane)==4,"Other notes stay")
	var pasted=game.capture.notes.filter(func(n): return float(n.time)>=29.99 and not is_same(n,neighbour))
	pasted.sort_custom(func(x,y): return float(x.time)<float(y.time))
	var times=pasted.map(func(n): return snappedf(float(n.time)-30.0,.0001))
	check(times==[0.0,snappedf(beat,.0001),snappedf(2*beat,.0001),snappedf(3*beat,.0001)],"The first note lands on the selected note; the rest keep their spacing (%s)"%str(times))
	check(pasted.map(func(n): return int(n.lane))==[3,5,7,9] and pasted.map(func(n): return n.kind)==["tap","hold","slide","tap"],"Every note keeps the lane it was saved with, even beside another note")
	check(absf(float(pasted[1].duration)-beat)<.0001 and absf(float(pasted[2].path[1].offset)-beat)<.0001,"Holds and slides keep their length")
	# Another BPM: the rhythm stays the same in beats.
	var doubled=preload("res://scripts/recorder_sections.gd").placed({"bpm":game.chart_bpm(),"notes":list[0].notes},5.0,game.chart_bpm()*2.0)
	check(absf(float(doubled[3].time)-(5.0+1.5*beat))<.0001 and absf(float(doubled[1].duration)-beat*.5)<.0001,"At twice the BPM the section keeps its beats")
	# Same name replaces; Delete removes.
	game.arrange_selection={}
	sections.begin();select(game,a);bar._process(0);select(game,b);bar._process(0);sections.save_named("Riff")
	list=game.prefs.get_value("recorder","sections",[])
	check(list.size()==1 and list[0].notes.size()==2,"Saving under the same name replaces the section")
	sections.delete(0)
	check(game.prefs.get_value("recorder","sections",[]).is_empty(),"A section can be deleted")
	# Cancel leaves nothing behind.
	sections.begin();select(game,a);bar._process(0);bar.cancel_copy()
	check(sections.stage=="" and game.prefs.get_value("recorder","sections",[]).is_empty(),"Cancel stops saving")
	game.prefs.set_value("recorder","sections",saved_sections);game.prefs.save("user://preferences.cfg")
	print("Recorder sections: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
