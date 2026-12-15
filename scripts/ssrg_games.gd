extends Control
const CATALOG=preload("res://scripts/ssrg_game_catalog.gd")
const Action=preload("res://scripts/settings_action.gd")
var host:Control
var list:HFlowContainer
var scroll:ScrollContainer
var search:LineEdit
var add_dialog:ConfirmationDialog
var name_input:LineEdit
var image_picker:FileDialog
var icon_game=""
var pack_game=""
var pack_picker:FileDialog
var message:Label
func _ready():
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 # Album Takeover: the same soft cover-coloured light as every other menu, no stage photo.
 var stage=ColorRect.new();add_child(stage);stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);stage.color=Color.WHITE;stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
 # Bleed past the safe area so the light reaches every edge of the phone.
 stage.offset_left=-800;stage.offset_right=800;stage.offset_top=-400;stage.offset_bottom=400
 preload("res://scripts/background_motion.gd").attach(stage,preload("res://scripts/song_browser_background.gdshader"))
 host.action(self,"‹  Back",.02,.03,.12,.12,host.close,"nav")
 var heading=host.text(self,"Games",.15,.015,.6,.1,46,Color("f4f1ea"));heading.add_theme_font_override("font",preload("res://scripts/arcade_style.gd").SERIF)
 host.text(self,"Select a game to see its songs.",.15,.09,.7,.14,18,Color("bcb7ad"))
 # Add game: one game pack (make-game-pack.bat) brings the game, its songs and details, its look and icon.
 host.action(self,"+ Add game",.72,.035,.9,.12,func():choose_pack(""),"primary")
 host.action(self,"Empty game",.58,.05,.7,.105,func():name_input.clear();add_dialog.popup_centered())
 host.game.settings_gear(self,.92,.04,.975,.115)
 search=LineEdit.new();host.place(search,self,.02,.17,.98,.24);search.placeholder_text="Search games";search.clear_button_enabled=true;search.text_changed.connect(func(_value):refresh())
 scroll=ScrollContainer.new();host.place(scroll,self,.02,.28,.98,.92);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
 preload("res://scripts/drag_scroll.gd").attach(scroll)
 # Album Takeover: games stand on a shelf as large cover tiles, not as boxed rows.
 list=HFlowContainer.new();scroll.add_child(list);list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 list.add_theme_constant_override("h_separation",34);list.add_theme_constant_override("v_separation",26)
 message=host.text(self,"",.02,.94,.98,.99,16,host.MUTED)
 add_dialog=ConfirmationDialog.new();add_child(add_dialog);add_dialog.title="Add a game";add_dialog.ok_button_text="ADD GAME";add_dialog.min_size=Vector2i(440,140)
 preload("res://scripts/modal_input.gd").register(add_dialog)
 name_input=LineEdit.new();add_dialog.add_child(name_input);name_input.placeholder_text="Game name";name_input.max_length=80
 add_dialog.confirmed.connect(add_game)
 image_picker=FileDialog.new();add_child(image_picker);image_picker.use_native_dialog=true;image_picker.access=FileDialog.ACCESS_FILESYSTEM;image_picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE;image_picker.filters=PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp;Game icon"])
 preload("res://scripts/modal_input.gd").register(image_picker);image_picker.file_selected.connect(save_icon)
 pack_picker=FileDialog.new();add_child(pack_picker);pack_picker.use_native_dialog=true;pack_picker.access=FileDialog.ACCESS_FILESYSTEM;pack_picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE;pack_picker.filters=PackedStringArray(["*.zip;Game pack"])
 preload("res://scripts/modal_input.gd").register(pack_picker);pack_picker.file_selected.connect(install_pack)
 visibility_changed.connect(func():if not visible:add_dialog.hide();image_picker.hide();pack_picker.hide())
func refresh():
 for child in list.get_children():list.remove_child(child);child.queue_free()
 var needle=search.text.strip_edges().to_lower();var count=0
 for entry in CATALOG.entries(host.game):
  if not needle.is_empty() and not (str(entry.name)+" "+str(entry.id)).to_lower().contains(needle):continue
  count+=1
  list.add_child(tile(entry))
 message.text="%d game%s  ·  Add game loads a game pack (make-game-pack.bat on a PC): songs, details, look and icon. Pack updates one game." % [count,"" if count==1 else "s"]
