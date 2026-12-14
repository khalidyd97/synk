extends SceneTree
# Unified UI (Settings): a unified UI pack replaces every SSRG game's own art; switching it off brings each
# game's own (or the built-in) art back. Run windowed (texture pixels are read back).
var failures=0
func check(ok: bool,label: String) -> void:
	if not ok: failures+=1; push_error(label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var pack=OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size()>0 else ""
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	var catalog=preload("res://scripts/ssrg_game_catalog.gd")
	var was_on=bool(game.prefs.get_value("ssrg","unified_ui",false))
	var plate=load("res://assets/ssrg_ui/skd/start_plate.png") as Texture2D
	SsrgGameArt.restore()
	var built_in=plate.get_image().get_pixel(50,50)
	check(game.load_unified_ui_pack(pack)=="","The unified UI pack loads")
	check(catalog.has_pack(SsrgGameArt.UNIFIED_ID) and catalog.pack_art(SsrgGameArt.UNIFIED_ID).size()==37,"All 37 sprites are installed")
	game.change_unified_ui(true)
	for id in ["SSYG","TESTGAME"]:
		SsrgGameArt.apply(id)
		check(SsrgGameArt.current==catalog.normalize(SsrgGameArt.UNIFIED_ID),"Unified UI on: %s shows the unified look" % id)
		check(not plate.get_image().get_pixel(50,50).is_equal_approx(built_in),"Unified UI on: the Start plate is the pack's for %s" % id)
	var accent=SsrgGameArt.color("accent",Color.BLACK)
	check(absf(accent.r-Color("b44cff").r)+absf(accent.g-Color("b44cff").g)+absf(accent.b-Color("b44cff").b)<.003,"Unified UI colours replace the game's")
	game.change_unified_ui(false)
	SsrgGameArt.apply("TESTGAME")
	check(SsrgGameArt.current==catalog.normalize("TESTGAME") and plate.get_image().get_pixel(50,50).is_equal_approx(built_in),"Unified UI off: a game without a pack is back on the built-in art")
	SsrgGameArt.restore()
	game.change_unified_ui(was_on)
	print("SSRG unified UI failures: ",failures)
	quit(failures)
