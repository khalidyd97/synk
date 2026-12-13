extends Control
# flow-9: SKD's IngameLoadingView, built from the data SYNK has for an imported song (imported runs only).
# IngameLoadingScene.unity (CanvasScaler reference 1136x640): Padding/Normal/Top is a white 1002x100 bar at
# y +220 holding the Album (77x77 at x -450), MusicName (28 pt, x +110, y +18), GroupName (24 pt, y -18) and
# Difficult (24 pt, right -28, y +20), all black; LoadingGauge is an 8-unit strip on the bottom edge
# (back (.235,.235,.235), Bar (.043,.945,.851)). Phone screenshots: D:\SKD\test\pages\p9.png, p10.png.
# No record row: the scene's 'Middle' GameObject (MyRecord, World Record, profile) is saved inactive
# (m_IsActive 0), ShowNormalLayout only turns on normalBase, and p9/p10 show just the top bar, the logo
# background and the gauge. Also left out: the Bottom mission / challenge / reward boxes and the Masters Arena tag.
const BAR_COLOR=Color(0.043137256,0.94509804,0.8509804)
const GAUGE_BACK=Color(0.23529412,0.23529412,0.23529412)
const PADDING_BLACK=Color(0,0,0,0.3529412)
const DIFFICULTY_NAMES={4:"Easy",7:"Normal",13:"Hard"}

var game:Control
var progress:=0.0
var backdrop:TextureRect
var shade:ColorRect
var emblem:TextureRect
var pads:Array=[]
var top:ColorRect
var album:TextureRect
var music_name:Label
var group_name:Label
var difficulty:Label
var gauge_back:ColorRect
var gauge_bar:ColorRect

func _ready() -> void:
	name="SkdLoadingView";set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var base=ColorRect.new();add_child(base);base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);base.color=Color(.02,.0,.03)
	backdrop=TextureRect.new();add_child(backdrop);backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;backdrop.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	shade=ColorRect.new();add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.color=Color(0,0,0,.35)
	# SKD's loading art is its own logo over a soft background; an imported song shows its group emblem.
	emblem=TextureRect.new();add_child(emblem);emblem.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;emblem.modulate=Color(1,1,1,.85)
	for side in 2:
		var pad=ColorRect.new();add_child(pad);pad.color=PADDING_BLACK;pads.append(pad)
	top=ColorRect.new();add_child(top);top.color=Color.WHITE
	album=TextureRect.new();add_child(album);album.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;album.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	music_name=caption(Color.BLACK);group_name=caption(Color.BLACK)
	difficulty=caption(Color.BLACK);difficulty.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	gauge_back=ColorRect.new();add_child(gauge_back);gauge_back.color=GAUGE_BACK
	gauge_bar=ColorRect.new();add_child(gauge_bar);gauge_bar.color=BAR_COLOR
	for node in get_children():
		if node is Control:node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(layout)

func caption(color:Color,parent:Control=null) -> Label:
	var node=Label.new();(parent if parent else self).add_child(node)
	node.add_theme_color_override("font_color",color);node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	node.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;node.clip_text=true;node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return node

## Fills the view for the song about to play (called by stage_intro.begin for an imported run).
func setup(title:String,artist:String,lane_count:int,cover:Texture2D,background:Texture2D,group_emblem:Texture2D) -> void:
	music_name.text=title;group_name.text=artist
	difficulty.text=str(DIFFICULTY_NAMES.get(lane_count,"Lv %d" % lane_count))
	album.texture=cover
	backdrop.texture=preload("res://scripts/gaussian_blur.gd").of(background,48,4.0) if background else null
	emblem.texture=group_emblem
	if group_emblem and game and game.ssrg_playables:
		emblem.material=game.ssrg_playables.white_mark()
	progress=0.0;layout()

func unit() -> float:return size.y/640.0
# A rectangle centred at Unity (cx, cy) (y up from the screen centre) in the 1136x640 reference.
func box(cx:float,cy:float,w:float,h:float) -> Rect2:
	var u=unit();return Rect2(size*.5+Vector2(cx-w*.5,-cy-h*.5)*u,Vector2(w,h)*u)
func place(node:Control,rect:Rect2) -> void:node.position=rect.position;node.size=rect.size
func font(node:Label,points:float) -> void:node.add_theme_font_size_override("font_size",maxi(8,roundi(points*unit())))

func layout() -> void:
	if size.y<=0:return
	var u=unit()
	var safe=Rect2(Vector2.ZERO,size)
	if game and game.has_method("safe_rect_for"):safe=game.safe_rect_for(self)
	# PaddingBG Left/Right: translucent black outside the safe area.
	place(pads[0],Rect2(0,0,safe.position.x,size.y));place(pads[1],Rect2(safe.end.x,0,size.x-safe.end.x,size.y))
	# Where SKD's logo background sits: centred a little below the screen middle (p9/p10).
	place(emblem,box(0,-45,600,400))
	var bar=box(0,220,1002,100);place(top,bar)
	place(album,Rect2(bar.position+Vector2(501-450-38.5,50-38.5)*u,Vector2(77,77)*u))
	place(music_name,Rect2(bar.position+Vector2(110,50-18-20.5)*u,Vector2(720,41)*u));font(music_name,28)
	place(group_name,Rect2(bar.position+Vector2(110,50+18-18)*u,Vector2(720,36)*u));font(group_name,24)
	place(difficulty,Rect2(bar.position+Vector2(1002-28-240,50-20-18)*u,Vector2(240,36)*u));font(difficulty,24)
	# LoadingGauge: 8 units on the bottom edge across the padded area.
	place(gauge_back,Rect2(safe.position.x,size.y-8*u,safe.size.x,8*u))
	place(gauge_bar,Rect2(safe.position.x,size.y-8*u,safe.size.x*clampf(progress,0,1),8*u))

func _process(_delta:float) -> void:
	if visible:layout()
