extends RefCounted
# Optional display metadata for recognized folder names; never creates list entries.
const GAMES=[
 {"id":"SSSM","name":"SuperStar SMTOWN","badge":"SM","color":"ff83b2","aliases":["SMTOWN","SSM","SM"]},
 {"id":"SSJYP","name":"SuperStar JYPNATION","badge":"JYP","color":"55cfff","aliases":["JYP","JYPNATION"]},
 {"id":"SSYG","name":"SuperStar YG","badge":"YG","color":"fafafa","aliases":["YG"]},
 {"id":"SSSTAYC","name":"SuperStar STAYC","badge":"STAYC","color":"e69aff","aliases":["STAYC","SSSC"]},
 {"id":"SSPLEDIS","name":"SuperStar PLEDIS","badge":"P","color":"9ecaff","aliases":["PLEDIS","SSP"]},
 {"id":"SSSTARSHIP","name":"SuperStar STARSHIP","badge":"STAR","color":"97e3de","aliases":["STARSHIP","SSS"]},
 {"id":"SSWOOLLIM","name":"SuperStar WOOLLIM","badge":"W","color":"f8d15d","aliases":["WOOLLIM","SSW"]},
 {"id":"SSFNC","name":"SuperStar FNC","badge":"FNC","color":"91baff","aliases":["FNC"]},
 {"id":"SSATEEZ","name":"SuperStar ATEEZ","badge":"ATZ","color":"ffb267","aliases":["ATEEZ","SSA"]},
 {"id":"SSTHEBOYZ","name":"SuperStar THE BOYZ","badge":"TBZ","color":"ff767e","aliases":["THEBOYZ","SSTB"]}
]
static func compact(value:String)->String:
 return value.to_upper().replace(" ","").replace("_","").replace("-","")
static func normalize(value:String)->String:
 var key=compact(value)
 if key.is_empty() or key in ["SSRG","IMPORTED"]:return "IMPORTED"
 for entry in GAMES:
  if key==entry.id or key==compact(entry.name):return entry.id
  for alias in entry.aliases:
   if key==compact(alias):return entry.id
 return value.strip_edges().to_upper().left(80)
static func category(song:Dictionary)->String:
 return normalize(str(song.get("ssrg_game",song.get("album","IMPORTED"))))
static func entries(game:Control)->Array:
 var result=[];var names={}
 for entry in result:names[entry.id]=true
 var custom=game.prefs.get_value("ssrg_games","custom",[])
 if custom is Array:
  for name in custom:
   var id=normalize(str(name))
   if not names.has(id):result.append({"id":id,"name":str(name),"badge":str(name).left(3).to_upper(),"color":"b9a1ff"});names[id]=true
 for song in game.library.songs:
  if not song.has("ssrg"):continue
  var id=category(song)
  if not names.has(id):result.append({"id":id,"name":display_name(id),"badge":"♫" if id=="IMPORTED" else id.left(3),"color":"b9a1ff"});names[id]=true
 for entry in result:
  for known in GAMES:
   if known.id==entry.id:entry.badge=known.badge;entry.color=known.color;break
  entry.count=game.library.songs.filter(func(song):return song.has("ssrg") and category(song)==entry.id).size()
 return result
static func display_name(id:String)->String:
 for entry in GAMES:
  if entry.id==normalize(id):return entry.name
 return "Imported songs" if id=="IMPORTED" else id
static func icon_path(id:String)->String:return "user://ssrg_games/"+normalize(id).sha256_text()+".png"
# A game pack (tools/make_game_pack.py) unpacks here: the song list's stage clips, one per difficulty.
const PACK_MANIFEST="synk_game_pack.json"

const PACK_CLIPS={4:"select_easy.ogv",7:"select_normal.ogv",13:"select_hard.ogv"}
static func pack_dir(id:String)->String:return "user://ssrg_games/"+normalize(id).sha256_text()
# The game's own stage clip for a key count, or "" when its pack has none (the built-in still shows).
static func stage_video(id:String,keys:int)->String:
 if id.is_empty():return ""
 # Unified UI: the SYNK gold look's own difficulty backgrounds (res://), for every game.
 if SsrgGameArt.unified_ready():
  var unified=SsrgGameArt.GOLD.FOLDER+str(PACK_CLIPS.get(keys,PACK_CLIPS[13]))
  if ResourceLoader.exists(unified):return unified
 var path=pack_dir(id).path_join(str(PACK_CLIPS.get(keys,PACK_CLIPS[13])))
 return path if FileAccess.file_exists(path) else ""
static func has_pack(id:String)->bool:return FileAccess.file_exists(pack_dir(id).path_join(PACK_MANIFEST))
# The pack's art: res:// sprite path -> its file inside the pack folder (art/N.png). Empty without art.
static func pack_art(id:String)->Dictionary:
 var path=pack_dir(id).path_join(PACK_MANIFEST)
 if not FileAccess.file_exists(path):return {}
 var manifest=JSON.parse_string(FileAccess.get_file_as_string(path))
 return manifest.get("art",{}) if manifest is Dictionary and manifest.get("art",{}) is Dictionary else {}
