extends Control
# The card shop, opened from the lobby: packs bought with the coins songs pay, and the collection.
# The rules and the save are card_store.gd (game.cards); opening a pack is card_opening.gd.
# Drawn on a canvas 860 units high that fills the safe area; its width follows the phone.
const Arcade = preload("res://scripts/arcade_style.gd")
const Store = preload("res://scripts/card_store.gd")
const CardFace = preload("res://scripts/card_face.gd")
const CardPack = preload("res://scripts/card_pack.gd")
const CoinButton = preload("res://scripts/coin_button.gd")
const ButtonArt = preload("res://scripts/song_browser_button.gd")
const UiMotion = preload("res://scripts/ui_motion.gd")
const UiSound = preload("res://scripts/ui_sound.gd")
const HEIGHT = 860.0
const PACK_WIDTH = 272.0
const CARD_WIDTH = 238.0
const GAP = 24.0

var game: Control
var store: RefCounted
var canvas: Control
var balance: Button
var tabs: Dictionary = {}
var packs_page: Control
var stands: Dictionary = {}   # pack id -> {"root", "art", "button", "about", "name"}
var odds: Label
var cards_page: ScrollContainer
var shelf: Control
var tiles: Array = []         # {"face", "card", "song"}
var opening: Control
var zoom: Control
var zoom_face: Control
var zoom_words: Label
var zoom_name: Label
var page = "packs"
var bought = ""
var clock = 0.0
var dragging = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP; store = game.cards
	var stage = ColorRect.new(); stage.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(stage); stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preload("res://scripts/background_motion.gd").attach(stage, preload("res://scripts/song_browser_background.gdshader"))
	canvas = Control.new(); canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(canvas)
	var leave = ButtonArt.new(); leave.name = "Back"; leave.menu_motion = true; leave.text = "‹"; leave.caption_size = 30; canvas.add_child(leave)
	leave.position = Vector2(0, 6); leave.size = Vector2(106, 96); leave.pressed.connect(back)
	var title = write("Card shop", 62, Arcade.TEXT, Arcade.SERIF); canvas.add_child(title); title.name = "Title"
	title.position = Vector2(136, 6); title.size = Vector2(330, 96)
	for key in ["packs", "cards"]:
		var tab = ButtonArt.new(); tab.menu_motion = true; tab.tab = true; tab.caption_size = 29; tab.text = "Packs" if key == "packs" else "My cards"; canvas.add_child(tab)
		tab.pressed.connect(func(): show_page(key)); tabs[key] = tab
	balance = CoinButton.new(); balance.name = "Balance"; balance.plain = true; balance.font_size = 34; balance.mouse_filter = Control.MOUSE_FILTER_IGNORE; canvas.add_child(balance)
	build_packs(); build_cards(); build_zoom()
	opening = preload("res://scripts/card_opening.gd").new(); opening.shop = self; opening.name = "Opening"; canvas.add_child(opening); canvas.move_child(opening, zoom.get_index())
	opening.closed.connect(func(): UiMotion.back(self); refresh())
	opening.again.connect(func(): buy(bought))
	opening.looked_at.connect(look_at_card)
	resized.connect(layout); game.safe_area_changed.connect(layout); layout()

func write(text: String, font_size: int, color: Color, font: Font = null) -> Label:
	var label = Label.new(); label.text = text; label.mouse_filter = Control.MOUSE_FILTER_IGNORE; label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font if font else Arcade.sans(500)); label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color); return label

# --- Packs ---
func build_packs() -> void:
	packs_page = Control.new(); packs_page.name = "Packs"; packs_page.mouse_filter = Control.MOUSE_FILTER_IGNORE; canvas.add_child(packs_page)
	for entry in Store.PACKS:
		var id = str(entry.id); var root = Control.new(); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; packs_page.add_child(root)
		var art = CardPack.new(); root.add_child(art); art.show_pack(entry)
		# The pack itself can be tapped too.
		var touch = Button.new(); touch.flat = true; touch.focus_mode = Control.FOCUS_NONE; root.add_child(touch)
		for state in ["normal", "hover", "pressed", "disabled", "focus"]: touch.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		var about = write(str(entry.about), 25, Color("d9d4ca")); root.add_child(about); about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var button = CoinButton.new(); button.name = "Buy_" + id; button.font_size = 31; root.add_child(button)
		button.pressed.connect(buy.bind(id)); touch.pressed.connect(buy.bind(id))
		stands[id] = {"root": root, "art": art, "touch": touch, "about": about, "button": button}
	var parts: Array = []
	for grade in Store.GRADES: parts.append("%s %s%%" % [grade.name, String.num(grade.odds, 1).trim_suffix(".0")])
	var earn = write("Finish songs to earn coins. Fewer misses pay more.", 26, Color("f4f1ea")); earn.name = "Earn"; packs_page.add_child(earn); earn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	odds = write("Chance for each card:   " + "   ·   ".join(parts), 24, Color("bcb7ad")); packs_page.add_child(odds); odds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

