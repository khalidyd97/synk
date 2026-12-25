extends Control
# Song details, opened from the song browser: title, artist, album, track number, album art
# and the gameplay background shown behind the highway. Nothing is written until SAVE.
const Action = preload("res://scripts/settings_action.gd")
const TEXT = Color("f4f1ea")
const MUTED = Color("bcb7ad")
const ACCENT = Color("ff8a5b")

var game: Control
var song_id = ""
var canvas: Control
var heading: Label
var fields: Dictionary = {}
var cover_preview: TextureRect
var cover_note: Label
var background_preview: TextureRect
var background_black: ColorRect
var background_note: Label
var remove_cover_button: Button
var remove_background_button: Button
var choose_cover_button: Button
var message: Label
var picker: FileDialog
var picking = ""
var recognition:Node
var recognition_button:Button
var recognition_setup:ConfirmationDialog
var recognition_token:LineEdit
var recognition_fallback_token:LineEdit
const TOKEN_FILE="user://recognition.cfg"
# Pending edits: an Image to save, "remove", or null for unchanged.
var pending_cover: Variant = null
var pending_background: Variant = null

func style(fill: Color=Color(1,1,1,.05),edge: Color=Color("34353a"),radius: int=22) -> StyleBoxFlat:
	var box=StyleBoxFlat.new(); box.bg_color=fill; box.border_color=edge; box.set_corner_radius_all(radius); box.set_border_width_all(1); return box
func place(node: Control,parent: Control,x: float,y: float,w: float,h: float) -> Control:
	parent.add_child(node); node.position=Vector2(x,y); node.size=Vector2(w,h); return node
func label(parent: Control,value: String,x: float,y: float,w: float,h: float,font_size: int,tint: Color=TEXT) -> Label:
	var n=Label.new(); place(n,parent,x,y,w,h); n.text=value
	n.add_theme_font_size_override("font_size",font_size); n.add_theme_color_override("font_color",tint)
	n.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; n.mouse_filter=Control.MOUSE_FILTER_IGNORE
	n.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	return n
