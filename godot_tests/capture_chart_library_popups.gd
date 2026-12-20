extends SceneTree
# The Create charts screen (chart library) on a phone-shaped window with a notch-side safe area,
# and every popup it opens: new chart level picker, Manage (delete), History, song Details and
# Settings. Writes recordings/chart_library/<name>.png. Run with a window and a scratch APPDATA.
const OUT="res://recordings/chart_library"
var game
func shot(name: String) -> void:
	for i in 40:
		safe(); await process_frame
	await RenderingServer.frame_post_draw
	var img: Image=root.get_texture().get_image(); img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [OUT,name]); print("captured ",name)
func safe() -> void:
	var full=game.size
	game.set_safe_area_pixels(Rect2(full.x*.05,0,full.x*.9,full.y*.95),full)
func _initialize(): run.call_deferred()
func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.size=Vector2i(2400,1080)
	AudioServer.set_bus_mute(0,true)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await create_timer(3.5).timeout
	game.app_login.hide()
	game.stage_intro_enabled=false
	# A fuller song list: titles short and long, some charted.
	for i in 14:
		var title=["Starlight","A Much Longer Song Title That Keeps Going On","Nova","Midnight Run (Extended Mix)","Bloom","Echoes"][i%6]
		game.library.songs.append({"id":"lib_fixture_%d"%i,"title":title,"artist":"Artist %d"%i,"album":"Album","length":150.0+i,"file":"x.ogg","added":float(i)})
	game.lobby.refresh()
	game.set_mode("library")
	safe()
	var lib=game.chart_library
	await shot("library")
	lib.ask_level("editor"); await shot("level_popup"); lib.level_popup.visible=false
	lib.ask_delete(lib.selected_entry()); await shot("manage"); lib.confirm.visible=false
	game.open_chart_history(lib.selected_id,lib.selected_variant); await shot("history")
	for child in game.ui.get_children(): if child.has_method("close_view"): child.close_view()
	game.open_song_details(lib.selected_id); await shot("details")
	game.close_song_details()
	game.open_lobby_settings(); await shot("settings")
	quit(0)
