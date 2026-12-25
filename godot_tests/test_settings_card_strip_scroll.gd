extends SceneTree
# Settings > Visuals > Notes: the Note design and Background card rows scroll sideways when a finger
# drags across them (the cards swallow touches, so the rows carry their own drag). A sideways drag
# scrolls the row without choosing a card; an up-and-down drag is left to the page; a tap still
# chooses the card under it.
var failures=0
func check(ok: bool,message: String) -> void:
	if not ok: failures+=1; push_error(message)
func _initialize() -> void: run.call_deferred()

func touch(index: int, at: Vector2, down: bool) -> void:
	var e=InputEventScreenTouch.new(); e.index=index; e.position=at; e.pressed=down
	root.push_input(e,true); await process_frame
func drag_to(index: int, at: Vector2) -> void:
	var e=InputEventScreenDrag.new(); e.index=index; e.position=at
	root.push_input(e,true); await process_frame
# A mouse click (the GUI's own press), for choosing a card.
func click(at: Vector2) -> void:
	for down in [true,false]:
		var e=InputEventMouseButton.new(); e.button_index=MOUSE_BUTTON_LEFT; e.position=at; e.global_position=at; e.pressed=down
		if down: e.button_mask=MOUSE_BUTTON_MASK_LEFT
		root.push_input(e,true); await process_frame
func swipe(from: Vector2, to: Vector2) -> void:
	await touch(0,from,true)
	for i in range(1,13): await drag_to(0,from.lerp(to,i/12.0))
	await touch(0,to,false)
	for i in 3: await process_frame

func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1280,720)
	var g=load("res://scenes/main.tscn").instantiate(); root.add_child(g); await process_frame
	await create_timer(2.0).timeout   # past the loading screen
	var before={"design":g.synk_note_design,"backdrop":g.synk_backdrop_style,"style":g.highway_style}
	g.highway_style="synk"   # the Background row shows in SYNK mode
	var s=g.settings_panel
	g.open_lobby_settings(); s.show_page("visuals",false); s.show_section("notes",false)
	for i in 4: await process_frame

	var strip: ScrollContainer=s.note_design_cards.pill.get_parent().get_parent()
	var page: ScrollContainer=s.pages.visuals.sections.notes.scroll
	check(strip.get_node_or_null("DragScroll")!=null,"The note design row has its own drag")
	# Bring the row onto the screen first.
	page.ensure_control_visible(strip); for i in 3: await process_frame
	var bar=strip.get_h_scroll_bar()
	check(bar.max_value-bar.page>50,"The note design row is wider than the screen (%s of %s)" % [bar.page,bar.max_value])
	var row=strip.get_global_rect()
	var mid=Vector2(row.position.x+row.size.x*.6,row.get_center().y)

	# A sideways drag scrolls the row and chooses nothing.
	var design=g.synk_note_design
	await swipe(mid,mid-Vector2(420,0))
	check(strip.scroll_horizontal>100,"A sideways drag scrolls the note design row (%d)" % strip.scroll_horizontal)
	check(g.synk_note_design==design,"Dragging across a card does not choose it")

	# An up-and-down drag on the row leaves it where it is and moves the page.
	var across=strip.scroll_horizontal; var page_before=page.scroll_vertical
	await swipe(mid,mid+Vector2(0,-160))
	check(absi(strip.scroll_horizontal-across)<=2,"An up-and-down drag does not scroll the row sideways")
	check(page.scroll_vertical!=page_before or page.get_v_scroll_bar().max_value<=page.get_v_scroll_bar().page,"An up-and-down drag on the row scrolls the page")

	# A tap on a list at rest still chooses a card (the last one, now scrolled into view).
	for i in 600:
		if page.get_node("DragScroll").velocity==0.0 and strip.get_node("DragScroll").velocity==0.0: break
		await process_frame
	check(page.get_node("DragScroll").velocity==0.0,"The page comes to rest")
	page.ensure_control_visible(strip); for i in 3: await process_frame
	var last: Button=s.note_design_cards.prism
	strip.ensure_control_visible(last); for i in 3: await process_frame
	var spot=last.get_global_rect().get_center()
	check(row.has_point(Vector2(spot.x,row.get_center().y)),"The last card is scrolled into view")
	await click(spot); for i in 3: await process_frame
	check(g.synk_note_design=="prism","Tapping a card still chooses it (%s)" % g.synk_note_design)

	# The Background row (Highway section) scrolls the same way.
	s.show_section("highway",false); s.refresh(); for i in 4: await process_frame
	page=s.pages.visuals.sections.highway.scroll
	var backdrops: ScrollContainer=s.backdrop_cards.values()[0].get_parent().get_parent()
	check(backdrops.get_node_or_null("DragScroll")!=null,"The background row has its own drag")
	page.ensure_control_visible(backdrops); for i in 3: await process_frame
	var brow=backdrops.get_global_rect(); var bmid=Vector2(brow.position.x+brow.size.x*.6,brow.get_center().y)
	var backdrop=g.synk_backdrop_style
	await swipe(bmid,bmid-Vector2(420,0))
	check(backdrops.scroll_horizontal>100,"A sideways drag scrolls the background row (%d)" % backdrops.scroll_horizontal)
	check(g.synk_backdrop_style==backdrop,"Dragging across a background does not choose it")

	g.change_synk_note_design(before.design); g.change_synk_backdrop(before.backdrop); g.highway_style=before.style
	print("FAILURES: %d" % failures)
	quit(1 if failures>0 else 0)
