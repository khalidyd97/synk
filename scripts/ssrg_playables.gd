extends Control
const ScreenStyle = preload("res://scripts/screen_style.gd")
const Action = preload("res://scripts/settings_action.gd")
const Levels = preload("res://scripts/chart_levels.gd")
const SkdAudio = preload("res://scripts/ssrg_skd_audio.gd")
const SkdResult = preload("res://scripts/ssrg_skd_result.gd")
const UiIcons = preload("res://scripts/ui_icons.gd")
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
#   Song select is laid out like SuperStar KANGDANIEL's (SelectMusicScene, docs/ssrg-song-select-vs-skd.md),
#   built from SKD's own sprites (assets/ssrg_ui/skd) and fonts (assets/fonts/skd) on SKD's 1136x640
#   canvas, scaled like its CanvasScaler (Expand: the smaller of width/1136 and height/640):
#   - the top bar: profile, nickname (the SYNK sign-in name, or "SuperStar" and the game) and the ≡
#     menu, which holds SYNK's own controls (speed, note size, AUTO, search, shuffle, song options,
#     add songs, settings, log out);
#   - top left: the sort button (opens the sort list) and SYNK's Groups mode; the favourites heart
#     and the « jump-to-first arrow on the left edge; the X close button at the top right;
#   - the fixed purple stage, the shelf of album-coloured cards, Easy / Normal / Hard beside it;
#   - the bottom: record block (world record "-", my record), member-card block (the song's cover),
#     score strip and the pink Start.
#   ADD SONGS offers the import wizard or a scan; the scan reads the ssrg folder on the phone's storage:
#   ssrg/<GAME>/seq (charts), ssrg/<GAME>/music and ssrg/<GAME>/background, one game per folder. Songs play on the player's regular SYNK highway.

# SKD's look: sprites cropped from its Unity export, fonts copied from Resources/fonts.
const SKD_UI = "res://assets/ssrg_ui/skd/"
const SKD_FONTS = "res://assets/fonts/skd/"
const CANVAS = Vector2(1136.0,640.0)
const PINK = Color(1,.145,.647)            # Difficult circle_line / circle and their titles
const PLUM = Color(.443,.075,.413)         # START text &2268
# A game pack can bring its own colours for these (SsrgGameArt.color); SKD's are the built-in ones.
func pink() -> Color: return SsrgGameArt.color("accent",PINK)
func plum() -> Color: return SsrgGameArt.color("start_text",PLUM)
const HEART_TINT = Color(1,.788,.941)      # SelectMusicItem Heart/Image
const DIFFICULTY_KEYS = [4,7,13]
const DIFFICULTY_NAMES = {4: "Easy", 7: "Normal", 13: "Hard"}
const STAR_SPRITES = {4: "star_easy", 7: "star_normal", 13: "star_hard"}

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
var import_button: Button
var import_panel: Control
var import_wizard:Control
# Short messages ("Loading…", import results) shown as a toast over the screen.
# Panels opened over the song list (the ≡ menu, list popups, the import window) draw above the raised
# selected card (z 1) and the difficulty buttons, whatever their order in the tree.
const OVERLAY_Z = 10
var status_label: Label
var status_shown = ""
var status_time = 0.0
var stats_text = ""
var speed_label: Label
var note_size_button: Button
# Speed goes from 1.0 to 10.0 in steps of 0.1; holding − or + keeps stepping.
const SPEED_STEP = 0.1
var speed_held_step = 0.0
var speed_held_time = 0.0
var search: LineEdit
var game_filter = ""
# The sort list (SKD's sort button opens it; it does not cycle). Names as shown on the button.
const SORTS = ["GAME", "TITLE", "ARTIST", "NEWEST", "BEST", "PLAYED", "PLAYS"]
const SORT_NAMES = {"GAME": "Game Order", "TITLE": "Title", "ARTIST": "Artist", "NEWEST": "Recently Added", "BEST": "Best Score", "PLAYED": "Last Played", "PLAYS": "Play Count"}
var sort_mode = "GAME"
var sort_button: Button
var favorites: Array = []
# The selected song's preview: the whole song from 30%, looping, at the music volume.
var preview_player: AudioStreamPlayer
var preview_delay = -1.0
var preview_id = ""
# The preview's audio is read on a worker thread so tapping a song never stalls the screen.
var preview_loader = -1
var preview_loaded: AudioStream
var preview_fade: Tween
# LOG OUT for the game-wide sign-in (app_login.gd); in the ≡ menu, shown only when that sign-in is on.
var logout_button: Button
# With hundreds of songs the list must stay cheap: chart details are read once per song and
# kept, and picking a song only restyles two rows instead of rebuilding the list.
var chart_cache: Dictionary = {}
var rows: Dictionary = {}   # song id -> {"row": Button, "slot", "star", "stars", "frame", "detail", "count"}
# Rows still to add; the list is built a few dozen rows per frame.
var row_queue: Array = []
const ROWS_PER_FRAME = 12
var song_list: HBoxContainer

func fit(control: Control, rect: Rect2) -> void:
	control.anchor_left = rect.position.x; control.anchor_top = rect.position.y; control.anchor_right = rect.end.x; control.anchor_bottom = rect.end.y
	control.offset_left = 0; control.offset_top = 0; control.offset_right = 0; control.offset_bottom = 0

# SKD's song select (SelectMusicScene, 1136x640 canvas): 214x312 cards every 246 px; the chosen
# card grows to 1.12x in 0.083 s and is centred by a 0.1 s linear tween; a sort change slides the
# cards in one by one from 1500 px over 0.42 s. Swipes glide, then brake (song_list_scroll.gd skd_braking).
const CARD_RATIO = 214.0/312.0
const CARD_GAP_RATIO = 32.0/312.0
const CARD_SELECTED_SCALE = 1.12
const GROUPS = "\u0001groups"   # game_filter for the group -> album -> songs view
var group_level = ""   # chosen group in the GROUPS view; empty shows every group
var crumb_button: Button
var add_button: Button
# A small menu opened from a button (sort list, song options, add songs), closed by tapping outside it.
var menu_layer: Control
var carousel: ScrollContainer
var backdrop: TextureRect
var padding_bars: Array = []
var stage_clip: Control
var stage_video: VideoStreamPlayer
var stage_video_path = ""
var empty_label: Label
# Shown when no SSRG songs are imported yet: an illustration and the two ways to add songs.
var empty_state: Control
# SKD's Left and Right containers (they slide in on entry) and the per-selection pieces.
var left_side: Control
var right_side: Control
var detail: Control
var touch_lock: Control
var options_panel: Control
var start_sweep: TextureRect
var start_sweep_clip: Control
var sweep_clock = 0.0
var laid_out_unit = 0.0
# Horizontal drag on the carousel: a press that moves is a scroll, not a card tap.
var carousel_press = false
var carousel_dragged = false
var carousel_tween: Tween
var carousel_drag:Node
var selected_id = ""
var selected_variant = ""
var delete_armed = 0.0
var delete_button: Button
# Song whose row delete button was tapped once (a second tap within a few seconds deletes it).
var row_armed_id = ""
var pending: Dictionary = {}
var launch_at = -1.0
# The run started from this screen: its best score is kept when the results appear.
var running: Dictionary = {}
# motion-2: cards slide in one by one after entry or a sort change, once the shelf is laid out.
var slide_pending = false
var slide_queued = false
var cards_wait = 0
var center_pending = false
var lock_until = 0.0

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

# SYNK UI sprites (assets/ssrg_ui) are still used by the import wizard and the empty state.
var ui_cache: Dictionary = {}
func ui(name: String) -> Texture2D:
	if not ui_cache.has(name): ui_cache[name] = load("res://assets/ssrg_ui/"+name+".png")
	return ui_cache[name]

# SKD's sprites (assets/ssrg_ui/skd) and fonts (assets/fonts/skd), loaded on first use.
func skd(name: String) -> Texture2D:
	var key = "skd/"+name
	if not ui_cache.has(key): ui_cache[key] = load(SKD_UI+name+".png")
	return ui_cache[key]

var font_cache: Dictionary = {}
func skd_font(name: String) -> Font:
	var unified = SsrgGameArt.font(name)
	if unified != null: return unified
	if not font_cache.has(name): font_cache[name] = load(SKD_FONTS+name)
	return font_cache[name]
# NotoSansCJKsc-DemiLight: SKD's card titles, sort and nickname text; NotoSans-Bold: difficulty
# titles; IF_Std_Lt: record scores; ChakraPetch-Bold: Start.
func font_title() -> Font: return skd_font("NotoSansCJKsc-DemiLight.otf")
func font_bold() -> Font: return skd_font("NotoSans-Bold.ttf")
func font_record() -> Font: return skd_font("IF_Std_Lt.ttf")
func font_start() -> Font: return skd_font("ChakraPetch-Bold.ttf")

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

# Group emblems are drawn in plain white, whatever their own colours.
var white_mark_material: ShaderMaterial
func white_mark() -> ShaderMaterial:
	if white_mark_material == null:
		var shader = Shader.new(); shader.code = "shader_type canvas_item;\nvoid fragment(){ COLOR = vec4(1.0, 1.0, 1.0, texture(TEXTURE, UV).a * COLOR.a); }"
		white_mark_material = ShaderMaterial.new(); white_mark_material.shader = shader
	return white_mark_material

# --- SKD canvas helpers ------------------------------------------------------------------
func page_size() -> Vector2:
	var page = song_page.size if song_page != null and song_page.size.x > 0 else size
	return page if page.x > 0 and page.y > 0 else Vector2(1600,720)

# One SKD canvas pixel in screen pixels (CanvasScaler ScaleWithScreenSize, Expand, 1136x640).
func unit() -> float:
	var page = page_size()
	return minf(page.x/CANVAS.x,page.y/CANVAS.y)

# The shelf's centre line: SKD's Left/Right containers and the cards sit on the canvas centre.
func center_y() -> float: return page_size().y*.5

func put(node: Control, parent: Node, rect: Rect2) -> Control:
	if node.get_parent() == null: parent.add_child(node)
	node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	node.position = rect.position; node.size = rect.size
	if node is Control and not node is BaseButton and not node is LineEdit: node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node

func sprite(parent: Node, name: String, rect: Rect2, tint: Color = Color.WHITE, keep_aspect: bool = false) -> TextureRect:
	var rect_node = TextureRect.new(); rect_node.texture = skd(name); rect_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if keep_aspect else TextureRect.STRETCH_SCALE
	rect_node.modulate = tint
	put(rect_node,parent,rect)
	return rect_node

# A 9-slice sprite drawn at SKD's scale: its borders grow with the canvas like Unity's sliced Image.
# margins are left, top, right, bottom in sprite pixels.
func nine(parent: Node, name: String, rect: Rect2, margins: Array, tint: Color = Color.WHITE) -> NinePatchRect:
	var u = unit()
	var patch = NinePatchRect.new(); patch.texture = skd(name); patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	patch.patch_margin_left = margins[0]; patch.patch_margin_top = margins[1]; patch.patch_margin_right = margins[2]; patch.patch_margin_bottom = margins[3]
	patch.modulate = tint
	parent.add_child(patch); patch.set_anchors_preset(Control.PRESET_TOP_LEFT)
	patch.position = rect.position; patch.size = rect.size/u; patch.scale = Vector2(u,u)
	return patch

# SKD's "background" pill (192x54, borders 26 and 32) drawn smaller than its borders: Unity shrinks
# the borders to fit, so a 46x46 pill becomes a ring. Drawn here at the smallest size that keeps its
# borders whole, then scaled down to the rect.
func capsule(parent: Node, rect: Rect2) -> NinePatchRect:
	var patch = NinePatchRect.new(); patch.texture = skd("pill_background"); patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	patch.patch_margin_left = 26; patch.patch_margin_right = 32
	parent.add_child(patch); patch.set_anchors_preset(Control.PRESET_TOP_LEFT)
	patch.position = rect.position; patch.size = Vector2(58,54); patch.scale = rect.size/Vector2(58,54)
	return patch

func block(parent: Node, rect: Rect2, color: Color) -> ColorRect:
	var fill = ColorRect.new(); fill.color = color
	put(fill,parent,rect)
	return fill

func skd_label(parent: Node, value: String, rect: Rect2, font: Font, font_px: float, color: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label = Label.new(); label.text = value
	label.add_theme_font_override("font",font); label.add_theme_font_size_override("font_size",maxi(6,roundi(font_px)))
	label.add_theme_color_override("font_color",color)
	label.horizontal_alignment = align; label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_OFF; label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	put(label,parent,rect)
	return label

# An invisible button over an SKD sprite group (SKD's TouchArea objects).
func touch(parent: Node, rect: Rect2, callback: Callable) -> Button:
	var button = Button.new(); button.focus_mode = Control.FOCUS_NONE; button.flat = true
	for state in ["normal","hover","pressed","focus","disabled"]: button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	put(button,parent,rect)
	button.pressed.connect(func():
		if not touch_locked(): callback.call())
	return button

func touch_locked() -> bool: return Time.get_ticks_msec() < lock_until

# --- SYNK's flat song list ---------------------------------------------------------------
# The default look (tools/ui_source/song_list, hand-written SVGs rendered to assets/ssrg/song_list by
# tools/render_ui_svgs.gd), matching the pause menu: dark surfaces, a coral accent, amber stars and Inter Tight
# text. The settings' "SYNK look" switch (the song list and the result screen) turns it off to show each game's own art (SKD's layout).
const FLAT_ART = "res://assets/ssrg/song_list/"
const FLAT_TEXT = Color("fff1dc")
const FLAT_MUTED = Color(1.0,0.945,0.863,.55)
const FLAT_CORAL = Color("ff6b3d")
const FLAT_CORAL_DOWN = Color("e85a2e")
const FLAT_AMBER = Color("ffc36b")
const FLAT_DARK = Color("0e0c10")
const FLAT_SURFACE = Color("1d1a1f")
func flat() -> bool: return str(game.prefs.get_value("ssrg","list_look","synk")) != "game"
func set_flat(on: bool) -> void:
	game.prefs.set_value("ssrg","list_look","synk" if on else "game"); game.prefs.save("user://preferences.cfg")
	update_stage_video(); refresh_songs()
func flat_tex(name: String) -> Texture2D:
	var key = "flat/"+name
	if not ui_cache.has(key): ui_cache[key] = load(FLAT_ART+name+".png")
	return ui_cache[key]
func flat_pic(parent: Node, name: String, rect: Rect2, tint: Color = Color.WHITE) -> TextureRect:
	var node = TextureRect.new(); node.texture = flat_tex(name); node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE; node.modulate = tint
	put(node,parent,rect)
	return node
# Inter Tight at a weight, with letter spacing in em of the size it is drawn at.
var inter_cache: Dictionary = {}
func inter(weight: int, px: float = 0.0, spacing_em: float = 0.0) -> Font:
	var spacing = roundi(px*spacing_em)
	var key = "%d|%d" % [weight,spacing]
	if not inter_cache.has(key):
		var font = FontVariation.new(); font.base_font = load("res://assets/fonts/InterTight-Variable.ttf")
		font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):weight}
		font.spacing_glyph = spacing
		inter_cache[key] = font
	return inter_cache[key]
func flat_label(parent: Node, value: String, rect: Rect2, weight: int, px: float, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, spacing_em: float = 0.0) -> Label:
	return skd_label(parent,value,rect,inter(weight,px,spacing_em),px,color,align)
# A touch area drawn with a picture, and its pressed picture when there is one.
func flat_button(parent: Node, rect: Rect2, picture: String, callback: Callable, pressed_picture: String = "") -> Button:
	var button = touch(parent,rect,callback); button.flat = false
	for state in ["normal","hover","pressed","disabled"]:
		var style = StyleBoxTexture.new()
		style.texture = flat_tex(pressed_picture if state == "pressed" and not pressed_picture.is_empty() else picture)
		if state == "pressed" and pressed_picture.is_empty(): style.modulate_color = Color(.85,.85,.85)
		button.add_theme_stylebox_override(state,style)
	return button
# A round icon button (icon_button at 66 px, a full finger on a phone) with a 32 px line icon, centred in rect.
func flat_icon_button(parent: Node, rect: Rect2, icon: String, callback: Callable, tint: Color = Color.WHITE) -> Button:
	var u = unit()
	var button = flat_button(parent,Rect2(rect.get_center()-Vector2(33,33)*u,Vector2(66,66)*u),"icon_button",callback,"icon_button_pressed")
	flat_pic(button,icon,Rect2(Vector2(17,17)*u,Vector2(32,32)*u),tint)
	return button
# A picture clipped to a rounded rectangle (covers, member slots, the profile picture).
# A popup's shade (the sort menu, SSRG settings): it runs past the safe area to every edge of the display, so
# the notch and home-bar strips dim too. node sits in a layer that fills the page.
func cover_screen(node: Control) -> void:
	var e = edge_bleed()
	node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	node.position = -Vector2(e.x,e.z); node.size = page_size()+Vector2(e.x+e.y,e.z+e.w)

func rounded_clip(parent: Node, rect: Rect2, radius: float) -> Panel:
	var holder = Panel.new(); put(holder,parent,rect); holder.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	holder.add_theme_stylebox_override("panel",box(Color.WHITE,Color(0,0,0,0),roundi(radius)))
	return holder

