extends SceneTree
# Settings > Visual effects > Notes, scrolled to the note type selector: recordings/pill/note_selector.png
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1280,720)
	var g=load("res://scenes/main.tscn").instantiate(); root.add_child(g); await process_frame
	await create_timer(2.0).timeout
	var s=g.settings_panel
	g.open_lobby_settings(); s.show_page("visuals",false); s.show_section("notes",false)
	await create_timer(1.0).timeout
	var card: Control=s.note_design_cards.pill
	var scroll: ScrollContainer=null
	var node: Node=card
	while node:
		if node is ScrollContainer and (node as ScrollContainer).vertical_scroll_mode!=ScrollContainer.SCROLL_MODE_DISABLED: scroll=node; break
		node=node.get_parent()
	if scroll: scroll.ensure_control_visible(card)
	await create_timer(.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/pill/note_selector.png")
	print("captured")
	quit(0)
