extends Control
const ScreenStyle = preload("res://scripts/screen_style.gd")
const Action = preload("res://scripts/settings_action.gd")
const Levels = preload("res://scripts/chart_levels.gd")
const SsrgImport = preload("res://scripts/ssrg_import.gd")
const TEXT = Color("f4f1ea")
const MUTED = Color(.8,.82,.95,.6)
const ACCENT = Color("ffd36a")
const STAR = "★"
const STAR_OFF = "☆"
const KEY_COLORS = {4: Color("5fd0ff"), 7: Color("ffd36a"), 13: Color("ff8a5b")}

# SSRG Playables (lobby button). The player picks the files of an SSRG song from their own copy
# of the game: the song audio (.bytes, really Ogg) and its 4, 7 and 13 key charts (.bytes).
# Importing adds the song to the library with one chart per key count (saved as Lv 4, Lv 7 and
# Lv 13). Nothing from SSRG ships with SYNK.
#   Song select: the selected song's art fills the background. Under the header, search, the
#   SONGS / FAVOURITES tabs, sort and shuffle. Across the middle, a sideways shelf of large album
#   cards (cover, version tag, title, favourite heart, best-rank stars) with step arrows. EASY,
#   NORMAL and HARD sit in the header. GROUPS browses by group (artist), then album, then songs.
#   The bottom bar holds the song's facts and best result, play settings, the ··· menu, AUTO, START.
#   ADD SONGS offers the import wizard or a scan; the scan reads the ssrg folder on the phone's storage:
#   ssrg/<GAME>/seq (charts), ssrg/<GAME>/music and ssrg/<GAME>/background, one game per folder. Songs play on the player's regular SYNK highway.

var game: Control
var safe_content: Control
var song_page:Control
var games_page:Control
var selected_game=""
var title_label:Label
var picker: FileDialog
var image_picker: FileDialog
# Which picture the image picker is choosing: "background" or "cover".
var image_target = "background"
var staged_audio = ""
var staged_charts: Dictionary = {}
var staged_label: Label
var import_status: Label
var import_button: Button
var import_panel: Control
var import_wizard:Control
var status_label: Label
var speed_label: Label
var note_size_button: Button
# Speed goes from 1.0 to 10.0 in steps of 0.1; holding − or + keeps stepping.
const SPEED_STEP = 0.1
var speed_held_step = 0.0
var speed_held_time = 0.0
var search: LineEdit
# Category tabs: one per game folder (SSYG, SSFNC, ...) plus ALL; "" shows every game.
var game_tabs: HBoxContainer
var game_filter = ""
# List order (cycled by SORT) and favourites (a star on a song; the star tab shows only those).
const SORTS = ["GAME", "TITLE", "ARTIST", "NEWEST", "BEST"]
var sort_mode = "GAME"
var sort_button: Button
var favorites: Array = []
# A short clip of the selected song (PREVIEW in the song panel turns it off).
var preview_player: AudioStreamPlayer
var preview_delay = -1.0
var preview_id = ""
# The preview's audio is read on a worker thread so tapping a song never stalls the screen.
var preview_loader = -1
var preview_loaded: AudioStream
# LOG OUT for the game-wide sign-in (app_login.gd); shown only when that sign-in is on.
var logout_button: Button
# With hundreds of songs the list must stay cheap: chart details are read once per song and
# kept, and picking a song only restyles two rows instead of rebuilding the list.
var chart_cache: Dictionary = {}
var rows: Dictionary = {}   # song id -> {"row": Button, "trash": Button}
# Rows still to add; the list is built a few dozen rows per frame.
var row_queue: Array = []
const ROWS_PER_FRAME = 12
var song_list: HBoxContainer
# The selected song's panel (right side) and its fixed play settings, in screen fractions.
const BAR = Rect2(.02,.8,.96,.175)   # bottom bar: song facts, play settings, START
var speed_caption: Label
var speed_pill: Panel
var size_caption: Label

# The bar's right-hand row (SPEED, NOTE SIZE, ···, AUTO, START), laid out from the right edge with
# every size taken from the bar's height, so it keeps its shape on any display ratio. Returns
# song-page fractions per piece, plus "text_end": where the song's text must stop.
func bar_layout() -> Dictionary:
	var page = song_page.size if song_page.size.x > 0 else size
	var bar = Rect2(BAR.position*page,BAR.size*page)
	var h = bar.size.y; var pill = h*.54; var gap = h*.12
	var pill_top = bar.position.y+h*.32
	var x = bar.end.x-h*.14
	var out = {}
	var pieces = [["start",pill*2.7],["auto",pill*1.5],["more",pill],["size",pill*1.75],["speed",pill*3.1]]
	# On squarer displays the bar is tall for its width: narrow the row to at most 60% of the bar so
	# the song's title keeps room (heights stay, so the controls stay easy to hit).
	var natural = 0.0
	for piece in pieces: natural += float(piece[1])+gap
	var squeeze = minf(1.0,bar.size.x*.6/maxf(1.0,natural+h*.14))
	gap *= squeeze
	for piece in pieces:
		var w: float = float(piece[1])*squeeze
		var rect = Rect2(x-w,pill_top,w,pill) if piece[0] != "start" else Rect2(x-w,bar.position.y+h*.12,w,h*.76)
		out[piece[0]] = Rect2(rect.position/page,rect.size/page)
		if piece[0] in ["speed","size"]:
			out[piece[0]+"_caption"] = Rect2(Vector2(rect.position.x,bar.position.y+h*.06)/page,Vector2(w,h*.24)/page)
		x -= w+gap
	out.text_end = (x+gap-h*.1-bar.position.x)/bar.size.x
	return out

func fit(control: Control, rect: Rect2) -> void:
	control.anchor_left = rect.position.x; control.anchor_top = rect.position.y; control.anchor_right = rect.end.x; control.anchor_bottom = rect.end.y
	control.offset_left = 0; control.offset_top = 0; control.offset_right = 0; control.offset_bottom = 0

func apply_bar_layout() -> void:
	var lay = bar_layout()
	fit(speed_caption,lay.speed_caption); fit(speed_pill,lay.speed)
	fit(size_caption,lay.size_caption); fit(note_size_button,lay.size)
const CARD_GAP = 26.0
# SKD's song select (SelectMusicScene, 1136x640 canvas): 214x312 cards every 246 px; the chosen
# card grows to 1.12x in 0.083 s and is centred by a 0.1 s linear tween; a sort change slides the
# list in from 1500 px over 0.42 s. Swipes glide, then brake (song_list_scroll.gd skd_braking).
const CARD_RATIO = 214.0/312.0
const CARD_GAP_RATIO = 32.0/312.0
const CARD_SELECTED_SCALE = 1.12
const DIFFICULTY_NAMES = {4: "EASY", 7: "NORMAL", 13: "HARD"}
const GROUPS = "\u0001groups"   # game_filter for the group -> album -> songs view
var group_level = ""   # chosen group in the GROUPS view; empty shows every group
var album_level = ""   # chosen album within group_level; empty shows that group's albums
var album_chosen = false
var crumb_button: Button
var hero: Panel
var play_settings: Control
var add_button: Button
# A small menu opened from a button (Add songs, the song's ⋯), closed by tapping outside it.
var menu_layer: Control
func hero_rect(left: float, top: float, right: float, bottom: float) -> Rect2:
	return Rect2(BAR.position+BAR.size*Vector2(left,top),BAR.size*Vector2(right-left,bottom-top))
var carousel: ScrollContainer
var backdrop_layers:Array[TextureRect]=[]
var backdrop: TextureRect
var empty_label: Label
# Shown when no SSRG songs are imported yet: an illustration and the two ways to add songs.
var empty_state: Control
var list_arrows: Array = []
# Horizontal drag on the carousel: a press that moves is a scroll, not a card tap.
var carousel_press = false
var carousel_dragged = false
var carousel_tween: Tween
var carousel_drag:Node
var detail: Control
var selected_id = ""
var selected_variant = ""
var delete_armed = 0.0
var delete_button: Button
# Song whose row delete button was tapped once (a second tap within a few seconds deletes it).
var row_armed_id = ""
var pending: Dictionary = {}
# The run started from this screen: its best score is kept when the results appear.
var running: Dictionary = {}

func place(node: Control, parent: Control, left: float, top: float, right: float, bottom: float) -> void:
	if parent==self and safe_content!=null: parent=song_page if song_page!=null else safe_content
	parent.add_child(node)
	node.anchor_left = left; node.anchor_top = top; node.anchor_right = right; node.anchor_bottom = bottom
	node.offset_left = 0; node.offset_top = 0; node.offset_right = 0; node.offset_bottom = 0

func text(parent: Control, value: String, left: float, top: float, right: float, bottom: float, font_size: int, color: Color = TEXT) -> Label:
	var result = Label.new(); place(result,parent,left,top,right,bottom)
	result.text = value; result.add_theme_font_size_override("font_size",font_size)
	result.add_theme_color_override("font_color",color)
	result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

func action(parent: Control, caption: String, left: float, top: float, right: float, bottom: float, callback: Callable, variant: String = "tool") -> Button:
	var result=Action.new(); result.text=caption; result.primary=variant=="primary"
	result.caption_size=16 if variant=="small" else (18 if variant=="tool" else 22)
	place(result,parent,left,top,right,bottom); result.pressed.connect(callback)
	return result

func box(fill: Color, edge: Color, radius: int = 22) -> StyleBoxFlat:
	var style = StyleBoxFlat.new(); style.bg_color = fill; style.set_corner_radius_all(radius)
	style.border_color = edge; style.set_border_width_all(1)
	return style

