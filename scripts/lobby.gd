extends Control
const UiMotion=preload("res://scripts/ui_motion.gd")
const UiSound=preload("res://scripts/ui_sound.gd")
const LobbyWordmark=preload("res://scripts/lobby_wordmark.gd")
const LobbyCard=preload("res://scripts/lobby_card.gd")
const SongBrowser=preload("res://scripts/song_browser.gd")
var game: Control
var gateway: Control
var browser: Control
var browser_visibility: Array=[]
var gateway_entrance_items: Array=[]
var launch_items: Array=[]
var home_video: VideoStreamPlayer
var background_video: VideoStreamPlayer
var title_label: Label
var source_label: Label
var detail_label: Label
var play_button: Button
var create_chart_button: Button
var settings_button: Button
var auto_button: Button
var auto_enabled=false
var search: LineEdit
var track_list: GridContainer
var track_scroll: ScrollContainer
var track_count_label: Label
var filtered_entries: Array=[]
var track_filter="all"
var favorites: Array=[]
var recent: Dictionary={}
var ratings: Dictionary={}
var preview_player: AudioStreamPlayer
var preview_delay=-1.0
var preview_remaining=0.0
var preview_song_id=""
var preview_enabled=true
var preview_start=0.0
func place(node: Control,parent: Node,left: float,top: float,right: float,bottom: float) -> void:
    parent.add_child(node); node.anchor_left=left; node.anchor_top=top; node.anchor_right=right; node.anchor_bottom=bottom
func text(parent: Node,value: String,left: float,top: float,right: float,bottom: float,font_size: int,color: Color=Color("f4f1ea")) -> Label:
    var n=Label.new(); place(n,parent,left,top,right,bottom); n.text=value
    n.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; n.add_theme_font_size_override("font_size",font_size)
    n.add_theme_color_override("font_color",color); n.mouse_filter=Control.MOUSE_FILTER_IGNORE; return n
func _ready() -> void:
    mouse_filter=Control.MOUSE_FILTER_PASS
    preview_enabled=bool(game.prefs.get_value("audio","song_preview",true))
    var stored=game.prefs.get_value("lobby","favorites",[])
    favorites=stored if stored is Array else []
    var history=game.prefs.get_value("lobby","recent",{})
    recent=history if history is Dictionary else {}
    preview_player=AudioStreamPlayer.new(); add_child(preview_player); preview_player.volume_db=-14
    browser=SongBrowser.new(); browser.lobby=self; browser.game=game; add_child(browser)
    browser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    search=browser.search; track_list=browser.list; track_scroll=browser.scroll
    title_label=browser.title_label; source_label=browser.artist_label; detail_label=browser.details_label
    play_button=browser.play; create_chart_button=browser.create; track_count_label=browser.count
    visibility_changed.connect(func():
        if not is_visible_in_tree(): stop_preview()
        elif title_label: schedule_preview())
    refresh(); build_gateway(); show_gateway()
func _process(delta: float) -> void:
    if not is_visible_in_tree() or (gateway and gateway.visible): return
    if preview_delay>=0:
        preview_delay-=delta
        if preview_delay<0: begin_preview()
    if preview_player.playing:
        preview_remaining-=delta
        if preview_remaining<=0: stop_preview()
func play_entrance() -> void:
    UiMotion.reveal(browser)
    animate_browser.call_deferred()
# Rows, the detail card and the header fly in one after another.
func animate_browser() -> void:
    if browser and browser.is_visible_in_tree(): UiMotion.cascade(browser)
# A new filter or search deals the song rows in again.
func animate_rows() -> void:
    if not track_list or not track_list.is_visible_in_tree(): return
    await get_tree().process_frame
    var i=0
    for row in track_list.get_children():
        if row is Control and row.visible:
            UiMotion.enter(row,minf(i*.04,.4)); i+=1
func refresh() -> void:
    if browser and title_label: refresh_tracks()
static func display_title(raw: String) -> String:
    var cleaned=raw.replace("_"," ")
    var tag=RegEx.create_from_string(r"(?i)\s*[\(\[](mp3|m4a|wav|ogg|flac)[^\)\]]*[\)\]]\s*$")
    cleaned=tag.sub(cleaned,"")
    while cleaned.contains("  "): cleaned=cleaned.replace("  "," ")
    return cleaned.strip_edges()