# The songs that can be cards: those with a cover of their own.
func cover_songs() -> Array:
	var result: Array = []
	for song in [{"id": "eclipse", "title": "Eclipse", "artist": "SYNK Originals"}] + game.library.songs:
		if str(song.id) == "eclipse" or game.has_custom_cover(str(song.id)):
			result.append({"id": str(song.id), "title": game.lobby.display_title(str(song.title)), "artist": str(song.get("artist", "")).strip_edges()})
	return result
func cover_of(card: Dictionary) -> Texture2D: return game.lobby.backdrop_for(str(card.song)) if card.has("song") else null

func refresh_packs() -> void:
	balance.amount = CoinButton.ENDLESS if store.endless else store.coins
	packs_page.get_node("Earn").text = "Coins are unlimited while the shop is being tested." if store.endless else "Finish songs to earn coins. Fewer misses pay more."
	var songs = cover_songs().size()
	for id in stands:
		var button = stands[id].button; var short = store.missing(id); var few = id == "songs" and songs < Store.PER_PACK
		button.disabled = short > 0 or few; button.tail = "more" if short > 0 else ""
		if few: button.amount = -1; button.caption = "Needs 5 songs with covers"
		elif store.is_free(id): button.amount = -1; button.caption = "Open today's free pack"
		elif short > 0: button.amount = short; button.caption = "Need"
		else: button.amount = store.price(id); button.caption = "Open"
		button.role = "primary" if not button.disabled and (store.is_free(id) or not store.is_free("synk")) else "surface"
		stands[id].art.modulate = Color(1, 1, 1, 1) if not button.disabled else Color(.62, .62, .64, 1)
	# The song pack wears one of your covers.
	var latest = str(game.song.id)
	if latest != "eclipse" and game.has_custom_cover(latest): stands.songs.art.show_pack(Store.pack("songs"), game.cover_texture_for_id(latest))

func buy(id: String) -> void:
	if stands[id].button.disabled and not opening.visible: return
	if opening.visible and opening.phase != "done": return
	var pulls = store.open(id, cover_songs())
	if pulls.is_empty():
		if store.missing(id) == 0: game.tell("The pack could not be saved, so no coins were taken. Check that your device has free space.", "error")
		return
	bought = id; UiSound.play(self, "transition")
	var face: Texture2D = null
	if id == "songs": face = stands.songs.art.body.material.get_shader_parameter("cover")
	opening.start(Store.pack(id), pulls, face)
# "Open another", when there are coins for it.
func set_again(button: Button) -> void:
	var short = store.missing(bought); button.tail = "more" if short > 0 else ""
	button.caption = "Open another" if short == 0 else "Need"; button.amount = store.price(bought) if short == 0 else short; button.disabled = short > 0

# --- Collection ---
func build_cards() -> void:
	cards_page = ScrollContainer.new(); cards_page.name = "Cards"; canvas.add_child(cards_page)
	# Not "disabled": that would keep the page at least as wide as its last contents.
	cards_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER; cards_page.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	shelf = Control.new(); shelf.mouse_filter = Control.MOUSE_FILTER_PASS; cards_page.add_child(shelf)
	preload("res://scripts/drag_scroll.gd").attach(cards_page)