# SYNK UI sprites (assets/ssrg_ui): card frame and glow, pills, hearts, stars, arrows, panels.
var ui_cache: Dictionary = {}
func ui(name: String) -> Texture2D:
	if not ui_cache.has(name): ui_cache[name] = load("res://assets/ssrg_ui/"+name+".png")
	return ui_cache[name]

# A sprite panel: margin > 0 keeps that many corner pixels unstretched (9-slice); 0 stretches it all.
func sprite_box(name: String, margin: int = 0, tint: Color = Color.WHITE) -> StyleBoxTexture:
	var style = StyleBoxTexture.new(); style.texture = ui(name); style.modulate_color = tint
	style.texture_margin_left = margin; style.texture_margin_right = margin; style.texture_margin_top = margin; style.texture_margin_bottom = margin
	return style

func sprite_button(parent: Control, caption: String, left: float, top: float, right: float, bottom: float, name: String, margin: int, ink: Color, font_size: int, callback: Callable) -> Button:
	var button = Button.new(); place(button,parent,left,top,right,bottom); button.text = caption; button.focus_mode = Control.FOCUS_NONE
	set_sprite(button,name,margin)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]: button.add_theme_color_override(state,ink)
	button.add_theme_font_size_override("font_size",font_size)
	button.pressed.connect(callback)
	preload("res://scripts/ui_motion.gd").bind_button(button)
	return button

func set_sprite(button: Button, name: String, margin: int = 0) -> void:
	for state in ["normal","focus","disabled"]: button.add_theme_stylebox_override(state,sprite_box(name,margin))
	button.add_theme_stylebox_override("hover",sprite_box(name,margin,Color(1.08,1.08,1.08)))
	button.add_theme_stylebox_override("pressed",sprite_box(name,margin,Color(.85,.85,.85)))

# A − or + inside a pill: just the glyph, brightening to gold under the finger.
func pill_glyph(parent: Control, glyph: String, left: float, top: float, right: float, bottom: float) -> Button:
	var button = Button.new(); place(button,parent,left,top,right,bottom); button.text = glyph; button.focus_mode = Control.FOCUS_NONE
	for state in ["normal","hover","pressed","focus","disabled"]: button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size",24); button.add_theme_color_override("font_color",TEXT)
	button.add_theme_color_override("font_hover_color",ACCENT); button.add_theme_color_override("font_pressed_color",ACCENT)
	return button

# Group emblems are drawn in plain white, whatever their own colours.
var white_mark_material: ShaderMaterial
func white_mark() -> ShaderMaterial:
	if white_mark_material == null:
		var shader = Shader.new(); shader.code = "shader_type canvas_item;\nvoid fragment(){ COLOR = vec4(1.0, 1.0, 1.0, texture(TEXTURE, UV).a * COLOR.a); }"
		white_mark_material = ShaderMaterial.new(); white_mark_material.shader = shader
	return white_mark_material

