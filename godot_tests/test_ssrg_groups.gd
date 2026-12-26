extends SceneTree
# Groups in the SSRG song list: it opens at the group of the chosen song, its card marked, the chosen song stays
# chosen inside it, and going back (to the groups or the songs) returns to where you were.
var failures=0
var b
func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)
func _initialize() -> void: run.call_deferred()
func settle() -> void:
	for i in 240:
		await process_frame
		if b.row_queue.is_empty() and not b.center_pending and not b.slide_pending:break
	await create_timer(1.3).timeout
func on_screen(slot) -> bool:
	var x=slot.position.x-b.carousel.scroll_horizontal
	return x>=-1 and x+slot.size.x<=b.carousel.size.x+1
func marked() -> Array:
	return b.song_list.get_children().filter(func(s):return s.has_meta("group") and s.get_child(0).has_node("ChosenGroup")).map(func(s):return str(s.get_meta("group")))
func run() -> void:
	root.size=Vector2i(1950,900);AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game);await process_frame;await process_frame
	game.app_login.hide()
	for node in game.find_children("*","Control",true,false):
		if node.get_script() and node.get_script().resource_path.ends_with("app_intro.gd"):node.queue_free()
	game.prefs.set_value("ssrg","preview",false);game.prefs.set_value("ssrg","sort","TITLE")
	for i in 90:
		game.library.songs.append({"id":"group_%03d" % i,"title":"Song %03d" % i,"artist":"Artist %02d" % (i%30),"album":"Album","ssrg":[13],"ssrg_game":"GROUPTEST","bpm":120.0,"file":""})
	b=game.ssrg_playables;game.set_mode("menu");game.open_ssrg_playables();b.open_game("GROUPTEST");await settle()
	for look in [true,false]:
		if b.flat()!=look:b.set_flat(look);await settle()
		var name="SYNK look" if look else "game look"
		b.select_song("group_052");await settle()   # Artist 22, far along the list
		b.toggle_groups();await settle()
		var slot=b.chosen_group_slot()
		check(b.browsing_groups() and slot!=null and str(slot.get_meta("group"))=="Artist 22" and on_screen(slot),name+": Groups opens at the chosen song's group (scrolled to %d)" % b.carousel.scroll_horizontal)
		check(marked()==["Artist 22"],name+": and marks it alone (%s)" % [marked()])
		if OS.get_environment("SHOTS")!="":
			await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png(OS.get_environment("SHOTS")+("_flat" if look else "_game")+".png")
		slot.get_child(0).pressed.emit();await settle()
		check(b.group_level=="Artist 22" and b.selected_id=="group_052" and b.shelf_ids().size()==3,name+": opened, the same song is still chosen (%s)" % b.selected_id)
		b.group_back();await settle()
		check(b.browsing_groups() and marked()==["Artist 22"] and on_screen(b.chosen_group_slot()),name+": back shows the group just left")
		b.open_group("Artist 05");await settle()
		check(b.selected_id=="group_005",name+": another group opens at its first song (%s)" % b.selected_id)
		b.group_back();await settle();check(marked()==["Artist 05"] and on_screen(b.chosen_group_slot()),name+": and back shows that group")
		b.toggle_groups();await settle()
		var song=b.song_list.get_children().filter(func(s):return str(s.get_meta("song_id",""))=="group_005")
		check(not b.browsing_groups() and b.selected_id=="group_005" and song.size()==1 and on_screen(song[0]),name+": Groups off returns to the songs at the chosen one")
	print("SSRG groups: ","PASS" if failures==0 else str(failures)+" FAILED");quit(1 if failures else 0)