func lock_touch(seconds: float) -> void:
	lock_until = maxi(lock_until,Time.get_ticks_msec()+roundi(seconds*1000.0))

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	DirAccess.make_dir_recursive_absolute(CARD_ART_DIR)
	# layout-1: the stage clip SKD opens in SetDifficult (VideoControl.Open(SelectMusic)): one looping clip per
	# difficulty (video_easy / video_normal / video_hard, 12.6 s, 1136x640). Each game brings its own in a game
	# pack (tools/make_game_pack.py, the Games tile's Pack button); without one the purple still shows.
	backdrop = TextureRect.new(); place(backdrop,self,0,0,1,1); backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.texture = skd("select_stage"); backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	stage_clip = Control.new(); place(stage_clip,self,0,0,1,1); stage_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE; stage_clip.clip_contents = true
	stage_video = VideoStreamPlayer.new(); stage_clip.add_child(stage_video); stage_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_video.expand = true; stage_video.loop = true; stage_video.volume_db = -80.0
	stage_clip.resized.connect(fit_stage_video)
	visibility_changed.connect(update_stage_video)
	# SKD dims what lies outside its padded canvas (paddingBG: black at 0.35); here, outside the safe area.
	for side in 2:
		var bar = ColorRect.new(); add_child(bar); bar.color = Color(0,0,0,.353); bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		padding_bars.append(bar)
	safe_content=game.safe_parent("SafeSsrgControls",self)
	song_page=Control.new();safe_content.add_child(song_page);song_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	song_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The song list has SKD's own entrance (motion-1, motion-2): SYNK's screen cascade
	# (UiMotion.cascade) leaves it alone.
	song_page.set_meta("interface_life_decoration",true)
	song_page.visible = false

	# The shelf: one album card per song, scrolling sideways across the whole width (layout-10).
	carousel = ScrollContainer.new(); place(carousel,self,0,.2,1,.8)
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
	song_list.add_theme_constant_override("separation",32)
	empty_label = text(self,"",.1,.4,.9,.6,17,MUTED); empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# SKD's Left and Right containers: the edge shadows and the controls that slide in on entry.
	for i in 2:
		var side = Control.new(); song_page.add_child(side); side.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		side.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Above the raised selected card (z 1), so a card at either edge never hides these controls.
		side.z_index = 2
		if i == 0: left_side = side
		else: right_side = side
	# The top bar and the bottom blocks; rebuilt for each selection (no fade: they update in place).
	detail = Control.new(); song_page.add_child(detail); detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); detail.mouse_filter = Control.MOUSE_FILTER_IGNORE

	empty_state = Control.new(); place(empty_state,self,.1,.16,.9,.92); empty_state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art = Control.new(); place(art,empty_state,.3,0,.7,.42); art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(func(): draw_empty_art(art))
	var heading = text(empty_state,"No SSRG songs yet",0,.44,1,.56,30,TEXT); heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint = text(empty_state,"Add .ssrg files or a folder of charts." + "\n" + "Songs with only some levels import too.",0,.56,1,.72,23,MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action(empty_state,"+  ADD SONGS",.2,.78,.49,.92,open_import,"primary")
	action(empty_state,"SCAN FOR SONGS",.51,.78,.8,.92,scan_phone,"large")
	empty_state.visible = false

	build_options_panel()
	# SKD's TouchLock: blocks taps while the entry or sort animation runs.
	touch_lock = Control.new(); song_page.add_child(touch_lock); touch_lock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch_lock.mouse_filter = Control.MOUSE_FILTER_STOP; touch_lock.visible = false
	# Rotations and window changes re-lay the screen for the new shape.
	song_page.resized.connect(func():
		if not song_page.visible: return
		# An open popup's shade keeps covering the whole display after a rotation.
		for popup in [menu_layer,ssrg_settings]:
			if popup and is_instance_valid(popup) and popup.get_child_count() > 0: cover_screen(popup.get_child(0))
		layout_page()
		if absf(unit()-laid_out_unit) > .01 and not selected_game.is_empty(): refresh_songs()
		else: refresh_detail())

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
	# enter-leave-1: Start fades the screen to black over 0.5 s before the run opens.
	# Toast for short messages (SKD's ShowToastMessage), above both pages.
	status_label = Label.new(); safe_content.add_child(status_label); status_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE; status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var toast = StyleBoxFlat.new(); toast.bg_color = SsrgGameArt.tint("panel",Color(0.031,0.035,0.082,.88)); toast.set_corner_radius_all(6)
	toast.content_margin_left = 18; toast.content_margin_right = 18; toast.content_margin_top = 8; toast.content_margin_bottom = 8
	status_label.add_theme_stylebox_override("normal",toast); status_label.add_theme_font_size_override("font_size",17)
	status_label.modulate.a = 0.0; status_label.visible = false
	status_label.set_meta("interface_life_decoration",true)  # its own fade; screen entrances leave it alone
	preview_player = AudioStreamPlayer.new(); add_child(preview_player); preview_player.volume_db = preview_db()
	# preview-4: SKD's preview loops (BgmPlayer.Play(..., loop=true)): start again from the same point.
	preview_player.finished.connect(func():
		if visible and song_page.visible and preview_id == selected_id and preview_enabled() and pending.is_empty(): play_preview())
	var stored = game.prefs.get_value("ssrg","favorites",[])
	favorites = stored if stored is Array else []
	sort_mode = str(game.prefs.get_value("ssrg","sort","GAME"))
	if sort_mode not in SORTS: sort_mode = "GAME"
	refresh_staged(); refresh_speed()
	games_page=preload("res://scripts/ssrg_games.gd").new();games_page.host=self;safe_content.add_child(games_page);games_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_content.move_child(status_label,safe_content.get_child_count()-1)

func build_import_panel() -> void:
	import_wizard=preload("res://scripts/ssrg_import_wizard.gd").new();import_wizard.host=self
	place(import_wizard,self,0,0,1,1);import_panel=import_wizard
	# Above the raised song card (z 1) and the status toast.
	import_wizard.z_index=OVERLAY_Z

# The game a run started from: leaving its result or pause screen returns to that game's song list.
var return_game = ""

func open() -> void:
	pending = {}; delete_armed = 0; launch_at = -1.0
	visible = true
	logout_button.visible = game.app_login != null and game.app_login.required()
	if return_game.is_empty(): show_games()
	else:
		var back_to = return_game; return_game = ""
		games_page.hide(); open_game(back_to)

func show_games() -> void:
	close_menu();close_options();close_ssrg_settings();stop_preview();carousel_drag.stop()
	if import_wizard.job.busy():return
	save_last_song()
	import_wizard.hide();song_page.hide();games_page.show();games_page.refresh()
	selected_game=""
	for bar in padding_bars: bar.visible = false

func open_game(id:String) -> void:
	update_stage_video.call_deferred()
	selected_game=preload("res://scripts/ssrg_game_catalog.gd").normalize(id)
	# The game's own art (game pack) for its song list, songs and results.
	SsrgGameArt.apply(selected_game)
	game_filter=selected_game;group_level="";search.clear()
	# input-2: the last selected song (SKD's SelectedMusicCode), on the one global difficulty (input-1).
	selected_id=str(game.prefs.get_value("ssrg_last_song",selected_game,""))
	selected_variant=""
	games_page.hide();song_page.show()
	layout_page()
	slide_pending = true
	if not keep_shelf(): refresh_songs()
	play_intro()

func back() -> void:
	if ssrg_settings and is_instance_valid(ssrg_settings): close_ssrg_settings()
	elif import_wizard.visible:
		if not import_wizard.job.busy():import_wizard.hide()
	elif menu_layer != null and is_instance_valid(menu_layer): close_menu()
	elif song_page.visible:
		# input-3: ignored while the entry or sort animation holds the touch lock; plays CANCEL.
		if touch_locked(): return
		SkdAudio.play(self,"cancel")
		show_games()
	else:close()

func close() -> void:
	close_menu();close_options();close_ssrg_settings();stop_preview();save_last_song()
	visible = false
	game.close_ssrg_playables()

func log_out() -> void:
	stop_preview()
	close()
	if game.app_login: game.app_login.sign_out()

func save_last_song() -> void:
	if selected_game.is_empty() or selected_id.is_empty() or browsing_groups(): return
	if str(game.prefs.get_value("ssrg_last_song",selected_game,"")) == selected_id: return
	game.prefs.set_value("ssrg_last_song",selected_game,selected_id); game.prefs.save("user://preferences.cfg")

# --- Layout ------------------------------------------------------------------------------
# Places the shelf for the current shape: the cards sit on the canvas centre line, the scroller
# spans the whole width (cards run under the edge shadows) and leaves room for the 1.12x card
# and its reflection.
func layout_page() -> void:
	var u = unit(); var page = page_size(); var cy = center_y()
	carousel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# Full screen: the shelf runs under the side insets to the screen edges (cards keep their spots).
	var edges = edge_bleed()
	carousel.position = Vector2(-edges.x,cy-200.0*u); carousel.size = Vector2(page.x+edges.x+edges.y,436.0*u)
	empty_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	empty_label.position = Vector2(page.x*.1,cy-40.0*u); empty_label.size = Vector2(page.x*.8,80.0*u)
	# paddingBG: dim whatever lies outside the safe area.
	var inner = song_page.get_global_rect(); var outer = get_global_rect()
	padding_bars[0].position = Vector2.ZERO; padding_bars[0].size = Vector2(maxf(0.0,inner.position.x-outer.position.x),outer.size.y)
	padding_bars[1].position = Vector2(inner.end.x-outer.position.x,0); padding_bars[1].size = Vector2(maxf(0.0,outer.end.x-inner.end.x),outer.size.y)
	# SYNK shows the song list full screen: no paddingBG dimming beside the safe area.
	for bar in padding_bars: bar.visible = false
	status_label.position = Vector2(page.x*.2,cy+150.0*u); status_label.size = Vector2(page.x*.6,0)
	status_label.add_theme_font_size_override("font_size",roundi(17.0*u))

# Card height: SKD's 312 of its 640 canvas (layout-27).
func card_height() -> float: return roundf(312.0*unit())
func card_width() -> float: return roundf(214.0*unit())
# Where a card's top sits inside the shelf (the card's centre is the canvas centre line).
func card_top() -> float: return roundf(200.0*unit()-156.0*unit())

# Blank space at each end of the shelf (SKD pads 590 px) so the first and last cards can be centred.
func shelf_spacer() -> Control:
	var spacer = Control.new(); spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Only the right column's width: the list stops with the last card beside the circles, never on empty space.
	spacer.custom_minimum_size.x = maxf(0.0,roundf(108.0*unit())+edge_bleed().y-roundf(32.0*unit()))
	return spacer

# The shelf's first spot: a card's left edge sits just right of the « arrow, at SKD's 99 canvas px.
func first_spot() -> float: return roundf(99.0*unit())+edge_bleed().x

# Screen pixels beyond the page (the safe area) on each side: x left, y right, z top, w bottom. The bars
# and the shelf reach into them so the screen fills the display; buttons and text stay inside the page.
func edge_bleed() -> Vector4:
	if song_page == null or not is_instance_valid(song_page) or not song_page.is_inside_tree(): return Vector4.ZERO
	var inner = song_page.get_global_rect(); var outer = get_global_rect()
	return Vector4(maxf(0.0,inner.position.x-outer.position.x),maxf(0.0,outer.end.x-inner.end.x),maxf(0.0,inner.position.y-outer.position.y),maxf(0.0,outer.end.y-inner.end.y))

# The leading spacer: with the shelf scrolled to the start, the first card sits in the first spot.
func lead_spacer() -> Control:
	var spacer = Control.new(); spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.custom_minimum_size.x = maxf(0.0,first_spot()-roundf(32.0*unit()))
	return spacer

# --- Sort, favourites, shuffle, preview ----------------------------------------------
# layout-13: SKD's sort button opens a list of sorts (OnApplySort plays no sound).
func open_sort_menu() -> void:
	var items: Array = []
	for mode in SORTS:
		var chosen = mode
		items.append([("✓  " if mode == sort_mode else "     ")+str(SORT_NAMES[mode]),func(): apply_sort(chosen)])
	open_menu(sort_button,items,true)

func apply_sort(mode: String) -> void:
	sort_mode = mode
	game.prefs.set_value("ssrg","sort",sort_mode); game.prefs.save("user://preferences.cfg")
	slide_pending = true
	refresh_songs()

func best_score(id: String) -> int:
	var top = -1
	for count in [4,7,13]: top = maxi(top, int(best(id,Levels.key(count)).get("score",-1)))
	return top

func play_count(id: String) -> int: return int(game.prefs.get_value("ssrg_plays",id,0))

func sort_key(song: Dictionary) -> Array:
	match sort_mode:
		"TITLE": return [str(song.title).to_lower()]
		"ARTIST": return [str(song.get("artist","")).to_lower(), str(song.title).to_lower()]
		"NEWEST": return [-float(song.get("added",0)), str(song.title).to_lower()]
		"BEST": return [-best_score(str(song.id)), str(song.title).to_lower()]
		"PLAYED": return [-float(game.prefs.get_value("ssrg_played_at",str(song.id),0.0)), str(song.title).to_lower()]
		"PLAYS": return [-play_count(str(song.id)), str(song.title).to_lower()]
	return [category(song), str(song.title).to_lower()]

func is_favorite(id: String) -> bool: return id in favorites

func toggle_favorite(id: String) -> void:
	var on = not id in favorites
	if on: favorites.append(id)
	else: favorites.erase(id)
	# sound-5: HEART_ON when turned on, CANCEL when turned off.
	SkdAudio.play(self,"heart_on" if on else "cancel")
	game.prefs.set_value("ssrg","favorites",favorites); game.prefs.save("user://preferences.cfg")
	if rows.has(id) and is_instance_valid(rows[id].star):
		rows[id].star.queue_redraw(); heart_pulse(rows[id].star,on)
	if game_filter == STAR: refresh_songs()
	else: refresh_stats(); refresh_detail()

# motion-5: SKD's BtnEffectHeart_On / _Off clips on a copy of the heart.
func heart_pulse(heart: Control, on: bool) -> void:
	var u = unit()
	var pulse = TextureRect.new(); heart.add_child(pulse); pulse.texture = skd("heart_full")
	pulse.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pulse.stretch_mode = TextureRect.STRETCH_SCALE; pulse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pulse.size = Vector2(26,22)*u; pulse.position = heart.size*.5-pulse.size*.5; pulse.pivot_offset = pulse.size*.5
	var tween = pulse.create_tween()
	if on:
		pulse.scale = Vector2.ONE*2.0; pulse.modulate = Color(1,1,1,1)
		tween.tween_property(pulse,"scale",Vector2.ONE*2.1,.1167)
		tween.tween_property(pulse,"scale",Vector2.ONE,.1333)
		tween.parallel().tween_property(pulse,"modulate:a",0.0,.4167).from(1.0)
	else:
		pulse.scale = Vector2.ONE; pulse.modulate = Color(0,0,0,0)
		tween.set_parallel(true)
		tween.tween_property(pulse,"scale",Vector2.ONE*2.2,.15)
		tween.tween_property(pulse,"modulate:a",.5,.15)
		tween.chain().tween_property(pulse,"scale",Vector2.ONE*2.6,.2833)
		tween.parallel().tween_property(pulse,"modulate:a",0.0,.2833)
	tween.finished.connect(pulse.queue_free)

# layout-12: SKD's favourite heart beside the shelf switches between every song and the favourites.
func toggle_favourite_filter() -> void:
	if game_filter == STAR:
		SkdAudio.play(self,"cancel")
		game_filter = selected_game
	else:
		var have = ssrg_songs().any(func(s): return category(s)==selected_game and is_favorite(str(s.id)))
		# layout-26: SKD never shows an empty list; it keeps the list and shows a toast instead.
		if not have:
			status_label.text = "No favourites yet. Tap the heart on a song."
			return
		SkdAudio.play(self,"heart_on")
		game_filter = STAR
	group_level = ""
	slide_pending = true
	refresh_songs()

# Groups, and back to the songs. The groups open at the one holding the chosen song, its card marked as
# the chosen one; the songs come back at that song.
func toggle_groups() -> void:
	SkdAudio.play(self,"select")
	game_filter = selected_game if game_filter == GROUPS else GROUPS
	group_level = ""
	slide_pending = true
	refresh_songs()

func shuffle() -> void:
	if browsing_groups(): return
	var pool = shown_songs()
	if pool.size() < 2: return
	var pick = pool[randi() % pool.size()]
	while str(pick.id) == selected_id: pick = pool[randi() % pool.size()]
	select_song(str(pick.id))

func preview_enabled() -> bool: return bool(game.prefs.get_value("ssrg","preview",true))

func toggle_preview() -> void:
	game.prefs.set_value("ssrg","preview",not preview_enabled()); game.prefs.save("user://preferences.cfg")
	if preview_enabled(): schedule_preview()
	else: stop_preview()
	refresh_detail()

# preview-3: SKD plays the preview at full BGM volume (1.0); here that is SYNK's music volume.
func preview_db() -> float:
	var level = 1.0
	if game and game.menu_music: level = float(game.menu_music.volume)
	return linear_to_db(maxf(level,.0001))

func stop_preview() -> void:
	preview_delay = -1.0
	if preview_fade: preview_fade.kill(); preview_fade = null
	if preview_player: preview_player.stop(); preview_player.volume_db = preview_db()

# preview-2: a short debounce stays (deliberate): decoding a whole song while scrolling is costly.
func schedule_preview() -> void:
	stop_preview()
	if preview_enabled() and visible and song_page.visible and not selected_id.is_empty() and not browsing_groups(): preview_delay = .45

func start_preview() -> void:
	var song: Dictionary = game.song_entry_for_id(selected_id)
	if song.is_empty() or not visible or str(song.get("file","")).is_empty(): return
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
	if id == selected_id and preview_enabled() and visible and pending.is_empty(): play_preview()
	elif preview_enabled() and visible and pending.is_empty(): start_preview()

func play_preview() -> void:
	var length = preview_player.stream.get_length()
	preview_player.volume_db = preview_db()
	preview_player.play(minf(length*.3, maxf(0.0,length-12.0)))

func refresh_stats() -> void:
	var songs = shown_songs() if not selected_game.is_empty() else ssrg_songs()
	var shown_ids = {}
	for song in songs: shown_ids[str(song.id)] = true
	var liked = favorites.filter(func(id): return shown_ids.has(id)).size()
	stats_text = "%d song%s  ·  %d favourite%s" % [songs.size(),"" if songs.size()==1 else "s",liked,"" if liked==1 else "s"]
	if search_stats and is_instance_valid(search_stats): search_stats.text = stats_text

# --- SSRG songs ------------------------------------------------------------------------
func ssrg_songs() -> Array:
	return game.library.songs.filter(func(s): return s.has("ssrg"))

func charts_for(id: String) -> Array:
	# [{keys, variant}] (plus notes, density and bpm when known) for each saved key count, fewest keys first.
	if chart_cache.has(id): return chart_cache[id]
	# Songs imported by this version carry a summary, so the chart files need not be read.
	var entry: Dictionary = game.song_entry_for_id(id)
	if entry.get("ssrg_charts") is Array and not entry.ssrg_charts.is_empty():
		chart_cache[id] = entry.ssrg_charts; return chart_cache[id]
	# Imported songs list their key counts (song.ssrg); the list only needs which difficulties exist,
	# so their chart files are not opened and parsed here (about 30 ms a song on a phone).
	if entry.get("ssrg") is Array and not entry.ssrg.is_empty():
		var listed: Array = []
		for count in [4,7,13]:
			if count in entry.ssrg.map(func(k): return int(k)) and FileAccess.file_exists(Levels.chart_path(id,Levels.key(count))):
				listed.append({"keys":count,"variant":Levels.key(count)})
		if not listed.is_empty():
			chart_cache[id] = listed; return listed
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

# input-1: one difficulty for every song (SKD's GameControl.SelectedDifficult, saved as "cfg_dif").
# The stage clip covers the screen (the clips are 1136x640) and follows the chosen difficulty; it plays
# only while the song list is on screen.
func fit_stage_video() -> void:
	if stage_video == null: return
	var area = stage_clip.size; var clip = Vector2(1136,640)
	var scale = maxf(area.x/clip.x,area.y/clip.y)
	stage_video.size = clip*scale; stage_video.position = (area-clip*scale)*.5

func update_stage_video() -> void:
	if stage_video == null: return
	if not is_visible_in_tree():
		if stage_video.is_playing(): stage_video.stop()
		return
	var path = preload("res://scripts/ssrg_game_catalog.gd").stage_video(selected_game,difficulty())
	# The flat look has its own quiet background (background.svg) and no stage clip.
	backdrop.texture = flat_tex("background") if flat() else skd("select_stage")
	if flat(): path = ""
	stage_clip.visible = not path.is_empty()
	if path.is_empty():
		if stage_video.is_playing(): stage_video.stop()
		stage_video_path = ""; return
	if path != stage_video_path:
		var stream: VideoStream
		if path.begins_with("res://"):
			stream = load(path)  # the built-in SYNK gold backgrounds
		else:
			stream = VideoStreamTheora.new()
			stream.file = path
		stage_video.stream = stream; stage_video_path = path
		stage_video.play()
	elif not stage_video.is_playing(): stage_video.play()
	fit_stage_video()

func difficulty() -> int:
	var keys = int(game.prefs.get_value("ssrg","difficulty",13))
	return keys if keys in DIFFICULTY_KEYS else 13

# The chart a song plays on the chosen difficulty: that key count, or the nearest one it has
# (the stored choice is not changed).
func chart_for(id: String) -> Dictionary:
	var charts = charts_for(id)
	if charts.is_empty(): return {}
	var want = difficulty(); var pick: Dictionary = charts[0]
	for chart in charts:
		var keys = int(chart.keys)
		if keys == want: return chart
		if absi(keys-want) < absi(int(pick.keys)-want) or (absi(keys-want) == absi(int(pick.keys)-want) and keys > int(pick.keys)): pick = chart
	return pick

func set_difficulty(keys: int) -> void:
	if touch_locked(): return
	# sound-2: EASY, NORMAL and HARD all play SKD's SELECT (easy.a.bytes).
	SkdAudio.play(self,"select")
	if keys == difficulty(): return
	game.prefs.set_value("ssrg","difficulty",keys); game.prefs.save("user://preferences.cfg")
	update_stage_video()
	# layout-5: every card's stars follow the chosen difficulty; the list is not slid in again.
	if browsing_groups(): refresh_songs(); return
	for id in rows:
		if is_instance_valid(rows[id].get("stars")): rows[id].stars.queue_redraw()
	refresh_detail()

# The song shelf set aside while groups are shown (Groups toggle, a group opened), put back as it was when
# the same songs come back in the same order: {"ids": Array, "slots": Array, "rows": Dictionary, "unit": float}.
var stashed_shelf: Dictionary = {}

func drop_stashed_shelf() -> void:
	for slot in stashed_shelf.get("slots",[]):
		if is_instance_valid(slot) and slot.get_parent() == null: trash.append(slot)
	stashed_shelf = {}

func refresh_songs() -> void:
	if carousel_drag:carousel_drag.stop()
	if carousel_tween:carousel_tween.kill()
	# A song shelf (not groups) is kept aside instead of freed: the Groups toggle and back is then instant.
	var shelf_slots = song_list.get_children().filter(func(child): return child.has_meta("song_id"))
	if not shelf_slots.is_empty() and row_queue.is_empty():
		drop_stashed_shelf()
		for slot in shelf_slots:
			if slot.get_child_count() > 0 and slot.get_child(0).has_meta("slide"):
				var slide_tween: Tween = slot.get_child(0).get_meta("slide")
				if slide_tween: slide_tween.kill()
				# A stopped slide leaves the card where it was; the kept shelf comes back with it in place.
				slot.get_child(0).position.x = 0.0
			song_list.remove_child(slot)
		stashed_shelf = {"ids":shelf_slots.map(func(slot): return str(slot.get_meta("song_id"))),"slots":shelf_slots,"rows":rows.duplicate(),"unit":unit()}
	for child in song_list.get_children():
		# A card still sliding in stops first, so its tween never runs on a freed card.
		if child.get_child_count() > 0 and child.get_child(0).has_meta("slide"):
			var slide: Tween = child.get_child(0).get_meta("slide")
			if slide: slide.kill()
			child.get_child(0).position.x = 0.0
		song_list.remove_child(child); trash.append(child)
	# Cards built but not yet on the shelf (group cards are built up front) are freed too.
	for item in row_queue:
		if item is Node: item.queue_free()
	rows.clear(); row_queue.clear(); group_art_cache.clear()
	laid_out_unit = unit()
	song_list.add_theme_constant_override("separation",roundi(32.0*unit()))
	song_list.add_child(lead_spacer())
	var listed = shelf_songs()
	var songs: Array = listed[0]; var matching: Array = listed[1]
	if not songs.any(func(s): return str(s.id)==selected_id): selected_id = str(songs[0].id) if not songs.is_empty() else ""
	var shown = 0
	if browsing_groups():
		for entry in group_entries(matching):
			shown += 1
			var slot = group_card(entry); row_queue.append(slot)
			if entry.songs.any(func(song): return str(song.id) == selected_id): mark_group_card(slot.get_child(0),roundf(216.0*unit()),card_height())
		center_pending = true
	else:
		# Every song gets a light slot at once, so the shelf has its full width and can centre the
		# chosen song straight away; a slot's card (cover, blur, title) is built only when it comes
		# near the view (build_near_cards), so a folder of hundreds of songs opens without stalling.
		var wanted = matching.map(func(song): return str(song.id))
		if not stashed_shelf.is_empty() and stashed_shelf.ids == wanted and absf(float(stashed_shelf.unit)-unit()) < .01:
			# The same songs in the same order: the set-aside shelf goes back, built cards and all.
			for slot in stashed_shelf.slots: song_list.add_child(slot)
			rows = stashed_shelf.rows
			for id in rows.keys():
				if is_instance_valid(rows[id].get("row")): style_row(rows[id].row,id == selected_id)
			stashed_shelf = {}; shown = wanted.size()
		else:
			drop_stashed_shelf()
			for song in matching:
				shown += 1
				var slot = card_slot(str(song.id),card_width()); slot.set_meta("song",song)
				song_list.add_child(slot)
		center_pending = true
	cards_wait = 1
	row_queue.append(shelf_spacer())
	empty_state.visible = songs.is_empty() and game_filter not in [STAR,GROUPS]
	carousel.visible = not empty_state.visible
	empty_label.text = "" if shown > 0 or empty_state.visible else ("No favourites yet. Tap the heart on a song." if game_filter == STAR else "No songs match your search.")
	carousel.scroll_horizontal = 0
	if browsing_groups(): slide_pending = slide_pending and shown > 0
	# A grid with nothing selectable (groups) slides in as soon as its first cards are laid out.
	if shown == 0: slide_pending = false
	refresh_detail(); refresh_stats()

# The shelf's songs in order: [every song in the filter, sorted; those also matching the search].
func shelf_songs() -> Array:
	var query = search.text.strip_edges().to_lower()
	# Grouped by game folder, A to Z, then by title; a heading starts each game.
	var songs = ssrg_songs().filter(func(x): return in_filter(x))
	# Each song's sort key is worked out once (not on every comparison: hundreds of songs meant
	# thousands of key builds per sort).
	var keyed: Array = songs.map(func(song): return [sort_key(song),song])
	keyed.sort_custom(func(a, b): return a[0] < b[0])
	songs = keyed.map(func(pair): return pair[1])
	var matching: Array = []
	for song in songs:
		var haystack = " ".join([str(song.title),str(song.get("artist","")),str(song.get("album",""))]).to_lower()
		if not query.is_empty() and not haystack.contains(query): continue
		matching.append(song)
	return [songs,matching]

# The list is kept between visits: opening it again, or coming back from a song, rebuilds it only when its
# songs or their order changed (new or deleted songs, another sort order, a record that moves a song in a
# score or play sort). Otherwise the built shelf stays as it was; only the selection, play counts and
# stars are brought up to date. Returns true when the shelf was kept.
func keep_shelf() -> bool:
	if browsing_groups() or not row_queue.is_empty() or abs(unit()-laid_out_unit) > .01: return false
	var shown: Array = []
	for slot in song_list.get_children():
		if slot.has_meta("song_id"): shown.append(str(slot.get_meta("song_id")))
	var wanted: Array = shelf_songs()[1].map(func(song): return str(song.id))
	if shown.is_empty() or shown != wanted: return false
	if not selected_id in wanted: selected_id = wanted[0]
	for id in rows.keys():
		if not is_instance_valid(rows[id].get("row")): continue
		style_row(rows[id].row,id == selected_id)
		if is_instance_valid(rows[id].get("count")): rows[id].count.text = str(play_count(id))
		if is_instance_valid(rows[id].get("stars")): rows[id].stars.queue_redraw()
	center_selected(false); refresh_detail(); refresh_stats()
	return true

func in_filter(song: Dictionary) -> bool:
	if not selected_game.is_empty() and category(song)!=selected_game:return false
	if game_filter.is_empty(): return true
	if game_filter == STAR: return is_favorite(str(song.id))
	if game_filter == GROUPS:
		if not group_level.is_empty() and group_of(song) != group_level: return false
		return true
	return category(song) == game_filter

# The songs the list currently shows (filter and search applied).
func shown_songs() -> Array:
	var query = search.text.strip_edges().to_lower()
	return ssrg_songs().filter(func(x):
		var haystack = " ".join([str(x.title),str(x.get("artist","")),str(x.get("album",""))]).to_lower()
		return in_filter(x) and (query.is_empty() or haystack.contains(query)))

# The game folder a song was scanned from; songs added with + FILES go under IMPORTED.
# Normalising a game name walks the catalogue's aliases; the list asks for hundreds of songs at a
# time (filter, sort, stats), so each raw name's answer is remembered.
var category_memo: Dictionary = {}
func category(song: Dictionary) -> String:
	var raw = str(song.get("ssrg_game",song.get("album","IMPORTED")))
	if not category_memo.has(raw): category_memo[raw] = preload("res://scripts/ssrg_game_catalog.gd").category(song)
	return category_memo[raw]

# --- Cards -------------------------------------------------------------------------------
# layout-2: SKD tints each card with its album's bgColor and writes the title in its fontColor.
# SKD's colour table is not available, so the colour comes from the cover: the average of its
# border pixels, darkened 15%; the ink is white or black by luminance. Cached per song.
var card_color_cache: Dictionary = {}

# A card's cover pieces - fill and ink colours, cropped art and its blur - kept per song. Saved covers
# are read and processed on a worker thread from the image file (no GPU readback on the main
# thread); card_art_ready starts that work and says whether the pieces are there yet.
var card_art_cache: Dictionary = {}
var art_jobs: Dictionary = {}
var art_results: Dictionary = {}
var art_mutex := Mutex.new()
const ART_BLUR = preload("res://scripts/gaussian_blur.gd")

# Cover pieces kept for at most this many songs (the cards near the screen); older ones are let go.
const ART_CACHE_SIZE = 48
# Covers prepared at once; cards on screen may always start one.
const ART_JOBS_NEAR = 4
var art_used: Array = []
# Blurs of shared pictures (the placeholder art), by texture.
var shared_blur: Dictionary = {}
var shared_fill: Dictionary = {}

func card_art_ready(id: String, start: bool = true) -> bool:
	if card_art_cache.has(id): return true
	if art_jobs.has(id):
		if not WorkerThreadPool.is_task_completed(art_jobs[id]): return false
		WorkerThreadPool.wait_for_task_completion(art_jobs[id]); art_jobs.erase(id)
		art_mutex.lock(); var result = art_results.get(id); art_results.erase(id); art_mutex.unlock()
		if result is Dictionary: store_card_art(id,result)
		else: make_card_art(id)
		return true
	if game.has_custom_cover(id) and not game.song_cover_textures.has(id):
		if not start: return false
		var path = ProjectSettings.globalize_path(game.cover_path(id))
		var saved = ProjectSettings.globalize_path(CARD_ART_DIR.path_join(id.sha1_text().left(20)))
		art_jobs[id] = WorkerThreadPool.add_task(func():
			var result = prepare_card_art(path,saved)
			art_mutex.lock(); art_results[id] = result; art_mutex.unlock())
		return false
	make_card_art(id)
	return true

# Processed covers are saved here (card-size art, its blur and colour), so each cover is worked out once:
# <song hash>_<cover file's modified time>_art.png / _blur.png / .json. A changed cover gets a new time.
const CARD_ART_DIR = "user://ssrg_card_art"
const CARD_ART_SIDE = 360

# Worker thread: the saved cover's border colour, its crop to visible pixels, and the crop's blur, read
# from the saved copy when there is one (saved_base: the song's path prefix in CARD_ART_DIR).
static func prepare_card_art(path: String, saved_base: String = "") -> Variant:
	var stamp = "%s_%d" % [saved_base,FileAccess.get_modified_time(path)]
	if not saved_base.is_empty() and FileAccess.file_exists(stamp+".json"):
		var fill_info = JSON.parse_string(FileAccess.get_file_as_string(stamp+".json"))
		var art_image = Image.load_from_file(stamp+"_art.png") if FileAccess.file_exists(stamp+"_art.png") else null
		var blur_image = Image.load_from_file(stamp+"_blur.png") if FileAccess.file_exists(stamp+"_blur.png") else null
		if fill_info is Array and fill_info.size() >= 3 and art_image and blur_image:
			return {"art":art_image,"blur":blur_image,"fill":Color(fill_info[0],fill_info[1],fill_info[2])}
	var cover = Image.new()
	if cover.load(path) != OK or cover.is_empty(): return null
	if cover.is_compressed(): cover.decompress()
	var small = cover.duplicate(); small.convert(Image.FORMAT_RGBA8); small.resize(16,16,Image.INTERPOLATE_BILINEAR)
	var total = Color(0,0,0,0); var count = 0
	for y in 16:
		for x in 16:
			if x in [0,1,14,15] or y in [0,1,14,15]:
				var pixel = small.get_pixel(x,y)
				if pixel.a > .5: total += pixel; count += 1
	var fill = Color(total.r/count,total.g/count,total.b/count) if count > 0 else Color(0.1,0.1,0.12)
	var trimmed: Image = null
	var used = cover.get_used_rect()
	if used.size.x > 8 and used.size.y > 8 and (used.size.x < cover.get_width()*.97 or used.size.y < cover.get_height()*.97):
		trimmed = cover.get_region(used)
	var art: Image = trimmed if trimmed else cover
	var blur: Image = ART_BLUR.of_image(art,20,2.6)
	# Card size is enough for the card (and keeps memory down); the full cover stays on disk.
	if maxi(art.get_width(),art.get_height()) > CARD_ART_SIDE:
		art = art.duplicate()
		var scale = float(CARD_ART_SIDE)/maxi(art.get_width(),art.get_height())
		art.resize(maxi(1,roundi(art.get_width()*scale)),maxi(1,roundi(art.get_height()*scale)),Image.INTERPOLATE_LANCZOS)
	if not saved_base.is_empty():
		# The song's older saved copies (an earlier cover) go first.
		var folder = saved_base.get_base_dir(); var prefix = saved_base.get_file()+"_"
		for old in DirAccess.get_files_at(folder):
			if old.begins_with(prefix): DirAccess.remove_absolute(folder.path_join(old))
		art.save_png(stamp+"_art.png"); blur.save_png(stamp+"_blur.png")
		var out = FileAccess.open(stamp+".json",FileAccess.WRITE)
		if out: out.store_string(JSON.stringify([fill.r,fill.g,fill.b])); out.close()
	return {"art":art,"blur":blur,"fill":fill}

func store_card_art(id: String, result: Dictionary) -> void:
	# The card keeps its own textures (not the game's shared cover cache), so letting it go frees them.
	var art: Texture2D = ImageTexture.create_from_image(result.art)
	var fill: Color = result.fill
	fill = Color(fill.r*.85,fill.g*.85,fill.b*.85,1.0)
	var ink = Color.WHITE if fill.get_luminance() < .6 else Color(0.05,0.05,0.06)
	card_color_cache[id] = [fill,ink]
	card_art_cache[id] = {"art":art,"blur":ImageTexture.create_from_image(result.blur),"tint":Color.WHITE}
	remember_art(id)

# Most recently used last; beyond ART_CACHE_SIZE the oldest pieces not on a built card are dropped.
func remember_art(id: String) -> void:
	art_used.erase(id); art_used.append(id)
	var index = 0
	while art_used.size() > ART_CACHE_SIZE and index < art_used.size():
		var old = str(art_used[index])
		if old != selected_id and not (rows.has(old) and is_instance_valid(rows[old].row)):
			art_used.remove_at(index); card_art_cache.erase(old); card_color_cache.erase(old)
		else: index += 1

# Main thread: covers already loaded, and the shared placeholder art.
func make_card_art(id: String) -> void:
	card_colors(id)
	var texture = game.cover_texture_for_id(id)
	var trimmed = trimmed_art(texture)
	# Songs without their own cover share one placeholder picture: blur it once, not once per song.
	var blur: Texture2D = null
	if trimmed:
		var key = trimmed.get_instance_id()
		if not shared_blur.has(key): shared_blur[key] = ART_BLUR.of(trimmed,20,2.6)
		blur = shared_blur[key]
		if game.has_custom_cover(id): shared_blur.erase(key)
	card_art_cache[id] = {"art":trimmed,"blur":blur,"tint":Color.WHITE if game.has_custom_cover(id) else game.cover_tint_for_id(id)}
	remember_art(id)

func card_colors(id: String) -> Array:
	if card_color_cache.has(id): return card_color_cache[id]
	var fill = Color(0.1,0.1,0.12)
	var texture: Texture2D = game.cover_texture_for_id(id)
	# A shared picture (the placeholder) is read back and averaged once, then only tinted per song.
	var shared_key = texture.get_instance_id() if texture and not game.has_custom_cover(id) else 0
	var image: Image = null
	if shared_key != 0 and shared_fill.has(shared_key): fill = shared_fill[shared_key]
	else: image = texture.get_image() if texture else null
	if image and not image.is_empty():
		image = image.duplicate()
		if image.is_compressed(): image.decompress()
		image.convert(Image.FORMAT_RGBA8); image.resize(16,16,Image.INTERPOLATE_BILINEAR)
		var total = Color(0,0,0,0); var count = 0
		for y in 16:
			for x in 16:
				if x in [0,1,14,15] or y in [0,1,14,15]:
					var pixel = image.get_pixel(x,y)
					if pixel.a > .5: total += pixel; count += 1
		if count > 0: fill = Color(total.r/count,total.g/count,total.b/count)
		if shared_key != 0: shared_fill[shared_key] = fill
	if shared_key != 0: fill *= game.cover_tint_for_id(id)
	fill = Color(fill.r*.85,fill.g*.85,fill.b*.85,1.0)
	var ink = Color.WHITE if fill.get_luminance() < .6 else Color(0.05,0.05,0.06)
	card_color_cache[id] = [fill,ink]
	return card_color_cache[id]

# Puts album art in a card's window: trimmed to its visible pixels, fitted whole, over a blurred,
# slightly darkened copy of itself that fills the rest of the window (portrait, landscape or padded art).
func set_card_art(art: TextureRect, texture: Texture2D, tint: Color = Color.WHITE) -> void:
	var trimmed = trimmed_art(texture)
	art.texture = trimmed; art.modulate = tint
	var blur: TextureRect = art.get_meta("blur")
	blur.texture = preload("res://scripts/gaussian_blur.gd").of(trimmed,20,2.6) if trimmed else null
	blur.modulate = Color(tint.r*.72,tint.g*.72,tint.b*.72); blur.visible = true

# The art window: a square clip holding the art (fitted) over a blurred copy that fills it.
func art_window(parent: Control, rect: Rect2) -> TextureRect:
	var window = Control.new(); put(window,parent,rect); window.clip_contents = true
	var blur = TextureRect.new(); blur.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; blur.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	window.add_child(blur); blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art = TextureRect.new(); art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	window.add_child(art); art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_meta("blur",blur)
	return art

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

# A shelf slot: the HBox lays out a plain slot as tall as the shelf; the card inside it can grow
# when chosen (a container would reset a direct child's scale every time it sorts).
func card_slot(id: String, width: float) -> Control:
	var slot = Control.new(); slot.custom_minimum_size = Vector2(width,carousel.size.y); slot.size_flags_vertical = Control.SIZE_FILL
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not id.is_empty(): slot.set_meta("song_id",id)
	return slot

func card_button(slot: Control, width: float, height: float) -> Button:
	var card = Button.new(); slot.add_child(card); card.position = Vector2(0,card_top()); card.size = Vector2(width,height); card.focus_mode = Control.FOCUS_NONE
	card.pivot_offset = Vector2(width,height)*.5
	for state in ["normal","hover","pressed","focus","disabled"]: card.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	# motion-2: a card added while the slide is pending waits off to the right.
	if slide_pending: card.position.x = 1500.0*unit()
	return card

# One shelf card, laid out like SKD's AlbumItem inside SelectMusicItem (214x312, in canvas px):
# Box (black 0.5), Fill (album colour, top 262), album art 187x187 inset 52 above the centre,
# the title (FlowTitle, 184x38 at -74), the heart with the play count at (-84,-131), the three
# stars at (40,-131) in the chosen difficulty's colour, the 1 px Line, the reflection below; the
# selected card adds the cyan Frame and the magnifier (BtnDetail).
func song_row(song: Dictionary) -> Control:
	var slot = card_slot(str(song.id),card_width())
	build_card(slot,song)
	return slot

# Builds a song's card inside its shelf slot.
func build_card(slot: Control, song: Dictionary) -> void:
	slot.remove_meta("song"); slot.set_meta("song_data",song)
	var id = str(song.id); var u = unit()
	var width = card_width(); var height = card_height()
	var card = card_button(slot,width,height); card.set_meta("song_id",id)
	card.pressed.connect(func():
		if carousel_dragged or touch_locked(): return
		# sound-1: OnSelect plays SELECT on every card tap, even on the selected card.
		SkdAudio.play(self,"select")
		if id != selected_id: select_song(id))
	if flat(): build_flat_card(card,slot,song,width,height); return
	var colors = card_colors(id)
	block(card,Rect2(Vector2.ZERO,Vector2(width,height)),Color(0,0,0,.502))
	block(card,Rect2(Vector2.ZERO,Vector2(width,262.0*u)),colors[0])
	var side = 256.0*.73*u
	var art = art_window(card,Rect2(Vector2((width-side)*.5,(156.0-52.0)*u-side*.5),Vector2(side,side)))
	if not card_art_cache.has(id): make_card_art(id)
	var pieces: Dictionary = card_art_cache[id]
	art.texture = pieces.art; art.modulate = pieces.tint
	var blur: TextureRect = art.get_meta("blur")
	blur.texture = pieces.blur; blur.visible = true
	blur.modulate = Color(pieces.tint.r*.72,pieces.tint.g*.72,pieces.tint.b*.72)
	version_tag(card,str(song.title),Rect2(Vector2((width-side)*.5,(156.0-52.0)*u-side*.5),Vector2(side,side)),float(song.get("length",0.0)))
	marquee_title(card,str(song.title),Vector2(15.0*u,211.0*u),Vector2(184.0*u,38.0*u),20.0*u,colors[1])
	# The heart (36 px ring, 26x22 heart, 70 px touch) and the play count beside it (layout-4).
	var heart = Button.new(); card.add_child(heart); heart.focus_mode = Control.FOCUS_NONE; heart.flat = true
	heart.position = Vector2(23.0*u-35.0*u,287.0*u-35.0*u); heart.size = Vector2(70,70)*u; heart.tooltip_text = "Favourite"
	for state in ["normal","hover","pressed","focus"]: heart.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	heart.draw.connect(func():
		var c = heart.size*.5
		heart.draw_texture_rect(skd("heart_ring"),Rect2(c-Vector2(18,18)*u,Vector2(36,36)*u),false)
		var on = is_favorite(id)
		heart.draw_texture_rect(skd("heart_full" if on else "heart_empty"),Rect2(c-Vector2(13,12)*u,Vector2(26,22)*u),false,HEART_TINT if on else Color.WHITE))
	heart.pressed.connect(func():
		if carousel_dragged or touch_locked(): return
		toggle_favorite(id))
	var count = skd_label(card,str(play_count(id)),Rect2(Vector2(41.6*u,280.0*u),Vector2(48.0*u,30.0*u)),font_title(),17.0*u,Color.WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	count.add_theme_color_override("font_shadow_color",Color(0,0,0,.5)); count.add_theme_constant_override("shadow_offset_x",1); count.add_theme_constant_override("shadow_offset_y",1)
	# Stars: the empty strip (116x38), then up to three filled stars from the right (stars[0] is at +39).
	var stars = Control.new(); put(stars,card,Rect2(Vector2(89.0*u,268.0*u),Vector2(116.0*u,38.0*u)))
	stars.draw.connect(func():
		stars.draw_texture_rect(skd("star_empty"),Rect2(Vector2.ZERO,stars.size),false)
		var keys = int(chart_for(id).get("keys",difficulty()))
		var earned = star_count(id,difficulty())
		# GetAlbumItemViewData (0xC0551C): difficulty 3 (rainbow star_3) once the chart has an
		# all-SUPER-PERFECT clear (IsAllSuperPerfectCleared, 0xC05650); UpdateStar (0x1283024) then shows
		# starCount stars of that sprite.
		var sprite_name = "star_prism" if star_prism(id,difficulty()) else STAR_SPRITES.get(keys,"star_hard")
		for i in earned:
			var center = Vector2(stars.size.x*.5+(39.0-39.0*i)*u,stars.size.y*.5)
			stars.draw_texture_rect(skd(sprite_name),Rect2(center-Vector2(19,19)*u,Vector2(38,38)*u),false))
	nine(card,"card_line",Rect2(Vector2(-2.5,-2.5)*u,Vector2(219,317)*u),[10,10,10,10],Color(1,1,1,.627))
	var frame = nine(card,"card_frame_selected",Rect2(Vector2(0,-1.5)*u,Vector2(214,315)*u),[22,22,22,30])
	frame.visible = false; frame.modulate.a = 0.0
	# layout-7: the magnifier on the selected card opens the song's details (OnInfo plays SELECT).
	var info = Button.new(); card.add_child(info); info.focus_mode = Control.FOCUS_NONE; info.flat = true; info.visible = false
	info.position = Vector2(164.0*u,142.0*u); info.size = Vector2(50,50)*u; info.tooltip_text = "Song details"
	for state in ["normal","hover","pressed","focus"]: info.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	info.draw.connect(func(): info.draw_texture_rect(skd("detail_button"),Rect2(info.size*.5-Vector2(27,28)*u,Vector2(54,57)*u),false))
	info.pressed.connect(func():
		if carousel_dragged or touch_locked(): return
		SkdAudio.play(self,"select"); open_song_menu(id,info))
	# layout-8: SKD's reflection sprite (219x36 at alpha 0.47) under the card; it scales with the card.
	sprite(card,"card_reflection",Rect2(Vector2(-2.5*u,320.0*u),Vector2(219,36)*u),Color(1,1,1,.471))
	rows[id] = {"row":card,"trash":null,"star":heart,"slot":slot,"stars":stars,"frame":frame,"detail":info,"count":count}
	style_row(card,id == selected_id)

# The flat card (song_card, 212x312 drawn at the card's size): the cover in its rounded window with the
# section tag (card_tag), the title, the heart and play count, and amber stars over the drawn-in outlines. The
# selected card grows 1.12x (as song_card_selected) and shows song_card_frame (the coral edge and bar) and the
# preview button, which opens the song's details.
func build_flat_card(card: Button, slot: Control, song: Dictionary, width: float, height: float) -> void:
	var id = str(song.id); var u = unit()
	var k = Vector2(width/212.0,height/312.0)
	flat_pic(card,"song_card",Rect2(Vector2.ZERO,Vector2(width,height)))
	var cover_rect = Rect2(Vector2(12,12)*k,Vector2(188,188)*k)
	var window = rounded_clip(card,cover_rect,14.0*u)
	var art = art_window(window,Rect2(Vector2.ZERO,cover_rect.size))
	if not card_art_cache.has(id): make_card_art(id)
	var pieces: Dictionary = card_art_cache[id]
	art.texture = pieces.art; art.modulate = pieces.tint
	var blur: TextureRect = art.get_meta("blur")
	blur.texture = pieces.blur; blur.visible = true
	blur.modulate = Color(pieces.tint.r*.72,pieces.tint.g*.72,pieces.tint.b*.72)
	version_tag(card,str(song.title),cover_rect,float(song.get("length",0.0)),true)
	marquee_title(card,str(song.title),Vector2(14.0*k.x,214.0*k.y),Vector2(184.0*k.x,36.0*k.y),17.0*u,FLAT_TEXT,inter(700))
	# The heart: its outline is drawn in (18 px at 12,273); a favourite fills it coral. 60 px touch.
	var heart = Button.new(); card.add_child(heart); heart.focus_mode = Control.FOCUS_NONE; heart.flat = true
	heart.position = Vector2(21,282)*k-Vector2(30,30)*u; heart.size = Vector2(60,60)*u; heart.tooltip_text = "Favourite"
	for state in ["normal","hover","pressed","focus"]: heart.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	heart.draw.connect(func():
		if is_favorite(id): heart.draw_texture_rect(flat_tex("icon_heart_filled"),Rect2(heart.size*.5-Vector2(9,9)*u,Vector2(18,18)*u),false,FLAT_CORAL))
	heart.pressed.connect(func():
		if carousel_dragged or touch_locked(): return
		toggle_favorite(id))
	var count = flat_label(card,str(play_count(id)),Rect2(Vector2(36,270)*k,Vector2(60,24)*k),500,16.5*u,FLAT_MUTED)
	# Stars: filled amber from the left over the three drawn-in outlines (18 px at 136 / 158 / 180, 273); a chart
	# cleared all SUPER PERFECT shows them coral.
	var stars = Control.new(); put(stars,card,Rect2(Vector2(136,273)*k,Vector2(62,18)*k))
	stars.draw.connect(func():
		var earned = star_count(id,difficulty())
		var tint = FLAT_CORAL if star_prism(id,difficulty()) else Color.WHITE
		for i in earned:
			stars.draw_texture_rect(flat_tex("star_filled"),Rect2(Vector2(22.0*i*k.x,0),Vector2(18,18)*k),false,tint))
	var frame = flat_pic(card,"song_card_frame",Rect2(Vector2.ZERO,Vector2(width,height)))
	frame.visible = false; frame.modulate.a = 0.0
	var info = Button.new(); card.add_child(info); info.focus_mode = Control.FOCUS_NONE; info.flat = true; info.visible = false
	info.position = Vector2(130,130)*k; info.size = Vector2(66,66)*k.x; info.tooltip_text = "Song details"
	for state in ["normal","hover","focus"]: info.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	var press = StyleBoxEmpty.new(); info.add_theme_stylebox_override("pressed",press)
	info.draw.connect(func(): info.draw_texture_rect(flat_tex("preview_button"),Rect2(Vector2.ZERO,info.size),false,Color(.88,.88,.88) if info.button_pressed else Color.WHITE))
	info.pressed.connect(func():
		if carousel_dragged or touch_locked(): return
		SkdAudio.play(self,"select"); open_song_menu(id,info))
	rows[id] = {"row":card,"trash":null,"star":heart,"slot":slot,"stars":stars,"frame":frame,"detail":info,"count":count}
	style_row(card,id == selected_id)

# Builds the cards of slots in or near the visible shelf: those on screen first (up to
# `in_view` a frame), then one just outside it. Returns true when every slot on screen has its card.
func build_near_cards(in_view: int, nearby: int) -> bool:
	var left = float(carousel.scroll_horizontal); var right = left+carousel.size.x
	var margin = 2.0*card_width()
	var on_screen: Array = []; var close: Array = []
	for slot in song_list.get_children():
		if not slot.has_meta("song"): continue
		var a = slot.position.x; var b = a+slot.size.x
		if b > left and a < right: on_screen.append(slot)
		elif b > left-margin and a < right+margin: close.append(slot)
	var centre = (left+right)*.5
	var nearest = func(x: Control, y: Control): return absf(x.position.x-centre) < absf(y.position.x-centre)
	on_screen.sort_custom(nearest); close.sort_custom(nearest)
	# card_art_ready also starts the cover work for every slot in reach, so it runs ahead in the background.
	var built = 0; var waiting = 0
	for slot in on_screen:
		if built < in_view and card_art_ready(str(slot.get_meta("song_id"))):
			build_card(slot,slot.get_meta("song")); built += 1
		else: waiting += 1
	built = 0
	for slot in close:
		# Off-screen cards only start cover work while few are running, so a fast swipe does not queue
		# a cover for every card it passes.
		if built < nearby and card_art_ready(str(slot.get_meta("song_id")),art_jobs.size() < ART_JOBS_NEAR):
			build_card(slot,slot.get_meta("song")); built += 1
	release_far_cards(left,right)
	return waiting == 0

# Cards more than RELEASE_SCREENS shelf widths away are let go (nodes, title marquee and all) and built
# again when the shelf comes back near; a long list then costs the same as a short one.
const RELEASE_SCREENS = 2.0
func release_far_cards(left: float, right: float) -> void:
	var reach = carousel.size.x*RELEASE_SCREENS
	var released = 0
	for slot in song_list.get_children():
		if released >= 6: return
		if slot.has_meta("song") or not slot.has_meta("song_data") or slot.get_child_count() == 0: continue
		var id = str(slot.get_meta("song_id",""))
		if id == selected_id: continue
		var a = slot.position.x; var b = a+slot.size.x
		if b > left-reach and a < right+reach: continue
		for child in slot.get_children(): slot.remove_child(child); child.queue_free()
		slot.set_meta("song",slot.get_meta("song_data"))
		if rows.has(id) and rows[id].get("slot") == slot: rows.erase(id)
		released += 1

# layout-9: SKD shows a white version tag at the top right of every card's art ("Verse 1", "full").
# SuperStar games name only the extra cuts: "Mad [Verse 2]", "Lies [Full]", "Breakthrough (Full Version)".
# A plain title is the game's standard first-verse cut (YG: every plain song runs 66-143 s, every
# [Full] 164-250 s), so it says "Verse 1"; a plain song longer than FULL_LENGTH is a full track.
const FULL_LENGTH = 155.0
func version_text(title: String, length: float = 0.0) -> String:
	var found = RegEx.create_from_string("[\\[(]\\s*(Full(?:\\s*Ver(?:sion|\\.)?)?|Verse\\s*\\d)\\s*[\\])]\\s*$").search(title.strip_edges())
	if found:
		var value = found.get_string(1)
		if value.to_lower().begins_with("full"): return "full"
		return "Verse " + value.right(1)
	return "full" if length >= FULL_LENGTH else "Verse 1"

func version_tag(parent: Control, title: String, art: Rect2, length: float = 0.0, flat_look: bool = false) -> void:
	var u = unit()
	var tag = Label.new(); tag.text = version_text(title,length)
	tag.add_theme_font_override("font",font_bold()); tag.add_theme_font_size_override("font_size",roundi(10.5*u))
	tag.add_theme_color_override("font_color",Color(0.05,0.05,0.06))
	if flat_look:
		# card_tag: an amber pill (20 px) with the tag in dark capitals, 8 px in from the cover's top left.
		tag.text = tag.text.to_upper()
		tag.add_theme_font_override("font",inter(800,9.5*u,.08)); tag.add_theme_font_size_override("font_size",roundi(9.5*u))
		tag.add_theme_color_override("font_color",FLAT_DARK)
		# card_tag's pill (amber at 90%, fully round) at the tag's own width.
		var amber = StyleBoxFlat.new(); amber.bg_color = Color(FLAT_AMBER,.9); amber.set_corner_radius_all(roundi(10.0*u))
		amber.content_margin_left = 9.0*u; amber.content_margin_right = 9.0*u; amber.content_margin_top = 0; amber.content_margin_bottom = 0
		tag.add_theme_stylebox_override("normal",amber); tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		parent.add_child(tag)
		tag.position = art.position+Vector2(8,8)*u; tag.size = Vector2(tag.get_minimum_size().x,20.0*u)
		return
	var pill = StyleBoxFlat.new(); pill.bg_color = Color.WHITE; pill.set_corner_radius_all(roundi(7.0*u))
	pill.content_margin_left = 7.0*u; pill.content_margin_right = 7.0*u; pill.content_margin_top = 0; pill.content_margin_bottom = 0
	tag.add_theme_stylebox_override("normal",pill); tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(tag)
	var width = tag.get_minimum_size().x
	tag.position = Vector2(art.end.x-4.0*u-width,art.position.y+4.0*u); tag.size = Vector2(width,15.0*u)

# A card title that fits sits centred; a longer one scrolls past like SKD's FlowTitle (40 canvas px
# a second, motion-7), pausing at the start.
func marquee_title(parent: Control, value: String, at: Vector2, box_size: Vector2, font_px: float, color: Color, title_font: Font = null) -> void:
	var clip = Control.new(); parent.add_child(clip); clip.position = at; clip.size = box_size
	clip.clip_contents = true; clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font: Font = title_font if title_font else font_title(); var font_size = maxi(8,roundi(font_px))
	var width = font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var fits = width <= box_size.x
	var strip = Control.new(); clip.add_child(strip); strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gap = box_size.x*.4
	for i in (1 if fits else 2):
		var label = Label.new(); strip.add_child(label); label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.text = value; label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font",font)
		label.add_theme_font_size_override("font_size",font_size); label.add_theme_color_override("font_color",color)
		if fits:
			label.position = Vector2.ZERO; label.size = box_size; label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			label.position = Vector2(i*(width+gap),0); label.size = Vector2(width+2,box_size.y)
	if fits: return
	var travel = width+gap
	var ticker = strip.create_tween().set_loops()
	ticker.tween_interval(1.0)
	ticker.tween_property(strip,"position:x",-travel,travel/(40.0*unit())).from(0.0)

# layout-5: the song's stars on one difficulty (AlbumItemView.UpdateStar(starCount, difficult)): the best
# SKD star count saved with the record (ssrg_skd_result.gd star_count, the result screen's rule). Records
# saved before that field fall back to SS three, S two, any other clear one.
func star_record(id: String, keys: int) -> Dictionary:
	if keys == 0: keys = difficulty()
	var chart = chart_for(id) if keys == difficulty() else {}
	if chart.is_empty():
		for c in charts_for(id):
			if int(c.keys) == keys: chart = c
	if chart.is_empty(): return {}
	return best(id,str(chart.variant))

func star_count(id: String, keys: int = 0) -> int:
	var record = star_record(id,keys)
	if record.has("stars"): return int(record.stars)
	var rank = str(record.get("rank",""))
	if rank.is_empty(): return 0
	return 3 if rank == "SS" else (2 if rank == "S" else 1)

# The chart's best is an all-SUPER-PERFECT clear (older records: 100 % accuracy).
func star_prism(id: String, keys: int = 0) -> bool:
	var record = star_record(id,keys)
	if record.has("prism"): return bool(record.prism)
	return not record.is_empty() and float(record.get("accuracy",0.0)) >= 100.0

# --- Groups view: group (artist) -> songs ----------------------------------
func group_of(song: Dictionary) -> String:
	var value = str(song.get("artist","")).strip_edges()
	return value if not value.is_empty() else "Unknown artist"

func album_of(song: Dictionary) -> String:
	var value = str(song.get("album","")).strip_edges()
	return value if not value.is_empty() else "Singles"

# The shelf shows group or album cards rather than songs.
func browsing_groups() -> bool:
	return game_filter == GROUPS and group_level.is_empty()

# One entry per group, A to Z, with the songs it holds.
func group_entries(songs: Array) -> Array:
	var buckets = {}
	for song in songs:
		var key = group_of(song)
		if not buckets.has(key): buckets[key] = []
		buckets[key].append(song)
	var keys = buckets.keys(); keys.sort_custom(func(a, b): return str(a).naturalnocasecmp_to(str(b)) < 0)
	var entries: Array = []
	for key in keys:
		entries.append({"name":key,"songs":buckets[key]})
	return entries

# The shelf slot of the group holding the chosen song, or null.
func chosen_group_slot() -> Control:
	var key = group_of(game.song_entry_for_id(selected_id)) if not selected_id.is_empty() else ""
	for slot in song_list.get_children():
		if slot.has_meta("group") and str(slot.get_meta("group")) == key: return slot
	return null

# The chosen song's group card stands out as the chosen song's card does: larger, in the accent frame.
func mark_group_card(card: Button, width: float, height: float) -> void:
	var u = unit(); card.z_index = 1; card.scale = Vector2.ONE*CARD_SELECTED_SCALE
	var frame = Panel.new(); frame.name = "ChosenGroup"; put(frame,card,Rect2(Vector2.ZERO,Vector2(width,height))); frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style = box(Color(0,0,0,0),FLAT_CORAL if flat() else pink(),roundi((20.0 if flat() else 4.0)*u)); style.set_border_width_all(maxi(2,roundi(3.0*u)))
	frame.add_theme_stylebox_override("panel",style)

func open_group(key: String) -> void:
	# sound-6: opening a group plays SELECT.
	SkdAudio.play(self,"select")
	group_level = key
	# The chosen song stays chosen in its own group; another group opens at its first song.
	if group_of(game.song_entry_for_id(selected_id)) != key: selected_id = ""
	refresh_songs()

func group_back() -> void:
	# sound-6: closing a group plays CANCEL.
	SkdAudio.play(self,"cancel")
	group_level = ""
	refresh_songs()   # at the group just left: its song is still the chosen one

# The group's emblem or photo saved by the importer (groups/<key>_<kind>.png), or null.
var group_art_cache: Dictionary = {}
func group_art(song: Dictionary, kind: String) -> Texture2D:
	var path = game.library.root_path.path_join("groups/"+preload("res://scripts/ssrg_import_transaction.gd").group_key(category(song),group_of(song))+"_"+kind+".png")
	if group_art_cache.has(path): return group_art_cache[path]
	var image = Image.load_from_file(ProjectSettings.globalize_path(path)) if FileAccess.file_exists(path) else null
	group_art_cache[path] = ImageTexture.create_from_image(image) if image else null
	return group_art_cache[path]

# A group or album card in the style of SKD's closed group header (SelectMusicFoldingClose, 216x312):
# the album_sort_close plate and Line, the white emblem at +96 (an album shows its cover there),
# the name, the star total for the chosen difficulty, the all-perfect count, the song count with
# the sort icon, and the favourite heart with its count.
func group_card(entry: Dictionary) -> Control:
	var first: Dictionary = entry.songs[0]; var u = unit()
	var width = roundf(216.0*u); var height = card_height()
	var slot = card_slot("",width)
	var card = card_button(slot,width,height)
	var key = str(entry.name); slot.set_meta("group",key)
	card.pressed.connect(func():
		if not carousel_dragged and not touch_locked(): open_group(key))
	if flat(): build_flat_group_card(card,entry,width,height); return slot
	sprite(card,"group_card",Rect2(Vector2.ZERO,Vector2(width,height)))
	nine(card,"group_line",Rect2(Vector2(-2.5,-2.5)*u,Vector2(221,317)*u),[10,10,10,10],Color(1,1,1,.627))
	var emblem_rect = Rect2(Vector2(108.0-50.4,60.0-42.7)*u,Vector2(100.8,85.4)*u)
	if group_level.is_empty():
		var emblem = group_art(first,"emblem")
		if emblem:
			var mark = TextureRect.new(); put(mark,card,emblem_rect); mark.texture = emblem; mark.material = white_mark()
			mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		else:
			var initials = skd_label(card,key,emblem_rect,font_bold(),26.0*u,Color.WHITE)
			initials.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; initials.clip_text = true
	else:
		var side = 90.0*u
		var art = art_window(card,Rect2(Vector2(width*.5-side*.5,60.0*u-side*.5),Vector2(side,side)))
		var id = str(first.id)
		set_card_art(art,game.cover_texture_for_id(id),Color.WHITE if game.has_custom_cover(id) else game.cover_tint_for_id(id))
	var name = skd_label(card,key,Rect2(Vector2(18,101)*u,Vector2(180,50)*u),font_title(),18.0*u,Color.WHITE)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; name.max_lines_visible = 2
	var keys = difficulty(); var earned = 0; var perfect = 0; var liked = 0
	for song in entry.songs:
		var id = str(song.id)
		earned += star_count(id,keys)
		var chart = chart_for(id)
		if not chart.is_empty() and star_prism(id,keys): perfect += 1
		if is_favorite(id): liked += 1
	var total = entry.songs.size()
	sprite(card,STAR_SPRITES[keys],Rect2(Vector2(57.0-15.2,166.0-15.2)*u,Vector2(30.4,30.4)*u))
	var stars = RichTextLabel.new(); stars.bbcode_enabled = true; stars.scroll_active = false; stars.autowrap_mode = TextServer.AUTOWRAP_OFF
	stars.add_theme_font_override("normal_font",font_record()); stars.add_theme_font_size_override("normal_font_size",roundi(19.2*u))
	stars.text = "%d [color=#b4b4b4]/ %d[/color]" % [earned,total*3]
	put(stars,card,Rect2(Vector2(80,154)*u,Vector2(120,28)*u))
	sprite(card,"star_prism",Rect2(Vector2(57.0-15.2,200.0-15.2)*u,Vector2(30.4,30.4)*u))
	skd_label(card,str(perfect),Rect2(Vector2(80,186)*u,Vector2(120,28)*u),font_record(),19.2*u,Color.WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	skd_label(card,"Songs",Rect2(Vector2(13,232)*u,Vector2(190,24)*u),font_title(),16.0*u,Color.WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	sprite(card,"icon_sort",Rect2(Vector2(33.0-19.5,282.0-19.5)*u,Vector2(39,39)*u))
	skd_label(card,str(total),Rect2(Vector2(57,272)*u,Vector2(50,28)*u),font_title(),18.0*u,Color.WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	capsule(card,Rect2(Vector2(139.5-20,282-20)*u,Vector2(40,40)*u))
	sprite(card,"heart_full" if liked > 0 else "heart_empty",Rect2(Vector2(139.5-13,281-11)*u,Vector2(26,22)*u),HEART_TINT if liked > 0 else Color.WHITE)
	skd_label(card,str(liked),Rect2(Vector2(161.5,272)*u,Vector2(48,30)*u),font_title(),17.0*u,Color.WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	return slot

# The flat group card: the song card's surface (no drawn-in heart or stars), the group's emblem (or the album's
# cover), its name, and its songs, stars and favourites in rows.
func build_flat_group_card(card: Button, entry: Dictionary, width: float, height: float) -> void:
	var first: Dictionary = entry.songs[0]; var u = unit(); var key = str(entry.name)
	var plate = Panel.new(); put(plate,card,Rect2(Vector2.ZERO,Vector2(width,height)))
	var style = box(Color("262229"),Color(1,1,1,.12),roundi(20.0*u)); style.set_border_width_all(maxi(1,roundi(1.5*u)))
	plate.add_theme_stylebox_override("panel",style)
	var emblem_rect = Rect2(Vector2(width*.5-60.0*u,24.0*u),Vector2(120,100)*u)
	if group_level.is_empty():
		var emblem = group_art(first,"emblem")
		if emblem:
			var mark = TextureRect.new(); put(mark,card,emblem_rect); mark.texture = emblem; mark.material = white_mark()
			mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		else:
			var initials = flat_label(card,key,emblem_rect,800,26.0*u,FLAT_TEXT,HORIZONTAL_ALIGNMENT_CENTER)
			initials.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		var side = 100.0*u
		var window = rounded_clip(card,Rect2(Vector2(width*.5-side*.5,24.0*u),Vector2(side,side)),14.0*u)
		var art = art_window(window,Rect2(Vector2.ZERO,window.size))
		var id = str(first.id)
		set_card_art(art,game.cover_texture_for_id(id),Color.WHITE if game.has_custom_cover(id) else game.cover_tint_for_id(id))
	var name = flat_label(card,key,Rect2(Vector2(16,136)*u,Vector2(width/u-32.0,48)*u),700,17.0*u,FLAT_TEXT,HORIZONTAL_ALIGNMENT_CENTER)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; name.max_lines_visible = 2
	var keys = difficulty(); var earned = 0; var liked = 0
	for song in entry.songs:
		var id = str(song.id)
		earned += star_count(id,keys)
		if is_favorite(id): liked += 1
	var total = entry.songs.size()
	var rows_y = [200.0,232.0,264.0]
	var marks = [["icon_play",Color.WHITE,"%d song%s" % [total,"" if total == 1 else "s"]],["star_filled",Color.WHITE,"%d / %d" % [earned,total*3]],["icon_heart_filled" if liked > 0 else "icon_heart",FLAT_CORAL if liked > 0 else Color.WHITE,str(liked)]]
	for i in 3:
		flat_pic(card,marks[i][0],Rect2(Vector2(28.0,rows_y[i])*u,Vector2(18,18)*u),marks[i][1])
		flat_label(card,marks[i][2],Rect2(Vector2(56.0,rows_y[i]-4.0)*u,Vector2(width/u-72.0,26)*u),600,17.0*u,FLAT_TEXT if i == 0 else FLAT_MUTED)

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

# The selected card grows to 1.12x while its cyan frame fades in, both over 5 frames
# (select_music_selected); the card losing selection snaps back at once (ForceStop with rewind).
func style_row(row: Button, selected: bool) -> void:
	var id = str(row.get_meta("song_id",""))
	var entry: Dictionary = rows.get(id,{})
	var frame: Control = entry.get("frame") if entry.get("frame") is Control else null
	var info: Control = entry.get("detail") if entry.get("detail") is Control else null
	var previous:Tween=row.get_meta("ssrg_selection") if row.has_meta("ssrg_selection") else null
	if previous:previous.kill()
	row.z_index = 1 if selected else 0
	if info: info.visible = selected
	if not selected:
		row.scale = Vector2.ONE
		if frame: frame.visible = false; frame.modulate.a = 0.0
		return
	if frame: frame.visible = true
	if not row.is_inside_tree():
		row.scale = Vector2.ONE*CARD_SELECTED_SCALE
		if frame: frame.modulate.a = 1.0
		return
	var tween=row.create_tween().set_parallel(true)
	tween.tween_property(row,"scale",Vector2.ONE*CARD_SELECTED_SCALE,5.0/60.0)
	if frame: tween.tween_property(frame,"modulate:a",1.0,5.0/60.0)
	row.set_meta("ssrg_selection",tween)

func select_song(id: String) -> void:
	if rows.has(selected_id) and is_instance_valid(rows[selected_id].row): style_row(rows[selected_id].row,false)
	selected_id = id; delete_armed = 0; disarm_row()
	if rows.has(id): style_row(rows[id].row,true)
	center_selected(true)
	refresh_detail()
	schedule_preview()

# Previous or next song in the carousel (keyboard).
func step_song(direction: int) -> void:
	var ids = shelf_ids()
	if ids.is_empty():
		var stride = 246.0*unit()
		if carousel_tween: carousel_tween.kill()
		carousel_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		carousel_tween.tween_property(carousel,"scroll_horizontal",int(carousel.scroll_horizontal+direction*stride),.3)
		return
	var at = ids.find(selected_id)
	select_song(ids[clampi(at+direction,0,ids.size()-1)] if at >= 0 else ids[0])

func shelf_ids() -> Array:
	var ids: Array = []
	for child in song_list.get_children():
		if child.has_meta("song_id"): ids.append(str(child.get_meta("song_id")))
	for item in row_queue:
		if item is Dictionary: ids.append(str(item.id))
	return ids

# layout-11: SKD's « (BtnGoFirst → OnFirst) plays SELECT and goes back to the first song.
func jump_first() -> void:
	if touch_locked(): return
	SkdAudio.play(self,"select")
	var ids = shelf_ids()
	if ids.is_empty():
		if carousel_tween: carousel_tween.kill()
		carousel_tween = create_tween(); carousel_tween.tween_property(carousel,"scroll_horizontal",0,.1)
		return
	# A long way back: jump most of it at once (no card on the way is built or loads its cover),
	# then make the usual short slide to the first song.
	var near = first_spot()+carousel.size.x
	if carousel.scroll_horizontal > near*2:
		if carousel_tween: carousel_tween.kill()
		if carousel_drag: carousel_drag.stop()
		carousel.scroll_horizontal = int(near)
	select_song(ids[0])

func center_selected(animate: bool) -> void:
	var card: Control = null
	if rows.has(selected_id) and is_instance_valid(rows[selected_id].row): card = rows[selected_id].get("slot",rows[selected_id].row)
	elif browsing_groups(): card = chosen_group_slot()
	else:
		for slot in song_list.get_children():
			if str(slot.get_meta("song_id","")) == selected_id: card = slot; break
	if card == null or not card.is_inside_tree(): return
	# Opening the shelf puts the chosen card in the first spot beside the « arrow (the start of the
	# list sits there too). Choosing another card scrolls only when it is not fully on screen, just
	# enough to bring it in, in SKD's 0.1 s linear tween.
	var bar = carousel.get_h_scroll_bar()
	var left = carousel.scroll_horizontal
	# The right margin clears the column of circles (shuffle, Easy, Normal, Hard), so the chosen card never sits under it.
	var spot = first_spot(); var margin = roundf(108.0*unit())+edge_bleed().y
	var wanted = card.position.x-spot
	if animate:
		var on_left = card.position.x-left; var on_right = on_left+card.size.x
		if on_left >= spot-1.0 and on_right <= carousel.size.x-margin+1.0: wanted = left
		elif on_right > carousel.size.x-margin: wanted = card.position.x+card.size.x-(carousel.size.x-margin)
	var target = int(clampf(wanted,0,maxf(0,bar.max_value-bar.page)))
	if carousel_tween: carousel_tween.kill()
	if carousel_drag:carousel_drag.stop()
	if target == left: return
	if not animate: carousel.scroll_horizontal = target; return
	carousel_tween = create_tween()
	carousel_tween.tween_property(carousel,"scroll_horizontal",target,.1)

func disarm_row() -> void:
	row_armed_id = ""

# --- Entry and sort motion -----------------------------------------------------------------
# motion-1: scene_intro_select_music (0.4167 s, flat tangents): the Left container slides in from
# 1098 canvas px to the left, the Right one from 436 px to the right; TouchLock holds meanwhile.
func play_intro() -> void:
	var u = unit()
	left_side.position.x = -1098.0*u; right_side.position.x = 436.0*u
	lock_touch(.4167)
	var tween = left_side.create_tween()
	tween.tween_method(func(t: float):
		var s = t*t*(3.0-2.0*t)
		left_side.position.x = lerpf(-1098.0*u,0.0,s); right_side.position.x = lerpf(436.0*u,0.0,s),0.0,1.0,.4167)

# motion-2: select_music_sorting: each visible card slides from 1500 canvas px to 0 over 0.4167 s
# (end slopes +485 and +349 per second: a slight overshoot), 0.04 s after the card before it.
func start_sort_slide() -> void:
	slide_pending = false
	var u = unit(); var view = Rect2(Vector2(carousel.scroll_horizontal,0),carousel.size)
	var cards: Array = []
	for slot in song_list.get_children():
		if slot.get_child_count() == 0 or not slot.get_child(0) is Button: continue
		var card: Control = slot.get_child(0)
		if Rect2(slot.position,slot.size).intersects(view): cards.append(card)
		else: card.position.x = 0.0
	var duration = .4167; var longest = 0.0
	for i in cards.size():
		var card: Control = cards[i]; var delay = i*.04
		card.position.x = 1500.0*u
		var tween = card.create_tween(); card.set_meta("slide",tween)
		tween.tween_interval(delay)
		tween.tween_method(func(t: float):
			var t2 = t*t; var t3 = t2*t
			card.position.x = ((2*t3-3*t2+1)*1500.0+(t3-2*t2+t)*duration*485.43+(t3-t2)*duration*348.63)*u,0.0,1.0,duration)
		tween.tween_callback(func(): card.position.x = 0.0)
		longest = maxf(longest,delay+duration)
	lock_touch(minf(3.0,longest))
	# Once the slide is over, every card is back in its slot, even one whose tween was stopped or that
	# scrolled into view mid-slide; a stranded card showed up a few slots further on, leaving gaps.
	get_tree().create_timer(longest+.05).timeout.connect(settle_cards)

func settle_cards() -> void:
	if song_list == null or not is_instance_valid(song_list): return
	for slot in song_list.get_children():
		if slot.get_child_count() == 0 or not slot.get_child(0) is Button: continue
		var card: Control = slot.get_child(0)
		var slide = card.get_meta("slide") if card.has_meta("slide") else null
		if slide is Tween and slide.is_valid() and slide.is_running(): continue
		card.position.x = 0.0

# --- Bottom blocks, top bar and side controls ----------------------------------------------
# Removed pieces are freed on the next frame: main.gd's text-size floor (_floor_text_size) runs a
# deferred check on every new label and button, which must not meet an already freed node.
var trash: Array = []
func clear_layer(layer: Control) -> void:
	for child in layer.get_children():
		layer.remove_child(child); trash.append(child)

# Pieces outside the tree (removed this frame, or the ≡ menu's parts while it is closed) go with the screen.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE: return
	# Cover work still running writes into this screen; let it finish first.
	for task in art_jobs.values(): WorkerThreadPool.wait_for_task_completion(task)
	art_jobs.clear()
	for node in trash + [speed_label,note_size_button,search,logout_button,add_button] + stashed_shelf.get("slots",[]):
		if node is Node and is_instance_valid(node) and node.get_parent() == null: node.free()
	trash.clear()

func empty_trash() -> void:
	for node in trash:
		if is_instance_valid(node): node.queue_free()
	trash.clear()

func nickname() -> String:
	if game.app_login != null and game.app_login.required():
		var entry = game.app_login.record()
		if not str(entry.get("user","")).is_empty(): return str(entry.user)
	return "SuperStar"

func game_name() -> String:
	return preload("res://scripts/ssrg_game_catalog.gd").display_name(selected_game) if not selected_game.is_empty() else ""

func refresh_detail() -> void:
	for layer in [detail,left_side,right_side]: clear_layer(layer)
	delete_button = null; start_sweep = null; start_sweep_clip = null
	sort_button = null; crumb_button = null
	if song_page == null or not is_instance_valid(song_page): return
	var u = unit(); var page = page_size(); var W = page.x; var H = page.y; var cy = center_y()
	var song: Dictionary = {}
	if not browsing_groups():
		for s in ssrg_songs():
			if str(s.id) == selected_id: song = s
	var chart: Dictionary = chart_for(selected_id) if not song.is_empty() else {}
	selected_variant = str(chart.get("variant",""))
	build_top_bar(u,W)
	build_left(u,W,H,cy)
	build_right(u,W,H,cy,song)
	if not empty_state.visible: build_bottom(u,W,H,song,chart)
	if title_label: title_label.text = game_name().to_upper() if flat() else game_name()

# The top bar (56 px): a soft dark gradient with a thin accent line under it; the profile picture in an
# accent ring with the name and the game stacked beside it; the search and the settings button at the right.
func build_top_bar(u: float, W: float) -> void:
	if flat(): build_flat_top_bar(u,W); return
	var e = edge_bleed(); var accent = pink()
	var shade = TextureRect.new(); put(shade,detail,Rect2(-e.x,-e.z,W+e.x+e.y,FLAT_BAR*u+e.z)); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; shade.stretch_mode = TextureRect.STRETCH_SCALE
	var top_color = SsrgGameArt.tint("topbar_left",Color(0.0,0.004,0.059)); top_color.a = .92
	var bottom_color = SsrgGameArt.tint("topbar",Color(0.141,0.0,0.078)); bottom_color.a = .55
	shade.texture = vertical_gradient(top_color,bottom_color)
	var line = TextureRect.new(); put(line,detail,Rect2(-e.x,56.0*u-2.0*u,W+e.x+e.y,2.0*u)); line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; line.stretch_mode = TextureRect.STRETCH_SCALE
	var line_texture = GradientTexture2D.new(); line_texture.width = 256; line_texture.height = 1
	line_texture.gradient = Gradient.new(); line_texture.gradient.offsets = PackedFloat32Array([0.0,.18,.82,1.0])
	line_texture.gradient.colors = PackedColorArray([Color(accent,0.0),Color(accent,.75),Color(accent,.75),Color(accent,0.0)])
	line.texture = line_texture
	# Profile picture, clipped round, in an accent ring.
	var face_rect = Rect2(Vector2(16.0,8.0)*u,Vector2(40,40)*u)
	var face = Panel.new(); put(face,detail,face_rect); face.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	face.add_theme_stylebox_override("panel",box(Color.WHITE,Color(0,0,0,0),roundi(20.0*u))); face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite(face,"profile_face",Rect2(Vector2.ZERO,face_rect.size))
	var ring = Panel.new(); put(ring,detail,face_rect.grow(2.0*u)); ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring_style = box(Color(0,0,0,0),accent,roundi(22.0*u)); ring_style.set_border_width_all(maxi(2,roundi(2.0*u))); ring.add_theme_stylebox_override("panel",ring_style)
	var name = nickname()
	var name_label = skd_label(detail,name,Rect2(Vector2(66,7)*u,Vector2(BAR_LEFT-74.0,24)*u),font_bold(),18.0*u,Color.WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	name_label.clip_text = true
	title_label = skd_label(detail,game_name(),Rect2(Vector2(66,30)*u,Vector2(BAR_LEFT-74.0,18)*u),font_title(),12.5*u,Color(accent.lightened(.35),.9),HORIZONTAL_ALIGNMENT_LEFT)
	title_label.clip_text = true
	build_bar_controls()

# The flat top bar (top_bar, 56 px): the profile picture in a coral ring (avatar_ring), the name and the game,
# then (in build_bar_controls) the counts, the search, shuffle and settings.
func build_flat_top_bar(u: float, W: float) -> void:
	var e = edge_bleed()
	flat_pic(detail,"top_bar",Rect2(-e.x,-e.z,W+e.x+e.y,FLAT_BAR*u+e.z))
	var face = rounded_clip(detail,Rect2(Vector2(20,21)*u,Vector2(36,36)*u),18.0*u)
	sprite(face,"profile_face",Rect2(Vector2.ZERO,face.size))
	flat_pic(detail,"avatar_ring",Rect2(Vector2(16,17)*u,Vector2(44,44)*u))
	flat_label(detail,nickname(),Rect2(Vector2(70,14)*u,Vector2(BAR_LEFT-78.0,26)*u),800,20.0*u,FLAT_TEXT)
	title_label = flat_label(detail,game_name().to_upper(),Rect2(Vector2(70,42)*u,Vector2(BAR_LEFT-78.0,22)*u),600,16.5*u,FLAT_MUTED,HORIZONTAL_ALIGNMENT_LEFT,.04)
	build_bar_controls()

func vertical_gradient(top: Color, bottom: Color) -> GradientTexture2D:
	var texture = GradientTexture2D.new(); texture.width = 1; texture.height = 64
	texture.fill_from = Vector2(0,0); texture.fill_to = Vector2(0,1)
	texture.gradient = Gradient.new(); texture.gradient.colors = PackedColorArray([top,bottom])
	return texture

# Left container (SelectMusicScene Left, anchored to the canvas's left edge and centre line):
# the edge shadow, the sort button (and SYNK's Groups button and crumb beside it), the favourite
# heart and the « arrow.
func build_left(u: float, W: float, H: float, cy: float) -> void:
	if flat(): build_flat_left(u,W,H,cy); return
	sprite(left_side,"shelf_shadow",Rect2(-edge_bleed().x,cy-266.0*u,140.0*u+edge_bleed().x,466.0*u))
	var top = cy-241.0*u
	sort_button = touch(left_side,Rect2(16.0*u,top,170.0*u,48.0*u),open_sort_menu); sort_button.tooltip_text = "Sort"
	nine(sort_button,"sort_button",Rect2(Vector2.ZERO,Vector2(170,48)*u),[3,3,3,3],Color(1,1,1,.702))
	var sort_text = skd_label(sort_button,str(SORT_NAMES[sort_mode]),Rect2(Vector2(8,0)*u,Vector2(130,48)*u),font_title(),16.0*u,Color.WHITE)
	sort_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; sort_text.max_lines_visible = 2
	var arrow = sprite(sort_button,"sort_arrow",Rect2(Vector2(150.3-9.0,26.9-9.0)*u,Vector2(18,18)*u),Color.WHITE,true)
	arrow.pivot_offset = arrow.size*.5; arrow.rotation = -PI*.5
	# SKD's BtnSelectGroup (btnBg08, plum text) beside the sort: SYNK's group -> songs mode.
	var x = 283.0*u
	var groups = touch(left_side,Rect2(x,top,90.0*u,48.0*u),toggle_groups); groups.tooltip_text = "Groups"
	sprite(groups,"group_button",Rect2(Vector2.ZERO,Vector2(90,48)*u),Color(1,1,1,1) if game_filter == GROUPS else Color(1,1,1,.85))
	skd_label(groups,"Songs" if game_filter == GROUPS else "Groups",Rect2(Vector2(1,0)*u,Vector2(88,48)*u),font_title(),16.0*u,SsrgGameArt.color("group_text",Color(.38,0,.349)))
	if game_filter == GROUPS and not group_level.is_empty():
		# layout-25: the crumb shows only the last level and is clipped with an ellipsis.
		x += 100.0*u
		crumb_button = touch(left_side,Rect2(x,top,minf(240.0*u,W-x-120.0*u),48.0*u),group_back)
		nine(crumb_button,"sort_button",Rect2(Vector2.ZERO,crumb_button.size),[3,3,3,3],Color(1,1,1,.702))
		skd_label(crumb_button,"‹  "+group_level,Rect2(Vector2(10.0*u,0),crumb_button.size-Vector2(20.0*u,0)),font_title(),16.0*u,Color.WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	# ToggleHeart (46 px, top 154 above the centre line): favourites only.
	var heart = touch(left_side,Rect2(Vector2(42.0-23.0,0)*u+Vector2(0,cy-154.0*u),Vector2(46,46)*u),toggle_favourite_filter)
	heart.tooltip_text = "Favourites"
	var on = game_filter == STAR
	capsule(heart,Rect2(Vector2.ZERO,Vector2(46,46)*u))
	sprite(heart,"heart_full" if on else "heart_empty",Rect2(Vector2(23.0-14.0,23.0-12.0-2.0)*u,Vector2(28,24)*u),SsrgGameArt.color("heart_on",Color(1,.753,.937)) if on else Color.WHITE)
	# BtnGoFirst (80x100 at -23): two chevrons at alpha 0.52, pointing left.
	var first = touch(left_side,Rect2(Vector2(2.0*u,cy+23.0*u-50.0*u),Vector2(80,100)*u),jump_first); first.tooltip_text = "First song"
	for dx in [-6.0,6.0]:
		var chevron = sprite(first,"go_first",Rect2(Vector2(40.0+dx-19.0,50.0-36.0)*u,Vector2(38,72)*u),Color(1,1,1,.522))
		chevron.flip_h = true

# The flat left side: the sort button (sort_button, its chevron drawn in), the Groups toggle (toggle / toggle_on)
# and its crumb, the favourites heart (icon_button) and the first-song arrow (page_arrow).
func build_flat_left(u: float, W: float, H: float, cy: float) -> void:
	var top = cy-241.0*u
	sort_button = flat_button(left_side,Rect2(16.0*u,top,255.0*u,66.0*u),"sort_button",open_sort_menu,"sort_button_pressed"); sort_button.tooltip_text = "Sort"
	flat_label(sort_button,str(SORT_NAMES[sort_mode]),Rect2(Vector2(24,0)*u,Vector2(174,66)*u),600,19.0*u,FLAT_TEXT)
	var on = game_filter == GROUPS
	var x = 283.0*u
	var groups = flat_button(left_side,Rect2(x,top,144.0*u,66.0*u),"toggle_on" if on else "toggle",toggle_groups); groups.tooltip_text = "Groups"
	flat_label(groups,"GROUPS",Rect2(Vector2.ZERO,Vector2(144,66)*u),800,18.0*u,FLAT_CORAL if on else FLAT_TEXT,HORIZONTAL_ALIGNMENT_CENTER,.04)
	if on and not group_level.is_empty():
		crumb_button = touch(left_side,Rect2(x+234.0*u,top,minf(300.0*u,W-x-354.0*u),66.0*u),group_back)
		for state in ["normal","hover","pressed"]:
			crumb_button.add_theme_stylebox_override(state,box(FLAT_SURFACE.lightened(.06 if state == "pressed" else 0.0),Color(1,1,1,.12),roundi(22.0*u)))
		flat_label(crumb_button,"‹  "+group_level,Rect2(Vector2(14.0*u,0),crumb_button.size-Vector2(28.0*u,0)),600,19.0*u,FLAT_TEXT)
	var liked = game_filter == STAR
	var heart = flat_icon_button(left_side,Rect2(x+156.0*u,top,66.0*u,66.0*u),"icon_heart_filled" if liked else "icon_heart",toggle_favourite_filter,FLAT_CORAL if liked else Color.WHITE)
	heart.tooltip_text = "Favourites"
	var first = flat_button(left_side,Rect2(Vector2(12.0*u,cy+23.0*u-49.0*u),Vector2(66,98)*u),"page_arrow",jump_first,"page_arrow_pressed"); first.tooltip_text = "First song"

# Right container: the edge shadow, the X (59 px from the right, 109 from the top at 16:9) and
# Easy / Normal / Hard as 80 px circles 54 px from the right edge at +104 / 0 / -104.
const CIRCLE_STEP = 92.0
func build_right(u: float, W: float, H: float, cy: float, song: Dictionary) -> void:
	if flat(): build_flat_right(u,W,H,cy,song); return
	var shadow = sprite(right_side,"shelf_shadow",Rect2(W-140.0*u,cy-266.0*u,140.0*u+edge_bleed().y,466.0*u)); shadow.flip_h = true
	var close_button = touch(right_side,Rect2(Vector2(W-59.0*u-50.0*u,cy-208.0*u-50.0*u),Vector2(100,100)*u),back)
	close_button.tooltip_text = "Close"
	sprite(close_button,"close_x",Rect2(Vector2(25,25)*u,Vector2(50,50)*u))
	var charts = charts_for(selected_id) if not song.is_empty() else []
	# SHUFFLE above Easy: four circles down the right side.
	var mix = touch(right_side,Rect2(Vector2(W-54.0*u-40.0*u,cy-1.5*CIRCLE_STEP*u-40.0*u),Vector2(80,80)*u),func(): SkdAudio.play(self,"select"); shuffle())
	mix.tooltip_text = "Shuffle"; mix.disabled = browsing_groups(); mix.modulate.a = .4 if mix.disabled else 1.0
	sprite(mix,"difficulty_ring",Rect2(Vector2.ZERO,Vector2(80,80)*u),pink())
	var mark = Control.new(); put(mark,mix,Rect2(Vector2(40.0-13.0,40.0-13.0)*u,Vector2(26,26)*u)); mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.draw.connect(func(): UiIcons.draw(mark,"retry",mark.size*.5,mark.size.x*.9,pink()))
	for i in 3:
		var keys: int = DIFFICULTY_KEYS[i]
		var chosen = keys == difficulty()
		var has_chart = song.is_empty() or charts.any(func(c): return int(c.keys) == keys)
		var circle = touch(right_side,Rect2(Vector2(W-54.0*u-40.0*u,cy+(i-.5)*CIRCLE_STEP*u-40.0*u),Vector2(80,80)*u),func(): set_difficulty(keys))
		circle.tooltip_text = DIFFICULTY_NAMES[keys]
		circle.modulate.a = 1.0 if has_chart else .4
		sprite(circle,"difficulty_fill" if chosen else "difficulty_ring",Rect2(Vector2.ZERO,Vector2(80,80)*u),pink())
		var title = skd_label(circle,DIFFICULTY_NAMES[keys],Rect2(Vector2.ZERO,Vector2(80,80)*u),font_bold(),16.0*u,SsrgGameArt.color("difficulty_text",Color.WHITE) if chosen else pink())
		title.clip_text = false
		title.add_theme_color_override("font_shadow_color",Color(0,0,0,.5)); title.add_theme_constant_override("shadow_offset_x",1); title.add_theme_constant_override("shadow_offset_y",1)

# The flat right side: the close button (icon_button) and EASY / NORMAL / HARD (difficulty, the chosen one
# difficulty_selected) centred on the shelf; shuffle sits in the top bar.
func build_flat_right(u: float, W: float, H: float, cy: float, song: Dictionary) -> void:
	var close_button = flat_icon_button(right_side,Rect2(Vector2(W-59.0*u-50.0*u,cy-208.0*u-50.0*u),Vector2(100,100)*u),"icon_close",back)
	close_button.tooltip_text = "Close"
	var charts = charts_for(selected_id) if not song.is_empty() else []
	for i in 3:
		var keys: int = DIFFICULTY_KEYS[i]
		var chosen = keys == difficulty()
		var has_chart = song.is_empty() or charts.any(func(c): return int(c.keys) == keys)
		var circle = flat_button(right_side,Rect2(Vector2(W-54.0*u-44.0*u,cy+(i-1)*CIRCLE_STEP*u-44.0*u),Vector2(88,88)*u),"difficulty_selected" if chosen else "difficulty",func(): set_difficulty(keys))
		circle.tooltip_text = DIFFICULTY_NAMES[keys]
		circle.modulate.a = 1.0 if has_chart else .4
		flat_label(circle,str(DIFFICULTY_NAMES[keys]).to_upper(),Rect2(Vector2.ZERO,Vector2(88,88)*u),800,16.5*u,FLAT_DARK if chosen else FLAT_TEXT,HORIZONTAL_ALIGNMENT_CENTER).clip_text = false

# The bottom: Record (330x120, bottom left), Info (between, 120 high) holding the member-card
# slots, and Start (330x120, flush with the bottom right; the score strip is dropped, SYNK has no bonuses).
func build_bottom(u: float, W: float, H: float, song: Dictionary, chart: Dictionary) -> void:
	if flat(): build_flat_bottom(u,W,H,song,chart); return
	var id = str(song.get("id",""))
	# Record: my record only (there is no world record without a server), one row centred in the block:
	# the MR badge, my picture and name, and the best score (or NO RECORD) at the right.
	var e = edge_bleed()
	block(detail,Rect2(-e.x,H-120.0*u,330.0*u+e.x,120.0*u+e.w),Color(0.118,0.11,0.184))
	var mid = H-60.0*u
	sprite(detail,"record_my",Rect2(Vector2(14.0*u,mid-11.5*u),Vector2(46,23)*u))
	var face_rect = Rect2(Vector2(70.0*u,mid-18.0*u),Vector2(36,36)*u)
	var face = Panel.new(); put(face,detail,face_rect); face.clip_children = CanvasItem.CLIP_CHILDREN_ONLY; face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_theme_stylebox_override("panel",box(Color.WHITE,Color(0,0,0,0),roundi(18.0*u)))
	sprite(face,"profile_face",Rect2(Vector2.ZERO,face_rect.size))
	var record: Dictionary = best(id,str(chart.variant)) if not chart.is_empty() else {}
	var name_label = skd_label(detail,nickname(),Rect2(Vector2(116.0*u,mid-19.0*u),Vector2(100,22)*u),font_title(),15.0*u,Color.WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	name_label.clip_text = true
	skd_label(detail,"MY RECORD",Rect2(Vector2(116.0*u,mid+2.0*u),Vector2(100,16)*u),font_title(),10.5*u,Color(1,1,1,.5),HORIZONTAL_ALIGNMENT_LEFT)
	var score_rect = Rect2(Vector2(330.0*u-16.0*u-110.0*u,mid-16.0*u),Vector2(110,32)*u)
	if record.is_empty():
		skd_label(detail,"NO RECORD",score_rect,font_record(),17.0*u,Color(1,1,1,.55),HORIZONTAL_ALIGNMENT_RIGHT).clip_text = false
	else:
		skd_label(detail,game.format_score(int(record.get("score",0))),score_rect,font_record(),22.0*u,Color.WHITE,HORIZONTAL_ALIGNMENT_RIGHT).clip_text = false
	# Info &1362: SKD's member-card slots (94x132 at 0.7, 75 apart) show the selected song's cover.
	nine(detail,"info_block",Rect2(330.0*u,H-120.0*u,W-660.0*u,120.0*u+e.w),[45,0,45,0],SsrgGameArt.color("info",Color(0.114,0,0.481)))
	var cover: Texture2D = trimmed_art(game.cover_texture_for_id(id)) if not id.is_empty() else null
	if cover:
		for i in 3:
			var center = Vector2(330.0*u+(50.0+75.0*i)*u,H-60.0*u)
			var slot = Control.new(); put(slot,detail,Rect2(center-Vector2(32.2,45.5)*u,Vector2(64.4,91.0)*u)); slot.clip_contents = true
			var art = TextureRect.new(); art.texture = cover; art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			put(art,slot,Rect2(Vector2.ZERO,slot.size))
			if not game.has_custom_cover(id): art.modulate = game.cover_tint_for_id(id)
			sprite(detail,"member_frame",Rect2(center-Vector2(32.9,46.2)*u,Vector2(65.8,92.4)*u))
	# The rest of the block: the song's title, artist, album and length; with the groups showing, how many
	# groups and songs there are. Without it the block read as an empty gap.
	var info_x = 330.0*u+(262.0*u if cover else 28.0*u); var info_w = maxf(0.0,W-330.0*u-20.0*u-info_x)
	if info_w > 40.0*u:
		var lines: Array = []
		if browsing_groups():
			var matching: Array = shelf_songs()[1]
			var groups = group_entries(matching).size()
			lines = [["%d group%s" % [groups,"" if groups == 1 else "s"],font_bold(),22.0*u,Color.WHITE],
				["%d song%s  ·  tap a group to open it" % [matching.size(),"" if matching.size() == 1 else "s"],font_title(),13.0*u,Color(1,1,1,.6)]]
		elif not song.is_empty():
			var extra: Array = []
			if not str(song.get("album","")).strip_edges().is_empty() and str(song.get("album","")) != str(song.get("ssrg_game","")): extra.append(str(song.album))
			var seconds = int(float(song.get("length",song.get("duration",0.0))))
			if seconds > 0: extra.append("%d:%02d" % [seconds/60,seconds%60])
			lines = [[str(song.get("title","")),font_bold(),20.0*u,Color.WHITE],[str(song.get("artist","")),font_title(),14.0*u,Color(1,1,1,.8)]]
			if not extra.is_empty(): lines.append(["  ·  ".join(extra),font_title(),12.0*u,Color(1,1,1,.55)])
		var heights = {22.0:30.0,20.0:28.0,14.0:22.0,13.0:20.0,12.0:18.0}
		var total = 0.0
		for line in lines: total += float(heights.get(snappedf(line[2]/u,1.0),24.0))*u
		var y = H-60.0*u-total*.5
		for line in lines:
			var h = float(heights.get(snappedf(line[2]/u,1.0),24.0))*u
			var label = skd_label(detail,str(line[0]),Rect2(Vector2(info_x,y),Vector2(info_w,h)),line[1],line[2],line[3],HORIZONTAL_ALIGNMENT_LEFT)
			label.clip_text = true; label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			y += h
	# BtnStart &1580: the pink plate (btnBg06), the looping sweep (btn_sweep) and "Start".
	var start = touch(detail,Rect2(W-330.0*u,H-120.0*u,330.0*u+e.y,120.0*u+e.w),func(): play(selected_id,selected_variant,auto_play_on()))
	start.name = "Start"; start.tooltip_text = "Start"
	# A solid backing in the game's accent: some games' plates are see-through (The SuperStar's is ~15% opaque).
	block(start,Rect2(Vector2.ZERO,start.size),pink().darkened(.3))
	nine(start,"start_plate",Rect2(Vector2.ZERO,start.size),[1,1,1,1])
	start_sweep_clip = Control.new(); put(start_sweep_clip,start,Rect2(Vector2.ZERO,start.size)); start_sweep_clip.clip_contents = true
	start_sweep = TextureRect.new(); start_sweep.texture = skd("start_sweep"); start_sweep.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; start_sweep.stretch_mode = TextureRect.STRETCH_SCALE
	put(start_sweep,start_sweep_clip,Rect2(start.size*.5-Vector2(250,78)*u,Vector2(500,156)*u))
	start_sweep.pivot_offset = start_sweep.size*.5; start_sweep.rotation = PI*.25
	update_sweep()
	var label = skd_label(start,"Start",Rect2(Vector2(70.0*u,0),Vector2(250,120)*u),font_start(),52.0*u,plum())
	label.clip_text = false
	label.add_theme_color_override("font_shadow_color",Color(1,.145,.647,.216)); label.add_theme_constant_override("shadow_offset_x",-1); label.add_theme_constant_override("shadow_offset_y",1)
	# AUTO: a toggle at the left of Start; Start then plays the chart by itself.
	var auto_on = auto_play_on()
	var auto = touch(start,Rect2(Vector2(14,38)*u,Vector2(76,44)*u),toggle_auto_play); auto.tooltip_text = "Auto play"
	var chip = Panel.new(); put(chip,auto,Rect2(Vector2.ZERO,auto.size)); chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A solid chip either way: dark with white text when off, white with dark text and a tick when on.
	var chip_style = box(Color.WHITE if auto_on else Color(0.09,0.0,0.08,.78),Color(1,1,1,.9) if auto_on else Color(1,1,1,.28),roundi(20.0*u))
	chip_style.shadow_color = Color(0,0,0,.25); chip_style.shadow_size = roundi(4.0*u)
	chip.add_theme_stylebox_override("panel",chip_style)
	skd_label(auto,"AUTO ✓" if auto_on else "AUTO",Rect2(Vector2(0,1)*u,auto.size),font_bold(),13.0*u,Color(0.20,0.0,0.18) if auto_on else Color(1,1,1,.9))
	if chart.is_empty():
		start.disabled = true
		block(start,Rect2(Vector2.ZERO,start.size),Color(0.217,0,0.199,.4))
	elif not record.is_empty():
		start.tooltip_text = "Start  ·  best %s %s, combo %d" % [str(record.get("rank","")),game.format_score(int(record.get("score",0))),int(record.get("combo",0))]

# The flat bottom bar (bottom_bar, 120 px): the personal best and the MR badge, three member slots showing the
# song's cover, the song's title / artist and length / difficulty, the AUTO toggle and START (coral, flush right).
func build_flat_bottom(u: float, W: float, H: float, song: Dictionary, chart: Dictionary) -> void:
	var id = str(song.get("id",""))
	var e = edge_bleed(); var top = H-120.0*u; var mid = H-60.0*u
	flat_pic(detail,"bottom_bar",Rect2(-e.x,top,W+e.x+e.y,120.0*u+e.w))
	var record: Dictionary = best(id,str(chart.variant)) if not chart.is_empty() else {}
	flat_label(detail,"PERSONAL BEST",Rect2(Vector2(20.0*u,top+14.0*u),Vector2(156,22)*u),600,16.5*u,FLAT_MUTED)
	if record.is_empty():
		flat_label(detail,"NO RECORD",Rect2(Vector2(20.0*u,top+38.0*u),Vector2(150,34)*u),700,18.0*u,FLAT_MUTED)
	else:
		flat_label(detail,game.format_score(int(record.get("score",0))),Rect2(Vector2(20.0*u,top+38.0*u),Vector2(150,34)*u),800,26.0*u,FLAT_TEXT)
	flat_pic(detail,"mr_badge",Rect2(Vector2(20.0*u,top+78.0*u),Vector2(60,30)*u))
	flat_label(detail,"MR",Rect2(Vector2(20.0*u,top+78.0*u),Vector2(60,30)*u),800,16.5*u,FLAT_AMBER,HORIZONTAL_ALIGNMENT_CENTER,.06)
	var cover: Texture2D = trimmed_art(game.cover_texture_for_id(id)) if not id.is_empty() else null
	for i in 3:
		var slot_rect = Rect2(Vector2((180.0+72.0*i)*u,mid-45.0*u),Vector2(64,90)*u)
		if cover:
			var clip = rounded_clip(detail,slot_rect.grow(-1.0*u),11.0*u)
			var art = TextureRect.new(); art.texture = cover; art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			put(art,clip,Rect2(Vector2.ZERO,clip.size))
			if not game.has_custom_cover(id): art.modulate = game.cover_tint_for_id(id)
		flat_pic(detail,"member_slot",slot_rect)
	var auto_rect = Rect2(Vector2(W-330.0*u-20.0*u-120.0*u,mid-33.0*u),Vector2(120,66)*u)
	var info_x = 412.0*u; var info_w = maxf(0.0,auto_rect.position.x-16.0*u-info_x)
	if info_w > 40.0*u:
		var lines: Array = []
		if browsing_groups():
			var matching: Array = shelf_songs()[1]
			var groups = group_entries(matching).size()
			lines = [["%d group%s" % [groups,"" if groups == 1 else "s"],800,20.0,FLAT_TEXT,0.0],
				["%d song%s  ·  tap a group to open it" % [matching.size(),"" if matching.size() == 1 else "s"],500,17.0,FLAT_MUTED,0.0]]
		elif not song.is_empty():
			var second: Array = [str(song.get("artist",""))]
			var seconds = int(float(song.get("length",song.get("duration",0.0))))
			if seconds > 0: second.append("%02d:%02d" % [seconds/60,seconds%60])
			var third = str(DIFFICULTY_NAMES.get(int(chart.get("keys",difficulty())),"")).to_upper()
			var album = str(song.get("album","")).strip_edges()
			if not album.is_empty() and album != str(song.get("ssrg_game","")): third += "  ·  "+album
			lines = [[str(song.get("title","")),800,20.0,FLAT_TEXT,0.0],["  ·  ".join(second),500,17.0,FLAT_MUTED,0.0],[third,700,16.5,FLAT_AMBER,.04]]
		var heights = {20.0:29.0,17.0:25.0,16.5:24.0}
		var total = 0.0
		for line in lines: total += float(heights.get(line[2],22.0))*u
		var y = mid-total*.5
		for line in lines:
			var h = float(heights.get(line[2],22.0))*u
			var label = flat_label(detail,str(line[0]),Rect2(Vector2(info_x,y),Vector2(info_w,h)),line[1],line[2]*u,line[3],HORIZONTAL_ALIGNMENT_LEFT,line[4])
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			y += h
	var auto_on = auto_play_on()
	var auto = flat_button(detail,auto_rect,"auto_toggle_on" if auto_on else "auto_toggle",toggle_auto_play); auto.tooltip_text = "Auto play"
	flat_label(auto,"AUTO",Rect2(Vector2.ZERO,auto_rect.size),800,18.0*u,FLAT_DARK if auto_on else FLAT_TEXT,HORIZONTAL_ALIGNMENT_CENTER,.04)
	var start = touch(detail,Rect2(W-330.0*u,top,330.0*u+e.y,120.0*u+e.w),func(): play(selected_id,selected_variant,auto_play_on()))
	start.name = "Start"; start.tooltip_text = "Start"; start.flat = false
	for state in ["normal","hover","pressed","disabled"]:
		var plate = StyleBoxFlat.new(); plate.bg_color = FLAT_CORAL_DOWN if state == "pressed" else FLAT_CORAL
		if state == "disabled": plate.bg_color = Color(FLAT_CORAL,.35)
		plate.corner_radius_top_left = roundi(20.0*u); plate.corner_radius_bottom_left = roundi(20.0*u)
		start.add_theme_stylebox_override(state,plate)
	# start_button's play mark: its triangle (7,4.5 / 20,12 / 7,19.5 on a 24 grid at 2x, from 32,36) with a 2 px
	# round stroke, drawn here so it sits on any plate (pressed, or dimmed with no chart).
	var icon = Control.new(); put(icon,start,Rect2(Vector2(32,36)*u,Vector2(48,48)*u))
	icon.draw.connect(func():
		var points = PackedVector2Array([Vector2(7,4.5)*2.0*u,Vector2(20,12)*2.0*u,Vector2(7,19.5)*2.0*u])
		icon.draw_colored_polygon(points,FLAT_DARK)
		for i in 3: icon.draw_line(points[i],points[(i+1)%3],FLAT_DARK,4.0*u,true)
		for point in points: icon.draw_circle(point,2.0*u,FLAT_DARK))
	flat_label(start,"START",Rect2(Vector2(100,0)*u,Vector2(210,120)*u),800,40.0*u,FLAT_DARK,HORIZONTAL_ALIGNMENT_CENTER,.02).clip_text = false
	if chart.is_empty(): start.disabled = true
	elif not record.is_empty():
		start.tooltip_text = "Start  ·  best %s %s, combo %d" % [str(record.get("rank","")),game.format_score(int(record.get("score",0))),int(record.get("combo",0))]

# motion-6: btn_sweep: the band crosses Start at x -400 -> 100 (0.667 s) -> 400 (1 s), then rests
# until 4 s; driven by one clock so rebuilding the button never restarts it.
func update_sweep() -> void:
	if start_sweep == null or not is_instance_valid(start_sweep): return
	var u = unit(); var t = fmod(sweep_clock,4.0); var x = 400.0
	if t < .6667: x = lerpf(-400.0,100.0,ease(t/.6667,1.6))
	elif t < 1.0: x = lerpf(100.0,400.0,ease((t-.6667)/.3333,.6))
	start_sweep.position.x = start_sweep_clip.size.x*.5-start_sweep.size.x*.5+x*u

# --- The top bar's controls: the search and the SSRG settings button ---------------------------------
# AUTO is a toggle on Start, SHUFFLE a circle above Easy, and song options open from the card's magnifier.
var options_tiles: Control
var search_stats: Label
const TILE_H = 44.0
const BAR_LEFT = 360.0  # the profile, name and game take this much of the bar
const SEARCH_W = 280.0
# The flat look: a bar tall enough for finger-sized buttons, and its wider search field.
const FLAT_BAR = 78.0
const FLAT_SEARCH = 330.0
func build_options_panel() -> void:
	options_panel = Control.new(); song_page.add_child(options_panel); options_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	options_panel.z_index = OVERLAY_Z; options_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	options_tiles = Control.new(); options_panel.add_child(options_tiles); options_tiles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_label = Label.new(); note_size_button = Button.new()
	logout_button = Button.new()
	search = LineEdit.new(); search.placeholder_text = "Search title, artist or album"; search.clear_button_enabled = true
	search.text_changed.connect(func(_t): refresh_songs())
	add_button = Button.new()

# The flat bar's right end: the counts, the search (search_field, its magnifier drawn in), shuffle (icon_reset)
# and settings (icon_settings).
func build_flat_bar_controls(u: float, W: float) -> void:
	var gear = flat_icon_button(options_tiles,Rect2(Vector2(W-16.0*u-66.0*u,0),Vector2(66,66)*u),"icon_settings",open_ssrg_settings)
	gear.tooltip_text = "SSRG settings"
	var mix = flat_icon_button(options_tiles,Rect2(gear.position-Vector2(76.0*u,0),Vector2(66,66)*u),"icon_reset",func(): SkdAudio.play(self,"select"); shuffle())
	mix.tooltip_text = "Shuffle"; mix.disabled = browsing_groups(); mix.modulate.a = .4 if mix.disabled else 1.0
	if search.get_parent() != options_tiles:
		if search.get_parent(): search.get_parent().remove_child(search)
		options_tiles.add_child(search)
	search.position = Vector2(mix.position.x-12.0*u-FLAT_SEARCH*u,0); search.size = Vector2(FLAT_SEARCH*u,66.0*u)
	search.add_theme_font_override("font",inter(500)); search.add_theme_font_size_override("font_size",roundi(18.0*u))
	search.add_theme_color_override("font_color",FLAT_TEXT); search.add_theme_color_override("font_placeholder_color",FLAT_MUTED)
	search.add_theme_color_override("caret_color",FLAT_CORAL)
	for state in ["normal","focus"]:
		# search_field's pill, drawn at a finger's height; its magnifier is added below.
		var field = box(FLAT_SURFACE,Color(1,1,1,.12) if state == "normal" else Color(FLAT_CORAL,.8),roundi(33.0*u)); field.set_border_width_all(maxi(1,roundi(1.5*u)))
		field.content_margin_left = 56.0*u; field.content_margin_right = 14.0*u
		search.add_theme_stylebox_override(state,field)
	flat_pic(options_tiles,"icon_search",Rect2(search.position+Vector2(22,22)*u,Vector2(22,22)*u))
	search_stats = flat_label(options_tiles,stats_text,Rect2(Vector2(search.position.x-12.0*u-240.0*u,0),Vector2(240,66)*u),500,16.5*u,FLAT_MUTED,HORIZONTAL_ALIGNMENT_RIGHT)

# Kept for older callers: the controls are always in the bar now.
func close_options() -> void: pass
func open_options() -> void: build_bar_controls()

# The bar's right end: the search with the list's counts under it, then a settings button that opens the
# SSRG settings panel (speed, note size, X judge, touch sync, health, looks, add songs, log out). Rebuilt with
# the top bar; the search field stays where it is, so typing never loses the keyboard.
func build_bar_controls() -> void:
	if options_tiles == null: return
	var u = unit(); var W = page_size().x
	for keep in [speed_label,note_size_button]:
		if keep.get_parent(): keep.get_parent().remove_child(keep)
	for child in options_tiles.get_children():
		if child == search: continue
		options_tiles.remove_child(child); trash.append(child)
	options_tiles.position = Vector2(0,6.0*u); options_tiles.size = Vector2(W,(66.0 if flat() else TILE_H)*u)
	if flat(): build_flat_bar_controls(u,W); return
	var gear_rect = Rect2(Vector2(W-16.0*u-44.0*u,0),Vector2(44,44)*u)
	var gear = Button.new(); gear.focus_mode = Control.FOCUS_NONE; gear.tooltip_text = "SSRG settings"; put(gear,options_tiles,gear_rect)
	var face = SsrgGameArt.color("tile_a",Color(0.149,0.043,0.141))
	gear.add_theme_stylebox_override("normal",box(Color(face,.8),Color(pink(),.45),roundi(12.0*u)))
	gear.add_theme_stylebox_override("hover",box(Color(face.lightened(.12),.9),Color(pink(),.7),roundi(12.0*u)))
	gear.add_theme_stylebox_override("pressed",box(Color(pink(),.45),Color(pink(),.8),roundi(12.0*u)))
	gear.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	sprite(gear,"icon_setting",Rect2(Vector2(11,11)*u,Vector2(22,22)*u))
	gear.pressed.connect(open_ssrg_settings)
	if search.get_parent() != options_tiles:
		if search.get_parent(): search.get_parent().remove_child(search)
		options_tiles.add_child(search)
	search.position = Vector2(gear_rect.position.x-10.0*u-SEARCH_W*u,0); search.size = Vector2(SEARCH_W*u,28.0*u)
	search.add_theme_font_override("font",font_title()); search.add_theme_font_size_override("font_size",roundi(13.0*u))
	for state in ["normal","focus"]:
		var field = box(Color(1,1,1,.1 if state=="focus" else .06),Color(pink(),.75 if state=="focus" else .25),roundi(14.0*u))
		field.content_margin_left = 12.0*u; field.content_margin_right = 6.0*u
		search.add_theme_stylebox_override(state,field)
	search_stats = skd_label(options_tiles,stats_text,Rect2(Vector2(search.position.x,29.0*u),Vector2(SEARCH_W*u,15.0*u)),font_title(),9.5*u,Color(1,1,1,.6))
	refresh_speed()

# --- SSRG settings: everything that only changes SSRG games, kept here instead of the global Settings ---
# Two columns. Play: note speed, note size, X judge, touch sync, disable health. Look & songs: SYNK look,
# Unified UI, Skin, add songs and log out. All settings opens the global Settings.
var ssrg_settings: Control
func open_ssrg_settings() -> void:
	close_ssrg_settings()
	SkdAudio.play(self,"select")
	var u = unit(); var page = page_size()
	ssrg_settings = Control.new(); song_page.add_child(ssrg_settings); ssrg_settings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ssrg_settings.z_index = OVERLAY_Z
	var catcher = Button.new(); ssrg_settings.add_child(catcher); cover_screen(catcher); catcher.focus_mode = Control.FOCUS_NONE
	for state in ["normal","hover","pressed","focus"]: catcher.add_theme_stylebox_override(state,box(Color(0,0,0,.55),Color(0,0,0,0),0))
	catcher.pressed.connect(close_ssrg_settings)
	var play_rows: Array = [
		["Note speed","1.0 to 10.0; 3.0 is standard.","stepper",func(): return "%.1f" % game.ssrg_speed_setting(),func(d): change_speed(SPEED_STEP*d)],
		["Note size","Tap to cycle the note size.","cycle",func(): return "%d%%" % roundi(game.ssrg_note_scale()*100.0),func(): cycle_note_size()],
		["X judge","S.PERFECT also needs your touch near the lane centre.","toggle",bool(game.prefs.get_value("ssrg","x_judgement",false)),func(on): game.prefs.set_value("ssrg","x_judgement",on); game.prefs.save("user://preferences.cfg")],
		["Touch sync","Positive makes up for touches that arrive late.","stepper",func(): return ("%+d ms" % int(game.ssrg_touch_sync_ms)) if int(game.ssrg_touch_sync_ms) != 0 else "0 ms",func(d): game.change_ssrg_touch_sync(game.ssrg_touch_sync_ms+5.0*d)],
		["Disable health","Health stays full and you never fail.","toggle",game.ssrg_health_disabled,func(on): game.change_ssrg_health_disabled(on)]]
	var look_rows: Array = [["SYNK look","Flat song list and results. Off shows each game's own art.","toggle",flat(),func(on): set_flat(on)],["Unified UI","Every SSRG game uses the SYNK gold look.","toggle",SsrgGameArt.unified,func(on): game.change_unified_ui(on); refresh_songs()]]
	# Always offered: SSRG songs play on the SSRG highway whatever the main highway style is.
	look_rows.append(["Skin","SMTOWN, PLEDIS, SBTS, Current, or Loop (each in turn).","cycle",func(): return game.SSRG_LOOK_NAMES[game.ssrg_look_setting()],func(): cycle_ssrg_look()])
	look_rows.append(["Add songs","Import song files or scan the phone's folders.","actions",[["Files",func(): close_ssrg_settings(); open_import()],["Scan",func(): close_ssrg_settings(); scan_phone()]],null])
	if game.app_login != null and game.app_login.required():
		look_rows.append(["Log out","Sign out of SYNK.","actions",[["Log out",func(): close_ssrg_settings(); log_out()]],null])
	var gap = 28.0; var column = clampf((page.x/u-40.0-48.0-gap)*.5,470.0,600.0); var row_h = 98.0
	var width = 24.0*2.0+column*2.0+gap
	var height = 112.0+maxi(play_rows.size(),look_rows.size())*row_h+10.0
	var sheet = Panel.new(); ssrg_settings.add_child(sheet); sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet.size = Vector2(width,height)*u; sheet.position = ((page-sheet.size)*.5).max(Vector2.ZERO)
	var plate = box(Color(SsrgGameArt.tint("panel",Color(0.031,0.035,0.082)),.98),Color(pink(),.4),roundi(18.0*u)); plate.shadow_color = Color(0,0,0,.5); plate.shadow_size = roundi(16.0*u)
	sheet.add_theme_stylebox_override("panel",plate)
	skd_label(sheet,"SSRG settings",Rect2(Vector2(24,22)*u,Vector2(400,40)*u),font_bold(),26.0*u,Color.WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	var close = touch(sheet,Rect2(Vector2(width-78.0,8.0)*u,Vector2(66,66)*u),close_ssrg_settings); close.tooltip_text = "Close"
	sprite(close,"close_x",Rect2(Vector2(21,21)*u,Vector2(24,24)*u))
	for c in 2:
		var left = 24.0+c*(column+gap)
		skd_label(sheet,"PLAY" if c == 0 else "LOOK & SONGS",Rect2(Vector2(left,80.0)*u,Vector2(column,26)*u),font_bold(),16.5*u,Color(pink(),.9),HORIZONTAL_ALIGNMENT_LEFT)
		var list: Array = play_rows if c == 0 else look_rows
		for i in list.size():
			settings_row(sheet,list[i],Vector2(left,112.0+i*row_h),column,row_h)
	var all = touch(sheet,Rect2(Vector2(width-78.0-212.0,8.0)*u,Vector2(200.0,66.0)*u),func(): close_ssrg_settings(); game.open_lobby_settings())
	all.tooltip_text = "All settings"
	var all_box = Panel.new(); put(all_box,all,Rect2(Vector2.ZERO,all.size)); all_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	all_box.add_theme_stylebox_override("panel",box(Color(1,1,1,.06),Color(1,1,1,.12),roundi(33.0*u)))
	skd_label(all,"All settings  ›",Rect2(Vector2.ZERO,all.size),font_title(),18.0*u,Color(1,1,1,.8))

# One row: [title, hint, kind, value or read(), callback]; kind is toggle, stepper, cycle or actions.
func settings_row(sheet: Control, info: Array, at: Vector2, width: float, height: float) -> void:
	var u = unit()
	block(sheet,Rect2(at*u,Vector2(width,1.0)*u),Color(1,1,1,.07))
	var control_w = {"toggle":120.0,"stepper":236.0,"cycle":140.0,"actions":126.0*(info[3].size() if info[3] is Array else 1)}.get(str(info[2]),200.0)
	skd_label(sheet,str(info[0]),Rect2((at+Vector2(0,10))*u,Vector2(width-control_w-16.0,30)*u),font_title(),20.0*u,Color.WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	var hint = skd_label(sheet,str(info[1]),Rect2((at+Vector2(0,41))*u,Vector2(width-control_w-16.0,50)*u),font_title(),16.5*u,Color(1,1,1,.55),HORIZONTAL_ALIGNMENT_LEFT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	hint.clip_text = false; hint.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING; hint.max_lines_visible = 2
	var control_top = at.y+(height-66.0)*.5
	match str(info[2]):
		"toggle": settings_toggle(sheet,Rect2(Vector2(at.x+width-120.0,control_top)*u,Vector2(120,66)*u),bool(info[3]),info[4])
		"stepper": settings_stepper(sheet,Rect2(Vector2(at.x+width-236.0,control_top)*u,Vector2(236,66)*u),info[3],info[4])
		"cycle":
			var read: Callable = info[3]; var act: Callable = info[4]
			var b = settings_button(sheet,Rect2(Vector2(at.x+width-140.0,control_top)*u,Vector2(140,66)*u),read.call())
			b.pressed.connect(func(): act.call(); b.text = read.call())
		"actions":
			var actions: Array = info[3]; var x = at.x+width+6.0
			for k in range(actions.size()-1,-1,-1):
				x -= 126.0
				var b = settings_button(sheet,Rect2(Vector2(x,control_top)*u,Vector2(120,66)*u),str(actions[k][0]))
				b.pressed.connect(actions[k][1])

func settings_button(parent: Control, rect: Rect2, caption: String) -> Button:
	var u = unit()
	var b = Button.new(); b.text = caption; b.focus_mode = Control.FOCUS_NONE; put(b,parent,rect)
	b.add_theme_font_override("font",font_bold()); b.add_theme_font_size_override("font_size",roundi(18.0*u))
	b.add_theme_stylebox_override("normal",box(Color(1,1,1,.07),Color(1,1,1,.18),roundi(rect.size.y*.5)))
	b.add_theme_stylebox_override("hover",box(Color(1,1,1,.12),Color(pink(),.5),roundi(rect.size.y*.5)))
	b.add_theme_stylebox_override("pressed",box(Color(pink(),.45),Color(pink(),.8),roundi(rect.size.y*.5)))
	b.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	for color_state in ["font_color","font_hover_color","font_pressed_color"]: b.add_theme_color_override(color_state,Color.WHITE)
	b.pressed.connect(func(): SkdAudio.play(self,"select"))
	return b

func close_ssrg_settings() -> void:
	if ssrg_settings and is_instance_valid(ssrg_settings):
		ssrg_settings.queue_free()
		# The bar and the screen show what changed here.
		if is_visible_in_tree(): build_bar_controls()
	ssrg_settings = null

# An ON / OFF pill in the accent colour.
func settings_toggle(parent: Control, rect: Rect2, on: bool, callback: Callable) -> Button:
	var u = unit()
	var pill = Button.new(); pill.toggle_mode = true; pill.button_pressed = on; pill.focus_mode = Control.FOCUS_NONE
	put(pill,parent,rect)
	var paint = func():
		var lit = pill.button_pressed
		var look = box(Color(pink(),.9) if lit else Color(1,1,1,.07),Color(pink(),.9) if lit else Color(1,1,1,.18),roundi(rect.size.y*.5))
		for state in ["normal","hover","pressed","focus","hover_pressed"]: pill.add_theme_stylebox_override(state,look)
		pill.text = "ON" if lit else "OFF"
		for color_state in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]: pill.add_theme_color_override(color_state,Color.WHITE if lit else Color(1,1,1,.6))
	pill.add_theme_font_override("font",font_bold()); pill.add_theme_font_size_override("font_size",roundi(18.0*u))
	paint.call()
	pill.toggled.connect(func(value): SkdAudio.play(self,"select"); paint.call(); callback.call(value))
	return pill

# − value +: read() gives the text shown, step(direction) changes the value.
func settings_stepper(parent: Control, rect: Rect2, read: Callable, step: Callable) -> void:
	var u = unit()
	var holder = Panel.new(); put(holder,parent,rect); holder.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.add_theme_stylebox_override("panel",box(Color(1,1,1,.06),Color(1,1,1,.16),roundi(rect.size.y*.5)))
	var readout = skd_label(holder,str(read.call()),Rect2(Vector2(70,0)*u,Vector2(rect.size.x/u-140.0,rect.size.y/u)*u),font_bold(),19.0*u,Color.WHITE)
	for pair in [["−",0.0,-1],["+",rect.size.x/u-70.0,1]]:
		var b = Button.new(); b.text = pair[0]; b.flat = true; b.focus_mode = Control.FOCUS_NONE
		put(b,holder,Rect2(Vector2(float(pair[1])*u,0),Vector2(70.0*u,rect.size.y)))
		b.add_theme_font_size_override("font_size",roundi(28.0*u))
		for color_state in ["font_color","font_hover_color","font_pressed_color"]: b.add_theme_color_override(color_state,pink() if color_state != "font_color" else Color.WHITE)
		var direction = int(pair[2])
		b.pressed.connect(func(): step.call(direction); readout.text = str(read.call()))

func auto_play_on() -> bool: return bool(game.prefs.get_value("ssrg","auto_play",false))
func toggle_auto_play() -> void:
	SkdAudio.play(self,"select")
	game.prefs.set_value("ssrg","auto_play",not auto_play_on()); game.prefs.save("user://preferences.cfg")
	refresh_detail()

# SYNK's own song list (the lobby) shows SYNK songs; an imported SSRG song joins it once added here (its saved
# "synk_list" flag; the lobby shows flagged songs too). Its charts are already SYNK charts, so it plays like any song.
func in_synk_list(id: String) -> bool:
	for song in game.library.songs:
		if str(song.id) == id: return bool(song.get("synk_list",false))
	return false
func set_in_synk_list(id: String, on: bool) -> void:
	for song in game.library.songs:
		if str(song.id) != id: continue
		if on: song["synk_list"] = true
		else: song.erase("synk_list")
		if game.library.atomic_write(game.library.root_path.path_join("songs/library.json"),game.library.songs) != OK:
			status_label.text = "Could not save the song list."; return
		status_label.text = ("Added %s to SYNK's song list." if on else "Removed %s from SYNK's song list.") % str(song.get("title",""))
		if game.lobby and game.lobby.has_method("refresh_tracks"): game.lobby.refresh_tracks()
		return
# The magnifier on the chosen card: add it to (or remove it from) SYNK's song list, then the song's options.
func open_song_menu(id: String, anchor: Control) -> void:
	var listed = in_synk_list(id)
	var items: Array = [["Remove from SYNK song list" if listed else "Add to SYNK song list",func(): set_in_synk_list(id,not listed)]]
	items.append_array(song_tools(id))
	open_menu(anchor,items,true)

# The song's options (from the ≡ menu). Delete keeps the menu open: its first tap arms it, the second deletes.
func song_tools(id: String) -> Array:
	var tools: Array = [["Song details",func(): game.open_song_details(id)],["Change cover",choose_cover],["Change background",choose_background]]
	if game.has_custom_cover(id): tools.append(["Remove cover",func(): game.remove_cover(id); card_color_cache.erase(id); refresh_songs()])
	if game.has_background(id): tools.append(["Remove background",func(): game.remove_background(id); refresh_detail()])
	tools.append(["Preview: " + ("on" if preview_enabled() else "off"),toggle_preview])
	tools.append(["Delete song",delete_selected,true])
	return tools

# A list popup in SKD's dark style, under its button (the sort list, song options, add songs).
func open_menu(anchor: Control, items: Array, quiet: bool = false) -> void:
	close_menu()
	if not quiet: SkdAudio.play(self,"select")
	var u = unit()
	menu_layer = Control.new(); song_page.add_child(menu_layer); menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_layer.z_index = OVERLAY_Z
	var catcher = Button.new(); menu_layer.add_child(catcher); cover_screen(catcher)
	catcher.focus_mode = Control.FOCUS_NONE
	for state in ["normal","hover","pressed","focus"]: catcher.add_theme_stylebox_override(state,box(Color(0,0,0,.25),Color(0,0,0,0),0))
	catcher.pressed.connect(close_menu)
	var row_height = 66.0*u; var width = maxf(360.0*u,anchor.size.x if anchor else 0.0)
	var sheet = Panel.new(); menu_layer.add_child(sheet)
	var plate = StyleBoxFlat.new(); plate.bg_color = SsrgGameArt.tint("panel",Color(0.031,0.035,0.082,.96)); plate.border_color = Color(1,1,1,.25); plate.set_border_width_all(1)
	# The flat look: a surface panel (radius 16, 1.5 px edge) with Inter Tight rows and a coral highlight.
	if flat():
		plate.bg_color = Color(FLAT_SURFACE,.98); plate.border_color = Color(1,1,1,.12); plate.set_border_width_all(maxi(1,roundi(1.5*u))); plate.set_corner_radius_all(roundi(16.0*u))
	sheet.add_theme_stylebox_override("panel",plate)
	var corner = anchor.get_global_rect().position - menu_layer.get_global_rect().position + Vector2(0,anchor.size.y+4.0*u) if anchor else Vector2(16,80)*u
	sheet.size = Vector2(width,items.size()*row_height+8.0*u)
	sheet.position = Vector2(clampf(corner.x,8,menu_layer.size.x-width-8),clampf(corner.y,8,maxf(8.0,menu_layer.size.y-sheet.size.y-8)))
	for i in items.size():
		var item: Array = items[i]
		var button = Button.new(); sheet.add_child(button); button.focus_mode = Control.FOCUS_NONE
		button.position = Vector2(4.0*u,4.0*u+i*row_height); button.size = Vector2(width-8.0*u,row_height)
		button.text = "   " + str(item[0]); button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_override("font",inter(600) if flat() else font_title()); button.add_theme_font_size_override("font_size",roundi((19.0 if flat() else 20.0)*u))
		var danger = str(item[0]).begins_with("Delete")
		for color_state in ["font_color","font_hover_color","font_pressed_color"]: button.add_theme_color_override(color_state,Color("ff8a7a") if danger else (FLAT_TEXT if flat() else Color.WHITE))
		for state in ["normal","focus"]: button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		for state in ["hover","pressed"]: button.add_theme_stylebox_override(state,box(Color(FLAT_CORAL if flat() else pink(),.18),Color(0,0,0,0),roundi(10.0*u) if flat() else 0))
		var keep_open = item.size() > 2 and bool(item[2])
		if keep_open: delete_button = button
		var callback: Callable = item[1]
		button.pressed.connect(func():
			if not keep_open: close_menu()
			callback.call())

func close_menu() -> void:
	if menu_layer and is_instance_valid(menu_layer):
		if menu_layer.get_parent(): menu_layer.get_parent().remove_child(menu_layer)
		trash.append(menu_layer)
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
	SkdAudio.play(self,"select")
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
	card_color_cache.erase(selected_id)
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

# A game pack's songs: the import window opens on them with the pack's song details loaded.
func import_game_pack(path:String,details:String) -> void:
	import_wizard.open()
	# A pack imports by itself: one loader, then a report of what still needs a hand.
	if not import_wizard.job.busy():
		import_wizard.clear()
		import_wizard.start_automatic(preload("res://scripts/ssrg_game_catalog.gd").display_name(str(selected_game)))
	if not details.is_empty():import_wizard.set_csv(details)
	import_wizard.add_sources(PackedStringArray([path]))

func refresh_staged() -> void:
	# Kept for older callers; the review wizard owns its current selection.
	if import_wizard:import_wizard.update_controls()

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


# sound-4 / enter-leave-1: Start plays SELECT, the preview fades out over 0.7 s and the screen fades
# to black over 0.5 s; the run opens when the fade ends (and the song is loaded).
func play(id: String, variant: String, automated: bool) -> void:
	if touch_locked() or not pending.is_empty(): return
	var index = -1
	for i in game.library.songs.size():
		if str(game.library.songs[i].id) == id: index = i + 1
	if index < 0 or variant.is_empty(): return
	SkdAudio.play(self,"select")
	game.prefs.set_value("charts",id,variant)
	if not selected_game.is_empty(): game.prefs.set_value("ssrg_last_song",selected_game,id)
	game.prefs.set_value("ssrg_played_at",id,Time.get_unix_time_from_system())
	game.prefs.save("user://preferences.cfg")
	return_game = selected_game
	pending = {"id":id,"variant":variant,"auto":automated}
	preview_delay = -1.0
	if preview_fade: preview_fade.kill()
	if preview_player.playing:
		preview_fade = preview_player.create_tween()
		preview_fade.tween_property(preview_player,"volume_db",-60.0,.7).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		preview_fade.tween_callback(preview_player.stop)
	# No fade to black (SKD's enter-leave-1): the run opens as soon as the song is loaded, straight into its
	# loading screen. The touch lock still stops a second tap.
	launch_at = -1.0
	lock_touch(.5)
	if game.select_song(index): pass

func _process(delta: float) -> void:
	empty_trash()
	repeat_held_speed(delta)
	finish_preview_load()
	sweep_clock += delta; update_sweep()
	touch_lock.visible = touch_locked()
	if carousel_drag: carousel_drag.set_process_input(not touch_locked())
	if status_label.text != status_shown:
		status_shown = status_label.text; status_time = 2.5 if not status_shown.is_empty() else 0.0
	if status_time > 0.0:
		status_time -= delta
		status_label.modulate.a = clampf(status_time/.3,0.0,1.0)
	else: status_label.modulate.a = 0.0
	# Hidden, not only clear, between messages: a screen's entrance fades its children's opacity in, and an
	# empty toast would show as a dark bar while it does.
	status_label.visible = status_time > 0.0 and not status_shown.is_empty()
	if preview_delay >= 0:
		preview_delay -= delta
		if preview_delay < 0: start_preview()
	for i in mini(ROWS_PER_FRAME,row_queue.size()):
		var item = row_queue.pop_front()
		var added: Control = item if item is Control else song_row(item)
		song_list.add_child(added)
		# Once the selected card is laid out, the shelf opens centred on it (and the slide starts).
		if str(added.get_meta("song_id","")) == selected_id:
			slide_queued = true
			get_tree().process_frame.connect(func():
				center_selected(false)
				slide_queued = false
				if slide_pending: start_sort_slide(),CONNECT_ONE_SHOT)
	# Song slots: wait one frame for the shelf to lay them out, centre the chosen song, then build the
	# cards on screen (a few a frame) and slide them in once they are all there.
	var cards_ready = true
	if browsing_groups() and center_pending:
		# Groups: once every card is on the shelf and laid out, it opens at the chosen song's group.
		cards_ready = false
		if row_queue.is_empty():
			if cards_wait > 0: cards_wait -= 1
			else: center_pending = false; center_selected(false)
	elif cards_wait > 0: cards_wait -= 1; cards_ready = false
	elif center_pending:
		center_pending = false; center_selected(false); cards_ready = false
	else: cards_ready = build_near_cards(4 if slide_pending else 6,1)
	# Without a selected card on the shelf (groups, or a search that hides it), slide in once the
	# first screenful is laid out.
	if slide_pending and not slide_queued and cards_ready and row_queue.is_empty():
		slide_queued = true
		get_tree().process_frame.connect(func():
			slide_queued = false
			if slide_pending: start_sort_slide(),CONNECT_ONE_SHOT)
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
			if visible and not keep_shelf(): refresh_songs()
	if launch_at >= 0.0:
		launch_at -= delta
		if launch_at >= 0.0: return
	if not visible or pending.is_empty() or game.loading_song_index > 0: return
	launch_at = -1.0
	if str(game.song.id) == str(pending.id): launch()
	else: pending = {}; status_label.text = "Could not load this song."

# SSRG skin: SuperStar BTS's gem notes, PLEDIS, the old STAYC UI, the current SKD art or Loop, in turn.
func cycle_ssrg_look() -> void:
	SkdAudio.play(self,"select")
	var looks: Array = game.SSRG_LOOKS
	game.change_ssrg_look(looks[(looks.find(game.ssrg_look_setting())+1)%looks.size()])

func launch() -> void:
	var run = pending; pending = {}
	game.features.choose_level(str(run.variant))
	var notes: Array = game.baseline_notes()
	if notes.is_empty(): status_label.text = "This chart could not be loaded."; return
	notes=notes.duplicate(true)
	for note in notes:
		if note.kind=="slide": note.ssrg_path=true
	status_label.text = ""
	preview_delay = -1.0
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
	# layout-4: completed plays per song (auto runs are not counted), shown beside each card's heart.
	var id = str(running.id)
	game.prefs.set_value("ssrg_plays",id,play_count(id)+1)
	var key = id+"|"+str(running.variant)
	var previous = best(id,str(running.variant))
	var record = previous.duplicate()
	if int(game.score) > int(previous.get("score",-1)):
		record = {"score":int(game.score),"rank":game.rank_name(),"combo":int(game.max_combo),"accuracy":snappedf(game.accuracy(),.01)}
	# The SKD stars and the all-SUPER-PERFECT flag keep their best ever, whichever run had the best score.
	record["stars"] = maxi(int(previous.get("stars",0)),SkdResult.star_count(game.judgment_counts))
	record["prism"] = bool(previous.get("prism",false)) or SkdResult.all_super_perfect(game.judgment_counts)
	game.prefs.set_value("ssrg_best_v2",key,record)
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