func selected_track_id() -> String:
    if game.loading_song_index>0 and game.loading_song_index<=game.library.songs.size(): return str(game.library.songs[game.loading_song_index-1].id)
    return str(game.song.id)
static func duration_text(seconds: float) -> String:
    if seconds<=0: return "—:—"
    var total=roundi(seconds); return "%d:%02d" % [total/60,total%60]
func cover_for(id: String) -> Texture2D:
    if id=="eclipse" or game.has_custom_cover(id): return game.cover_texture_for_id(id)
    return SongBrowser.PLACEHOLDER
# Background for a song's screens: its cover, or a soft gradient in its placeholder colours.
var backdrop_cache: Dictionary={}
func backdrop_for(id: String) -> Texture2D:
    if id=="eclipse" or game.has_custom_cover(id): return game.cover_texture_for_id(id)
    if not backdrop_cache.has(id):
        var hue=float(posmod(id.hash(),360))/360.0
        var ramp=Gradient.new(); ramp.set_color(0,Color.from_hsv(hue,.65,.75)); ramp.set_color(1,Color.from_hsv(fmod(hue+.22,1),.8,.55))
        var texture=GradientTexture2D.new(); texture.gradient=ramp; texture.width=64; texture.height=64
        texture.fill_from=Vector2(0,0); texture.fill_to=Vector2(1,1); backdrop_cache[id]=texture
    return backdrop_cache[id]
# Two-letter initials for a generated cover: "Starfall Runner" -> "SR".
func initials_for(id: String) -> String:
    var title=id
    for song in game.library.songs:
        if str(song.id)==id: title=display_title(str(song.get("title",id))); break
    var letters=""
    for word in title.split(" ",false):
        if letters.length()<2 and word.length()>0 and word[0].to_upper()!=word[0].to_lower(): letters+=word[0].to_upper()
    return letters if letters!="" else title.left(1).to_upper()
func cover_initials(rect: TextureRect,id: String,shown: bool) -> void:
    var label: Label=rect.get_node_or_null("CoverInitials")
    if not shown:
        if label: label.visible=false
        return
    if label==null:
        label=Label.new(); label.name="CoverInitials"; rect.add_child(label); label.mouse_filter=Control.MOUSE_FILTER_IGNORE
        label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
        label.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
        label.add_theme_font_override("font",preload("res://scripts/arcade_style.gd").sans(650))
        label.add_theme_color_override("font_color",Color(1,1,1,.92))
        label.add_theme_color_override("font_shadow_color",Color(0,0,0,.25)); label.add_theme_constant_override("shadow_offset_y",1)
        rect.resized.connect(func(): fit_initials(label,rect))
    label.visible=true; label.text=initials_for(id); fit_initials(label,rect)
func fit_initials(label: Label,rect: TextureRect) -> void:
    var side=minf(rect.size.x,rect.size.y)
    label.add_theme_font_size_override("font_size",maxi(10,roundi(side*.3)))
    label.offset_left=side*.12; label.offset_bottom=-side*.06
func style_cover(rect: TextureRect,id: String,radius: float) -> void:
    cover_initials(rect,id,not (id=="eclipse" or game.has_custom_cover(id)))
    if id=="eclipse" or game.has_custom_cover(id):
        if rect.material and rect.material.shader==preload("res://scripts/song_placeholder.gdshader"):
            preload("res://scripts/screen_style.gd").round_cover(rect,radius)
        return
    var shader=preload("res://scripts/song_placeholder.gdshader")
    if rect.material==null or rect.material.shader!=shader:
        var mat=ShaderMaterial.new(); mat.shader=shader; rect.material=mat
        rect.resized.connect(func(): mat.set_shader_parameter("rect_size",rect.size))
    var hue=float(posmod(id.hash(),360))/360.0
    rect.material.set_shader_parameter("tint",Color.from_hsv(hue,.65,.95))
    rect.material.set_shader_parameter("secondary",Color.from_hsv(fmod(hue+.22,1),.8,.95))
    rect.material.set_shader_parameter("rect_size",rect.size); rect.material.set_shader_parameter("radius",radius)
func has_variant(id: String,variant: String) -> bool:
    return preload("res://scripts/chart_levels.gd").is_level(variant) and FileAccess.file_exists(preload("res://scripts/chart_levels.gd").chart_path(id,variant))
