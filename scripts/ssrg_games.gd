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
var stage:ColorRect
# The game-art look's header (the settings' "SYNK look" off); the flat look builds its own (build_flat).
var classic:Control
var flat_layer:Control
var flat_built:=Vector2.ZERO
var flat_dialog:Control
var flat_field:LineEdit
var flat_empty:Control
var message:Label
func _ready():
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 # Album Takeover: the same soft cover-coloured light as every other menu, no stage photo.
 stage=ColorRect.new();add_child(stage);stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);stage.color=Color.WHITE;stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
 # Bleed past the safe area so the light reaches every edge of the phone.
 stage.offset_left=-800;stage.offset_right=800;stage.offset_top=-400;stage.offset_bottom=400
 preload("res://scripts/background_motion.gd").attach(stage,preload("res://scripts/song_browser_background.gdshader"))
 classic=Control.new();add_child(classic);classic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);classic.mouse_filter=Control.MOUSE_FILTER_IGNORE
 host.action(classic,"‹  Back",.02,.03,.12,.12,host.close,"nav")
 var heading=host.text(classic,"Games",.15,.015,.6,.1,46,Color("f4f1ea"));heading.add_theme_font_override("font",preload("res://scripts/arcade_style.gd").SERIF)
 host.text(classic,"Select a game to see its songs.",.15,.09,.7,.14,18,Color("bcb7ad"))
 # Add game: one game pack (make-game-pack.bat) brings the game, its songs and details, its look and icon.
 host.action(classic,"+ Add game",.72,.035,.9,.12,func():choose_pack(""),"primary")
 host.action(classic,"Empty game",.58,.05,.7,.105,func():name_input.clear();add_dialog.popup_centered())
 host.game.settings_gear(classic,.92,.04,.975,.115)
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
 visibility_changed.connect(func():if not visible:add_dialog.hide();image_picker.hide();pack_picker.hide();close_flat_dialog())
 # The flat look follows the screen's size: rebuilt on rotation or a new safe area.
 resized.connect(func():if visible:refresh())
func refresh():
 apply_look()
 for child in list.get_children():list.remove_child(child);child.queue_free()
 var needle=search.text.strip_edges().to_lower();var count=0
 for entry in CATALOG.entries(host.game):
  if not needle.is_empty() and not (str(entry.name)+" "+str(entry.id)).to_lower().contains(needle):continue
  count+=1
  list.add_child(flat_tile(entry) if host.flat() else tile(entry))
 if flat_empty:flat_empty.visible=host.flat() and count==0 and needle.is_empty()
 message.text="%d game%s  ·  Add game loads a game pack: songs, details, look and icon. Pack updates one game." % [count,"" if count==1 else "s"]
# One game: its artwork (or a colour wash with its initials in the serif), the name below,
# and how many songs it holds. Hovering lifts the tile a little. Flat: no drop shadow under the artwork.
func tile(entry:Dictionary) -> Control:
 var A=preload("res://scripts/arcade_style.gd")
 var side=220.0
 var holder=Control.new();holder.custom_minimum_size=Vector2(side,side+80)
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
  var initials=Label.new();art.add_child(initials);initials.text=str(entry.badge);initials.position=Vector2(16,side-80);initials.size=Vector2(side-32,72)
  initials.add_theme_font_override("font",A.SERIF);initials.add_theme_font_size_override("font_size",56);initials.add_theme_color_override("font_color",Color(1,1,1,.92))
  initials.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM;initials.mouse_filter=Control.MOUSE_FILTER_IGNORE
 preload("res://scripts/screen_style.gd").round_cover(art,14)
 var title=Label.new();button.add_child(title);title.position=Vector2(2,side+10);title.size=Vector2(side-4,34);title.text=entry.name
 title.add_theme_font_override("font",A.SERIF);title.add_theme_font_size_override("font_size",26);title.add_theme_color_override("font_color",A.TEXT)
 title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;title.clip_text=true;title.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var info=Label.new();button.add_child(info);info.position=Vector2(3,side+46);info.size=Vector2(side,24)
 info.text="%d song%s" % [int(entry.count),"" if int(entry.count)==1 else "s"]
 info.add_theme_font_override("font",A.mono());info.add_theme_font_size_override("font_size",15);info.add_theme_color_override("font_color",A.MUTED);info.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var edit=Action.new();holder.add_child(edit);edit.text="Icon";edit.caption_size=12;edit.position=Vector2(side-68,10);edit.size=Vector2(58,32);edit.tooltip_text="Use your own artwork for this game"
 edit.pressed.connect(func():if not Action.was_dragged(edit):choose_icon(entry.id))
 # Pack: the game's own song list videos (a .zip from tools/make_game_pack.py). Marked once installed.
 var pack=Action.new();holder.add_child(pack);pack.text="Pack ✓" if CATALOG.has_pack(entry.id) else "Pack";pack.caption_size=12
 pack.size=Vector2(76 if CATALOG.has_pack(entry.id) else 58,32);pack.position=Vector2(side-68-pack.size.x-6,10);pack.tooltip_text="Load this game's own videos (game pack .zip)"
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

