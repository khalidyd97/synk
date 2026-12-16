extends SceneTree
# A still of SKD's result screen for an imported SSRG run, after its sequence: recordings/ssrg_compare/result.png.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	root.size=Vector2i(1600,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.app_login.hide()
	for child in game.get_children():
		if child is CanvasLayer and child.layer>=90:child.hide()
	game.ssrg_playable_run=true;game.ssrg_lane_count=13;game.highway_style="ssrg"
	game.set_mode("results")
	game.ssrg_screens.show_results({"ssrg":true,"ssrg_lane_count":13,"ssrg_style":"gold","title":"Midnight Signal","rank":"S","score":985420,"accuracy":98.5,"max_combo":412,
		"counts":{"PERFECT":380,"GREAT":24,"GOOD":6,"MISS":2},"rave_bonus":4567,"new_best":true,"cover":game.cover_texture_for_id("eclipse")})
	var screen=game.ssrg_screens.skd_result
	screen.skip()
	for i in 60: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/ssrg_compare/result.png")
	print("captured result")
	quit(0)
