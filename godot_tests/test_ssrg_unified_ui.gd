extends SceneTree
# Unified UI (Settings): the built-in SYNK gold look (assets/ssrg_gold) replaces every SSRG game's own art,
# colours, font and song list backgrounds; switching it off brings each game's own (or the built-in) art back.
# Run windowed (texture pixels are read back).
var failures=0
func check(ok: bool,label: String) -> void:
	if not ok: failures+=1; push_error(label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	var catalog=preload("res://scripts/ssrg_game_catalog.gd")
	var was_on=bool(game.prefs.get_value("ssrg","unified_ui",false))
	var plate=load("res://assets/ssrg_ui/skd/start_plate.png") as Texture2D
	game.change_unified_ui(false)
	SsrgGameArt.restore()
	var built_in=plate.get_image().get_pixel(50,50)
	var gold=(load(SsrgGameArt.GOLD.FOLDER+"ssrg_ui/skd/start_plate.png") as Texture2D).get_image()
	if gold.is_compressed(): gold.decompress()
	check(SsrgGameArt.GOLD.ART.size()>=250,"The gold look covers every SSRG screen sprite")
	game.change_unified_ui(true)
	for id in ["SSYG","TESTGAME"]:
		SsrgGameArt.apply(id)
		check(SsrgGameArt.current==catalog.normalize(SsrgGameArt.UNIFIED_ID),"Unified UI on: %s shows the gold look" % id)
		check(plate.get_image().get_pixel(50,50).is_equal_approx(gold.get_pixel(50,50)) and not gold.get_pixel(50,50).is_equal_approx(built_in),"Unified UI on: the Start plate is gold for %s" % id)
	var accent=SsrgGameArt.color("accent",Color.BLACK)
	check(absf(accent.r-.9098)+absf(accent.g-.7059)+absf(accent.b-.3529)<.003,"Unified UI colours replace the game's")
	check(SsrgGameArt.font("ChakraPetch-Bold.ttf").resource_path.ends_with("FiraSans-Bold.ttf") and SsrgGameArt.font("IF_Std_Lt.ttf").resource_path.ends_with("FiraSans-Regular.ttf"),"Unified UI uses Fira Sans")
	for keys in [4,7,13]:
		var clip=catalog.stage_video("TESTGAME",keys)
		check(clip.begins_with(SsrgGameArt.GOLD.FOLDER) and load(clip) is VideoStream,"Unified UI: a built-in background for %d keys" % keys)
	game.change_unified_ui(false)
	SsrgGameArt.apply("TESTGAME")
	check(SsrgGameArt.current==catalog.normalize("TESTGAME") and plate.get_image().get_pixel(50,50).is_equal_approx(built_in),"Unified UI off: a game without a pack is back on the built-in art")
	check(SsrgGameArt.font("ChakraPetch-Bold.ttf")==null and catalog.stage_video("TESTGAME",13)=="","Unified UI off: no gold font or background")
	SsrgGameArt.restore()
	game.change_unified_ui(was_on)
	print("SSRG unified UI failures: ",failures)
	quit(failures)
