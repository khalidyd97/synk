extends SceneTree
# Frames from START to the run's loading screen with a real imported song from the library (the game with the most
# songs): recordings/ssrg_compare/launch_strip.png, and its loading screen: loading.png. Preferences are restored.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	root.size=Vector2i(1280,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.app_login.hide()
	for child in game.get_children():
		if child is CanvasLayer and child.layer>=90:child.hide()
	var browser=game.ssrg_playables
	game.set_mode("menu");game.open_ssrg_playables()
	var game_id="";var most=0
	for entry in preload("res://scripts/ssrg_game_catalog.gd").entries(game):
		if int(entry.count)>most:most=int(entry.count);game_id=str(entry.id)
	browser.open_game(game_id)
	for i in 60: await process_frame
	var frames=[]
	await RenderingServer.frame_post_draw;frames.append(root.get_texture().get_image())
	browser.lock_until=0
	browser.play(browser.selected_id,browser.selected_variant,true)
	for i in 14:
		for k in 4: await process_frame
		await RenderingServer.frame_post_draw
		frames.append(root.get_texture().get_image())
	var w=426;var h=240
	var strip=Image.create(w*5,h*3,false,Image.FORMAT_RGBA8)
	for i in mini(frames.size(),15):
		var shot:Image=frames[i];shot.convert(Image.FORMAT_RGBA8);shot.resize(w,h)
		strip.blit_rect(shot,Rect2i(0,0,w,h),Vector2i((i%5)*w,(i/5)*h))
	strip.save_png("res://recordings/ssrg_compare/launch_strip.png")
	# The loading screen itself (on a phone it shows while the song loads): this song's gameplay picture, blurred.
	# A view of its own, on top of everything (the game's flow hides its own once the stage is up).
	var id=browser.selected_id
	var cover=game.cover_texture_for_id(id)
	var picture=game.stage_backdrop_for_id(id)
	var layer=CanvasLayer.new();layer.layer=200;root.add_child(layer)
	var loading=preload("res://scripts/ssrg_skd_loading.gd").new();loading.game=game;layer.add_child(loading)
	loading.setup(str(game.song.get("title","")),str(game.song.get("artist","")),13,cover,picture if picture else cover)
	loading.progress=.45;loading.visible=true
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/ssrg_compare/loading.png")
	var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved);f.close()
	print("captured launch of ",game_id," ",browser.selected_id)
	quit(0)
