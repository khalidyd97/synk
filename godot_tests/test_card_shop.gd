extends SceneTree
# The card shop: what packs cost and hold, the save, the coins songs pay, and opening a pack by hand.
const Store = preload("res://scripts/card_store.gd")
const PATH = "user://test_cards.json"
var failures = 0
var game
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: run.call_deferred()
func clear() -> void:
	for file in [PATH, PATH + ".bak", PATH + ".tmp"]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
func mouse(at: Vector2, down: bool, up: bool = false) -> void:
	var event
	if down or up: event = InputEventMouseButton.new(); event.button_index = MOUSE_BUTTON_LEFT; event.pressed = down
	else: event = InputEventMouseMotion.new(); event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = at; event.global_position = at; root.push_input(event, true)
func tap(at: Vector2) -> void: mouse(at, true); mouse(at, false, true)

func rules() -> void:
	clear(); var store = Store.new(PATH); store.rng.seed = 4
	# Endless coins, for testing: every pack opens and the real balance stays as it was.
	store.endless = true; store.coins = 7
	check(store.missing("gold") == 0 and store.open("gold").size() == 5 and store.open("gold").size() == 5 and store.coins == 7, "Endless coins open any pack and leave the balance alone")
	clear(); store = Store.new(PATH); store.rng.seed = 4; store.endless = false
	check(store.coins == Store.WELCOME and store.owned.is_empty(), "A new player starts with coins and no cards")
	check(store.is_free("synk") and store.price("synk") == 0 and not store.is_free("gold"), "Today's First Press pack is free")
	var pulls = store.open("synk")
	check(pulls.size() == 5 and store.coins == Store.WELCOME, "The free pack holds five cards and costs nothing")
	check(not store.is_free("synk") and store.price("synk") == 500, "The second one of the day is paid for")
	check(store.open("gold").is_empty() and store.coins == Store.WELCOME, "A pack that costs too much stays shut")
	var before = store.coins; pulls = store.open("synk"); var back = 0
	for pull in pulls: back += pull.refund
	check(store.coins == before - 500 + back, "A pack costs its price, less the coins of cards owned already")
	var again = Store.new(PATH); again.endless = false
	check(again.coins == store.coins and again.owned.size() == store.owned.size() and not again.is_free("synk"), "Coins, cards and the free day are saved")
	# A damaged save falls back to the one before it.
	var file = FileAccess.open(PATH, FileAccess.WRITE); file.store_string("{broken"); file.close()
	check(Store.new(PATH).owned.size() == 5, "A damaged save falls back to its backup")
	# Every gold pack has a Gold card or better, and no card comes twice in one pack.
	store.coins = 10000000; var tally = [0, 0, 0, 0, 0]
	for i in 60:
		pulls = store.open("gold"); var ids = {}
		for pull in pulls: ids[pull.id] = true
		check(int(pulls[-1].grade) >= Store.GOLD, "Gold Press holds a Gold card or better"); check(ids.size() == 5, "Five different cards")
	for i in 20000: tally[store.roll_grade()] += 1
	for g in 5: check(absf(tally[g] / 200.0 - Store.GRADES[g].odds) < 1.5, "%s comes as often as the shop says (%.1f%%)" % [Store.GRADES[g].name, tally[g] / 200.0])
	# Songs.
	var songs = []
	for i in 6: songs.append({"id": "song%d" % i, "title": "Song %d" % i, "artist": "Band"})
	check(store.open("songs", songs.slice(0, 4)).is_empty(), "A song pack needs five songs")
	for i in 25: store.open("songs", songs)
	check(store.song_cards().size() == 6, "Each song is one card")
	for i in 80:
		var had = {}
		for id in store.owned: had[id] = store.owned[id].grade
		for pull in store.open("songs", songs):
			check(store.owned[pull.id].grade == maxi(had.get(pull.id, 0), pull.grade), "A song card keeps its best grade")
			check(pull.fresh or pull.better or pull.refund > 0, "A card owned already gives something back")
	check(Store.reward(300, 95.0, 4, false) == 228 and Store.reward(300, 100.0, 0, true) == 384 and Store.reward(0, 0.0, 0, true) == 0 and Store.reward(5000, 100, 1, false) == 400, "Songs pay by notes, accuracy and misses")
	clear()