# The pack's theme colours: role -> [r, g, b, a].
static func pack_colors(id:String)->Dictionary:
 var path=pack_dir(id).path_join(PACK_MANIFEST)
 if not FileAccess.file_exists(path):return {}
 var manifest=JSON.parse_string(FileAccess.get_file_as_string(path))
 return manifest.get("colors",{}) if manifest is Dictionary and manifest.get("colors",{}) is Dictionary else {}
# A pack's manifest and where its own files sit: format 2 keeps them under _synk_pack/ (beside the songs, in
# the import layout); format 1 had them at the top. {"manifest": Dictionary, "prefix": String, "error": String}
const PACK_FOLDER="_synk_pack/"
static func read_pack(zip:ZIPReader)->Dictionary:
 for prefix in [PACK_FOLDER,""]:
  if zip.file_exists(prefix+PACK_MANIFEST):
   var manifest=JSON.parse_string(zip.read_file(prefix+PACK_MANIFEST).get_string_from_utf8())
   if manifest is Dictionary and int(manifest.get("synk_game_pack",0))>=1:return {"manifest":manifest,"prefix":prefix,"error":""}
 return {"manifest":{},"prefix":"","error":"That .zip is not a SYNK game pack. Make one with make-game-pack.bat."}
# The game a pack is for (its manifest's name, as a game id), or "" when it is not a pack.
static func pack_game(zip_path:String)->String:
 var zip=ZIPReader.new()
 if zip.open(zip_path)!=OK:return ""
 var info=read_pack(zip);zip.close()
 return normalize(str(info.manifest.get("game",""))) if info.error.is_empty() and not str(info.manifest.get("game","")).is_empty() else ""
static func pack_name(zip_path:String)->String:
 var zip=ZIPReader.new()
 if zip.open(zip_path)!=OK:return ""
 var info=read_pack(zip);zip.close()
 return str(info.manifest.get("game",""))
# The pack's song details (details.csv) once installed, or "".
static func pack_details(id:String)->String:
 var path=pack_dir(id).path_join("details.csv")
 return path if FileAccess.file_exists(path) else ""
# Installs a game pack's look into the game's folder: song list videos, art, colours, the app icon (as the
# game's tile icon) and the song details. The songs themselves are imported from the same .zip by the import
# wizard. Read in place (Android content URIs open directly), so packs of any size work. Returns "" or what
# went wrong.
static func install_pack(id:String,zip_path:String)->String:
 var zip=ZIPReader.new()
 if zip.open(zip_path)!=OK:return "Could not open the pack (.zip)."
 var info=read_pack(zip)
 if not info.error.is_empty():zip.close();return info.error
 var manifest:Dictionary=info.manifest;var prefix:String=info.prefix
 var files=[]
 for file_name in PACK_CLIPS.values():
  if zip.file_exists(prefix+file_name):files.append(file_name)
 # The game's own sprites (art/N.png), listed in the manifest's "art".
 var art=manifest.get("art",{})
 if art is Dictionary:
  for file_name in art.values():
   if str(file_name).begins_with("art/") and str(file_name).ends_with(".png") and not ".." in str(file_name) and zip.file_exists(prefix+str(file_name)):files.append(str(file_name))
 for extra in ["details.csv","icon.png"]:
  if zip.file_exists(prefix+extra):files.append(extra)
 var problem=""
 var folder=pack_dir(id)
 DirAccess.make_dir_recursive_absolute(folder)
 for old in DirAccess.get_files_at(folder):DirAccess.remove_absolute(folder.path_join(old))
 if DirAccess.dir_exists_absolute(folder.path_join("art")):
  for old in DirAccess.get_files_at(folder.path_join("art")):DirAccess.remove_absolute(folder.path_join("art").path_join(old))
 DirAccess.make_dir_recursive_absolute(folder.path_join("art"))
 for file_name in files:
  var out=FileAccess.open(folder.path_join(file_name),FileAccess.WRITE)
  if out==null:problem="Could not save the pack's files.";break
  out.store_buffer(zip.read_file(prefix+file_name));out.close()
 zip.close()
 if not problem.is_empty():return problem
 # The app icon becomes the game's tile icon (256 px, like a hand-picked one).
 if FileAccess.file_exists(folder.path_join("icon.png")):
  var icon=Image.load_from_file(ProjectSettings.globalize_path(folder.path_join("icon.png")))
  if icon!=null and not icon.is_empty():
   icon.resize(256,256,Image.INTERPOLATE_LANCZOS);icon.save_png(icon_path(id))
 var saved=FileAccess.open(folder.path_join(PACK_MANIFEST),FileAccess.WRITE);saved.store_string(JSON.stringify(manifest));saved.close()
 return ""
