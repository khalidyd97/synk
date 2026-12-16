extends SceneTree
## SYNK's flat result screen for imported SSRG runs (scripts/ssrg_skd_result.gd, tools/ui_source/result): the
## default look, LAYOUT.md's 1.13 s sequence and its sounds, the stamp per outcome, NEW BEST, the buttons'
## lock and actions, and skip.
const SkdAudio=preload("res://scripts/ssrg_skd_audio.gd")
var failures=0
var game
var screen
var audio

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func freeze(node:Node) -> void:
	node.set_process(false);node.set_physics_process(false)
	for child in node.get_children():freeze(child)
func counts(sp:int,p:int,g:int,m:int) -> Dictionary:return {"PERFECT":sp,"GREAT":p,"GOOD":g,"MISS":m}
func info(c:Dictionary,lanes:int=13,new_best:bool=true) -> Dictionary:
	return {"ssrg":true,"ssrg_lane_count":lanes,"title":"Midnight Signal","artist":"Artist","rank":"S","score":985420,"accuracy":98.5,"max_combo":412,
		"counts":c,"new_best":new_best,"cover":game.cover_texture_for_id("eclipse")}
func node(name:String) -> Node:return screen.find_child(name,true,false)
func run_to(time:float) -> void:
	var steps=0
	while screen.t<time-.00001 and not screen.complete and steps<2000:
		screen.advance(minf(1.0/60.0,time-screen.t));steps+=1
	check(steps<2000,"The sequence advances (visible %s, t %.3f)" % [screen.visible,screen.t])
func open(result:Dictionary) -> void:
	game.set_mode("results");game.ssrg_screens.show_results(result);audio.played.clear()

func _initialize() -> void:run.call_deferred()
func run() -> void:
	root.size=Vector2i(1600,720)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	freeze(game)
	if game.prefs.has_section_key("ssrg","list_look"):game.prefs.erase_section_key("ssrg","list_look")
	audio=SkdAudio.find(game);screen=game.ssrg_screens.skd_result
	game.ssrg_playable_run=true;game.ssrg_lane_count=13;game.highway_style="ssrg"
	open(info(counts(380,24,6,2)))
	check(screen.visible and screen.flat_look,"The flat result screen is the default")
	check(str(node("Background").texture.resource_path).ends_with("ssrg/result/result_background.png"),"Its own background")
	check(node("Total").text=="0" and node("Count0").text=="0","Counts and the total start at 0")
	check(not node("Stamp").visible and not node("Star0").visible,"The stamp and stars wait")
	check(screen.buttons.MusicSelect.disabled and node("Skip").visible,"Buttons are locked while the sequence runs; a tap skips")
	run_to(.7)
	check(node("Total").text=="985,420" and node("Count0").text=="380" and node("Count3").text=="2","The counts and the total have rolled up by 0.68 s")
	run_to(1.2)
	check(screen.complete and not screen.buttons.MusicSelect.disabled and not node("Skip").visible,"The sequence ends at 1.13 s and unlocks the buttons")
	check(node("Star0").visible and node("Star1").visible and not node("Star2").visible,"Two stars for 2 misses in 412 (under 5%)")
	check(node("Stamp").visible and node("StampText").text=="CLEARED","A run with misses is CLEARED")
	check(node("NewBest")!=null and node("Rank").text=="S" and node("Accuracy").text=="98.5%" and node("MaxCombo").text=="412","NEW BEST, rank, accuracy and max combo show")
	check(node("Title").text=="Midnight Signal" and node("Artist").text=="Artist","The song's title and artist show")
	# Sounds on LAYOUT.md's beats (the cheer as the screen opens).
	game.set_mode("results");audio.played.clear();game.ssrg_screens.show_results(info(counts(380,24,6,2)))
	run_to(1.2)
	var played=audio.played.map(func(c):return str(c))
	check(played.count("cardreceive")==2 and played.has("resultcheer") and played.has("resultscore2s") and played.has("excellent"),"Cheer, count roll, a star sound per star and the stamp's sound")
	# Outcomes.
	open(info(counts(400,10,2,0),7,false));screen.skip()
	check(screen.complete and node("StampText").text=="FULL COMBO" and node("NewBest")==null,"No miss is FULL COMBO; no NEW BEST tag without a new best")
	open(info(counts(412,0,0,0),4));screen.skip()
	check(node("StampText").text=="ALL PERFECT" and str(node("Star0").texture.resource_path).ends_with("result_star_perfect.png"),"All SUPER PERFECT is ALL PERFECT with coral stars")
	# The game-art look keeps SKD's ResultScene.
	game.prefs.set_value("ssrg","list_look","game")
	open(info(counts(380,24,6,2)))
	check(not screen.flat_look and node("Cleared")!=null and node("Stage")!=null and node("Stamp")==null,"The switch brings back SKD's result screen")
	print("flat result: ","PASS" if failures==0 else "FAIL %d" % failures)
	quit(1 if failures>0 else 0)
