extends SceneTree
# The Background picker's previews (assets/synk_mode/backdrops/<key>.png): each SYNK stage on its
# own, as mid-song with a combo going, with no highway, notes or HUD over it.
const SIZE = Vector2i(352, 173)
func _initialize() -> void: run.call_deferred()
func hide_all_but_stage(g: Node) -> void:
	var world=g.field.world
	for child in world.get_children():
		if child != world.camera and "visible" in child: child.visible=false
	for child in world.camera.get_children():
		if child != world.cover_backdrop and "visible" in child: child.visible=false
	# The HUD and menus: every 2D piece except the view the 3D stage is drawn in (and its parents).
	var keep: Array=[]
	var node: Node=g.field
	while node and node != g: keep.append(node); node=node.get_parent()
	for layer in g.find_children("*", "CanvasLayer", true, false):
		if not layer in keep and not g.field.is_ancestor_of(layer) and not layer.is_ancestor_of(g.field): layer.visible=false
	for child in g.get_children():
		if child is CanvasItem and not child in keep and not child.is_ancestor_of(g.field): child.visible=false
	for child in g.field.get_children():
		if child is CanvasItem and not child.is_ancestor_of(world): child.visible=false
func run() -> void:
	var prefs_path = "user://preferences.cfg"
	var saved = FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	var only = OS.get_cmdline_user_args()   # keys after "--": capture just those
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1280,629)   # the cards' shape (352x173)
	var full = OS.get_environment("SYNK_FULL_CARD") == "1"
	var g=load("res://scenes/main.tscn").instantiate(); root.add_child(g)
	await process_frame; await process_frame
	for key in g.SYNK_BACKDROPS:
		if not only.is_empty() and not key in only: continue
		# One note far off, so none is on screen; the combo is set by hand so the stage glows as it
		# does mid-song.
		var notes=[SynkChart.note(60.0,6,"tap")]
		g.highway_style="synk"; g.stage_intro_enabled=false; g.synk_highway_design="classic"
		g.synk_backdrop_style=key
		g.start_game(notes,true)
		g.field.world.set_cover(null,Color.WHITE,false)
		g.field.world.refresh_highway_look()
		var start=Time.get_ticks_msec()
		while g.song_time<7.0 and Time.get_ticks_msec()-start<20000:
			var backdrop=g.field.world.ssrg_theme.synk_backdrop
			if backdrop: backdrop.full_stage=true
			g.combo=60
			hide_all_but_stage(g)
			await process_frame
		await RenderingServer.frame_post_draw
		# The stage's own view: none of the 2D HUD or panels over it, whatever is left showing.
		var image: Image=g.field.viewport.get_texture().get_image(); image.convert(Image.FORMAT_RGB8)
		if full: image.save_png("res://recordings/backdrop_full_%s.png" % key); print("captured ",key); continue
		image.resize(SIZE.x,SIZE.y,Image.INTERPOLATE_LANCZOS)
		image.save_png("res://assets/synk_mode/backdrops/%s.png" % key)
		print("captured ",key)
	var f = FileAccess.open(prefs_path, FileAccess.WRITE); f.store_buffer(saved); f.close()
	quit(0)