func refresh_cards() -> void:
	for child in shelf.get_children(): child.queue_free()
	tiles = []
	var width = maxf(cards_page.size.x, 300.0); var across = maxi(3, int((width + GAP) / (CARD_WIDTH + GAP)))
	var wide = (width - GAP * (across - 1)) / across; var tall = wide * CardFace.TALL
	var y = 4.0
	var mine = store.song_cards()
	var groups = [["SYNK cards", "%d of %d" % [store.collected(), Store.CARDS.size()], Store.all_cards()], ["Your songs", "%d card%s" % [mine.size(), "" if mine.size() == 1 else "s"], mine]]
	# With no SYNK card yet but some of your own, yours come first.
	if store.collected() == 0 and not mine.is_empty(): groups.reverse()
	for group in groups:
		var name_label = write(group[0], 40, Arcade.TEXT, Arcade.SERIF); shelf.add_child(name_label); name_label.position = Vector2(4, y); name_label.size = Vector2(500, 56)
		var number = write(group[1], 26, Color("bcb7ad")); shelf.add_child(number); number.position = Vector2(width - 304, y); number.size = Vector2(300, 56); number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		y += 70.0
		if group[2].is_empty():
			var empty = write("Open a Your Songs pack to turn your covers into cards.", 27, Color("bcb7ad")); shelf.add_child(empty); empty.position = Vector2(4, y); empty.size = Vector2(width, 60); y += 90.0
			continue
		for i in group[2].size():
			var card = group[2][i]; var face = CardFace.new(); shelf.add_child(face)
			face.position = Vector2((i % across) * (wide + GAP), y + (i / across) * (tall + GAP)); face.size = Vector2(wide, tall)
			face.locked = store.count(card.id) == 0; face.copies = store.count(card.id); face.sheen = .28 + .09 * (i % across)
			face.visible = false   # until its card is filled in, as it comes near the screen
			tiles.append({"face": face, "card": card, "ready": false})
			var touch = Button.new(); touch.flat = true; touch.focus_mode = Control.FOCUS_NONE; touch.mouse_filter = Control.MOUSE_FILTER_PASS; shelf.add_child(touch)
			for state in ["normal", "hover", "pressed", "disabled", "focus"]: touch.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			touch.position = face.position; touch.size = face.size; touch.disabled = face.locked
			touch.pressed.connect(func(): if not preload("res://scripts/drag_scroll.gd").was_dragged(cards_page): look_at_card(card))
		y += ceili(group[2].size() / float(across)) * (tall + GAP) + 26.0
	shelf.custom_minimum_size = Vector2(width, y + 60.0); fill_tiles(40)
# Covers are read from storage as their cards come near the screen, a few per frame.
func fill_tiles(most: int) -> void:
	var top = cards_page.scroll_vertical - 300.0; var bottom = cards_page.scroll_vertical + cards_page.size.y + 300.0; var read = 0
	for tile in tiles:
		if tile.ready or tile.face.position.y + tile.face.size.y < top or tile.face.position.y > bottom: continue
		tile.ready = true; tile.face.visible = true; tile.face.show_card(tile.card, cover_of(tile.card)); read += 1 if tile.card.has("song") else 0
		if read >= 2 or most <= 0: return
		most -= 1

# --- One card, close up: a finger turns it in the light ---
func build_zoom() -> void:
	zoom = Control.new(); zoom.name = "Zoom"; zoom.visible = false; canvas.add_child(zoom); zoom.gui_input.connect(zoom_input)
	var dark = ColorRect.new(); dark.name = "Dark"; dark.color = Color(.02, .02, .026, .93); dark.mouse_filter = Control.MOUSE_FILTER_IGNORE; zoom.add_child(dark)
	zoom_face = CardFace.new(); zoom.add_child(zoom_face)
	zoom_name = write("", 76, Arcade.TEXT, Arcade.SERIF); zoom.add_child(zoom_name); zoom_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; zoom_name.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	zoom_name.max_lines_visible = 3; zoom_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	zoom_words = write("", 30, Color("d9d4ca")); zoom.add_child(zoom_words); zoom_words.vertical_alignment = VERTICAL_ALIGNMENT_TOP