func levels_for(id: String, files: PackedStringArray = PackedStringArray()) -> Array: return preload("res://scripts/chart_levels.gd").existing(id, files)
func playable_variant(id: String,variant: String) -> bool:
    if not preload("res://scripts/chart_levels.gd").is_level(variant): return false
    var path=preload("res://scripts/chart_levels.gd").chart_path(id,variant)
    if not FileAccess.file_exists(path): return false
    var data=JSON.parse_string(FileAccess.get_file_as_string(path))
    if not data is Dictionary or str(data.get("song_id",""))!=id: return false
    var notes=SynkChart.notes_from_file(data)
    return notes is Array and not notes.is_empty()
func entry_for(source: Dictionary,index: int,chart_files: PackedStringArray=PackedStringArray()) -> Dictionary:
    var id=str(source.id); var meta: Dictionary=game.song_metadata.get(id,{})
    var duration=float(meta.get("duration",game.length() if id==str(game.song.id) else 0.0))
    if id=="eclipse" and game.demo_stream: duration=game.demo_stream.get_length()
    # Row intensity bars follow the song's highest chart level (Lv 30 fills all five).
    var song_levels=levels_for(id,chart_files)
    var top=preload("res://scripts/chart_levels.gd").number(song_levels[-1]) if not song_levels.is_empty() else 0
    ratings[id]={"signature":top,"rating":clampi(ceili(top/6.0),0,5)}
    var accent=game.cover_palette_for_id(id).notes[0] if id=="eclipse" or game.has_custom_cover(id) else Color.from_hsv(float(posmod(id.hash(),360))/360.0,.65,.95)
    return {"index":index,"id":id,"title":display_title(str(source.title)),"artist":artist_line(source),"genre":str(source.get("genre","")),"duration":duration,"bpm":float(source.get("bpm",128)),"rating":ratings[id].rating,"accent":accent}
# "Artist · Album" when the song has details; otherwise the album or library name.
func artist_line(source: Dictionary) -> String:
    var artist=str(source.get("artist","")).strip_edges()
    var album=str(source.get("album","")).strip_edges()
    if artist.is_empty(): return game.album_name(source)
    return artist+("  ·  "+album if not album.is_empty() and album.to_lower()!=artist.to_lower() else "")
# SYNK's songs, and the imported SSRG songs added to SYNK's list (the SSRG song list's magnifier menu).
func in_synk_list(song: Dictionary) -> bool:
    return not song.has("ssrg") or bool(song.get("synk_list",false))
func all_entries() -> Array:
    # The charts folder is listed once here, not once for every song (it holds every song's charts).
    var chart_files: PackedStringArray=DirAccess.get_files_at("user://charts") if DirAccess.dir_exists_absolute("user://charts") else PackedStringArray()
    if chart_files.is_empty(): chart_files=PackedStringArray(["-"])  # listed, and empty
    var entries: Array=[entry_for(game.eclipse_song(),0,chart_files)]
    for i in game.library.songs.size():
        if in_synk_list(game.library.songs[i]): entries.append(entry_for(game.library.songs[i],i+1,chart_files))
    return entries
func set_filter(value: String) -> void:
    if value not in ["all","favorites","recent","new","daily"]: return
    track_filter=value
    # The daily challenge sets today's modifier as it opens.
    if value=="daily" and game.extras: game.extras.start_daily()
    refresh_tracks()
    animate_rows.call_deferred()
func refresh_tracks() -> void:
    if not browser: return
    var was_empty=filtered_entries.is_empty()
    var query=search.text.strip_edges().to_lower()
    filtered_entries=[]
    for entry in all_entries():
        if track_filter=="favorites" and entry.id not in favorites: continue
        if track_filter=="recent" and not recent.has(entry.id): continue
        if track_filter=="new" and (entry.id=="eclipse" or recent.has(entry.id)): continue
        if track_filter=="daily" and (game.extras==null or entry.id!=str(game.extras.daily().get("id",""))): continue
        if not query.is_empty() and not (entry.title+" "+entry.artist+" "+entry.genre).to_lower().contains(query): continue
        filtered_entries.append(entry)
    if track_filter=="recent": filtered_entries.sort_custom(func(a,b): return float(recent.get(a.id,0))>float(recent.get(b.id,0)))
    if track_filter=="new": filtered_entries.reverse()
    browser.set_rows(filtered_entries)
    if filtered_entries.is_empty():
        stop_preview(); browser.show_empty(); return
    var found=filtered_entries.any(func(e): return str(e.id)==selected_track_id())
    # A metadata refresh in this hidden browser must never replace a song loaded
    # by SSRG Playables (whose songs intentionally do not appear in this list).
    if not found and is_visible_in_tree(): select_track(int(filtered_entries[0].index))
    refresh_song_details()
    if was_empty: schedule_preview()
