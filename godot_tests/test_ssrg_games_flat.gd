extends SceneTree
## SYNK's flat Games screen (scripts/ssrg_games.gd, tools/ui_source/games): the default look's header,
## search, tiles and footer, the in-game ADD A GAME popup (full-screen dim, Cancel, Enter, an empty name),
## the empty state, and the "SYNK look" switch back to the game-art screen. user://preferences.cfg is
## restored at the end.
var failures=0
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func texture_name(node:Node) -> String:
	return str(node.texture.resource_path).get_file() if node is TextureRect and node.texture else ""

func _initialize() -> void: run.call_deferred()
func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size=Vector2i(1600,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.app_login.hide()
	for child in game.get_children():
		if child is CanvasLayer and child.layer>=90:child.hide()
	if game.prefs.has_section_key("ssrg","list_look"):game.prefs.erase_section_key("ssrg","list_look")
	var browser=game.ssrg_playables
	game.set_mode("menu");game.open_ssrg_playables()
	for i in 40:await process_frame
	var page=browser.games_page
	check(page.visible and page.flat_layer!=null and page.flat_layer.visible and not page.classic.visible,"The flat Games screen is the default")
	var pictures=page.flat_layer.find_children("*","TextureRect",true,false).map(texture_name)
	for name in ["background.png","games_title_mark.png","games_footer_rule.png"]:check(name in pictures,"The screen shows "+name)
	var labels=page.flat_layer.find_children("*","Label",true,false).map(func(l):return l.text)
	for words in ["BACK","GAMES","EMPTY GAME","ADD GAME"]:check(words in labels,"The header reads "+words)
	check(page.search.has_node("SearchIcon") and page.search.get_theme_stylebox("normal") is StyleBoxFlat,"The search is a flat pill with its magnifier")
	var tiles=page.list.get_children()
	check(not tiles.is_empty(),"Games show as tiles")
	if not tiles.is_empty():
		var tile:Control=tiles[0]
		var card:Button=tile.get_child(0)
		check(str(card.get_theme_stylebox("normal").texture.resource_path).ends_with("game_tile.png") and str(card.get_theme_stylebox("pressed").texture.resource_path).ends_with("game_tile_pressed.png"),"A tile is game_tile, with the coral edge when pressed")
		check(tile.find_child("Pack",true,false)!=null and tile.find_child("Icon",true,false)!=null and tile.find_child("Name",true,false)!=null,"A tile has PACK, ICON and its name")
		check(tile.custom_minimum_size.is_equal_approx(Vector2(200,342)*page.unit()),"Tiles are 200x268 on the canvas, with PACK and ICON in a finger-tall row under them")
	var hint:Label=page.message
	check(hint.is_visible_in_tree() and hint.get_global_rect().end.y<=page.get_global_rect().end.y+1.0 and hint.text.contains("game"),"The footer hint shows on screen")
	# ADD A GAME: an in-game popup over a dim that covers the display.
	page.open_flat_dialog()
	await process_frame
	var popup:Control=page.flat_dialog
	var dim:ColorRect=popup.get_node("Dim")
	check(popup.visible and dim.get_global_rect().grow(1.0).encloses(browser.get_global_rect()),"ADD A GAME opens over a full-screen dim")
	page.flat_field.text="   "
	page.confirm_flat_dialog()
	check(popup.visible and page.message.text=="Enter a game name.","An empty name is refused")
	popup.find_child("Cancel",true,false).pressed.emit()
	check(not popup.visible,"CANCEL closes the popup")
	page.open_flat_dialog();page.flat_field.text="Flat Test Game"
	page.flat_field.text_submitted.emit(page.flat_field.text)
	for i in 5:await process_frame
	var custom=game.prefs.get_value("ssrg_games","custom",[])
	check(not popup.visible and custom is Array and custom.has("Flat Test Game"),"Enter adds the game")
	# The empty state is for no games at all, not for a search that matches nothing.
	browser.show_games();await process_frame
	page.search.text="zzzz-no-such-game";page.refresh()
	check(not page.flat_empty.visible,"A search with no match is not the empty state")
	page.search.text="";page.refresh()
	# The switch brings back the game-art screen.
	game.prefs.set_value("ssrg","list_look","game");page.refresh()
	check(page.classic.visible and not page.flat_layer.visible and page.stage.visible,"The switch shows the game-art Games screen")
	check(not page.search.has_node("SearchIcon") or page.search.get_node("SearchIcon").is_queued_for_deletion(),"The game-art search has no flat magnifier")
	check(is_equal_approx(page.search.anchor_left,.02) and is_equal_approx(page.scroll.anchor_bottom,.92),"The search and grid are back on their anchors")
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("flat games: ","PASS" if failures==0 else "FAIL %d" % failures)
	quit(1 if failures>0 else 0)