func action(parent: Control,value: String,x: float,y: float,w: float,h: float,callback: Callable,primary: bool=false) -> Button:
	var n=Action.new(); n.text=value; n.primary=primary; n.caption_size=22; place(n,parent,x,y,w,h)
	n.pressed.connect(func(): if not Action.was_dragged(n): callback.call())
	return n

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_STOP
	preload("res://scripts/modal_input.gd").register(self)
	var background=ColorRect.new(); add_child(background); background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var mat=preload("res://scripts/background_motion.gd").attach(background,preload("res://scripts/song_browser_background.gdshader"))
	mat.set_shader_parameter("ambience",Color(0.116,0.116,0.116))
	preload("res://scripts/screen_backdrop.gd").video(self,0.08,.5)  # magenta stage
	canvas=Control.new(); add_child(canvas); canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.theme=preload("res://scripts/game_theme.gd").arcade()
	resized.connect(layout); game.safe_area_changed.connect(layout); layout()
	var back=action(canvas,"‹",12,12,92,92,cancel); back.caption_size=38
	heading=label(canvas,"",122,12,600,92,42)
	var bold=FontVariation.new(); bold.base_font=preload("res://scripts/arcade_style.gd").HEAD; bold.variation_embolden=.5
	heading.add_theme_font_override("font",bold)
	# Cancel and Save sit at the top right, clear of the keyboard.
	for item in [["CANCEL",cancel,-412.0,-222.0],["SAVE",save,-212.0,-12.0]]:
		var b=action(canvas,item[0],0,0,0,0,item[1],item[0]=="SAVE"); b.caption_size=25
		b.anchor_left=1; b.anchor_right=1; b.offset_left=item[2]; b.offset_right=item[3]; b.offset_top=12; b.offset_bottom=104
	# Text details.
	var info=place(Panel.new(),canvas,12,120,706,644); info.add_theme_stylebox_override("panel",style())
	label(info,"Details",28,18,230,88,28)
	recognition_button=action(info,"RECOGNIZE SONG",386,18,300,88,configure_recognition)
	recognition_button.caption_size=22
	# name, caption, hint, x, y, width
	for field in [["title","Title","Song title",28.0,122.0,650.0],["artist","Artist","Artist name",28.0,292.0,650.0],["album","Album","Album name",28.0,462.0,436.0],["track","Track number","e.g. 3",484.0,462.0,194.0]]:
		label(info,field[1],field[3]+4,field[4],field[5],34,22,MUTED)
		var input=LineEdit.new(); place(input,info,field[3],field[4]+40,field[5],92)
		input.placeholder_text=field[2]; input.add_theme_font_size_override("font_size",26)
		var box=style(Color(1,1,1,.05),Color("34353a"),22); box.content_margin_left=24; box.content_margin_right=18
		input.add_theme_stylebox_override("normal",box)
		var focus=box.duplicate(); focus.border_color=ACCENT; input.add_theme_stylebox_override("focus",focus)
		input.text_submitted.connect(func(_text): input.release_focus())
		fields[field[0]]=input
	fields.track.max_length=4
	fields.track.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER
	fields.track.text_changed.connect(func(value):
		var digits=""
		for c in value: if c>="0" and c<="9": digits+=c
		if digits!=value:
			fields.track.text=digits; fields.track.caret_column=digits.length())
	# Artwork, as wide as the phone allows.
	var art=place(Panel.new(),canvas,734,120,710,644); art.add_theme_stylebox_override("panel",style())
	art.set_anchors_preset(Control.PRESET_TOP_WIDE); art.offset_left=734; art.offset_right=-12; art.offset_top=120; art.offset_bottom=764
	label(art,"Album art",28,18,400,34,22,MUTED)
	var cover_frame=place(Panel.new(),art,28,60,220,220); cover_frame.add_theme_stylebox_override("panel",style(Color(1,1,1,.05),Color("34353a"),18))
	cover_frame.clip_contents=true
	cover_preview=TextureRect.new(); place(cover_preview,cover_frame,0,0,220,220)
	cover_preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; cover_preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preload("res://scripts/screen_style.gd").round_cover(cover_preview,18)
	choose_cover_button=action(art,"CHOOSE IMAGE",268,60,230,88,func(): pick("cover"))
	remove_cover_button=action(art,"REMOVE",510,60,170,88,func(): pending_cover="remove"; refresh_previews())
	cover_note=label(art,"",272,162,408,110,22,MUTED); cover_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	cover_note.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	label(art,"Gameplay background",28,310,500,34,22,MUTED)
	var bg_frame=place(Panel.new(),art,28,352,300,169); bg_frame.add_theme_stylebox_override("panel",style(Color(1,1,1,.05),Color("34353a"),14))
	bg_frame.clip_contents=true
	background_black=ColorRect.new(); place(background_black,bg_frame,1,1,298,167); background_black.color=Color.BLACK
	background_preview=TextureRect.new(); place(background_preview,bg_frame,1,1,298,167)
	background_preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; background_preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	action(art,"CHOOSE IMAGE",346,352,186,88,func(): pick("background"))
	remove_background_button=action(art,"REMOVE",542,352,138,88,func(): pending_background="remove"; refresh_previews())
	background_note=label(art,"",350,454,330,120,22,MUTED); background_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	background_note.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	message=label(canvas,"",24,768,1400,44,22,Color("ff9bb5"))
	picker=FileDialog.new(); add_child(picker)
	picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE; picker.access=FileDialog.ACCESS_FILESYSTEM; picker.use_native_dialog=true
	picker.filters=PackedStringArray(["*.png,*.jpg,*.jpeg;Images;image/png,image/jpeg"])
	picker.file_selected.connect(picked)
	recognition=preload("res://scripts/music_recognition.gd").new();add_child(recognition)
	recognition.completed.connect(recognition_completed)
	recognition.progress.connect(func(text):if visible:message.text=text)
	recognition_setup=ConfirmationDialog.new();add_child(recognition_setup)
	recognition_setup.title="Recognize song";recognition_setup.ok_button_text="RECOGNIZE"
	recognition_setup.min_size=Vector2i(900,560); recognition_setup.theme=canvas.theme
	for b in [recognition_setup.get_ok_button(),recognition_setup.get_cancel_button()]: b.custom_minimum_size=Vector2(260,88); b.add_theme_font_size_override("font_size",24)
	preload("res://scripts/modal_input.gd").register(recognition_setup)
	var setup=VBoxContainer.new();recognition_setup.add_child(setup);setup.add_theme_constant_override("separation",16)
	var explanation=Label.new();setup.add_child(explanation);explanation.text="AcoustID first: sends a fingerprint, free for personal use.\nIf no match, AudD sends a 12-second audio excerpt.\nAudD account allowance applies. Leave its token blank to disable.\nReview results before SAVE. Keys stay on this device."
	recognition_token=LineEdit.new();setup.add_child(recognition_token);recognition_token.secret=true;recognition_token.placeholder_text="AcoustID application key"
	recognition_fallback_token=LineEdit.new();setup.add_child(recognition_fallback_token);recognition_fallback_token.secret=true;recognition_fallback_token.placeholder_text="AudD fallback token (optional)"
	var account=LinkButton.new();setup.add_child(account);account.text="Register a free application at acoustid.org"
	account.pressed.connect(func():OS.shell_open("https://acoustid.org/new-application"))
	for part in [explanation,recognition_token,recognition_fallback_token,account]: part.add_theme_font_size_override("font_size",24)
	for part in [recognition_token,recognition_fallback_token,account]: part.custom_minimum_size.y=88
	recognition_setup.confirmed.connect(start_recognition)
	visibility_changed.connect(func():
		if not visible:
			recognition.cancel();recognition_button.disabled=false;recognition_button.text="RECOGNIZE SONG";recognition_setup.hide())
	visible=false

func layout() -> void:
	if not canvas: return
	var available=game.safe_rect_for(self)
	var k=maxf(.1,minf(available.size.x/1456.0,available.size.y/819.0))
	canvas.scale=Vector2.ONE*k; canvas.size=available.size/k; canvas.position=available.position