# One game: its artwork (or a colour wash with its initials in the serif), the name below,
# and how many songs it holds. Hovering lifts the tile a little.
func tile(entry:Dictionary) -> Control:
 var A=preload("res://scripts/arcade_style.gd")
 var side=320.0
 var holder=Control.new();holder.custom_minimum_size=Vector2(side,side+96)
 var button=Button.new();holder.add_child(button);button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);button.focus_mode=Control.FOCUS_ALL;button.flat=true
 for state in ["normal","hover","pressed","focus","disabled"]:button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
 preload("res://scripts/ui_motion.gd").bind_button(button)
 button.pressed.connect(func():if not preload("res://scripts/drag_scroll.gd").was_dragged(scroll):host.open_game(entry.id))
 var art=TextureRect.new();button.add_child(art);art.position=Vector2.ZERO;art.size=Vector2(side,side);art.mouse_filter=Control.MOUSE_FILTER_IGNORE
 art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
 var path=CATALOG.icon_path(entry.id)
 if FileAccess.file_exists(path):
  art.texture=ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(path)))
 else:
  var hue=float(posmod(str(entry.id).hash(),360))/360.0
  var ramp=Gradient.new();ramp.set_color(0,Color.from_hsv(hue,.6,.85));ramp.set_color(1,Color.from_hsv(fmod(hue+.2,1.0),.75,.5))
  var wash=GradientTexture2D.new();wash.gradient=ramp;wash.width=64;wash.height=64;wash.fill_from=Vector2(0,0);wash.fill_to=Vector2(1,1)
  art.texture=wash
  var initials=Label.new();art.add_child(initials);initials.text=str(entry.badge);initials.position=Vector2(20,side-104);initials.size=Vector2(side-40,96)
  initials.add_theme_font_override("font",A.SERIF);initials.add_theme_font_size_override("font_size",76);initials.add_theme_color_override("font_color",Color(1,1,1,.92))
  initials.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM;initials.mouse_filter=Control.MOUSE_FILTER_IGNORE
 preload("res://scripts/screen_style.gd").round_cover(art,14)
 var shadow=Panel.new();button.add_child(shadow);button.move_child(shadow,0);shadow.position=Vector2.ZERO;shadow.size=Vector2(side,side);shadow.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var drop=StyleBoxFlat.new();drop.bg_color=Color(0,0,0,.25);drop.set_corner_radius_all(14);drop.shadow_color=Color(0,0,0,.45);drop.shadow_size=26;drop.shadow_offset=Vector2(0,14)
 shadow.add_theme_stylebox_override("panel",drop)
 var title=Label.new();button.add_child(title);title.position=Vector2(2,side+12);title.size=Vector2(side-4,40);title.text=entry.name
 title.add_theme_font_override("font",A.SERIF);title.add_theme_font_size_override("font_size",32);title.add_theme_color_override("font_color",A.TEXT)
 title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;title.clip_text=true;title.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var info=Label.new();button.add_child(info);info.position=Vector2(3,side+54);info.size=Vector2(side,28)
 info.text="%d song%s" % [int(entry.count),"" if int(entry.count)==1 else "s"]
 info.add_theme_font_override("font",A.mono());info.add_theme_font_size_override("font_size",17);info.add_theme_color_override("font_color",A.MUTED);info.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var edit=Action.new();holder.add_child(edit);edit.text="Icon";edit.caption_size=14;edit.position=Vector2(side-86,12);edit.size=Vector2(74,40);edit.tooltip_text="Use your own artwork for this game"
 edit.pressed.connect(func():if not Action.was_dragged(edit):choose_icon(entry.id))
 # Pack: the game's own song list videos (a .zip from tools/make_game_pack.py). Marked once installed.
 var pack=Action.new();holder.add_child(pack);pack.text="Pack ✓" if CATALOG.has_pack(entry.id) else "Pack";pack.caption_size=14
 pack.size=Vector2(96 if CATALOG.has_pack(entry.id) else 74,40);pack.position=Vector2(side-86-pack.size.x-8,12);pack.tooltip_text="Load this game's own videos (game pack .zip)"
 pack.pressed.connect(func():if not Action.was_dragged(pack):choose_pack(entry.id))
 return holder
func add_game():
 var value=name_input.text.strip_edges()
 if value.is_empty():message.text="Enter a game name.";return
 var names=host.game.prefs.get_value("ssrg_games","custom",[])
 if not names is Array:names=[]
 var id=CATALOG.normalize(value)
 if not CATALOG.entries(host.game).any(func(entry):return entry.id==id):names.append(value)
 host.game.prefs.set_value("ssrg_games","custom",names);host.game.prefs.save("user://preferences.cfg");refresh();host.open_game(id)