func panel(parent: Control, left: float, top: float, right: float, bottom: float, edge: Color = Color(ACCENT,.3)) -> Panel:
	var result = Panel.new(); place(result,parent,left,top,right,bottom)
	result.add_theme_stylebox_override("panel",box(Color(0.041,0.041,0.041,.86),edge))
	return result

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# The selected song's art, dimmed, behind everything (refresh_detail swaps it).
	var base = TextureRect.new(); place(base,self,0,0,1,1); base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Stage-light backdrop; the selected song's art glows faintly over it.
	base.texture = ui("shelf_background"); base.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; base.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop = TextureRect.new(); place(backdrop,self,0,0,1,1); backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.modulate = Color(1,1,1,.3)
	# Album Takeover: the game's art becomes soft coloured light rather than a photo.
	var blur = ShaderMaterial.new(); blur.shader = preload("res://scripts/blurred_art.gdshader"); blur.set_shader_parameter("radius",0.0)
	backdrop.material = blur
	backdrop_layers.append(backdrop)
	var shade = TextureRect.new(); place(shade,self,0,0,1,1); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gradient = Gradient.new(); gradient.colors = PackedColorArray([Color(0.03,0.03,0.06,.5),Color(0.03,0.03,0.06,.05),Color(0.03,0.03,0.06,.55)])
	gradient.offsets = PackedFloat32Array([0,.45,1])
	var fill = GradientTexture2D.new(); fill.gradient = gradient; fill.fill_from = Vector2(0,0); fill.fill_to = Vector2(0,1)
	shade.texture = fill; shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; shade.stretch_mode = TextureRect.STRETCH_SCALE
	safe_content=game.safe_parent("SafeSsrgControls",self)
	song_page=Control.new();safe_content.add_child(song_page);song_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Header: back and the game's name on the left; adding songs and settings on the right.
	# Everything else lives where it is used: finding songs on the left, playing on the right.
	action(self,"‹  GAMES",.02,.03,.12,.12,show_games,"nav")
	title_label=text(self,"SSRG PLAYABLES",.135,.022,.375,.09,32)
	title_label.add_theme_font_override("font",preload("res://scripts/arcade_style.gd").SERIF)
	title_label.autowrap_mode = TextServer.AUTOWRAP_OFF; title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label = text(self,"Play SSRG songs from your own game files.",.135,.085,.375,.125,14,MUTED)
	logout_button = action(self,"LOG OUT",.685,.035,.775,.115,log_out,"small")
	add_button = action(self,"+  ADD SONGS",.785,.035,.925,.115,func(): open_menu(add_button,[["Choose files",open_import],["Scan phone folder",scan_phone]]),"small")
	game.settings_gear(self,.935,.035,.98,.115)

	# Toolbar: search, SONGS / FAVOURITES, sort and shuffle.
	search = LineEdit.new(); place(search,self,.02,.15,.3,.215)
	search.placeholder_text = "Search title, artist or album"; search.clear_button_enabled = true
	search.add_theme_font_size_override("font_size",17)
	for state in ["normal","focus"]:
		var field = box(Color(0,0,0,.3 if state=="normal" else .45),Color(1,1,1,.1) if state=="normal" else Color(ACCENT,.5),24)
		field.content_margin_left = 20; field.content_margin_right = 12
		search.add_theme_stylebox_override(state,field)
	search.text_changed.connect(func(_t): refresh_songs())
	var tab_scroll = ScrollContainer.new(); place(tab_scroll,self,.315,.15,.66,.215)
	tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var tab_drag=preload("res://scripts/drag_scroll.gd").attach(tab_scroll);tab_drag.horizontal=true
	game_tabs = HBoxContainer.new(); tab_scroll.add_child(game_tabs); game_tabs.add_theme_constant_override("separation",6); game_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sort_button = sprite_button(self,"",.72,.15,.86,.215,"toolbar_pill",0,TEXT,15,cycle_sort)
	sprite_button(self,"SHUFFLE",.87,.15,.98,.215,"toolbar_pill",0,TEXT,15,shuffle)
	# Inside GROUPS: steps back to the album list, then to every group.
	crumb_button = sprite_button(self,"",.54,.15,.71,.215,"toolbar_pill",0,TEXT,15,group_back); crumb_button.visible = false
	# The shelf: one large album card per song, scrolling sideways; the selected card stands forward.
	carousel = ScrollContainer.new(); place(carousel,self,.06,.24,.94,.78)
	carousel.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	carousel.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	carousel_drag=preload("res://scripts/song_list_scroll.gd").new();carousel_drag.name="DragScroll";carousel_drag.scroll=carousel;carousel_drag.horizontal=true;carousel_drag.skd_braking=true;carousel.add_child(carousel_drag)
	carousel_drag.on_press=func():
		carousel_press=true;carousel_dragged=false
		if carousel_tween:carousel_tween.kill()
	carousel_drag.on_drag=func():carousel_dragged=true
	carousel_drag.on_release=func():carousel_press=false
	song_list = HBoxContainer.new(); carousel.add_child(song_list)
	song_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	song_list.alignment = BoxContainer.ALIGNMENT_CENTER
	song_list.add_theme_constant_override("separation",int(CARD_GAP))
	# Step arrows at both ends of the shelf.
	list_arrows = []
	for side in [-1,1]:
		var arrow = Button.new(); arrow.focus_mode = Control.FOCUS_NONE; arrow.flat = true
		place(arrow,self,.015 if side < 0 else .945,.42,.055 if side < 0 else .985,.6)
		for state in ["normal","hover","pressed","focus"]: arrow.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		arrow.draw.connect(func():
			var h = minf(arrow.size.y,arrow.size.x*160.0/96.0)*.8; var w = h*96.0/160.0
			arrow.draw_texture_rect(ui("shelf_arrow_left" if side < 0 else "shelf_arrow_right"),Rect2((arrow.size-Vector2(w,h))*.5,Vector2(w,h)),false,Color(1,1,1,1.0 if arrow.is_hovered() else .75)))
		arrow.mouse_entered.connect(arrow.queue_redraw); arrow.mouse_exited.connect(arrow.queue_redraw)
		arrow.pressed.connect(func(): step_song(side))
		list_arrows.append(arrow)
	empty_label = text(self,"",.1,.4,.85,.6,17,MUTED); empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Bottom bar: song facts and best result, play settings, the ··· menu, AUTO and START.
	hero = Panel.new(); place(hero,self,BAR.position.x,BAR.position.y,BAR.end.x,BAR.end.y)
	hero.add_theme_stylebox_override("panel",sprite_box("panel_bottom_bar",48))
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_settings = Control.new(); place(play_settings,self,0,0,1,1); play_settings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Play settings in the bar: SPEED as one pill ( −  3.0  + ) and NOTE SIZE as a pill, small captions above.
	var r = hero_rect(.47,.08,.63,.3)
	speed_caption = text(play_settings,"SPEED",r.position.x,r.position.y,r.end.x,r.end.y,11,MUTED); speed_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r = hero_rect(.47,.32,.63,.86)
	speed_pill = Panel.new(); place(speed_pill,play_settings,r.position.x,r.position.y,r.end.x,r.end.y); speed_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_pill.add_theme_stylebox_override("panel",sprite_box("toolbar_pill"))
	hold_speed(pill_glyph(speed_pill,"−",0,0,.3,1),-SPEED_STEP)
	speed_label = text(speed_pill,"",.3,0,.7,1,21); speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hold_speed(pill_glyph(speed_pill,"+",.7,0,1,1),SPEED_STEP)
	# SKD's own three note sizes (100%, 90%, 80%); SYNK's note-size setting doesn't apply here.
	r = hero_rect(.645,.08,.73,.3)
	size_caption = text(play_settings,"NOTE SIZE",r.position.x,r.position.y,r.end.x,r.end.y,11,MUTED); size_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r = hero_rect(.645,.32,.73,.86)
	note_size_button = sprite_button(play_settings,"",r.position.x,r.position.y,r.end.x,r.end.y,"toolbar_pill",0,TEXT,17,cycle_note_size)
	# Rotations and window changes re-lay the bar's right-hand row for the new shape.
	song_page.resized.connect(func():
		apply_bar_layout()
		if song_page.visible and not selected_id.is_empty(): refresh_detail())
	empty_state = Control.new(); place(empty_state,self,.1,.16,.9,.92); empty_state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art = Control.new(); place(art,empty_state,.3,0,.7,.42); art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(func(): draw_empty_art(art))
	var heading = text(empty_state,"No SSRG songs yet",0,.44,1,.56,30,TEXT); heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font",preload("res://scripts/arcade_style.gd").SERIF)
	var hint = text(empty_state,"Add .ssrg files or a folder of charts." + "\n" + "Songs with only some levels import too.",0,.56,1,.72,18,MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action(empty_state,"+  ADD SONGS",.2,.78,.49,.92,open_import,"primary")
	action(empty_state,"SCAN FOR SONGS",.51,.78,.8,.92,scan_phone,"large")
	empty_state.visible = false

	# Difficulties, song details and START are rebuilt for each selected song.
	detail = Control.new(); place(detail,self,0,0,1,1); detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	song_page.move_child(play_settings,song_page.get_child_count()-1)

	build_import_panel()
	picker = FileDialog.new(); add_child(picker)
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILES; picker.access = FileDialog.ACCESS_FILESYSTEM; picker.use_native_dialog = true
	picker.filters = PackedStringArray(["*.bytes,*.ogg;SSRG files;*/*"])
	picker.files_selected.connect(add_files)
	picker.file_selected.connect(func(path): add_files(PackedStringArray([path])))
	image_picker = FileDialog.new(); add_child(image_picker)
	image_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE; image_picker.access = FileDialog.ACCESS_FILESYSTEM; image_picker.use_native_dialog = true
	image_picker.filters = PackedStringArray(["*.png,*.jpg,*.jpeg;Images;image/png,image/jpeg"])
	image_picker.file_selected.connect(func(path): set_cover(path) if image_target=="cover" else set_background(path))
	move_child(safe_content,get_child_count()-1)
	preview_player = AudioStreamPlayer.new(); add_child(preview_player); preview_player.volume_db = -10
	var stored = game.prefs.get_value("ssrg","favorites",[])
	favorites = stored if stored is Array else []
	sort_mode = str(game.prefs.get_value("ssrg","sort","GAME"))
	if sort_mode not in SORTS: sort_mode = "GAME"
	refresh_staged(); refresh_speed(); refresh_sort_button()
	games_page=preload("res://scripts/ssrg_games.gd").new();games_page.host=self;safe_content.add_child(games_page);games_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func build_import_panel() -> void:
	import_wizard=preload("res://scripts/ssrg_import_wizard.gd").new();import_wizard.host=self
	place(import_wizard,self,0,0,1,1);import_panel=import_wizard

# The game a run started from: leaving its result or pause screen returns to that game's song list.
var return_game = ""

func open() -> void:
	pending = {}; delete_armed = 0
	visible = true
	logout_button.visible = game.app_login != null and game.app_login.required()
	if return_game.is_empty(): show_games()
	else:
		var back_to = return_game; return_game = ""
		games_page.hide(); open_game(back_to)
	for child in safe_content.get_children():
		if child is Control and child.visible and child!=detail and child!=import_panel:
			soft_reveal(child,minf(child.get_index()*.012,.10))

func show_games() -> void:
	close_menu();stop_preview();carousel_drag.stop()
	if import_wizard.job.busy():return
	import_wizard.hide();song_page.hide();games_page.show();games_page.refresh()
	selected_game="";backdrop.texture=null

func open_game(id:String) -> void:
	selected_game=preload("res://scripts/ssrg_game_catalog.gd").normalize(id)
	game_filter=selected_game;group_level="";album_level="";album_chosen=false;search.clear()
	# The game's last played song is chosen (and centred) again, on its last played difficulty.
	selected_id=str(game.prefs.get_value("ssrg_last_song",selected_game,""))
	selected_variant=str(game.prefs.get_value("charts",selected_id,"")) if not selected_id.is_empty() else ""
	games_page.hide();song_page.show()
	title_label.text=preload("res://scripts/ssrg_game_catalog.gd").display_name(selected_game)
	refresh_songs()

func back() -> void:
	if import_wizard.visible:
		if not import_wizard.job.busy():import_wizard.hide()
	elif song_page.visible:show_games()
	else:close()

func close() -> void:
	close_menu();stop_preview()
	visible = false
	game.close_ssrg_playables()

func log_out() -> void:
	stop_preview()
	close()
	if game.app_login: game.app_login.sign_out()

# --- Sort, favourites, shuffle, preview ----------------------------------------------
func refresh_sort_button() -> void:
	sort_button.text = "SORT: " + sort_mode

func cycle_sort() -> void:
	sort_mode = SORTS[(SORTS.find(sort_mode)+1) % SORTS.size()]
	game.prefs.set_value("ssrg","sort",sort_mode); game.prefs.save("user://preferences.cfg")
	refresh_sort_button(); refresh_songs()
	# SKD slides the re-sorted list in from the right (1500 of its 1136 px canvas) over 0.42 s.
	var from = carousel.size.x*1500.0/1136.0
	carousel.offset_left = from; carousel.offset_right = from
	var slide = carousel.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	slide.tween_property(carousel,"offset_left",0.0,25.0/60.0); slide.tween_property(carousel,"offset_right",0.0,25.0/60.0)

func best_score(id: String) -> int:
	var top = -1
	for count in [4,7,13]: top = maxi(top, int(best(id,Levels.key(count)).get("score",-1)))
	return top

func sort_key(song: Dictionary) -> Array:
	match sort_mode:
		"TITLE": return [str(song.title).to_lower()]
		"ARTIST": return [str(song.get("artist","")).to_lower(), str(song.title).to_lower()]
		"NEWEST": return [-float(song.get("added",0)), str(song.title).to_lower()]
		"BEST": return [-best_score(str(song.id)), str(song.title).to_lower()]
	return [category(song), str(song.title).to_lower()]

func is_favorite(id: String) -> bool: return id in favorites

func toggle_favorite(id: String) -> void:
	if id in favorites: favorites.erase(id)
	else: favorites.append(id)
	game.prefs.set_value("ssrg","favorites",favorites); game.prefs.save("user://preferences.cfg")
	if rows.has(id) and is_instance_valid(rows[id].star): rows[id].star.queue_redraw()
	if game_filter == STAR: refresh_songs()
	else: refresh_game_tabs(ssrg_songs()); refresh_detail(); refresh_stats()

func style_star(button: Button, on: bool) -> void:
	button.text = STAR if on else STAR_OFF
	button.add_theme_color_override("font_color",ACCENT if on else MUTED)
	button.add_theme_color_override("font_hover_color",ACCENT)

func shuffle() -> void:
	if browsing_groups(): return
	var pool = shown_songs()
	if pool.size() < 2: return
	var pick = pool[randi() % pool.size()]
	while str(pick.id) == selected_id: pick = pool[randi() % pool.size()]
	select_song(str(pick.id))
	status_label.text = "Shuffled: %s" % str(pick.title)

func preview_enabled() -> bool: return bool(game.prefs.get_value("ssrg","preview",true))

func toggle_preview() -> void:
	game.prefs.set_value("ssrg","preview",not preview_enabled()); game.prefs.save("user://preferences.cfg")
	if preview_enabled(): schedule_preview()
	else: stop_preview()
	refresh_detail()

func stop_preview() -> void:
	preview_delay = -1.0
	if preview_player: preview_player.stop()

func schedule_preview() -> void:
	stop_preview()
	if preview_enabled() and visible and song_page.visible and not selected_id.is_empty(): preview_delay = .45

func start_preview() -> void:
	var song: Dictionary = game.song_entry_for_id(selected_id)
	if song.is_empty() or not visible: return
	if preview_id == selected_id and preview_player.stream != null: play_preview(); return
	if preview_loader >= 0: return
	var path = "user://songs/"+str(song.file); var id = selected_id
	preview_loaded = null
	preview_loader = WorkerThreadPool.add_task(func(): preview_loaded = SynkLibrary.decode(path))
	set_meta("preview_for", id)

func finish_preview_load() -> void:
	if preview_loader < 0 or not WorkerThreadPool.is_task_completed(preview_loader): return
	WorkerThreadPool.wait_for_task_completion(preview_loader); preview_loader = -1
	var id = str(get_meta("preview_for",""))
	if preview_loaded == null: return
	preview_player.stream = preview_loaded; preview_id = id
	# Still the selected song: play it; otherwise start loading the newly selected one.
	if id == selected_id and preview_enabled() and visible: play_preview()
	elif preview_enabled() and visible: start_preview()

func play_preview() -> void:
	var length = preview_player.stream.get_length()
	preview_player.play(minf(length*.3, maxf(0.0,length-12.0)))

func refresh_stats() -> void:
	var songs = shown_songs() if not selected_game.is_empty() else ssrg_songs()
	var games = {}
	for song in songs: games[category(song)] = true
	var liked = favorites.filter(func(id): return songs.any(func(x): return str(x.id)==id)).size()
	status_label.text = ("%d song%s  ·  %d favourite%s" % [songs.size(),"" if songs.size()==1 else "s",liked,"" if liked==1 else "s"]) if not selected_game.is_empty() else ("%d songs  ·  %d games  ·  %d favourites" % [songs.size(),games.size(),liked])

# --- SSRG songs ------------------------------------------------------------------------
func ssrg_songs() -> Array:
	return game.library.songs.filter(func(s): return s.has("ssrg"))

func charts_for(id: String) -> Array:
	# [{keys, variant, notes, density, length}] for each saved key count, fewest keys first.
	if chart_cache.has(id): return chart_cache[id]
	# Songs imported by this version carry a summary, so the chart files need not be read.
	var entry: Dictionary = game.song_entry_for_id(id)
	if entry.get("ssrg_charts") is Array and not entry.ssrg_charts.is_empty():
		chart_cache[id] = entry.ssrg_charts; return chart_cache[id]
	var result: Array = []
	for count in [4,7,13]:
		var variant = Levels.key(count)
		var path = Levels.chart_path(id,variant)
		if not FileAccess.file_exists(path): continue
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		var notes = SynkChart.notes_from_file(data)
		if not notes is Array or notes.is_empty(): continue
		var span = maxf(1.0,float(notes[-1].time)-float(notes[0].time))
		result.append({"keys":count,"variant":variant,"notes":notes.size(),"density":notes.size()/span,"bpm":float(data.get("bpm",0))})
	chart_cache[id] = result
	return result

func best(id: String, variant: String) -> Dictionary:
	var value = game.prefs.get_value("ssrg_best_v2",id+"|"+variant,{})
	return value if value is Dictionary else {}

func song_length(song: Dictionary) -> float:
	var meta: Dictionary = game.song_metadata.get(str(song.id),{})
	return float(meta.get("duration",song.get("length",0.0)))

func refresh_songs() -> void:
	if carousel_drag:carousel_drag.stop()
	if carousel_tween:carousel_tween.kill()
	for child in song_list.get_children():
		song_list.remove_child(child); child.queue_free()
	rows.clear(); row_queue.clear(); group_art_cache.clear()
	song_list.add_theme_constant_override("separation",roundi(card_height()*CARD_GAP_RATIO))
	song_list.add_child(shelf_spacer())
	var query = search.text.strip_edges().to_lower()
	var all_songs = ssrg_songs()
	refresh_game_tabs(all_songs)
	# Grouped by game folder, A to Z, then by title; a heading starts each game.
	var songs = all_songs.filter(func(x): return in_filter(x))
	songs.sort_custom(func(a, b): return sort_key(a) < sort_key(b))
	if not songs.any(func(s): return str(s.id)==selected_id): selected_id = str(songs[0].id) if not songs.is_empty() else ""
	var shown = 0
	var matching: Array = []
	for song in songs:
		var haystack = " ".join([str(song.title),str(song.get("artist","")),str(song.get("album",""))]).to_lower()
		if not query.is_empty() and not haystack.contains(query): continue
		matching.append(song)
	if browsing_groups():
		for entry in group_entries(matching):
			shown += 1
			row_queue.append(group_card(entry))
	else:
		for song in matching:
			shown += 1
			row_queue.append(song)
	row_queue.append(shelf_spacer())
	empty_state.visible = songs.is_empty() and game_filter not in [STAR,GROUPS]
	# With no songs at all, only the empty state shows; the song panel needs a song.
	for node in [hero,play_settings,carousel,search,sort_button]+list_arrows: node.visible = not empty_state.visible
	hero.visible = hero.visible and (shown > 0 or game_filter == GROUPS); play_settings.visible = hero.visible and not browsing_groups()
	empty_label.text = "" if shown > 0 or empty_state.visible else ("No favourites yet. Tap the star on a song." if game_filter == STAR else "No songs match your search.")
	carousel.scroll_horizontal = 0
	crumb_button.visible = game_filter == GROUPS and not group_level.is_empty() and not empty_state.visible
	crumb_button.text = "‹  " + group_level + ("  ·  " + album_level if album_chosen else "")
	refresh_detail(); refresh_stats()

func in_filter(song: Dictionary) -> bool:
	if not selected_game.is_empty() and category(song)!=selected_game:return false
	if game_filter.is_empty(): return true
	if game_filter == STAR: return is_favorite(str(song.id))
	if game_filter == GROUPS:
		if not group_level.is_empty() and group_of(song) != group_level: return false
		return not album_chosen or album_of(song) == album_level
	return category(song) == game_filter

# The songs the list currently shows (tab and search applied).
func shown_songs() -> Array:
	var query = search.text.strip_edges().to_lower()
	return ssrg_songs().filter(func(x):
		var haystack = " ".join([str(x.title),str(x.get("artist","")),str(x.get("album",""))]).to_lower()
		return in_filter(x) and (query.is_empty() or haystack.contains(query)))

# The game folder a song was scanned from; songs added with + FILES go under IMPORTED.
func category(song: Dictionary) -> String:
	return preload("res://scripts/ssrg_game_catalog.gd").category(song)

func refresh_game_tabs(songs: Array) -> void:
	for child in game_tabs.get_children():game_tabs.remove_child(child);child.queue_free()
	if not selected_game.is_empty():
		for pair in [["SONGS",selected_game],["FAVOURITES",STAR],["GROUPS",GROUPS]]:
			var active=game_filter==pair[1]
			var tab=Button.new();tab.text=pair[0];tab.focus_mode=Control.FOCUS_NONE;tab.custom_minimum_size=Vector2(140,38)
			set_sprite(tab,"toolbar_pill_active" if active else "toolbar_pill")
			for state in ["font_color","font_hover_color","font_pressed_color"]:tab.add_theme_color_override(state,Color(0.12,0.1,0.14) if active else TEXT)
			tab.add_theme_font_size_override("font_size",15)
			tab.pressed.connect(func():game_filter=pair[1];group_level="";album_level="";album_chosen=false;refresh_songs());game_tabs.add_child(tab)
		return
	var names: Array = []
	for song in songs:
		if category(song) not in names: names.append(category(song))
	names.sort()
	var has_favorites = songs.any(func(x): return is_favorite(str(x.id)))
	if game_filter not in names and not (game_filter == STAR and has_favorites): game_filter = ""
	if names.size() < 2 and not has_favorites and game_filter.is_empty(): return
	for name in [""] + ([STAR] if has_favorites else []) + names:
		var tab = Action.new(); tab.text = "ALL" if name.is_empty() else name; tab.caption_size = 15
		tab.primary = name == game_filter; tab.custom_minimum_size = Vector2(maxf(84, tab.text.length()*11+36), 38)
		tab.pressed.connect(func(): game_filter = name; refresh_songs())
		game_tabs.add_child(tab)

# Every shelf card: the art window (the top square, rounded like the frame sprite), the frame sprite
# over it (cream title plate, dark strip) and the chosen-card glow (hidden until chosen).
func card_shell(card: Control, width: float, height: float) -> TextureRect:
	var window = Panel.new(); card.add_child(window); window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.position = Vector2.ZERO; window.size = Vector2(width,width); window.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	var mask = StyleBoxFlat.new(); mask.bg_color = Color.WHITE
	mask.corner_radius_top_left = roundi(width*28.0/428.0); mask.corner_radius_top_right = mask.corner_radius_top_left
	window.add_theme_stylebox_override("panel",mask)
	# Sizes are set after EXPAND_IGNORE_SIZE: before it, a TextureRect keeps its texture's size as a minimum.
	# Two layers fill the window at any art shape: the art blurred to cover it, the art itself fitted on top.
	var blur = TextureRect.new(); blur.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; blur.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	window.add_child(blur); blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art = TextureRect.new(); art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	window.add_child(art); art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_meta("blur",blur)
	var frame = TextureRect.new(); frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; frame.stretch_mode = TextureRect.STRETCH_SCALE
	card.add_child(frame); frame.texture = ui("song_card_frame"); frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var glow = TextureRect.new(); glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; glow.stretch_mode = TextureRect.STRETCH_SCALE
	card.add_child(glow); glow.texture = ui("song_card_selected_glow"); glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.position = Vector2(-width*24.0/428.0,-height*24.0/624.0); glow.size = Vector2(width*476.0/428.0,height*672.0/624.0); glow.visible = false
	card.set_meta("edge",glow)
	return art

# Puts album art in a card's window: trimmed to its visible pixels, fitted whole, over a blurred,
# slightly darkened copy of itself that fills the rest of the window (portrait, landscape or padded art).
func set_card_art(art: TextureRect, texture: Texture2D, tint: Color = Color.WHITE) -> void:
	var trimmed = trimmed_art(texture)
	art.texture = trimmed; art.modulate = tint
	var blur: TextureRect = art.get_meta("blur")
	blur.texture = preload("res://scripts/gaussian_blur.gd").of(trimmed,20,2.6) if trimmed else null
	blur.modulate = Color(tint.r*.72,tint.g*.72,tint.b*.72); blur.visible = true

# The art cut to its non-transparent pixels, so padding inside the image file does not show as bars.
var trim_cache: Dictionary = {}
func trimmed_art(texture: Texture2D) -> Texture2D:
	if texture == null: return null
	var key = texture.get_instance_id()
	if trim_cache.has(key): return trim_cache[key]
	var result: Texture2D = texture
	var image: Image = texture.get_image()
	if image and not image.is_empty():
		if image.is_compressed(): image = image.duplicate(); image.decompress()
		var used = image.get_used_rect()
		if used.size.x > 8 and used.size.y > 8 and (used.size.x < image.get_width()*.97 or used.size.y < image.get_height()*.97):
			result = ImageTexture.create_from_image(image.get_region(used))
	trim_cache[key] = result
	return result

# One shelf card: the album cover with its version tag, the title on the cream plate, and the
# strip with the favourite heart and up to three stars for the best rank on any difficulty.
func song_row(song: Dictionary) -> Control:
	var id = str(song.id)
	var height = card_height()
	var width = roundf(height*CARD_RATIO)
	var title_height = height*80.0/624.0; var strip_height = height*116.0/624.0
	# The shelf's HBox lays out a plain slot; the card inside it can grow when chosen (a container
	# would reset a direct child's scale every time it sorts).
	var slot = Control.new(); slot.custom_minimum_size = Vector2(width,height); slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE; slot.set_meta("song_id",id)
	var card = Button.new(); slot.add_child(card); card.position = Vector2.ZERO; card.size = Vector2(width,height); card.focus_mode = Control.FOCUS_NONE
	card.set_meta("song_id",id); card.pivot_offset = Vector2(width,height)*.5
	for state in ["normal","hover","pressed","focus","disabled"]: card.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	card.pressed.connect(func():
		if carousel_dragged or id == selected_id: return
		select_song(id))
	var art = card_shell(card,width,height)
	set_card_art(art,game.cover_texture_for_id(id),Color.WHITE if game.has_custom_cover(id) else game.cover_tint_for_id(id))
	var tag_text = version_tag(str(song.title))
	if not tag_text.is_empty():
		var tag = Label.new(); card.add_child(tag); tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.text = tag_text; tag.add_theme_font_size_override("font_size",maxi(12,roundi(height*.036)))
		tag.add_theme_color_override("font_color",Color(0.12,0.1,0.14))
		var pill = sprite_box("card_version_tag"); pill.content_margin_left = 10; pill.content_margin_right = 10; pill.content_margin_top = 2; pill.content_margin_bottom = 2
		tag.add_theme_stylebox_override("normal",pill)
		tag.set_anchors_preset(Control.PRESET_TOP_RIGHT); tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		tag.offset_right = -12; tag.offset_top = 12; tag.offset_left = -12; tag.offset_bottom = 12
	marquee_title(card,str(song.title),Vector2(14,width),Vector2(width-28,title_height),maxi(15,roundi(height*.05)),Color(0.12,0.1,0.14))
	var strip_top = width+title_height
	var heart = Button.new(); card.add_child(heart); heart.focus_mode = Control.FOCUS_NONE; heart.flat = true
	heart.position = Vector2(width*.04,strip_top); heart.size = Vector2(strip_height*1.1,strip_height); heart.tooltip_text = "Favourite"
	for state in ["normal","hover","pressed","focus"]: heart.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	heart.draw.connect(func():
		var side = minf(heart.size.x,heart.size.y)*.6
		heart.draw_texture_rect(ui("heart_full" if is_favorite(id) else "heart_empty"),Rect2((heart.size-Vector2(side,side))*.5,Vector2(side,side)),false))
	heart.pressed.connect(func():
		if carousel_dragged: return
		toggle_favorite(id))
	var earned = star_count(id)
	var stars = Control.new(); card.add_child(stars); stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars.position = Vector2(width*.42,strip_top); stars.size = Vector2(width*.53,strip_height)
	stars.draw.connect(func():
		var side = stars.size.y*.46
		for i in 3:
			var x = stars.size.x-(3-i)*side*1.12
			stars.draw_texture_rect(ui("star_full" if i < earned else "star_empty"),Rect2(Vector2(x,(stars.size.y-side)*.5),Vector2(side,side)),false))
	rows[id] = {"row":card,"trash":null,"star":heart,"slot":slot}
	style_row(card,id == selected_id)
	return slot

# "Mad [Verse 1]" -> "Verse 1"; "Lies (Full)" -> "Full". Titles without a bracketed version get no tag.
# Card height: the shelf's height with room for the chosen card's 1.12x growth.
func card_height() -> float:
	return maxf(200.0,(carousel.size.y-8.0)/(CARD_SELECTED_SCALE+.01))

# Blank space at each end of the shelf (SKD pads 590 px) so the first and last cards can be centred.
func shelf_spacer() -> Control:
	var spacer = Control.new(); spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.custom_minimum_size.x = maxf(0.0,(carousel.size.x-card_height()*CARD_RATIO)*.5-roundf(card_height()*CARD_GAP_RATIO))
	return spacer

# A card title that fits sits centred; a longer one scrolls past like SKD's ticker, pausing at the start.
func marquee_title(parent: Control, value: String, at: Vector2, box_size: Vector2, font_size: int, color: Color) -> void:
	var clip = Control.new(); parent.add_child(clip); clip.position = at; clip.size = box_size
	clip.clip_contents = true; clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font: Font = clip.get_theme_font("font","Label")
	var width = font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var fits = width <= box_size.x
	var strip = Control.new(); clip.add_child(strip); strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gap = box_size.x*.4
	for i in (1 if fits else 2):
		var label = Label.new(); strip.add_child(label); label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.text = value; label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size",font_size); label.add_theme_color_override("font_color",color)
		if fits:
			label.position = Vector2.ZERO; label.size = box_size; label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			label.position = Vector2(i*(width+gap),0); label.size = Vector2(width+2,box_size.y)
	if fits: return
	var travel = width+gap
	var ticker = strip.create_tween().set_loops()
	ticker.tween_interval(1.0)
	ticker.tween_property(strip,"position:x",-travel,travel/maxf(30.0,font_size*2.4)).from(0.0)

func version_tag(title: String) -> String:
	var found = RegEx.create_from_string("[\\[(]\\s*(Full|Verse\\s*\\d|Bridge|Remix|Acoustic|Short)\\s*[\\])]\\s*$").search(title)
	return found.get_string(1) if found else ""

# Stars from the best rank on any difficulty: SS three, S two, any other clear one.
func star_count(id: String) -> int:
	var most = 0
	for chart in charts_for(id):
		var rank = str(best(id,chart.variant).get("rank",""))
		if rank.is_empty(): continue
		most = maxi(most,3 if rank == "SS" else (2 if rank == "S" else 1))
	return most

func draw_heart(canvas: CanvasItem, center: Vector2, radius: float, filled: bool) -> void:
	var points = PackedVector2Array()
	for i in 48:
		var t = TAU*i/48.0
		points.append(center+Vector2(16*pow(sin(t),3),-(13*cos(t)-5*cos(2*t)-2*cos(3*t)-cos(4*t)))*radius/17.0)
	if filled: canvas.draw_colored_polygon(points,Color("ff5fa2"))
	else:
		points.append(points[0]); canvas.draw_polyline(points,Color(1,1,1,.8),2.0,true)

# --- Groups view: group (artist) -> album -> songs ----------------------------------
func group_of(song: Dictionary) -> String:
	var value = str(song.get("artist","")).strip_edges()
	return value if not value.is_empty() else "Unknown artist"

func album_of(song: Dictionary) -> String:
	var value = str(song.get("album","")).strip_edges()
	return value if not value.is_empty() else "Singles"

# The shelf shows group or album cards rather than songs.
func browsing_groups() -> bool:
	return game_filter == GROUPS and not album_chosen

# One entry per group, or per album of the chosen group, A to Z, with the songs it holds.
func group_entries(songs: Array) -> Array:
	var buckets = {}
	for song in songs:
		var key = group_of(song) if group_level.is_empty() else album_of(song)
		if not buckets.has(key): buckets[key] = []
		buckets[key].append(song)
	var keys = buckets.keys(); keys.sort_custom(func(a, b): return str(a).naturalnocasecmp_to(str(b)) < 0)
	var entries: Array = []
	for key in keys:
		var members: Array = buckets[key]
		var albums = {}
		for song in members: albums[album_of(song)] = true
		entries.append({"name":key,"songs":members,"albums":albums.size()})
	return entries

func open_group(key: String) -> void:
	if group_level.is_empty(): group_level = key
	else: album_level = key; album_chosen = true
	selected_id = ""; refresh_songs()

func group_back() -> void:
	if album_chosen: album_chosen = false; album_level = ""
	else: group_level = ""
	selected_id = ""; refresh_songs()

# The group's emblem or photo saved by the importer (groups/<key>_<kind>.png), or null.
var group_art_cache: Dictionary = {}
func group_art(song: Dictionary, kind: String) -> Texture2D:
	var path = game.library.root_path.path_join("groups/"+preload("res://scripts/ssrg_import_transaction.gd").group_key(category(song),group_of(song))+"_"+kind+".png")
	if group_art_cache.has(path): return group_art_cache[path]
	var image = Image.load_from_file(ProjectSettings.globalize_path(path)) if FileAccess.file_exists(path) else null
	group_art_cache[path] = ImageTexture.create_from_image(image) if image else null
	return group_art_cache[path]

# A group or album card: the first song's cover, the name, and how much it holds.
func group_card(entry: Dictionary) -> Control:
	var first: Dictionary = entry.songs[0]
	var height = card_height()
	var width = roundf(height*CARD_RATIO)
	var title_height = height*80.0/624.0; var strip_height = height*116.0/624.0
	var card = Button.new(); card.custom_minimum_size = Vector2(width,height); card.focus_mode = Control.FOCUS_NONE
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER; card.pivot_offset = card.custom_minimum_size*.5
	for state in ["normal","hover","pressed","focus","disabled"]: card.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	var key = str(entry.name)
	card.pressed.connect(func():
		if not carousel_dragged: open_group(key))
	var art = card_shell(card,width,height)
	if group_level.is_empty():
		# A group: one of its songs' backgrounds at random, blurred and darkened, with the group's
		# emblem in white on top (its name when the import brought no emblem).
		var pool = entry.songs.filter(func(x): return game.has_background(str(x.id)))
		var pick: Dictionary = pool[randi() % pool.size()] if not pool.is_empty() else first
		var picture = game.background_texture_for_id(str(pick.id)) if game.has_background(str(pick.id)) else game.cover_texture_for_id(str(pick.id))
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; (art.get_meta("blur") as Control).visible = false
		art.texture = preload("res://scripts/gaussian_blur.gd").of(picture,24,3.0); art.modulate = Color(.42,.4,.46)
		var emblem = group_art(first,"emblem")
		if emblem:
			var mark = TextureRect.new(); card.add_child(mark); mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mark.position = Vector2(width*.12,width*.3); mark.size = Vector2(width*.76,width*.4); mark.texture = emblem; mark.material = white_mark()
			mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		else:
			var name_mark = Label.new(); card.add_child(name_mark); name_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			name_mark.position = Vector2(width*.08,width*.3); name_mark.size = Vector2(width*.84,width*.4); name_mark.text = key
			name_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; name_mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			name_mark.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; name_mark.add_theme_font_size_override("font_size",roundi(width*.11))
			name_mark.add_theme_font_override("font",preload("res://scripts/arcade_style.gd").SERIF); name_mark.add_theme_color_override("font_color",Color.WHITE)
	else:
		var id = str(first.id)
		set_card_art(art,game.cover_texture_for_id(id),Color.WHITE if game.has_custom_cover(id) else game.cover_tint_for_id(id))
	marquee_title(card,key,Vector2(14,width),Vector2(width-28,title_height),maxi(15,roundi(height*.05)),Color(0.12,0.1,0.14))
	var count = entry.songs.size()
	var info = Label.new(); card.add_child(info); info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.position = Vector2(0,width+title_height); info.size = Vector2(width,strip_height)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info.text = ("%d album%s  ·  " % [int(entry.albums),"" if int(entry.albums)==1 else "s"] if group_level.is_empty() else "") + "%d song%s" % [count,"" if count==1 else "s"]
	info.add_theme_font_size_override("font_size",maxi(14,roundi(strip_height*.3))); info.add_theme_color_override("font_color",Color(TEXT,.85))
	return card

func soft_reveal(target:Control,delay:float=0.0) -> void:
	if not target.is_visible_in_tree():return
	var previous:Tween=target.get_meta("ssrg_reveal") if target.has_meta("ssrg_reveal") else null
	if previous:previous.kill()
	target.modulate.a=.18
	target.pivot_offset=target.size*.5
	target.scale=Vector2.ONE*.99
	var tween=target.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(target,"modulate:a",1.0,.24).set_delay(delay)
	tween.tween_property(target,"scale",Vector2.ONE,.28).set_delay(delay)
	target.set_meta("ssrg_reveal",tween)

func change_backdrop(texture:Texture2D) -> void:
	texture=preload("res://scripts/gaussian_blur.gd").of(texture,32,3.2)
	if backdrop.texture==texture:return
	# Fade from every live layer's current opacity; rapid selection never restarts a fade at full opacity.
	for layer in backdrop_layers.duplicate():
		var previous:Tween=layer.get_meta("ssrg_fade") if layer.has_meta("ssrg_fade") else null
		if previous:previous.kill()
		var fade=layer.create_tween()
		fade.tween_property(layer,"modulate:a",0.0,.32)
		fade.tween_callback(func():backdrop_layers.erase(layer);layer.queue_free())
		layer.set_meta("ssrg_fade",fade)
	backdrop=TextureRect.new();add_child(backdrop);move_child(backdrop,1)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;backdrop.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.texture=texture;backdrop.modulate=Color(1,1,1,0)
	var blur=ShaderMaterial.new(); blur.shader=preload("res://scripts/blurred_art.gdshader"); blur.set_shader_parameter("radius",0.0); backdrop.material=blur
	backdrop_layers.append(backdrop)
	var fade=backdrop.create_tween()
	fade.tween_property(backdrop,"modulate:a",.3,.32)
	backdrop.set_meta("ssrg_fade",fade)

func style_row(row: Button, selected: bool) -> void:
	# The selected card stands forward with a gold edge.
	if row.has_meta("edge"):(row.get_meta("edge") as Control).visible = selected
	# As in SKD, the chosen card grows to 1.12x over 5 frames; the others stay full size and undimmed.
	var scale_target = Vector2.ONE*CARD_SELECTED_SCALE if selected else Vector2.ONE
	var tint = Color.WHITE
	row.z_index = 1 if selected else 0
	var previous:Tween=row.get_meta("ssrg_selection") if row.has_meta("ssrg_selection") else null
	if previous:previous.kill()
	if not row.is_inside_tree():row.scale=scale_target;row.modulate=tint;return
	var tween=row.create_tween().set_parallel(true)
	tween.tween_property(row,"scale",scale_target,5.0/60.0)
	tween.tween_property(row,"modulate",tint,5.0/60.0)
	row.set_meta("ssrg_selection",tween)

func select_song(id: String) -> void:
	if rows.has(selected_id) and is_instance_valid(rows[selected_id].row): style_row(rows[selected_id].row,false)
	selected_id = id; selected_variant = str(game.prefs.get_value("charts",id,"")); delete_armed = 0; disarm_row()
	if rows.has(id): style_row(rows[id].row,true)
	center_selected(true)
	refresh_detail()
	schedule_preview()

# Previous or next song in the carousel.
func step_song(direction: int) -> void:
	var ids: Array = []
	for child in song_list.get_children():
		if child.has_meta("song_id"): ids.append(str(child.get_meta("song_id")))
	if ids.is_empty():
		var first = song_list.get_child(0) as Control if song_list.get_child_count() > 0 else null
		var stride = (first.size.x+CARD_GAP) if first else 300.0
		if carousel_tween: carousel_tween.kill()
		carousel_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		carousel_tween.tween_property(carousel,"scroll_horizontal",int(carousel.scroll_horizontal+direction*stride),.3)
		return
	var at = ids.find(selected_id)
	select_song(ids[clampi(at+direction,0,ids.size()-1)] if at >= 0 else ids[0])

func center_selected(animate: bool) -> void:
	if not rows.has(selected_id) or not is_instance_valid(rows[selected_id].row): return
	var card: Control = rows[selected_id].get("slot",rows[selected_id].row)
	if not card.is_inside_tree(): return
	# The selected card moves to the middle of the shelf: SKD's 0.1 s linear snap tween.
	var bar = carousel.get_h_scroll_bar()
	var target = int(clampf(card.position.x+card.size.x*.5-carousel.size.x*.5,0,maxf(0,bar.max_value-bar.page)))
	var left = carousel.scroll_horizontal
	if carousel_tween: carousel_tween.kill()
	if carousel_drag:carousel_drag.stop()
	if target == left: return
	if not animate: carousel.scroll_horizontal = target; return
	carousel_tween = create_tween()
	carousel_tween.tween_property(carousel,"scroll_horizontal",target,.1)

func disarm_row() -> void:
	if rows.has(row_armed_id) and rows[row_armed_id].trash != null and is_instance_valid(rows[row_armed_id].trash):
		rows[row_armed_id].trash.text = "✕"; rows[row_armed_id].trash.anchor_left = .86
		if rows[row_armed_id].has("star") and is_instance_valid(rows[row_armed_id].star): rows[row_armed_id].star.visible = true
	row_armed_id = ""

func refresh_detail() -> void:
	for child in detail.get_children():
		detail.remove_child(child);child.queue_free()
	delete_button = null
	var song: Dictionary = {}
	for s in ssrg_songs():
		if str(s.id) == selected_id: song = s
	if browsing_groups():
		var where = "All groups" if group_level.is_empty() else group_level
		var r0 = hero_rect(.02,.1,.6,.55)
		var place_label = text(detail,where,r0.position.x,r0.position.y,r0.end.x,r0.end.y,28)
		place_label.add_theme_font_override("font",preload("res://scripts/arcade_style.gd").SERIF)
		r0 = hero_rect(.02,.55,.6,.9)
		text(detail,"Choose a group, then an album." if group_level.is_empty() else "Choose an album.",r0.position.x,r0.position.y,r0.end.x,r0.end.y,15,MUTED)
		if song.is_empty(): change_backdrop(null)
		return
	if song.is_empty():
		change_backdrop(null)
		return
	var id = str(song.id)
	# The song's own background or album art; songs without art keep the plain backdrop.
	change_backdrop(game.stage_backdrop_for_id(id))

	# Bottom bar: title, facts and best result on the left; ··· menu, AUTO and START on the right.
	# The difficulties stand as round buttons on the right of the shelf.
	var charts = charts_for(id)
	if not charts.is_empty() and not charts.any(func(c): return c.variant == selected_variant): selected_variant = charts[-1].variant
	var chosen_chart: Dictionary = {}
	for chart in charts:
		if chart.variant == selected_variant: chosen_chart = chart
	# Left: the cover as a square thumbnail, then the title, artist · album · length · BPM, and a stats
	# line led by the difficulty in its colour.
	var thumb_share = BAR.size.y*.76*song_page.size.y/maxf(1.0,BAR.size.x*song_page.size.x)
	var r = hero_rect(.012,.12,.012+thumb_share,.88)
	var thumb = Panel.new(); place(thumb,detail,r.position.x,r.position.y,r.end.x,r.end.y); thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	var round_mask = StyleBoxFlat.new(); round_mask.bg_color = Color.WHITE; round_mask.set_corner_radius_all(12); thumb.add_theme_stylebox_override("panel",round_mask)
	var thumb_art = TextureRect.new(); thumb_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; thumb_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.add_child(thumb_art); thumb_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); thumb_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_art.texture = trimmed_art(game.cover_texture_for_id(id))
	if not game.has_custom_cover(id): thumb_art.modulate = game.cover_tint_for_id(id)
	var tx = .012+thumb_share+.018
	var text_end = maxf(tx+.05,bar_layout().text_end)
	r = hero_rect(tx,.1,text_end,.44)
	var heading = text(detail,str(song.title),r.position.x,r.position.y,r.end.x,r.end.y,26)
	heading.add_theme_font_override("font",preload("res://scripts/arcade_style.gd").SERIF)
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF; heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var length = song_length(song)
	var facts: Array = [str(song.get("artist","")),str(song.get("album",""))].filter(func(t): return not t.is_empty())
	if length > 0: facts.append(game.lobby.duration_text(length))
	if float(song.get("bpm",0)) > 0: facts.append("%d BPM" % roundi(float(song.bpm)))
	r = hero_rect(tx,.44,text_end,.66)
	var facts_label = text(detail,"  ·  ".join(facts),r.position.x,r.position.y,r.end.x,r.end.y,14,MUTED)
	facts_label.autowrap_mode = TextServer.AUTOWRAP_OFF; facts_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	r = hero_rect(tx,.66,text_end,.92)
	var stats = RichTextLabel.new(); place(stats,detail,r.position.x,r.position.y,r.end.x,r.end.y); stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.bbcode_enabled = true; stats.scroll_active = false; stats.autowrap_mode = TextServer.AUTOWRAP_OFF; stats.clip_contents = true
	stats.add_theme_font_size_override("normal_font_size",15); stats.add_theme_font_size_override("bold_font_size",15)
	stats.add_theme_color_override("default_color",Color(TEXT,.7))
	if chosen_chart.is_empty(): stats.text = "This song has no playable charts. Import its chart files again."
	else:
		var record = best(id,selected_variant)
		var tone = KEY_COLORS.get(int(chosen_chart.keys),ACCENT).to_html(false)
		var level = "[b][color=#%s]%s[/color][/b]" % [tone,str(DIFFICULTY_NAMES.get(int(chosen_chart.keys),""))]
		if record.is_empty(): stats.text = "%s    %d notes  ·  not played yet" % [level,int(chosen_chart.notes)]
		else: stats.text = "%s    [b][color=#ffd36a]%s[/color][/b]  %s  ·  combo %d" % [level,str(record.get("rank","")),game.format_score(int(record.get("score",0))),int(record.get("combo",0))]
	# Right: the song menu and AUTO as pills matching the play settings, then START.
	var lay = bar_layout(); apply_bar_layout()
	r = lay.more
	var more: Button = sprite_button(detail,"···",r.position.x,r.position.y,r.end.x,r.end.y,"toolbar_pill",0,TEXT,18,func(): pass)
	more.tooltip_text = "Song options"
	more.pressed.connect(func(): open_menu(more,song_tools(id)))
	# Difficulties in the header: EASY (4 keys), NORMAL (7) and HARD (13); a missing chart shows dimmed.
	for i in 3:
		var keys = [4,7,13][i]
		var chart: Dictionary = {}
		for c in charts:
			if int(c.keys) == keys: chart = c
		var color: Color = KEY_COLORS.get(keys,ACCENT)
		var chosen = not chart.is_empty() and chart.variant == selected_variant
		var pick = Button.new(); pick.focus_mode = Control.FOCUS_NONE; pick.flat = true; pick.disabled = chart.is_empty()
		place(pick,detail,.385+i*.098,.035,.475+i*.098,.115)
		for state in ["normal","hover","pressed","focus","disabled"]: pick.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		var pill = ui("difficulty_pill_%s%s" % [["easy","normal","hard"][i],"_selected" if chosen else ""])
		var dim = Color(1,1,1,.3 if chart.is_empty() else 1.0)
		pick.draw.connect(func(): pick.draw_texture_rect(pill,Rect2(Vector2.ZERO,pick.size),false,dim))
		var ink = Color(0.06,0.05,0.07) if chosen else (color if not chart.is_empty() else Color(1,1,1,.25))
		var record = best(id,chart.variant) if not chart.is_empty() else {}
		var word = text(pick,DIFFICULTY_NAMES[keys]+("  "+str(record.rank) if record.has("rank") else ""),0,0,1,1,17,ink)
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; word.autowrap_mode = TextServer.AUTOWRAP_OFF
		if not chart.is_empty(): pick.pressed.connect(func(): selected_variant = chart.variant; refresh_detail())
	if not charts.is_empty():
		r = lay.auto
		sprite_button(detail,"AUTO",r.position.x,r.position.y,r.end.x,r.end.y,"toolbar_pill",0,TEXT,15,func(): play(id,selected_variant,true))
		r = lay.start
		sprite_button(detail,"START",r.position.x,r.position.y,r.end.x,r.end.y,"start_button",48,Color(0.12,0.1,0.14),30,func(): play(id,selected_variant,false))
	for child in detail.get_children():
		if child is Control:soft_reveal(child,minf(child.get_index()*.018,.08))