func open(id: String) -> void:
	song_id=id; pending_cover=null; pending_background=null; message.text=""
	var entry: Dictionary=game.song_details_entry(id)
	# Show the same cleaned-up title the song lists use (no underscores or file tags).
	var clean_title=preload("res://scripts/lobby.gd").display_title(str(entry.get("title","")))
	heading.text=clean_title; fields.title.text=clean_title
	fields.artist.text=str(entry.get("artist",""))
	fields.album.text=str(entry.get("album",""))
	fields.track.text=str(int(entry.track)) if int(entry.get("track",0))>0 else ""
	refresh_previews()

# The album art and background previews show exactly what gameplay will use after SAVE.
func refresh_previews() -> void:
	var cover: Texture2D=null
	if pending_cover is Image: cover=ImageTexture.create_from_image(pending_cover)
	elif pending_cover==null and game.has_custom_cover(song_id): cover=game.cover_texture_for_id(song_id)
	var built_in=song_id=="eclipse" and cover==null
	if built_in: cover=game.ECLIPSE_COVER
	cover_preview.texture=cover if cover else preload("res://scripts/song_browser.gd").PLACEHOLDER
	remove_cover_button.disabled=not (pending_cover is Image or (pending_cover==null and game.has_custom_cover(song_id)))
	cover_note.text="Built-in cover. Choose an image to replace it." if built_in else ("Square images work best; others are cropped to the center." if cover else "No album art yet.")
	var background: Texture2D=null
	if pending_background is Image: background=ImageTexture.create_from_image(pending_background)
	elif pending_background==null and game.has_background(song_id): background=game.background_texture_for_id(song_id)
	remove_background_button.disabled=background==null
	if background:
		background_preview.texture=background; background_preview.modulate=Color.WHITE
		background_note.text="Shown behind the highway during play."
	elif cover:
		background_preview.texture=cover; background_preview.modulate=Color(1,1,1,.55)
		background_note.text="Not set: gameplay uses the album art."
	else:
		background_preview.texture=null
		background_note.text="Not set: gameplay uses a solid black background."

func pick(kind: String) -> void:
	picking=kind; message.text=""
	if NativeFilePicker.open_image(func(paths): picked(paths[0])): return
	if OS.get_name()=="iOS":
		picker.access=FileDialog.ACCESS_USERDATA; picker.current_dir="user://"
	picker.popup_centered_ratio(.75)

func picked(path: String) -> void:
	var result: Variant=game.load_picked_image(path)
	if result is String: message.text=result; return
	if picking=="cover": pending_cover=result
	else: pending_background=result
	refresh_previews()

func save() -> void:
	var error=""
	if pending_cover is Image: error=game.save_cover_image(song_id,pending_cover)
	elif pending_cover=="remove": game.remove_cover(song_id)
	if error.is_empty():
		if pending_background is Image: error=game.save_background_image(song_id,pending_background)
		elif pending_background=="remove": game.remove_background(song_id)
	if not error.is_empty(): message.text=error; return
	game.update_song_details(song_id,{"title":fields.title.text,"artist":fields.artist.text,"album":fields.album.text,"track":int(fields.track.text) if fields.track.text.is_valid_int() else 0})
	game.close_song_details()
	game.tell("Song details saved.")

func cancel() -> void:
	game.close_song_details()

func configure_recognition() -> void:
	var config=ConfigFile.new();config.load(TOKEN_FILE)
	recognition_token.text=str(config.get_value("acoustid","client",""))
	recognition_fallback_token.text=str(config.get_value("audd","token",""))
	recognition_setup.popup_centered()

func start_recognition() -> void:
	var token=recognition_token.text.strip_edges()
	if token.is_empty():message.text="Add an AcoustID application key to recognize songs.";return
	var entry=game.song_details_entry(song_id)
	var path="user://songs/"+str(entry.get("file",""))
	if song_id=="eclipse":message.text="Recognition is available for imported audio.";return
	var error=recognition.recognize(path,token,recognition_fallback_token.text)
	if not error.is_empty():message.text=error;return
	var config=ConfigFile.new();config.load(TOKEN_FILE);config.set_value("acoustid","client",token);config.set_value("audd","token",recognition_fallback_token.text.strip_edges());config.save(TOKEN_FILE)
	recognition_button.disabled=true;recognition_button.text="RECOGNIZING…"
	message.text="Looking up a local fingerprint with AcoustID…"

func recognition_completed(details:Dictionary,error:String) -> void:
	recognition_button.disabled=false;recognition_button.text="RECOGNIZE SONG"
	if not visible:return
	if not error.is_empty():message.text=error;return
	for key in ["title","artist","album","track"]:
		if details.has(key):fields[key].text=str(details[key])
	if details.get("cover") is Image:pending_cover=details.cover;refresh_previews()
	message.text="Match found with %s. Review the details and artwork, then SAVE." % str(details.get("provider","recognition"))