func refresh_song_details() -> void:
    if not browser or filtered_entries.is_empty(): return
    var loading=game.loading_song_index>0
    var source: Dictionary=game.library.songs[game.loading_song_index-1] if loading else game.song
    var entry=entry_for(source,game.loading_song_index if loading else 0)
    # Album Takeover: the chosen song's cover colours re-light every menu backdrop.
    if not (gateway and gateway.visible): preload("res://scripts/background_motion.gd").set_palette_from(backdrop_for(str(source.id)))
    if not loading: entry.bpm=game.chart_bpm()
    var available=not game.baseline_notes().is_empty() if not loading else has_variant(str(source.id),game.features.current_variant)
    browser.sections.disabled=loading
    if not game.section_available(game.play_mode): game.set_play_mode("full")
    browser.set_details(entry,loading,available)
    for row in track_list.get_children(): row.set_selected(str(row.entry.id)==selected_track_id())
    if not loading and preview_song_id!=str(source.id): schedule_preview()
func update_selected_track() -> void: refresh_song_details()
func update_track_card(id: String) -> void:
    # Metadata updates reuse existing rows and retain scrolling position.
    for row in track_list.get_children():
        if str(row.entry.id)==id:
            for entry in all_entries():
                if str(entry.id)==id: row.update_entry(entry); break
    if id==selected_track_id(): refresh_song_details()
func select_track(index: int) -> void:
    stop_preview()
    var ready=game.select_song(index)
    if ready or game.loading_song_index==index: refresh_song_details()
func toggle_favorite_id(id: String) -> void:
    if id in favorites: favorites.erase(id)
    else: favorites.append(id)
    game.prefs.set_value("lobby","favorites",favorites); game.prefs.save("user://preferences.cfg")
    refresh_tracks()
func toggle_favorite() -> void: toggle_favorite_id(selected_track_id())
func choose_difficulty(variant: String) -> void:
    if game.loading_song_index>0 or not has_variant(str(game.song.id),variant): return
    var index=game.features.VARIANTS.find(variant)
    if index>=0: game.features.choose_variant(index)
func remember_played(id: String) -> void:
    recent[id]=Time.get_unix_time_from_system()
    game.prefs.set_value("lobby","recent",recent); game.prefs.save("user://preferences.cfg")
func press_play() -> void:
    if game.loading_song_index>0 or filtered_entries.is_empty(): return
    var notes: Array=game.baseline_notes()
    if notes.is_empty(): return
    # The selected cover flies from the song list into the loading card.
    if browser and browser.cover and browser.cover.is_visible_in_tree() and game.stage_intro:
        game.stage_intro.arrive(browser.cover.get_global_rect())
    stop_preview(); game.start_game(notes,auto_enabled)
func set_preview_enabled(enabled: bool) -> void:
    preview_enabled=enabled; game.prefs.set_value("audio","song_preview",enabled); game.prefs.save("user://preferences.cfg")
    if enabled: schedule_preview()
    else: stop_preview()
func stop_preview() -> void:
    preview_delay=-1; preview_remaining=0
    if preview_player: preview_player.stop()
func schedule_preview() -> void:
    stop_preview(); preview_song_id=str(game.song.id)
    if preview_enabled and is_visible_in_tree() and not (gateway and gateway.visible) and not filtered_entries.is_empty(): preview_delay=.5
func begin_preview() -> void:
    if game.loading_song_index>0 or not preview_enabled or not is_visible_in_tree() or (gateway and gateway.visible) or filtered_entries.is_empty() or game.mode!="menu" or game.audio.stream==null: return
    var drag=track_scroll.get_node("DragScroll")
    if drag.pressing: preview_delay=.2; return
    preview_player.stream=game.audio.stream
    preview_start=minf(20,maxf(0,game.length()*.25)); preview_remaining=minf(10,game.length()-preview_start)
    preview_player.play(preview_start)

# Home screen, built from the SYNK UI elements (tools/lobby_ui renders them to assets/lobby/ui).
# Positions follow the 1920 x 900 design of the full mockup.
func design_rect(node: Control, parent: Control, x: float, y: float, w: float, h: float) -> void:
    place(node,parent,x/1920.0,y/900.0,(x+w)/1920.0,(y+h)/900.0)