# The song's ⋯ menu. Delete keeps the menu open: its first tap arms it, the second deletes.
func song_tools(id: String) -> Array:
	var tools: Array = [["Song details",func(): game.open_song_details(selected_id)],["Change cover",choose_cover],["Change background",choose_background]]
	if game.has_custom_cover(id): tools.append(["Remove cover",func(): game.remove_cover(id); refresh_songs()])
	if game.has_background(id): tools.append(["Remove background",func(): game.remove_background(id); refresh_detail()])
	tools.append(["Preview: " + ("on" if preview_enabled() else "off"),toggle_preview])
	tools.append(["Delete song",delete_selected,true])
	return tools

func open_menu(anchor: Control, items: Array) -> void:
	close_menu()
	menu_layer = Control.new(); add_child(menu_layer); menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var catcher = Button.new(); menu_layer.add_child(catcher); catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.focus_mode = Control.FOCUS_NONE
	for state in ["normal","hover","pressed","focus"]: catcher.add_theme_stylebox_override(state,box(Color(0,0,0,.25),Color(0,0,0,0),0))
	catcher.pressed.connect(close_menu)
	var row_height = 64.0; var width = maxf(300.0,anchor.size.x)
	var sheet = Panel.new(); menu_layer.add_child(sheet)
	sheet.add_theme_stylebox_override("panel",box(Color(0.07,0.065,0.08,.97),Color(1,1,1,.12),22))
	var corner = anchor.get_global_rect().end - menu_layer.get_global_rect().position
	sheet.size = Vector2(width,items.size()*row_height+16)
	sheet.position = Vector2(clampf(corner.x-width,8,menu_layer.size.x-width-8),minf(corner.y+10,menu_layer.size.y-sheet.size.y-8))
	for i in items.size():
		var item: Array = items[i]
		var button = Button.new(); sheet.add_child(button); button.focus_mode = Control.FOCUS_NONE
		button.position = Vector2(8,8+i*row_height); button.size = Vector2(width-16,row_height-4)
		button.text = "   " + str(item[0]); button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size",19)
		var danger = str(item[0]).begins_with("Delete")
		for color_state in ["font_color","font_hover_color","font_pressed_color"]: button.add_theme_color_override(color_state,Color("ff8a7a") if danger else TEXT)
		for state in ["normal","focus"]: button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		for state in ["hover","pressed"]: button.add_theme_stylebox_override(state,box(Color(1,1,1,.08),Color(0,0,0,0),14))
		var keep_open = item.size() > 2 and bool(item[2])
		if keep_open: delete_button = button
		var callback: Callable = item[1]
		button.pressed.connect(func():
			if not keep_open: close_menu()
			callback.call())