# --- SYNK's flat Games screen ------------------------------------------------------------------------------------
# The default look, with the song list and results (the settings' "SYNK look"): tools/ui_source/games
# (hand-written SVGs and LAYOUT.md, rendered to assets/ssrg/games by tools/render_ui_svgs.gd) on the song
# list's background. LAYOUT.md's 1136x640 canvas, scaled to fit; the right-hand header buttons keep to the
# right edge and the search, grid and footer span the width, so wide screens fill.
const FLAT_ART="res://assets/ssrg/games/"
const LIST_ART="res://assets/ssrg/song_list/"
const FLAT_TEXT=Color("fff1dc")
const FLAT_MUTED=Color(1.0,0.945,0.863,.55)
const FLAT_AMBER=Color("ffc36b")
const FLAT_CORAL=Color("ff6b3d")
const FLAT_DARK=Color("0e0c10")
const FLAT_SURFACE=Color("1d1a1f")
func unit()->float:return minf(size.x/1136.0,size.y/640.0) if size.x>0 and size.y>0 else 1.0
func art(name:String)->Texture2D:return load((LIST_ART if name in ["background","icon_button","icon_button_pressed","icon_settings","icon_search"] else FLAT_ART)+name+".png")
func pic(parent:Control,name:String,rect:Rect2,tint:Color=Color.WHITE)->TextureRect:
 var node=TextureRect.new();node.texture=art(name);node.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;node.stretch_mode=TextureRect.STRETCH_SCALE
 node.modulate=tint;node.mouse_filter=Control.MOUSE_FILTER_IGNORE;parent.add_child(node);node.position=rect.position;node.size=rect.size
 return node
func words(parent:Control,value:String,rect:Rect2,px:float,weight:int,color:Color,align:int=HORIZONTAL_ALIGNMENT_LEFT)->Label:
 return host.flat_label(parent,value,rect,weight,px,color,align)
# A button drawn with a picture and its pressed picture, and its words in the text area LAYOUT.md gives.
func art_button(parent:Control,rect:Rect2,picture:String,callback:Callable,caption:String="",text_rect:Rect2=Rect2(),px:float=14,weight:int=700,color:Color=FLAT_TEXT)->Button:
 var button=Button.new();button.focus_mode=Control.FOCUS_NONE;parent.add_child(button);button.position=rect.position;button.size=rect.size
 for state in ["normal","hover","pressed","disabled","focus"]:
  var style=StyleBoxTexture.new();style.texture=art(picture+("_pressed" if state=="pressed" else ""))
  button.add_theme_stylebox_override(state,style)
 button.pressed.connect(callback)
 if caption!="":words(button,caption,text_rect,px*unit(),weight,color,HORIZONTAL_ALIGNMENT_CENTER).mouse_filter=Control.MOUSE_FILTER_IGNORE
 return button

# Shows one look's pieces and hides the other's; the flat header is rebuilt when the size changes.
func apply_look():
 var flat=host.flat()
 classic.visible=not flat;stage.visible=not flat
 if flat_layer:flat_layer.visible=flat
 if flat:
  if flat_layer==null or flat_built!=size:build_flat()
  return
 # The game-art look: the search, the grid and the hint on their own anchors again.
 for spec in [[search,.02,.17,.98,.24],[scroll,.02,.28,.98,.92],[message,.02,.94,.98,.99]]:
  var node:Control=spec[0]
  node.anchor_left=spec[1];node.anchor_top=spec[2];node.anchor_right=spec[3];node.anchor_bottom=spec[4]
  node.offset_left=0;node.offset_top=0;node.offset_right=0;node.offset_bottom=0
 if search.has_node("SearchIcon"):search.get_node("SearchIcon").queue_free()
 for key in ["normal","focus"]:search.remove_theme_stylebox_override(key)
 for key in ["font_color","font_placeholder_color","caret_color"]:search.remove_theme_color_override(key)
 search.remove_theme_font_override("font");search.remove_theme_font_size_override("font_size")
 message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;message.clip_text=false
 message.remove_theme_font_override("font");message.add_theme_font_size_override("font_size",16);message.add_theme_color_override("font_color",host.MUTED)
 list.add_theme_constant_override("h_separation",34);list.add_theme_constant_override("v_separation",26)