func art(parent: Control, texture: Texture2D, x: float, y: float, w: float, h: float) -> TextureRect:
    var result=TextureRect.new(); design_rect(result,parent,x,y,w,h)
    result.texture=texture; result.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    result.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED; result.mouse_filter=Control.MOUSE_FILTER_IGNORE
    return result

func lobby_card(parent: Control,x: float,y: float,w: float,h: float,icon: String,eyebrow: String,title: String,description: String,accent: Color,colors: Array,sound: String) -> Button:
    var card=LobbyCard.new(); card.icon_kind=icon; card.eyebrow=eyebrow; card.title=title
    card.description=description; card.accent=accent; card.colors=colors; card.sound=sound
    design_rect(card,parent,x,y,w,h)
    return card

var home_record: Control
var resume_label: Button
var play_home_card: Button
var shop_button: Button   # the card shop, with your coins on it
func home_label(parent: Control,value: String,x: float,y: float,w: float,h: float,font_size: int,color: Color,bold: bool) -> Label:
    var result=Label.new(); design_rect(result,parent,x,y,w,h); result.text=value
    result.add_theme_font_size_override("font_size",font_size); result.add_theme_color_override("font_color",color)
    if bold: result.add_theme_font_override("font",preload("res://scripts/arcade_style.gd").sans(650))
    result.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; result.mouse_filter=Control.MOUSE_FILTER_IGNORE
    return result

# Home card details: recent covers, song and chart counts, and where you left off.
func refresh_home() -> void:
    if play_home_card==null: return
    shop_button.amount=shop_button.ENDLESS if game.cards.endless else game.cards.coins
    var songs: Array=game.library.songs.filter(in_synk_list)
    var order: Array=songs.duplicate()
    order.sort_custom(func(a,b): return float(recent.get(str(a.id),0))>float(recent.get(str(b.id),0)))
    var covers: Array=[]
    for song in order:
        if covers.size()>=3: break
        covers.append(backdrop_for(str(song.id)) if not (str(song.id)=="eclipse" or game.has_custom_cover(str(song.id))) else game.cover_texture_for_id(str(song.id)))
    play_home_card.covers=covers
    var total=all_entries().size()
    play_home_card.subtitle="%d song%s to play" % [total,"" if total==1 else "s"]
    var last: Dictionary=order[0] if not order.is_empty() and recent.has(str(order[0].id)) else {}
    var hero: Dictionary=last if not last.is_empty() else (order[0] if not order.is_empty() else {})
    if last.is_empty():
        resume_label.label="Start with"
    else:
        resume_label.label="Pick up where you left off"
    resume_label.song=display_title(str(hero.get("title","SYNK")))
    resume_label.detail=str(hero.get("artist",""))
    if home_record and not hero.is_empty():
        var cover=backdrop_for(str(hero.id))
        home_record.cover=cover
        var Motion=preload("res://scripts/background_motion.gd")
        Motion.set_palette_from(cover); home_record.label_color=Motion.palette_a