func close_menu() -> void:
	if menu_layer and is_instance_valid(menu_layer): menu_layer.queue_free()
	menu_layer = null

func change_speed(step: float) -> void:
	game.prefs.set_value("ssrg","speed_value",clampf(snappedf(game.ssrg_speed_setting()+step,SPEED_STEP),1.0,10.0))
	game.prefs.save("user://preferences.cfg")
	refresh_speed()

# One step on touch, then repeating while held (also used by the pause menu's − and +).
func hold_speed(button: BaseButton, step: float) -> void:
	button.button_down.connect(func(): change_speed(step); speed_held_step = step; speed_held_time = 0.0)
	button.button_up.connect(func(): speed_held_step = 0.0)

func repeat_held_speed(delta: float) -> void:
	if speed_held_step == 0.0: return
	var before = speed_held_time; speed_held_time += delta
	# After 0.4 s, about 12 steps a second.
	var steps = int(maxf(0.0,speed_held_time-.4)/.08)-int(maxf(0.0,before-.4)/.08)
	for i in steps: change_speed(speed_held_step)

func refresh_speed() -> void:
	speed_label.text = "%.1f" % game.ssrg_speed_setting()
	if note_size_button: note_size_button.text = "%d%%" % roundi(game.ssrg_note_scale()*100.0)