func look_at_card(card: Dictionary) -> void:
	zoom_face.copies = 0; zoom_face.show_card(card, cover_of(card)); zoom_name.text = str(card.name)
	var have = store.count(card.id); var lines = [str(Store.GRADES[int(card.grade)].name)]
	if str(card.get("artist", "")) != "": lines.append(str(card.artist))
	lines.append("You have %d" % have if have > 1 else "You have 1")
	zoom_words.text = "\n".join(lines); zoom.visible = true; dragging = false; layout_zoom()
	zoom_face.scale = Vector2.ONE * .86; zoom.modulate.a = 0.0
	var tween = create_tween().set_parallel(true); tween.tween_property(zoom, "modulate:a", 1.0, .16)
	tween.tween_property(zoom_face, "scale", Vector2.ONE, .34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
func layout_zoom() -> void:
	zoom.size = canvas.size; var dark = zoom.get_node("Dark"); dark.position = Vector2(-600, -600); dark.size = canvas.size + Vector2(1200, 1200)
	var tall = HEIGHT - 50.0; zoom_face.size = Vector2(tall / CardFace.TALL, tall); zoom_face.pivot_offset = zoom_face.size * .5
	zoom_face.position = Vector2(canvas.size.x * .5 - zoom_face.size.x - 20.0, 25)
	var left = canvas.size.x * .5 + 60.0; zoom_name.position = Vector2(left, 90); zoom_name.size = Vector2(canvas.size.x - left - 10, 340)
	zoom_words.position = Vector2(left + 4, 450); zoom_words.size = Vector2(canvas.size.x - left - 10, 200)
func zoom_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		zoom.accept_event()
		if event.pressed: dragging = false; zoom.set_meta("from", event.position)
		elif zoom.has_meta("from"):
			zoom.remove_meta("from")
			if not dragging: zoom.visible = false
			dragging = false
	elif event is InputEventMouseMotion and zoom.has_meta("from"):
		var by: Vector2 = event.position - zoom.get_meta("from")
		if by.length() > 14.0: dragging = true
		if dragging: zoom_face.sheen = fposmod(.35 + by.x / 700.0, 1.0); zoom_face.rotation = clampf(by.x / 5000.0, -.07, .07)

# --- The screen ---
func open() -> void:
	visible = true; opening.stop(); opening.visible = false; zoom.visible = false; show_page("packs", false)
func refresh() -> void:
	refresh_packs()
	if page == "cards": refresh_cards()
func show_page(key: String, animate: bool = true) -> void:
	page = key
	for name_key in tabs: tabs[name_key].set_selected(name_key == key)
	packs_page.visible = key == "packs"; cards_page.visible = key == "cards"
	if key == "cards": cards_page.scroll_vertical = 0
	refresh()
	if animate: UiMotion.reveal(packs_page if key == "packs" else cards_page)
func back() -> void:
	if zoom.visible: zoom.visible = false
	elif opening.visible: opening.back()
	else: game.close_card_shop()

func layout() -> void:
	if zoom == null or opening == null: return
	var safe: Rect2 = game.safe_rect_for(self)
	# A phone with no notch still gets a margin at the sides.
	var left = maxf(safe.position.x, 40.0); var right = minf(safe.end.x, size.x - 40.0)
	safe = Rect2(left, safe.position.y, right - left, safe.size.y)
	var fit = maxf(.1, minf(safe.size.y / HEIGHT, safe.size.x / 1240.0))
	canvas.position = safe.position; canvas.scale = Vector2.ONE * fit; canvas.size = safe.size / fit
	var wide = canvas.size.x; var tall = canvas.size.y
	tabs.packs.position = Vector2(wide * .5 - 210, 6); tabs.packs.size = Vector2(190, 96)
	tabs.cards.position = Vector2(wide * .5 - 10, 6); tabs.cards.size = Vector2(220, 96)
	balance.position = Vector2(wide - 300, 6); balance.size = Vector2(290, 96)
	packs_page.position = Vector2(0, 124); packs_page.size = Vector2(wide, tall - 124)
	var step = minf(430.0, wide / Store.PACKS.size()); var i = 0
	for id in stands:
		var stand = stands[id]; stand.root.position = Vector2((wide - step * stands.size()) * .5 + step * i, 0); stand.root.size = Vector2(step, tall - 124); i += 1
		var pack_size = Vector2(PACK_WIDTH, PACK_WIDTH * CardPack.TALL)
		stand.art.size = pack_size; stand.art.pivot_offset = pack_size * .5; stand.art.position = Vector2((step - pack_size.x) * .5, 14)
		stand.touch.size = pack_size; stand.touch.position = stand.art.position
		stand.about.position = Vector2(0, pack_size.y + 30); stand.about.size = Vector2(step, 44)
		stand.button.size = Vector2(minf(step - 24, 380), 104); stand.button.position = Vector2((step - stand.button.size.x) * .5, pack_size.y + 86)
	odds.position = Vector2(0, tall - 124 - 62); odds.size = Vector2(wide, 50)
	var earn = packs_page.get_node("Earn"); earn.position = Vector2(0, tall - 124 - 108); earn.size = Vector2(wide, 50)
	cards_page.position = Vector2(0, 116); cards_page.size = Vector2(wide, (size.y - safe.position.y) / fit - 116)   # down to the edge of the screen
	opening.position = Vector2.ZERO; opening.size = canvas.size; layout_zoom()
	if visible and page == "cards": refresh_cards()

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	clock += delta
	if packs_page.visible and not opening.visible:
		var i = 0
		for id in stands:
			var art = stands[id].art; art.sheen = clock * .16 + i * .37; art.rotation = sin(clock * .8 + i * 1.9) * .012; i += 1
	if zoom.visible and not dragging and not zoom.has_meta("from"):
		zoom_face.sheen = fposmod(zoom_face.sheen + delta * .13, 1.0); zoom_face.rotation = lerpf(zoom_face.rotation, 0.0, 1.0 - exp(-delta * 9.0))
	if cards_page.visible and not opening.visible: fill_tiles(40)
