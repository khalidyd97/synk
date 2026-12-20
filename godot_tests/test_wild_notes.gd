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
		check(game.studio.wild_button.text.ends_with(SynkWildScenes.NAMES[SynkWildScenes.ORDER[-1]]),"The Stage FX button shows a %s note's scene" % kind)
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
	# The recorder's Stage FX button opens the same picker; picking marks the chart note.
	game.open_stage_fx_picker(SynkWildScenes.of(game.document.notes[0]),game.set_arrange_wild)
	check(game.stage_fx_picker!=null and is_instance_valid(game.stage_fx_picker),"Correct mode opens the Stage FX picker")
	var taps_before=game.arrange_touches.size()
	var tap=InputEventScreenTouch.new(); tap.pressed=true; tap.position=Vector2(400,300)
	game._unhandled_input(tap)
	check(game.arrange_touches.size()==taps_before,"A touch over the open picker does not reach the stage")
	game.stage_fx_picker.choose("aurora")
	await process_frame
	check(SynkWildScenes.of(game.document.notes[0])=="aurora" and game.document.dirty,"Correct mode marks a note of the chart from the picker")
	check(not is_instance_valid(game.stage_fx_picker),"And the picker closes")
	game.set_arrange_wild("")
	check(not game.document.notes[0].has("wild"),"Picking Off in Correct mode unmarks it")
	game.arranging=false; game.set_mode("editor")

	# The picker: every scene has its preview; picking a card marks the note and closes it.
	for scene in SynkWildScenes.ORDER:
		var strip=SynkWildScenes.preview(scene)
		if strip==null or strip.get_width()!=SynkWildScenes.PREVIEW_SIZE.x*SynkWildScenes.PREVIEW_FRAMES: check(false,"%s has its preview strip" % scene)
	check(true,"Every scene has its preview strip")
	game.set_mode("editor")
	game.document.notes=[SynkChart.note(5.0,6)]; game.document.selected=0; game.refresh_editor()
	game.studio.wild_button.pressed.emit()
	check(game.stage_fx_picker!=null and is_instance_valid(game.stage_fx_picker) and game.stage_fx_picker.cards.size()==SynkWildScenes.ORDER.size()+1,"STAGE FX opens the picker with Off and every scene")
	# Every scene sits in exactly one intensity section.
	var grouped: Array = []
	for group in SynkWildScenes.GROUPS: grouped.append_array(group[1])
	var each_once = grouped.size()==SynkWildScenes.ORDER.size()
	for scene in SynkWildScenes.ORDER: each_once = each_once and grouped.count(scene)==1
	check(each_once,"Every scene is in one intensity section")
	check(SynkWildScenes.GROUPS[0][0]=="Note focus" and SynkWildScenes.GROUPS[0][1].size()==30,"The picker opens with the thirty Note focus scenes")
	# Dragging over the cards scrolls the list and picks nothing (the app's opening splash, still up
	# this early in a test, is put away first: it would own the input).
	for m in root.get_tree().get_nodes_in_group("synk_input_modals"):
		if m.get_script() and str(m.get_script().resource_path).ends_with("app_intro.gd"): m.visible=false
	for i in 3: await process_frame
	var list: ScrollContainer = game.stage_fx_picker.scroll
	var from = list.get_global_rect().get_center()
	var press=InputEventScreenTouch.new(); press.index=0; press.position=from; press.pressed=true; root.push_input(press,true); await process_frame
	for k in 8:
		var move=InputEventScreenDrag.new(); move.index=0; move.position=from-Vector2(0,30*(k+1)); move.relative=Vector2(0,-30); root.push_input(move,true); await process_frame
	var lift=InputEventScreenTouch.new(); lift.index=0; lift.position=from-Vector2(0,240); lift.pressed=false; root.push_input(lift,true)
	for i in 3: await process_frame
	check(is_instance_valid(game.stage_fx_picker) and list.scroll_vertical>100,"Dragging over the cards scrolls the picker")
	check(not game.document.notes[0].has("wild"),"And picks nothing")
	game.stage_fx_picker.choose("bloom")
	await process_frame
	check(SynkWildScenes.of(game.document.notes[0])=="bloom","Picking a card marks the note with it")
	check(not is_instance_valid(game.stage_fx_picker),"Picking closes the picker")
	game.studio.wild_button.pressed.emit()
	game.stage_fx_picker.choose("")
	await process_frame
	check(not game.document.notes[0].has("wild"),"Picking Off clears it")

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
		if world.wild_scene!=scene: check(false,"%s starts" % scene)
	check(is_equal_approx(world.wild_time,world.WILD_TAP_HOLD+world.WILD_TAP_FADE),"A tap's Stage FX is a quick hit")
	world.update_wild(world.WILD_TAP_HOLD+.2)
	check(world.wild_level()<1.0 and world.wild_level()>0.0,"It eases out right after")
	world.wild_age=-1.0

	# Note focus: the scene starts from the hit note's place on screen, and follows a held slide.
	world.go_wild("shockwave",2.0)
	var left_spot: Vector2=world.wild_note_screen()
	world.go_wild("shockwave",10.0)
	var right_spot: Vector2=world.wild_note_screen()
	check(left_spot.x<world.wild_bar_screen().x-.05 and right_spot.x>world.wild_bar_screen().x+.05,"Note focus scenes start from the hit note's lane")
	var glide=SynkChart.note(30.0,2,"slide"); glide.duration=2.0; glide.path=[{"offset":0.0,"lane":2},{"offset":2.0,"lane":10}]
	var glide_entry={"note":glide,"started":true,"done":false}
	world.go_wild("vortex",2.0,glide_entry)
	var game_time=game.song_time
	game.song_time=31.0
	world.update_wild(.01)
	check(world.wild_lane>4.0 and world.wild_lane<8.0,"A held slide carries the focus along with it")
	game.song_time=game_time
	world.wild_age=-1.0

	# Highway scenes move the road itself, never the judgment line, and let it go when they end.
	check(SynkWildScenes.GROUPS[1][0]=="Highway" and SynkWildScenes.GROUPS[1][1].size()==5,"The picker has the five Highway scenes")
	if world.uses_projected_highway():
		world.go_wild("sway",3.0); world.wild_age=.5; world.update_ssrg_warp()
		var swung=false
		for k in 20: swung=swung or absf(world.bend_at(float(k)/20.0))>.01
		check(swung and is_zero_approx(world.bend_at(1.0)),"Sway swings the road, not the judgment line")
		world.go_wild("twang",3.0); world.wild_age=.05; world.update_ssrg_warp()
		check(absf(world.bend_at(.75))>.01 and is_zero_approx(world.bend_at(1.0)),"Twang shakes the road between the line and the far end")
		var plain_width=world.width_at(1.0)
		world.go_wild("swell",3.0); world.wild_age=.02; world.update_ssrg_warp()
		check(world.width_at(1.0)>plain_width,"Swell widens the road")
		world.wild_age=-1.0; world.update_ssrg_warp()
		check(world.wild_bend().x==0.0 and is_equal_approx(world.road_spread,world.horizon_spread()),"The road settles back when the scene ends")
	else:
		check(false,"The play highway is projected (needed for the Highway scenes)")

	# Timed Stage FX: one runs from its start to its end in play, a note's own takes over for its
	# moment, then the timed one carries on; at its end it eases out.
	world.wild_age=-1.0
	game.play_settings["stage_fx"]=[{"scene":"lasers","start":40.0,"end":44.0}]
	var saved_countdown=game.countdown; game.countdown=0
	var saved_time=game.song_time
	game.song_time=39.0; game.update_timed_fx()
	check(world.wild_age<0.0,"Nothing runs before a timed Stage FX's start")
	game.song_time=40.5; game.update_timed_fx()
	check(world.wild_age>=0.0 and world.wild_scene=="lasers" and is_equal_approx(world.wild_level(),1.0),"It runs once the song reaches its start")
	world.update_wild(2.0)
	check(world.wild_age>=0.0 and is_equal_approx(world.wild_level(),1.0),"It stays full through its stretch")
	world.go_wild("shockwave",4.0)
	world.update_wild(world.wild_time)
	game.song_time=42.0; game.update_timed_fx()
	check(world.wild_scene=="lasers" and world.wild_age>=0.0,"After a note's own Stage FX it carries on")
	game.song_time=44.1; game.update_timed_fx()
	world.update_wild(.01)
	check(world.wild_fade_from>=0.0,"At its end it eases out")
	world.update_wild(1.0)
	check(world.wild_age<0.0,"And is gone a moment later")
	game.play_settings.erase("stage_fx"); game.song_time=saved_time; game.countdown=saved_countdown

	# A hold or slide keeps it going as long as it is held, then eases out.
	var hold=SynkChart.note(20.0,6,"hold"); hold.duration=3.0; hold.wild="aurora"
	var entry={"note":hold,"started":true,"done":false}
	world.go_wild("aurora",6.0,entry)
	world.update_wild(2.5)
	check(world.wild_age>=0.0 and is_equal_approx(world.wild_level(),1.0),"A held note's Stage FX stays full while it is held")
	entry.done=true
	world.update_wild(.01)
	check(world.wild_level()<1.0 or world.wild_fade_from>=0.0,"When the hold ends it starts easing out")
	world.update_wild(world.WILD_SUSTAIN_FADE)
	check(world.wild_age<0.0,"And is gone a moment later")
	# Let go early: it ends early too.
	entry={"note":hold,"started":true,"done":false}
	world.go_wild("aurora",6.0,entry)
	world.update_wild(.8); entry.done=true; world.update_wild(.01)
	world.update_wild(world.WILD_SUSTAIN_FADE)
	check(world.wild_age<0.0,"Letting a hold go early ends its Stage FX early")
	world.wild_age=-1.0

	game.set_mode("editor"); game.document.notes=original
	print("Wild notes: ","PASS" if failures==0 else str(failures)+" FAILED")
	game.queue_free();await process_frame;quit(failures)