func cycle_note_size() -> void:
	game.prefs.set_value("ssrg","note_scale_index",(game.ssrg_note_scale_index()+1)%game.SSRG_NOTE_SCALES.size())
	game.prefs.save("user://preferences.cfg")
	refresh_speed()

# --- Actions ---------------------------------------------------------------------------
func choose_background() -> void:
	image_target = "background"
	if NativeFilePicker.open_image(func(paths): set_background(paths[0])): return
	if OS.get_name()=="iOS": image_picker.access=FileDialog.ACCESS_USERDATA; image_picker.current_dir="user://"
	image_picker.popup_centered_ratio(.8)

func choose_cover() -> void:
	image_target = "cover"
	if NativeFilePicker.open_image(func(paths): set_cover(paths[0])): return
	if OS.get_name()=="iOS": image_picker.access=FileDialog.ACCESS_USERDATA; image_picker.current_dir="user://"
	image_picker.popup_centered_ratio(.8)

func set_cover(path: String) -> void:
	var picked = game.load_picked_image(path)
	if picked is String: status_label.text = picked; return
	var problem = game.save_cover_image(selected_id,picked)
	refresh_songs(); refresh_detail()
	status_label.text = problem if not problem.is_empty() else "Cover saved."

func set_background(path: String) -> void:
	var picked = game.load_picked_image(path)
	if picked is String: status_label.text = picked; return
	var problem = game.save_background_image(selected_id,picked)
	status_label.text = problem if not problem.is_empty() else "Background saved. It shows behind the highway in play."
	refresh_detail()