func build_flat():
 if flat_layer:remove_child(flat_layer);flat_layer.queue_free()
 flat_built=size
 var u=unit();var W=size.x;var H=size.y
 var right=func(x:float)->float:return W-(1136.0-x)*u
 flat_layer=Control.new();flat_layer.name="FlatGames";add_child(flat_layer);move_child(flat_layer,1)
 flat_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);flat_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
 # The song list's background, to every edge of the display.
 var e:Vector4=host.edge_bleed()
 var back_art=pic(flat_layer,"background",Rect2(-Vector2(e.x,e.z),size+Vector2(e.x+e.y,e.z+e.w)));back_art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
 # Header: BACK, GAMES with its coral mark and the subtitle, EMPTY GAME, ADD GAME and settings. The buttons are
 # LAYOUT.md's at 1.5 times, so each is a full finger-width on a phone.
 art_button(flat_layer,Rect2(Vector2(24,14)*u,Vector2(168,66)*u),"games_back",host.close,"BACK",Rect2(Vector2(54,0)*u,Vector2(99,66)*u),18)
 words(flat_layer,"GAMES",Rect2(Vector2(214,16)*u,Vector2(150,48)*u),36*u,800,FLAT_TEXT)
 pic(flat_layer,"games_title_mark",Rect2(Vector2(214,68)*u,Vector2(48,4)*u))
 var subtitle_w=maxf(0.0,right.call(527)-12*u-374*u)
 if subtitle_w>230*u:words(flat_layer,"Choose a game to see its songs",Rect2(Vector2(374,25)*u,Vector2(subtitle_w,44*u)),17*u,500,FLAT_MUTED)
 art_button(flat_layer,Rect2(Vector2(right.call(527),14*u),Vector2(225,66)*u),"games_btn_secondary",open_flat_dialog,"EMPTY GAME",Rect2(Vector2(12,0)*u,Vector2(201,66)*u),18)
 art_button(flat_layer,Rect2(Vector2(right.call(764),14*u),Vector2(270,66)*u),"games_btn_primary",func():choose_pack(""),"ADD GAME",Rect2(Vector2(60,0)*u,Vector2(195,66)*u),19,800,FLAT_DARK)
 var gear=art_button(flat_layer,Rect2(Vector2(right.call(1046),14*u),Vector2(66,66)*u),"icon_button",host.game.open_lobby_settings)
 gear.tooltip_text="Settings";pic(gear,"icon_settings",Rect2(Vector2(17,17)*u,Vector2(32,32)*u))
 # Search (a pill the width of the screen, its magnifier at the left), the grid, the footer rule and hint.
 for node in [search,scroll,message]:node.set_anchors_preset(Control.PRESET_TOP_LEFT)
 search.position=Vector2(24,92)*u;search.size=Vector2(W-48*u,66*u)
 for key in ["normal","focus"]:
  var field=StyleBoxFlat.new();field.bg_color=FLAT_SURFACE;field.set_corner_radius_all(roundi(33*u))
  field.border_color=Color(1,1,1,.12) if key=="normal" else Color(FLAT_CORAL,.8);field.set_border_width_all(maxi(1,roundi(1.5*u)))
  field.content_margin_left=58*u;field.content_margin_right=12*u
  search.add_theme_stylebox_override(key,field)
 search.add_theme_font_override("font",host.inter(500));search.add_theme_font_size_override("font_size",roundi(18*u))
 search.add_theme_color_override("font_color",FLAT_TEXT);search.add_theme_color_override("font_placeholder_color",FLAT_MUTED);search.add_theme_color_override("caret_color",FLAT_CORAL)
 if search.has_node("SearchIcon"):search.get_node("SearchIcon").free()
 var glass=pic(search,"icon_search",Rect2(Vector2(24,22)*u,Vector2(22,22)*u));glass.name="SearchIcon"
 scroll.position=Vector2(24,172)*u;scroll.size=Vector2(W-48*u,maxf(0.0,H-46*u-172*u))
 list.add_theme_constant_override("h_separation",roundi(22*u));list.add_theme_constant_override("v_separation",roundi(22*u))
 var rule=pic(flat_layer,"games_footer_rule",Rect2(Vector2(24*u,H-46*u),Vector2(W-48*u,maxf(1.0,u))))
 rule.name="FooterRule"
 # One line (cut with an ellipsis): wrapped, it grew taller than the screen and fell off the bottom.
 message.autowrap_mode=TextServer.AUTOWRAP_OFF;message.clip_text=true;message.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
 message.position=Vector2(24*u,H-38*u);message.size=Vector2(W-48*u,28*u)
 message.add_theme_font_override("font",host.inter(500));message.add_theme_font_size_override("font_size",roundi(16.5*u));message.add_theme_color_override("font_color",FLAT_MUTED)
 message.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
 # No games yet: the card stack, a title and a hint, centred.
 flat_empty=Control.new();flat_empty.name="EmptyGames";flat_layer.add_child(flat_empty);flat_empty.mouse_filter=Control.MOUSE_FILTER_IGNORE;flat_empty.visible=false
 var middle=W*.5
 pic(flat_empty,"games_empty",Rect2(Vector2(middle-120*u,213*u),Vector2(240,160)*u))
 words(flat_empty,"No games yet",Rect2(Vector2(middle-320*u,381*u),Vector2(640,34)*u),24*u,800,FLAT_TEXT,HORIZONTAL_ALIGNMENT_CENTER)
 words(flat_empty,"ADD GAME loads a game pack; EMPTY GAME starts one you fill yourself.",Rect2(Vector2(middle-320*u,421*u),Vector2(640,28)*u),17*u,500,FLAT_MUTED,HORIZONTAL_ALIGNMENT_CENTER)
 build_flat_dialog()

