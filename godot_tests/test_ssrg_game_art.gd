extends SceneTree
## Per-game art from a game pack: SsrgGameArt swaps the game's sprites into the loaded res:// textures,
## and restore() (or another game without art) brings the built-in pixels back. Only SSRG sprites can be
## swapped. The pack made here is removed at the end. Run it without --headless: the headless renderer
## is a dummy that keeps no texture pixels.
const CATALOG=preload("res://scripts/ssrg_game_catalog.gd")
const PLATE="res://assets/ssrg_ui/skd/start_plate.png"
var failures=0

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func centre(texture:Texture2D) -> Color:
	var image=RenderingServer.texture_2d_get(texture.get_rid())
	if image.is_compressed():image.decompress()
	return image.get_pixel(image.get_width()/2,image.get_height()/2)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var plate:Texture2D=load(PLATE)
	var built_in=centre(plate)
	var red=Image.create(plate.get_width(),plate.get_height(),false,Image.FORMAT_RGBA8);red.fill(Color(1,0,0,1))
	var zip_path="user://art_test_pack.zip"
	var zip=ZIPPacker.new();zip.open(zip_path)
	var manifest={"synk_game_pack":1,"game":"Art Test","videos":{},"art":{PLATE:"art/0.png","res://project.godot":"art/1.png"},"colors":{"accent":[.5,.25,0,1]}}
	zip.start_file(CATALOG.PACK_MANIFEST);zip.write_file(JSON.stringify(manifest).to_utf8_buffer());zip.close_file()
	for name in ["art/0.png","art/1.png"]:zip.start_file(name);zip.write_file(red.save_png_to_buffer());zip.close_file()
	zip.close()
	check(CATALOG.install_pack("ARTTEST",zip_path).is_empty(),"A pack with art only installs")
	check(CATALOG.pack_art("ARTTEST").size()==2,"The pack lists its art")

	SsrgGameArt.apply("ARTTEST")
	var swapped=centre(plate)
	check(swapped.r>.9 and swapped.g<.1 and swapped.b<.1,"The game's sprite replaces the built-in one (got %s)" % swapped)
	check((load(PLATE) as Texture2D)==plate,"Later loads get the same, swapped texture")
	check(SsrgGameArt.current=="ARTTEST" and not SsrgGameArt.held.has("res://project.godot"),"Only SSRG sprites can be swapped")
	SsrgGameArt.apply("NOARTGAME")
	check(centre(plate).is_equal_approx(built_in) and SsrgGameArt.held.is_empty(),"A game without art brings the built-in sprite back")
	check(SsrgGameArt.color("accent",Color.MAGENTA)==Color.MAGENTA,"A game without colours keeps the built-in colours")
	SsrgGameArt.apply("ARTTEST")
	check(SsrgGameArt.color("accent",Color.MAGENTA).is_equal_approx(Color(.5,.25,0,1)),"The game's theme colour replaces the built-in one")
	SsrgGameArt.restore()
	check(centre(plate).is_equal_approx(built_in) and SsrgGameArt.current=="" and SsrgGameArt.color("accent",Color.MAGENTA)==Color.MAGENTA,"restore() brings the built-in sprite and colours back")

	var folder=CATALOG.pack_dir("ARTTEST")
	for name in DirAccess.get_files_at(folder.path_join("art")):DirAccess.remove_absolute(folder.path_join("art").path_join(name))
	DirAccess.remove_absolute(folder.path_join("art"))
	for name in DirAccess.get_files_at(folder):DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder);DirAccess.remove_absolute(zip_path)
	print("SSRG game art failures: %d" % failures)
	quit(1 if failures>0 else 0)