func delete_selected() -> void:
	# Two taps: the first arms the button for a few seconds.
	if delete_armed <= 0:
		delete_armed = 3.0; row_armed_id = ""
		if delete_button: delete_button.text = "   Tap again to delete"
		return
	delete_song(selected_id)

func delete_song(id: String) -> void:
	close_menu()
	delete_armed = 0; row_armed_id = ""; chart_cache.erase(id)
	var title = ""
	for s in ssrg_songs():
		if str(s.id) == id: title = str(s.title)
	if str(game.song.id) == id: game.select_song(0)
	if game.library.delete_song(id) != OK: status_label.text = "Could not delete this song."; return
	for count in [4,7,13]:
		var key = id+"|"+Levels.key(count)
		if game.prefs.has_section_key("ssrg_best",key): game.prefs.erase_section_key("ssrg_best",key)
		if game.prefs.has_section_key("ssrg_best_v2",key): game.prefs.erase_section_key("ssrg_best_v2",key)
	game.prefs.save("user://preferences.cfg")
	game.song_metadata.erase(id)
	game.refresh_library()
	if game.lobby: game.lobby.refresh()
	if selected_id == id: selected_id = ""
	status_label.text = "Deleted %s." % title
	refresh_songs()

# --- Import ----------------------------------------------------------------------------
func open_import() -> void:
	if selected_game.is_empty():show_games();return
	import_wizard.open()

