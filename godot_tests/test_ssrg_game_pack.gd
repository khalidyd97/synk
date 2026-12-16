extends SceneTree
## Game packs (tools/make_game_pack.py): a pack .zip installs per game, and the SSRG song list plays that
## game's own stage clip for the chosen difficulty; a game without a pack keeps the built-in still.
## The pack and preferences made here are removed at the end.
const CATALOG=preload("res://scripts/ssrg_game_catalog.gd")
var failures=0

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func make_zip(path:String,manifest,clips:Array) -> void:
	var clip=FileAccess.get_file_as_bytes("res://assets/lobby/lobby_loop.ogv")
	var zip=ZIPPacker.new();zip.open(path)
	if manifest!=null:zip.start_file(CATALOG.PACK_MANIFEST);zip.write_file(JSON.stringify(manifest).to_utf8_buffer());zip.close_file()
	for name in clips:zip.start_file(name);zip.write_file(clip);zip.close_file()
	zip.close()

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var prefs_path="user://preferences.cfg"
	var saved_prefs=FileAccess.get_file_as_bytes(prefs_path) if FileAccess.file_exists(prefs_path) else PackedByteArray()
	var good="user://pack_test_good.zip";var bad="user://pack_test_bad.zip"
	make_zip(good,{"synk_game_pack":1,"game":"Pack Test","videos":{}},["select_easy.ogv","select_hard.ogv"])
	make_zip(bad,null,["select_easy.ogv"])
	check(not CATALOG.install_pack("PACKTEST",bad).is_empty(),"A .zip without the manifest is refused")
	check(not CATALOG.has_pack("PACKTEST"),"A refused pack installs nothing")
	check(CATALOG.install_pack("PACKTEST",good).is_empty(),"A game pack installs")
	check(CATALOG.has_pack("PACKTEST"),"The game is marked as having a pack")
	check(CATALOG.stage_video("PACKTEST",4).ends_with("select_easy.ogv"),"Easy uses the pack's easy clip")
	check(CATALOG.stage_video("PACKTEST",7).is_empty(),"A clip missing from the pack falls back to the still")
	check(CATALOG.stage_video("OTHERGAME",13).is_empty(),"Another game does not get this game's clips")

	root.size=Vector2i(1600,720)
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.app_login.hide()
	for child in game.get_children():
		if child is CanvasLayer and child.layer>=90:child.hide()
	game.prefs.set_value("ssrg","preview",false);game.prefs.set_value("ssrg","difficulty",13)
	# The game's stage clips play in the game-art look (the settings' "SYNK look" off).
	game.prefs.set_value("ssrg","list_look","game")
	for id in ["PACKTEST","OTHERGAME"]:
		game.library.songs.append({"id":"pack_fixture_"+id,"title":"Pack","artist":"A","album":"B","ssrg":[4,13],"ssrg_game":id,"length":120.0,"file":"x.ogg","added":0.0,"ssrg_charts":[{"keys":4,"variant":"lv4","notes":100,"density":2.0},{"keys":13,"variant":"lv13","notes":100,"density":2.0}]})
	var browser=game.ssrg_playables
	game.set_mode("menu");game.open_ssrg_playables()
	browser.open_game("PACKTEST")
	for i in 60:await process_frame
	check(browser.stage_clip.visible and browser.stage_video.is_playing() and browser.stage_video_path.ends_with("select_hard.ogv"),"The song list plays the game's hard clip")
	await create_timer(1.0).timeout
	browser.set_difficulty(4)
	await process_frame
	check(browser.stage_video_path.ends_with("select_easy.ogv") and browser.stage_video.is_playing(),"Changing difficulty switches to that clip")
	browser.back()
	for i in 60:await process_frame
	browser.open_game("OTHERGAME")
	for i in 30:await process_frame
	check(not browser.stage_clip.visible and not browser.stage_video.is_playing(),"A game without a pack shows the still")

	# One unified pack (format 2): songs in the import layout, the game's own files under _synk_pack/.
	var full="user://pack_test_full.zip"
	var icon=Image.create(64,64,false,Image.FORMAT_RGBA8);icon.fill(Color(1,.5,0,1))
	var zip=ZIPPacker.new();zip.open(full)
	var parts={CATALOG.PACK_FOLDER+CATALOG.PACK_MANIFEST:JSON.stringify({"synk_game_pack":2,"game":"Pack Two","videos":{"hard":"select_hard.ogv"},"art":{},"colors":{"accent":[.9,.7,.5,1]},"icon":"icon.png","details":"details.csv","songs":1}).to_utf8_buffer(),
		CATALOG.PACK_FOLDER+"details.csv":"id,title,artist,album,group\n9001,Packed Song,Pack Artist,Pack Album,9001\n".to_utf8_buffer(),
		CATALOG.PACK_FOLDER+"icon.png":icon.save_png_to_buffer(),
		CATALOG.PACK_FOLDER+"select_hard.ogv":FileAccess.get_file_as_bytes("res://assets/lobby/lobby_loop.ogv"),
		"Pack Two/seq/9001_13.seq":PackedByteArray([0,1,2,3]),"Pack Two/music/9001.ogg":FileAccess.get_file_as_bytes("res://assets/ssrg/imported/sfx/cancel.ogg"),
		"Pack Two/emblem/9001.png":icon.save_png_to_buffer(),"Pack Two/emblem/90011.png":icon.save_png_to_buffer()}
	for part in parts:zip.start_file(part);zip.write_file(parts[part]);zip.close_file()
	zip.close()
	check(CATALOG.pack_name(full)=="Pack Two" and CATALOG.pack_game(full)==CATALOG.normalize("Pack Two"),"A unified pack names its game")
	var listed=preload("res://scripts/ssrg_import_archive.gd").inspect(ProjectSettings.globalize_path(full))
	check(listed.error.is_empty() and listed.entries.size()==4 and listed.entries.all(func(entry):return not str(entry.name).begins_with(CATALOG.PACK_FOLDER)),"The song scan sees only the songs, not the pack's own files")
	var games=browser.games_page
	browser.back();for i in 60:await process_frame
	browser.show_games();await process_frame
	games.pack_game="";await games.install_pack(full)
	var id=CATALOG.normalize("Pack Two")
	check(CATALOG.has_pack(id) and FileAccess.file_exists(CATALOG.icon_path(id)) and not CATALOG.pack_details(id).is_empty(),"Add game installs the look, the app icon and the song details")
	check(CATALOG.entries(game).any(func(entry):return entry.id==id),"Add game creates the game")
	var emblem_file=game.library.root_path.path_join("groups/"+preload("res://scripts/ssrg_import_transaction.gd").group_key(id,"Pack Artist")+"_emblem.png")
	check(FileAccess.file_exists(emblem_file),"Installing a pack writes its artists' emblems into the library, without importing songs again")
	var JOB_SCRIPT=preload("res://scripts/ssrg_import_job.gd")
	check(JOB_SCRIPT.folder_role("aweoijs (emblem)")=="emblem" and JOB_SCRIPT.folder_role("Emblems")=="emblems" and JOB_SCRIPT.folder_role("foewghkc (bestGroupBg)")=="bestgroupbg","A SuperStar folder's role is read from its brackets")
	DirAccess.remove_absolute(emblem_file)
	check(browser.selected_game==id and browser.import_wizard.visible and browser.import_wizard.csv_path==CATALOG.pack_details(id) and ProjectSettings.globalize_path(full) in browser.import_wizard.sources or full in browser.import_wizard.sources,"Its songs open in the import window with the details loaded")
	if browser.import_wizard.job.busy():
		for i in 300:
			await process_frame
			if not browser.import_wizard.job.busy():break
	var scanned:Array=browser.import_wizard.job.plan
	check(scanned.size()==1 and str(scanned[0].get("group_emblem","")).get_file()=="9001.png","The pack's emblem folder binds each song's group emblem by its group code")
	var wizard=browser.import_wizard
	for i in 300:
		await process_frame
		if wizard.auto_done.visible:break
	check(wizard.automatic and wizard.auto_overlay.visible and wizard.auto_done.visible and not wizard.auto_cancel.visible,"A pack imports by itself behind the loader and ends on its report")
	check(wizard.auto_fix.visible and wizard.auto_report.get_child_count()==1 and "need a hand" in wizard.auto_phase.text and "ID 9001" in wizard.auto_report.get_child(0).get_child(0).get_child(0).text,"The report lists the song that could not be imported, for a manual fix")
	wizard.auto_fix.pressed.emit()
	check(not wizard.auto_overlay.visible and wizard.visible and not wizard.automatic,"FIX BY HAND opens the import window on those songs")
	browser.import_wizard.clear();browser.import_wizard.hide()

	for pack_id in ["PACKTEST",id]:
		var folder=CATALOG.pack_dir(pack_id)
		for sub in ["art",""]:
			var where=folder.path_join(sub) if not sub.is_empty() else folder
			for name in DirAccess.get_files_at(where):DirAccess.remove_absolute(where.path_join(name))
			DirAccess.remove_absolute(where)
	DirAccess.remove_absolute(CATALOG.icon_path(id))
	DirAccess.remove_absolute(good);DirAccess.remove_absolute(bad);DirAccess.remove_absolute(full)
	if saved_prefs.size()>0:
		var f=FileAccess.open(prefs_path,FileAccess.WRITE);f.store_buffer(saved_prefs);f.close()
	print("SSRG game pack failures: %d" % failures)
	quit(1 if failures>0 else 0)