# One game (game_tile, 200x268): its icon (or placeholder art with its initials) in the rounded slot, PACK (a
# check once installed) and ICON over the top right, the name and song count. Pressed: the coral edge, 0.98.
func flat_tile(entry:Dictionary)->Control:
 var u=unit();var tile_size=Vector2(200,268)*u
 # PACK and ICON sit in a row under the tile, each a full finger tall.
 var holder=Control.new();holder.custom_minimum_size=tile_size+Vector2(0,74)*u;holder.name="Tile_"+str(entry.id)
 var button=art_button(holder,Rect2(Vector2.ZERO,tile_size),"game_tile",func():if not preload("res://scripts/drag_scroll.gd").was_dragged(scroll):host.open_game(entry.id))
 button.focus_mode=Control.FOCUS_ALL;button.pivot_offset=tile_size*.5
 button.button_down.connect(func():button.create_tween().tween_property(button,"scale",Vector2.ONE*.98,.07))
 button.button_up.connect(func():button.create_tween().tween_property(button,"scale",Vector2.ONE,.1))
 var slot=host.rounded_clip(button,Rect2(Vector2(12,12)*u,Vector2(176,176)*u),14*u)
 var cover=TextureRect.new();slot.add_child(cover);cover.position=Vector2.ZERO;cover.size=slot.size;cover.mouse_filter=Control.MOUSE_FILTER_IGNORE
 cover.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;cover.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
 var path=CATALOG.icon_path(entry.id)
 if FileAccess.file_exists(path):cover.texture=ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(path)))
 else:
  cover.texture=art("placeholder_art_%d" % (posmod(str(entry.id).hash(),4)+1))
  words(button,str(entry.badge),Rect2(Vector2(24,120)*u,Vector2(140,56)*u),40*u,800,FLAT_TEXT).name="Initials"
 var title=words(button,str(entry.name),Rect2(Vector2(12,198)*u,Vector2(176,30)*u),18*u,700,FLAT_TEXT);title.name="Name"
 title.mouse_filter=Control.MOUSE_FILTER_IGNORE
 words(button,"%d song%s" % [int(entry.count),"" if int(entry.count)==1 else "s"],Rect2(Vector2(12,230)*u,Vector2(176,24)*u),16.5*u,500,FLAT_MUTED).mouse_filter=Control.MOUSE_FILTER_IGNORE
 var has_pack=CATALOG.has_pack(entry.id)
 var pack=chip(holder,Rect2(Vector2(0,276)*u,Vector2(106,66)*u),"PACK ✓" if has_pack else "PACK",func():choose_pack(entry.id),FLAT_AMBER if has_pack else FLAT_TEXT)
 pack.name="Pack";pack.tooltip_text="Load this game's own videos (game pack .zip)"
 var icon=chip(holder,Rect2(Vector2(112,276)*u,Vector2(88,66)*u),"ICON",func():choose_icon(entry.id),FLAT_TEXT)
 icon.name="Icon";icon.tooltip_text="Use your own artwork for this game"
 return holder