func choose_icon(id:String):
 icon_game=id
 if NativeFilePicker.open_image(func(paths):if visible:save_icon(paths[0])):return
 image_picker.popup_centered_ratio(.75)
func choose_pack(id:String):
 pack_game=id
 if NativeFilePicker.open(false,func(paths):if visible and not paths.is_empty():install_pack(paths[0])):return
 pack_picker.popup_centered_ratio(.75)
func install_pack(path:String):
 message.text="Loading the game pack..."
 await get_tree().process_frame
 # Add game: the pack names its game; a tile's Pack button loads it into that tile's game.
 var pack_title=CATALOG.pack_name(path)
 if pack_game.is_empty():
  if pack_title.is_empty():message.text="That .zip is not a SYNK game pack. Make one with make-game-pack.bat.";return
  pack_game=CATALOG.normalize(pack_title)
  var names=host.game.prefs.get_value("ssrg_games","custom",[])
  if not names is Array:names=[]
  if not CATALOG.entries(host.game).any(func(entry):return entry.id==pack_game):
   names.append(pack_title);host.game.prefs.set_value("ssrg_games","custom",names);host.game.prefs.save("user://preferences.cfg")
 var problem=CATALOG.install_pack(pack_game,path)
 if problem.is_empty():backfill_group_art(path,pack_game)
 if problem.is_empty() and pack_has_songs(path):
  # Its songs open in the import window with their details, for the game the pack is for.
  host.open_game(pack_game);host.import_game_pack(path,CATALOG.pack_details(pack_game));return
 refresh()
 message.text=problem if not problem.is_empty() else "Loaded %s's look and icon. Open the game to see them." % CATALOG.display_name(pack_game)
# Songs imported before the packs carried emblems have no group art. The pack's emblems go straight into
# the library (groups/<game|artist>_emblem.png, by details.csv's artist and group code), so those songs
# show them without being imported again. Art already there is never replaced.
func backfill_group_art(path:String,game_id:String)->int:
 var details=CATALOG.pack_details(game_id)
 if details.is_empty():return 0
 var rows:Dictionary=preload("res://scripts/ssrg_import_csv.gd").read(details).get("songs",{})
 var zip=ZIPReader.new()
 if zip.open(path)!=OK:return 0
 var emblems={}
 for file in zip.get_files():
  var folder=preload("res://scripts/ssrg_import_job.gd").folder_role(file.get_base_dir().get_file())
  if folder in ["emblem","emblems"] and file.get_extension().to_lower()=="png":emblems[preload("res://scripts/ssrg_import.gd").leading_id(file)]=file
 var root:String=host.game.library.root_path;var written=0;var done={}
 for id in rows:
  var row:Dictionary=rows[id];var artist=str(row.get("artist","")).strip_edges();var group=str(row.get("group",""))
  if artist.is_empty() or not emblems.has(group) or done.has(artist):continue
  done[artist]=true
  var target=root.path_join("groups/"+preload("res://scripts/ssrg_import_transaction.gd").group_key(game_id,artist)+"_emblem.png")
  if FileAccess.file_exists(target):continue
  var bytes=zip.read_file(emblems[group])
  if bytes.size()<8 or bytes.slice(0,8)!=PackedByteArray([137,80,78,71,13,10,26,10]):continue
  DirAccess.make_dir_recursive_absolute(target.get_base_dir())
  var out=FileAccess.open(target,FileAccess.WRITE)
  if out:out.store_buffer(bytes);out.close();written+=1
 zip.close()
 if written>0 and host.has_method("refresh_songs"):host.group_art_cache.clear()
 return written
func pack_has_songs(path:String)->bool:
 var zip=ZIPReader.new()
 if zip.open(path)!=OK:return false
 var found=false
 for file in zip.get_files():
  if not file.begins_with(CATALOG.PACK_FOLDER) and file.get_extension().to_lower()=="seq":found=true;break
 zip.close();return found
func save_icon(path:String):
 var image=host.game.load_picked_image(path)
 if image is String:message.text=image;return
 image.resize(256,256,Image.INTERPOLATE_LANCZOS)
 DirAccess.make_dir_recursive_absolute("user://ssrg_games")
 if image.save_png(CATALOG.icon_path(icon_game))!=OK:message.text="Could not save the game icon.";return
 refresh()