func build_gateway() -> void:
    gateway=Control.new(); place(gateway,self,0,0,1,1)
    # Album Takeover home: the last song's cover lights the room, its name is set big,
    # and the record turns beside it. Play is a disc; everything else is a text link.
    # Two columns fill the safe area top to bottom: title and Play on the left; the record
    # with Create charts and Games under its sleeve on the right, Settings over its edge.
    var stage=ColorRect.new(); stage.name="ArcadeStage"; stage.color=Color.WHITE; stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
    place(stage,gateway,0,0,1,1)
    preload("res://scripts/background_motion.gd").attach(stage,preload("res://scripts/song_browser_background.gdshader"))
    var safe_buttons=game.safe_parent("SafeLobbyButtons",gateway)
    var logo=preload("res://scripts/arcade_wordmark.gd").new(); logo.name="LobbyWordmark"
    design_rect(logo,safe_buttons,110,44,320,64)
    home_record=preload("res://scripts/arcade_record.gd").new(); home_record.name="HomeRecord"
    design_rect(home_record,safe_buttons,1020,120,800,600)
    resume_label=preload("res://scripts/arcade_resume_chip.gd").new(); resume_label.name="ResumeChip"
    design_rect(resume_label,safe_buttons,110,150,820,440)
    resume_label.pressed.connect(func(): UiSound.play(self,"confirm"); show_play_browser(true))
    var Note=preload("res://scripts/arcade_note_button.gd")
    var play=Note.new(); play.title="Play"; play.hot=true; play.title_size=110; play.subtitle="Songs ready"
    design_rect(play,safe_buttons,100,640,560,200); play.name="PlayCard"; play.tooltip_text="Choose a song and play"
    play.pressed.connect(func(): UiSound.play(self,"confirm"); show_play_browser(true))
    var create=Note.new(); create.title="Create charts"; create.title_size=72; create.subtitle="Write, record and edit notes"
    design_rect(create,safe_buttons,1020,738,390,112); create.name="CreateCard"; create.tooltip_text="Edit charts, import music, and record notes"
    create.pressed.connect(func(): UiSound.play(self,"confirm"); game.open_editor())
    var ssrg=Note.new(); ssrg.title="Games"; ssrg.title_size=72; ssrg.subtitle="Songs from your game files"
    design_rect(ssrg,safe_buttons,1430,738,390,112); ssrg.name="SsrgPlayablesButton"
    ssrg.tooltip_text="Import and play SSRG songs from your own game files"
    ssrg.pressed.connect(func(): UiSound.play(self,"confirm"); game.open_ssrg_playables())
    var settings=preload("res://scripts/settings_action.gd").new(); settings.text="Settings"; settings.caption_size=27
    design_rect(settings,safe_buttons,1590,24,230,104); settings.name="SettingsButton"
    settings.pressed.connect(func(): game.open_lobby_settings())
    shop_button=preload("res://scripts/coin_button.gd").new(); shop_button.name="ShopButton"; shop_button.caption="Shop"; shop_button.font_size=27
    design_rect(shop_button,safe_buttons,1290,24,286,104); shop_button.tooltip_text="Open card packs with the coins you earn"
    shop_button.pressed.connect(func(): UiSound.play(self,"confirm"); game.open_card_shop())
    play_home_card=play
    # Launch entrance (after the start-up intro): node, offset it arrives from, delay, bounce.
    launch_items=[[logo,Vector2(0,-30),.04,false],[resume_label,Vector2(-80,0),.12,false],[home_record,Vector2(140,0),.2,false],
        [play,Vector2(0,60),.3,true],[create,Vector2(0,50),.38,false],[ssrg,Vector2(0,50),.44,false],[shop_button,Vector2(0,-30),.46,false],[settings,Vector2(0,-30),.5,false]]
    gateway_entrance_items=[{"node":logo,"delay":.02},{"node":resume_label,"delay":.08},{"node":home_record,"delay":.14},{"node":play,"delay":.22},{"node":create,"delay":.28},{"node":ssrg,"delay":.32},{"node":shop_button,"delay":.34},{"node":settings,"delay":.36}]
    refresh_home()
    gateway.visible=false

# Plays every time the app launches, as the start-up intro clears: the wordmark drops in with
# a bounce, PLAY sweeps in from the left and CREATE CHARTS from the right, then the labels,
# settings and footer follow.
func play_launch_entrance() -> void:
    if not gateway or not gateway.visible: return
    # Same motion as every other entrance, so two animations never fight over one piece.
    for item in launch_items:
        if is_instance_valid(item[0]): UiMotion.enter(item[0],item[2])
    if home_record: home_record.pull_out(.3)
func show_gateway() -> void:
    if not gateway or gateway.visible: return
    if is_visible_in_tree(): UiMotion.back(self)
    stop_preview()
    browser_visibility=[]
    for node in get_children():
        if node is Control and node!=gateway:
            browser_visibility.append({"node":node,"visible":node.visible})
            node.visible=false
    gateway.visible=true
    refresh_home()
    if background_video: background_video.paused=true
    if home_video:
        if home_video.is_playing(): home_video.paused=false
        else: home_video.play()
    UiMotion.reveal(gateway)
    for item in gateway_entrance_items: UiMotion.enter(item.node,item.delay)
    if home_record: home_record.pull_out(.25)

func show_play_browser(slide: bool=true) -> void:
    if slide: UiMotion.transition(self,.36)
    if gateway: gateway.visible=false
    if background_video: background_video.paused=false
    if home_video: home_video.paused=true
    for item in browser_visibility:
        if is_instance_valid(item.node): item.node.visible=item.visible
    refresh()
    schedule_preview()
    animate_browser.call_deferred()
    play_entrance()