# A small tile action: a rounded plate with a word, as tall as a finger.
func chip(parent:Control,rect:Rect2,caption:String,callback:Callable,color:Color)->Button:
 var u=unit();var button=Button.new();button.focus_mode=Control.FOCUS_NONE;parent.add_child(button);button.position=rect.position;button.size=rect.size
 for state in ["normal","hover","pressed","disabled","focus"]:
  var style=StyleBoxFlat.new();style.bg_color=FLAT_SURFACE.lightened(.08 if state=="pressed" else 0.0);style.set_corner_radius_all(roundi(18*u))
  style.border_color=Color(1,1,1,.12);style.set_border_width_all(maxi(1,roundi(1.5*u)));button.add_theme_stylebox_override(state,style)
 button.pressed.connect(func():if not preload("res://scripts/drag_scroll.gd").was_dragged(scroll):callback.call())
 words(button,caption,Rect2(Vector2.ZERO,rect.size),16.5*u,700,color,HORIZONTAL_ALIGNMENT_CENTER).mouse_filter=Control.MOUSE_FILTER_IGNORE
 return button

# ADD A GAME: an in-game popup over a full-screen dim (#0E0C10 at 72%), replacing the system dialog: the
# card, the name field (coral edge while typing), CANCEL and ADD GAME. Enter adds it too.
func build_flat_dialog():
 var u=unit();var e:Vector4=host.edge_bleed()
 flat_dialog=Control.new();flat_dialog.name="AddGamePopup";flat_layer.add_child(flat_dialog);flat_dialog.z_index=20
 flat_dialog.position=Vector2.ZERO;flat_dialog.size=size;flat_dialog.mouse_filter=Control.MOUSE_FILTER_STOP;flat_dialog.visible=false
 preload("res://scripts/modal_input.gd").register(flat_dialog)
 var dim=ColorRect.new();dim.name="Dim";flat_dialog.add_child(dim);dim.color=Color(FLAT_DARK,.72);dim.mouse_filter=Control.MOUSE_FILTER_STOP
 dim.position=-Vector2(e.x,e.z);dim.size=size+Vector2(e.x+e.y,e.z+e.w)
 dim.gui_input.connect(func(event):if event is InputEventMouseButton and event.pressed:close_flat_dialog())
 var card=Control.new();card.name="Card";flat_dialog.add_child(card);card.mouse_filter=Control.MOUSE_FILTER_STOP
 card.size=Vector2(560,300)*u;card.position=(size-card.size)*.5
 pic(card,"dialog_card",Rect2(Vector2.ZERO,card.size))
 words(card,"ADD A GAME",Rect2(Vector2(40,34)*u,Vector2(480,32)*u),24*u,800,FLAT_TEXT,HORIZONTAL_ALIGNMENT_CENTER)
 words(card,"An empty game: add its songs from its song list.",Rect2(Vector2(40,68)*u,Vector2(480,26)*u),16.5*u,500,FLAT_MUTED,HORIZONTAL_ALIGNMENT_CENTER)
 flat_field=LineEdit.new();flat_field.name="Name";card.add_child(flat_field);flat_field.position=Vector2(40,104)*u;flat_field.size=Vector2(480,66)*u
 flat_field.placeholder_text="Game name";flat_field.max_length=80
 for key in ["normal","focus"]:
  var style=StyleBoxTexture.new();style.texture=art("text_field_focus" if key=="focus" else "text_field")
  style.content_margin_left=16*u;style.content_margin_right=16*u;flat_field.add_theme_stylebox_override(key,style)
 flat_field.add_theme_font_override("font",host.inter(500));flat_field.add_theme_font_size_override("font_size",roundi(20*u))
 flat_field.add_theme_color_override("font_color",FLAT_TEXT);flat_field.add_theme_color_override("font_placeholder_color",FLAT_MUTED);flat_field.add_theme_color_override("caret_color",FLAT_CORAL)
 flat_field.text_submitted.connect(func(_value):confirm_flat_dialog())
 art_button(card,Rect2(Vector2(40,196)*u,Vector2(232,66)*u),"dialog_cancel",close_flat_dialog,"CANCEL",Rect2(Vector2(12,0)*u,Vector2(208,66)*u),18).name="Cancel"
 art_button(card,Rect2(Vector2(288,196)*u,Vector2(232,66)*u),"dialog_confirm",confirm_flat_dialog,"ADD GAME",Rect2(Vector2(12,0)*u,Vector2(208,66)*u),18,800,FLAT_DARK).name="Confirm"
func open_flat_dialog():
 if flat_dialog==null:return
 flat_field.clear();flat_dialog.visible=true;flat_field.grab_focus()
func close_flat_dialog():
 if flat_dialog and is_instance_valid(flat_dialog):flat_dialog.visible=false
func confirm_flat_dialog():
 name_input.text=flat_field.text
 if name_input.text.strip_edges().is_empty():message.text="Enter a game name.";return
 close_flat_dialog();add_game()