func run() -> void:
	rules()
	AudioServer.set_bus_mute(0, true); root.size = Vector2i(1950, 900)
	game = load("res://scenes/main.tscn").instantiate(); root.add_child(game); await create_timer(.8).timeout
	for node in root.find_children("*", "", true, false):
		if node.get_script() and str(node.get_script().resource_path).ends_with("app_intro.gd"): node.queue_free()
	if game.app_login: game.app_login.hide()
	game.set_process(false); game.cards = null; clear(); game.cards = Store.new(PATH); game.cards.endless = false; game.card_shop.store = game.cards; game.cards.rng.seed = 2
	var shop = game.card_shop; var lobby = game.lobby
	var entry = lobby.gateway.find_child("ShopButton", true, false); lobby.refresh_home()
	check(entry != null and entry.amount == Store.WELCOME, "The lobby shows Shop with the coins")
	entry.pressed.emit(); await create_timer(.4).timeout
	check(shop.visible and not lobby.visible and shop.packs_page.visible, "Shop opens on its packs")
	check(not shop.stands.synk.button.disabled and shop.stands.gold.button.disabled and shop.stands.songs.button.disabled, "Only packs that can be bought are open to press")
	for id in shop.stands: check(Rect2(Vector2.ZERO, game.size).encloses(shop.stands[id].button.get_global_rect()), "The %s button is on screen" % id)
	shop.stands.synk.button.pressed.emit(); await create_timer(.6).timeout
	var show = shop.opening; var at = func(p: Vector2) -> Vector2: return shop.canvas.get_global_transform() * p
	check(show.visible and show.phase == "tear" and game.cards.owned.size() == 5, "The pack is saved as soon as it is bought")
	# A short pull closes up again; a long one tears it open, right under the finger.
	var edge = show.pack.position + Vector2(6, 60); var wide = show.pack.size.x
	mouse(at.call(edge), true); mouse(at.call(edge + Vector2(wide * .3, 0)), false)
	check(absf(show.pack.tear - (6 + wide * .3) / wide) < .01, "The tear is exactly at the finger")
	mouse(at.call(edge + Vector2(wide * .3, 0)), false, true); await create_timer(.35).timeout
	check(show.pack.tear == 0.0 and show.phase == "tear", "Letting go early closes it")
	mouse(at.call(edge), true); mouse(at.call(edge + Vector2(wide * .7, 0)), false); mouse(at.call(edge + Vector2(wide * .7, 0)), false, true)
	await create_timer(.55).timeout; check(show.phase == "deal" and show.lining.get_index() < show.faces[0].get_index() and show.faces.all(func(f): return f.visible and f.show_back and f.get_index() < show.pack.get_index()), "The cards come out between the back and the front of the pack")
	tap(at.call(Vector2(200, 200))); check(show.pace > 1.0, "A tap hurries the cards along")
	await create_timer(1.6).timeout; check(show.faces.all(func(f): return f.scale == Vector2.ONE and f.rotation == 0.0) and show.faces[3].position.distance_to(show.row_place(3).position) < 1.0, "Every card settles exactly in its place")
	check(show.phase == "turn" and show.faces.all(func(f): return f.visible and f.show_back), "Five cards are dealt face down")
	var glint = show.faces[4].sheen; await create_timer(.1).timeout; check(show.faces[4].sheen != glint, "Light runs over the cards still to be turned")
	tap(at.call(show.row_place(1).get_center())); await create_timer(.6).timeout
	check(not show.faces[1].show_back and show.faces[0].show_back, "A tap turns that card over")
	tap(at.call(show.row_place(1).get_center())); check(shop.zoom.visible, "Another tap shows it close up"); shop.back(); check(not shop.zoom.visible and show.visible, "Back closes the close-up first")
	mouse(at.call(show.row_place(2).get_center()), true)
	for i in [2, 3, 4]: mouse(at.call(show.row_place(i).get_center() + Vector2(20, 0)), false)
	mouse(at.call(show.row_place(4).get_center()), false, true); await create_timer(.6).timeout
	check(show.faces[4].show_back == false and show.phase == "turn", "Sliding across turns them too")
	show.reveal.pressed.emit(); await create_timer(1.1).timeout
	check(show.phase == "done" and show.more.visible and show.done.visible, "All turned: Done and Open another")
	show.done.pressed.emit(); check(not show.visible, "Done goes back to the packs")
	check(shop.balance.amount == game.cards.coins and shop.stands.synk.button.amount == 500, "The shop shows the new balance and price")
	# Collection.
	shop.show_page("cards", false); await process_frame
	check(shop.tiles.size() == Store.CARDS.size() and shop.tiles.filter(func(t): return not t.face.locked).size() == 5, "My cards shows what is owned and what is still to find")
	for tile in shop.tiles: check(tile.face.position.x + tile.face.size.x <= shop.cards_page.size.x + 1, "Cards fit the width")
	root.size = Vector2i(1600, 900); await create_timer(.2).timeout
	for tile in shop.tiles: check(tile.face.position.x + tile.face.size.x <= shop.cards_page.size.x + 1 and shop.cards_page.get_global_rect().end.x <= game.size.x + 1, "Cards fit a narrower screen after it changes")
	shop.back(); check(not shop.visible and lobby.visible and entry.amount == game.cards.coins, "Back returns to the lobby with the new balance")
	# Settings and other screens never leave the shop behind.
	game.open_card_shop(); game.set_mode("library"); check(not shop.visible, "Leaving the lobby closes the shop"); game.set_mode("menu")
	# Coins for playing.
	game.live = [{"note_hit": true}, {"note_hit": true}, {"note_hit": false}]; game.judgment_counts = {"PERFECT": 2, "GREAT": 0, "GOOD": 0, "MISS": 1}
	var had = game.cards.coins; game.auto_play = true; check(game.pay_for_song() == 0 and game.cards.coins == had, "Auto play earns nothing")
	game.auto_play = false; var paid = game.pay_for_song(); check(paid > 0 and game.cards.coins == had + paid, "A played song pays coins")
	clear(); game.queue_free(); await process_frame
	print("Card shop: ", "PASS" if failures == 0 else "%d FAILED" % failures); quit(0 if failures == 0 else 1)