func choose_files() -> void:
	import_wizard.open();import_wizard.choose_files()

func add_files(paths:PackedStringArray) -> void:
	import_wizard.open();import_wizard.add_sources(paths)

func clear_staged() -> void:
	staged_audio="";staged_charts.clear();import_wizard.clear()

func refresh_staged() -> void:
	# Kept for older callers; the review wizard owns its current selection.
	if import_wizard:import_wizard.update_controls()

func staged_title() -> String:
	for keys in staged_charts:
		if not str(staged_charts[keys].title).is_empty(): return str(staged_charts[keys].title)
	return ""

func import_staged() -> void:
	import_wizard.start_import()

func store_song(audio_path:String,charts:Dictionary,meta:Dictionary) -> Dictionary:
	# Compatibility entry point; interactive imports prepare on the worker instead.
	var item={"audio":audio_path,"audio_hash":FileAccess.get_sha256(audio_path),"charts":{},"parsed_charts":charts,"selected_keys":charts.keys(),"title":str(meta.get("title","Imported song")),"artist":str(meta.get("artist","")),"game":str(meta.get("album","SSRG")),"background":str(meta.get("background","")),"policy":"add_missing"}
	if not selected_game.is_empty():item.target_game=selected_game;item.game=selected_game
	if meta.get("presentation") is Dictionary:item.presentation=meta.presentation
	var transaction=preload("res://scripts/ssrg_import_transaction.gd")
	var prepared=transaction.prepare(game.library.root_path,item,game.library.songs)
	var result=transaction.commit(game.library.root_path,prepared,game.library.songs)
	if result.has("songs"):
		game.library.songs=result.songs;chart_cache.erase(str(result.id));game.song_metadata.erase(str(result.id));game.song_background_textures.erase(str(result.id))
	return result

func phone_root() -> String:
	if OS.get_name() == "Android": return "/storage/emulated/0/ssrg"
	if OS.get_name() == "iOS": return "user://ssrg"
	# Desktop: an "ssrg" folder beside Documents (for testing).
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).get_base_dir().path_join("ssrg")

func scan_phone() -> void:
	if import_wizard.job.busy():import_wizard.open();return
	if OS.get_name()=="Android" and "android.permission.MANAGE_EXTERNAL_STORAGE" not in OS.get_granted_permissions():
		OS.request_permission("android.permission.MANAGE_EXTERNAL_STORAGE")
		status_label.text="Allow All files access for SYNK, then tap SCAN PHONE again."
		return
	import_wizard.open()
	var folder=phone_root()
	if DirAccess.dir_exists_absolute(folder):import_wizard.add_sources(PackedStringArray([folder]))
	else:import_wizard.choose_folder()


func play(id: String, variant: String, automated: bool) -> void:
	var index = -1
	for i in game.library.songs.size():
		if str(game.library.songs[i].id) == id: index = i + 1
	if index < 0 or variant.is_empty(): return
	game.prefs.set_value("charts",id,variant)
	if not selected_game.is_empty(): game.prefs.set_value("ssrg_last_song",selected_game,id)
	game.prefs.save("user://preferences.cfg")
	return_game = selected_game
	pending = {"id":id,"variant":variant,"auto":automated}
	status_label.text = "Loading…"
	if game.select_song(index): launch()

func _process(delta: float) -> void:
	repeat_held_speed(delta)
	finish_preview_load()
	if preview_delay >= 0:
		preview_delay -= delta
		if preview_delay < 0: start_preview()
	for i in mini(ROWS_PER_FRAME,row_queue.size()):
		var item = row_queue.pop_front()
		var added: Control = item if item is Control else song_row(item)
		song_list.add_child(added)
		# Once the selected card is laid out, the shelf opens centred on it.
		if str(added.get_meta("song_id","")) == selected_id: get_tree().process_frame.connect(func(): center_selected(false),CONNECT_ONE_SHOT)
	if delete_armed > 0:
		delete_armed -= delta
		if delete_armed <= 0:
			if delete_button and is_instance_valid(delete_button): delete_button.text = "   Delete song"
			disarm_row()
	if not running.is_empty():
		if game.mode == "results" and not running.get("recorded",false):
			running.recorded = true; record_result()
		elif game.mode in ["menu","library","editor"]:
			running = {}
			if visible: refresh_songs()
	if not visible or pending.is_empty() or game.loading_song_index > 0: return
	if str(game.song.id) == str(pending.id): launch()
	else: pending = {}; status_label.text = "Could not load this song."

func launch() -> void:
	var run = pending; pending = {}
	game.features.choose_level(str(run.variant))
	var notes: Array = game.baseline_notes()
	if notes.is_empty(): status_label.text = "This chart could not be loaded."; return
	notes=notes.duplicate(true)
	for note in notes:
		if note.kind=="slide": note.ssrg_path=true
	status_label.text = ""
	stop_preview()
	running = run
	visible = false
	# SSRG visuals belong only to imported SSRG playables. Keep the user's normal
	# highway preference and restore it automatically when the run ends.
	game.ssrg_playable_previous_style=game.highway_style
	game.ssrg_playable_run=true
	game.ssrg_lane_count=Levels.number(str(run.variant))
	game.highway_style="ssrg"
	game.field.world.refresh_highway_look()
	game.start_game(notes,bool(run.auto))

func record_result() -> void:
	if bool(running.get("auto",false)): return
	var key = str(running.id)+"|"+str(running.variant)
	var previous = best(str(running.id),str(running.variant))
	if int(game.score) <= int(previous.get("score",-1)): return
	game.prefs.set_value("ssrg_best_v2",key,{"score":int(game.score),"rank":game.rank_name(),"combo":int(game.max_combo),"accuracy":snappedf(game.accuracy(),.01)})
	game.prefs.save("user://preferences.cfg")

# Stacked cover cards with a play mark and a coral "+": the empty library's illustration.
func draw_empty_art(art: Control) -> void:
	var side = minf(art.size.x,art.size.y)*.78; var c = art.size*.5
	for card in [[Vector2(-side*.18,side*.04),-.17,Color(1,1,1,.13)],[Vector2(side*.16,-side*.02),.14,Color("34323a")],[Vector2.ZERO,0.0,Color("f4f1ea")]]:
		art.draw_set_transform(c+card[0],card[1],Vector2.ONE)
		var plate = StyleBoxFlat.new(); plate.bg_color = card[2]; plate.set_corner_radius_all(roundi(side*.14))
		art.draw_style_box(plate,Rect2(-Vector2.ONE*side*.5,Vector2.ONE*side))
	art.draw_set_transform(Vector2.ZERO)
	var r = side*.2
	art.draw_colored_polygon(PackedVector2Array([c+Vector2(-r*.6,-r*.8),c+Vector2(r*.9,0),c+Vector2(-r*.6,r*.8)]),Color("1a1720"))
	var badge = c+Vector2(side*.52,-side*.46)
	art.draw_circle(badge,side*.12,Color("ff8a5b"))
	preload("res://scripts/ui_icons.gd").draw(art,"add",badge,side*.16,Color.WHITE)
