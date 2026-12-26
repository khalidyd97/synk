extends Control

# Full-page settings opened from the lobby gear. BACK returns to the lobby.
const Action = preload("res://scripts/settings_action.gd")
const TEXT = Color("f4f1ea")
const MUTED = Color(0.8,0.82,0.95,.78)
const ACCENT = Color("ff8a5b")
# The least height of anything meant for a finger, in design units (a phone shows 86 as 38 points).
const TOUCH = 86.0

var game: Control
var note_speed_input: Stepper
var timing_input: Stepper
var bluetooth_toggle: Switch
var bluetooth_latency_input: Stepper
var song_preview_toggle: Switch
var metronome_toggle: Switch
var render_scale_buttons: Dictionary = {}
var look_color_pickers:Dictionary={}
var look_color_resets:Dictionary={}
var hit_size_input: Stepper
var style_tiles: Dictionary = {}
var synk_mode_switch: Switch
var lane_rings_switch: Switch
# The SSRG highway is a fixed flat view: its style hides the angle row.
var color_pickers: Dictionary = {}
var color_reset_buttons: Dictionary = {}
var color_mode_tiles: Dictionary = {}

# A − value + control. The value sits on a bar that also slides under a finger. Setting `value` (in
# code, with the buttons or by sliding) emits value_changed.
class Stepper extends Control:
    signal value_changed(value: float)
    var min_value = 0.0
    var max_value = 1.0
    var step = 1.0
    var suffix = ""
    var decimals = 0
    var minus: Button
    var plus: Button
    var readout: Label
    var bar: Control
    var _value = 0.0
    var value: float:
        get: return _value
        set(v):
            v = clampf(v,min_value,max_value)
            var changed = not is_equal_approx(v,_value)
            _value = v; refresh()
            if changed: value_changed.emit(v)
    var editable = true:
        set(v):
            editable = v
            if is_inside_tree():
                var old=get_meta("disabled_tween") if has_meta("disabled_tween") else null
                if old is Tween: old.kill()
                var tween=create_tween(); tween.tween_property(self,"modulate:a",1.0 if v else .35,.18)
                set_meta("disabled_tween",tween)
            else: modulate.a=1.0 if v else .35
            refresh()

    func _init(low: float, high: float, increment: float, start: float, unit: String, places: int) -> void:
        min_value = low; max_value = high; step = increment; suffix = unit; decimals = places; _value = start
        mouse_filter = Control.MOUSE_FILTER_PASS
        minus = Action.new(); minus.text = "−"; minus.caption_size = 30
        plus = Action.new(); plus.text = "+"; plus.caption_size = 30
        readout = Label.new(); readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        readout.add_theme_font_size_override("font_size",24); readout.add_theme_color_override("font_color",TEXT)
        readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
        bar = Control.new(); bar.mouse_filter = Control.MOUSE_FILTER_PASS
        bar.draw.connect(draw_bar); bar.gui_input.connect(slide)
        for node in [minus,bar,readout,plus]: add_child(node)
        anchor(minus,0,.22); anchor(bar,.24,.76); anchor(readout,.24,.76); anchor(plus,.78,1)
        minus.pressed.connect(func(): tap(-1))
        plus.pressed.connect(func(): tap(1))
        # Held − or +: after a short wait, keep stepping until released.
        repeat_timer = Timer.new(); add_child(repeat_timer)
        repeat_timer.timeout.connect(func():
            var held = minus if minus.is_pressed() else (plus if plus.is_pressed() else null)
            if held == null or not editable: repeat_timer.stop(); return
            repeated = true; value = snappedf(value + (step if held == plus else -step), step); repeat_timer.start(.07))
        for button in [minus,plus]: button.button_down.connect(func(): repeated = false; repeat_timer.start(.42))
        refresh()

    # The bar: how far along its range the value is. Slid sideways it follows the finger; an
    # up-and-down drag is left to the page.
    var sliding = false
    var held = false
    var slide_start = Vector2.ZERO
    var slide_from = 0.0
    func draw_bar() -> void:
        var plate=StyleBoxFlat.new(); plate.set_corner_radius_all(18); plate.bg_color=Color(1,1,1,.10 if sliding else .06)
        var rect=Rect2(Vector2(0,4),bar.size-Vector2(0,8)); bar.draw_style_box(plate,rect)
        var share=(_value-min_value)/maxf(.0001,max_value-min_value)
        if share>.004:
            plate.bg_color=Color(1,1,1,.26 if sliding else .16)
            bar.draw_style_box(plate,Rect2(rect.position,Vector2(maxf(36,rect.size.x*share),rect.size.y)))
    func slide(event: InputEvent) -> void:
        if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
            held=event.pressed and editable; sliding=false; slide_start=event.position; slide_from=_value; bar.queue_redraw()
        elif event is InputEventMouseMotion and held:
            if absf(event.position.x)>5000: held=false; sliding=false; bar.queue_redraw(); return
            var moved: Vector2=event.position-slide_start
            if not sliding and absf(moved.x)>10 and absf(moved.x)>absf(moved.y):
                sliding=true; slide_start.x=event.position.x; slide_from=_value
                var at=get_parent()
                while at:
                    if at is ScrollContainer and at.has_node("DragScroll"): at.get_node("DragScroll").stop()
                    at=at.get_parent()
            if sliding: value=snappedf(slide_from+(event.position.x-slide_start.x)/maxf(1,bar.size.x)*(max_value-min_value),step)

    var repeat_timer: Timer
    var repeated = false
    func tap(direction: int) -> void:
        repeat_timer.stop()
        # A hold already stepped; its release is not one more step.
        if repeated: repeated = false; return
        if editable and not Action.was_dragged(self): value = snappedf(value + step*direction, step)

    func anchor(node: Control, left: float, right: float) -> void:
        node.anchor_left = left; node.anchor_right = right; node.anchor_top = 0; node.anchor_bottom = 1
        node.offset_left = 0; node.offset_right = 0; node.offset_top = 0; node.offset_bottom = 0

    func refresh() -> void:
        if readout == null: return
        readout.text = (("%." + str(decimals) + "f") % _value) + suffix
        minus.disabled = not editable or _value <= min_value
        plus.disabled = not editable or _value >= max_value
        bar.queue_redraw()

    func sync_value(v: float) -> void:
        _value=clampf(v,min_value,max_value); refresh()

# An on/off switch. Uses Button's toggle mode, so button_pressed and toggled work as usual.
class Switch extends Button:
    var knob=0.0
    var engagement=0.0
    func _init() -> void:
        toggle_mode=true; focus_mode=Control.FOCUS_ALL
        mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
        for state in ["normal","hover","pressed","disabled","focus","hover_pressed"]: add_theme_stylebox_override(state,StyleBoxEmpty.new())
        button_down.connect(func(): preload("res://scripts/ui_sound.gd").play(self,"click"))
    func _process(delta: float) -> void:
        if not is_visible_in_tree(): return
        knob=lerpf(knob,1.0 if button_pressed else 0.0,1-exp(-delta*15))
        engagement=lerpf(engagement,1.0 if preload("res://scripts/ui_motion.gd").hovered(self) or has_focus() else 0.0,1-exp(-delta*16))
        queue_redraw()
    func _draw() -> void:
        # Same soft plate as the buttons; the track fills cream when on.
        var Soft=preload("res://scripts/soft_button.gd")
        Soft.draw_plate(self,size,"quiet",engagement,0.0,0.0,disabled,18.0)
        var caption="ON" if button_pressed else "OFF"
        draw_string(Soft.font_for(self),Vector2(20,size.y*.5+8),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("8f8b94").lerp(Soft.TEXT,knob))
        var track=Rect2(size.x-94,(size.y-42)*.5,80,42)
        var pill=StyleBoxFlat.new(); pill.set_corner_radius_all(21); pill.bg_color=Color("3a3840").lerp(Soft.CREAM,knob)
        draw_style_box(pill,track)
        draw_circle(Vector2(track.position.x+21+knob*38,track.get_center().y),15,Color("cfcbd2").lerp(Soft.INK,knob))

# A selectable tile previewing a note shape.
# A highway style choice drawn as a tiny rail pair and band.
class StyleTile extends Button:
    var style_name = "gold"
    var selected = false:
        set(v): selected = v; queue_redraw()
    func _init(kind: String) -> void:
        style_name = kind; focus_mode = Control.FOCUS_ALL
        mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
        for state in ["normal","hover","pressed","disabled","focus","hover_pressed"]: add_theme_stylebox_override(state,StyleBoxEmpty.new())
    func _draw() -> void:
        var box = StyleBoxFlat.new(); box.set_corner_radius_all(18)
        box.bg_color = Color(1,1,1,.13) if selected else Color(1,1,1,.06)
        box.border_color = Color("f4f1ea") if selected else Color("34353a")
        if preload("res://scripts/ui_motion.gd").hovered(self) or has_focus(): box.border_color=Color("d9d4ca")
        box.set_border_width_all(2 if selected else 1)
        draw_style_box(box,Rect2(Vector2.ZERO,size))
        if style_name in ["aurora","solar"]:
            var solar=style_name=="solar"
            draw_rect(Rect2(Vector2(8,8),Vector2(size.x-16,size.y*.59)),Color.BLACK)
            var rail=Color("f5c482") if solar else Color("a2efff")
            var a=Vector2(size.x*.48,size.y*.16);var b=Vector2(size.x*.52,size.y*.16)
            var c=Vector2(size.x*.85,size.y*.64);var d=Vector2(size.x*.15,size.y*.64)
            draw_colored_polygon(PackedVector2Array([a,b,c,d]),Color("090b12"))
            draw_line(a,d,rail.darkened(.5),5,true);draw_line(b,c,rail.darkened(.5),5,true)
            draw_line(a,d,rail,1.5,true);draw_line(b,c,rail,1.5,true)
            draw_line(a.lerp(d,.87),b.lerp(c,.87),rail,1.5,true)
            var font=preload("res://scripts/arcade_style.gd").HEAD;var title:String=preload("res://scripts/concept_highway.gd").LABELS[style_name]
            var width=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
            draw_string(font,Vector2((size.x-width)*.5,size.y*.88),title,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.WHITE)
            return
        var gold = style_name=="gold"
        if style_name=="ssrg":
            # Dark glass track, silver rails, glass band and one glossy note.
            var t0=size.y*.14; var b0=size.y*.66
            var pa=Vector2(size.x*.40,t0); var pb=Vector2(size.x*.60,t0); var pc=Vector2(size.x*.86,b0); var pd=Vector2(size.x*.14,b0)
            draw_colored_polygon(PackedVector2Array([pa,pb,pc,pd]),Color(.05,.055,.09))
            draw_line(pa,pd,Color(.92,.94,1.0),2.5,true); draw_line(pb,pc,Color(.92,.94,1.0),2.5,true)
            draw_line(pa.lerp(pd,.8),pb.lerp(pc,.8),Color(1,1,1,.85),2,true)
            var note: Texture2D=preload("res://assets/ssrg/tap.png"); var nw=size.x*.26
            draw_texture_rect(note,Rect2(Vector2(size.x*.5-nw*.5,size.y*.36),Vector2(nw,nw*note.get_height()/note.get_width())),false)
            var font=preload("res://scripts/arcade_style.gd").HEAD; var w=font.get_string_size("SSRG",HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
            draw_string(font,Vector2((size.x-w)*.5,size.y*.88),"SSRG",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color.WHITE)
            return
        var top = size.y*.14; var bottom = size.y*.66
        var a = Vector2(size.x*.40,top); var b = Vector2(size.x*.60,top)
        var c = Vector2(size.x*.86,bottom); var d = Vector2(size.x*.14,bottom)
        draw_colored_polygon(PackedVector2Array([a,b,c,d]),Color("050505") if gold else Color(1,1,1,.07))
        var band_top = lerpf(top,bottom,.72)
        draw_colored_polygon(PackedVector2Array([a.lerp(d,.72),b.lerp(c,.72),c,d]),Color(1.0,.86,.34) if gold else Color(.60,.36,1.0,.85))
        for rail in [[a,d,Color("d9d4ca")],[b,c,Color("d9d4ca")]]:
            if gold: draw_line(rail[0],rail[1],Color(1.0,.96,.88),6,true)
            else:
                draw_line(rail[0],rail[1],Color(rail[2],.3),8,true)
                draw_line(rail[0],rail[1],rail[2],2,true)
        var font = preload("res://scripts/arcade_style.gd").HEAD; var caption = style_name.to_upper()
        var width = font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
        draw_string(font,Vector2((size.x-width)*.5,size.y*.88),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color.WHITE if selected else Color(1,1,1,.65))

# Theme colors (fixed swatches) or adaptive colors (drawn from a cover-like gradient).
class ModeTile extends Button:
    var mode = "theme"
    var selected = false:
        set(v): selected = v; queue_redraw()
    func _init(kind: String) -> void:
        mode = kind; focus_mode = Control.FOCUS_ALL
        mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
        for state in ["normal","hover","pressed","disabled","focus","hover_pressed"]: add_theme_stylebox_override(state,StyleBoxEmpty.new())
    func _draw() -> void:
        var box = StyleBoxFlat.new(); box.set_corner_radius_all(18)
        box.bg_color = Color(1,1,1,.13) if selected else Color(1,1,1,.06)
        box.border_color = Color("f4f1ea") if selected else Color("34353a")
        if preload("res://scripts/ui_motion.gd").hovered(self) or has_focus(): box.border_color=Color("d9d4ca")
        box.set_border_width_all(2 if selected else 1)
        draw_style_box(box,Rect2(Vector2.ZERO,size))
        var center = Vector2(size.x*.5,size.y*.38)
        if mode == "theme":
            var swatches = [Color(1.0,.96,.88),Color(1.0,.86,.34),Color("d9d4ca"),Color("d9d4ca")]
            for i in swatches.size(): draw_circle(center+Vector2((i-1.5)*30,0),11,swatches[i])
        else:
            # A small "artwork" whose colors flow into the swatches beside it.
            var art = Rect2(center-Vector2(62,20),Vector2(40,40))
            draw_polygon(PackedVector2Array([art.position,art.position+Vector2(art.size.x,0),art.end,art.position+Vector2(0,art.size.y)]),
                PackedColorArray([Color("ff8a5b"),Color("ffd166"),Color("7b2cbf"),Color("ff8a5b")]))
            draw_line(center+Vector2(-14,0),center+Vector2(2,0),Color(1,1,1,.7),2,true)
            for i in 3: draw_circle(center+Vector2(18+i*24,0),9,[Color("ff8a5b"),Color("ffd166"),Color("ff8a5b")][i])
        var font = preload("res://scripts/arcade_style.gd").HEAD; var caption = mode.to_upper()
        var width = font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x
        draw_string(font,Vector2((size.x-width)*.5,size.y*.88),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,23,Color.WHITE if selected else Color(1,1,1,.65))

var canvas: Control
var page_host: Panel
var pages: Dictionary={}
var nav_buttons: Dictionary={}
var selected_page="gameplay"
var page_tween: Tween
var sizing_inputs: Dictionary={}
var effect_inputs: Dictionary={}
var authoring_switches: Dictionary={}
var speed_button: Button
var back_button: Button
var subtab_buttons: Dictionary={}
var selected_sections: Dictionary={}
var trail_style_input: OptionButton
var rail_design_input: OptionButton
var hit_style_input: OptionButton
var rail_design_row: Control
var highway_design_input: OptionButton
var highway_design_row: Control
var backdrop_cards: Dictionary = {}
var backdrop_row: Control
var note_thickness_input: OptionButton
var note_design_cards: Dictionary = {}
const PAGE_NAMES={"gameplay":"Gameplay","audio":"Audio & sync","visuals":"Visual effects","editor":"Editor preferences"}
const SUBPAGES={"gameplay":{"play":"Play","browsing":"Browsing"},"audio":{"timing":"Timing","headset":"Headset"},"visuals":{"highway":"Highway","notes":"Notes","hits":"Hit effects","stage":"Stage effects","colors":"Colors"},"editor":{"recording":"Recording","guides":"Guides & audio"}}
const SUBPAGE_HINTS={"colors":"Choose Theme in Highway to use custom colors. Adaptive keeps your choices saved.","play":"Tune how notes travel while you play.","browsing":"Choose how the song library behaves.","timing":"Match the judgment timing to your music.","headset":"Compensate for wireless audio delay.","highway":"Choose your rail style and colors. Gameplay uses the SSRG view.","notes":"Choose trail styles and sizes.","hits":"Tune hit style, size, colour and brightness.","stage":"Choose your stage atmosphere.","recording":"Personal recording aids and playback preferences.","guides":"Listen for the rhythm while you create charts."}
const PAGE_HINTS={"gameplay":"Tune your highway and browsing experience.","audio":"Match your taps to the music and your headset.","visuals":"Customize the highway, note sizes and stage effects.","editor":"Personal preferences for every chart you create."}

func style(fill: Color=Color(1,1,1,.05),edge: Color=Color("34353a"),radius: int=22) -> StyleBoxFlat:
    # Album Takeover: dark fills become frosted glass and outlines go away.
    var box=StyleBoxFlat.new(); box.bg_color=Color(1,1,1,.05) if fill.a>.5 and fill.get_luminance()<.14 else fill
    box.set_corner_radius_all(radius); box.anti_aliasing=true; return box
func place(node: Control,parent: Control,x: float,y: float,w: float,h: float) -> void:
    parent.add_child(node); node.position=Vector2(x,y); node.size=Vector2(w,h)
func label(parent: Node,value: String,font_size: int=20,tint: Color=TEXT) -> Label:
    var n=Label.new(); parent.add_child(n); n.text=value
    # Never smaller than 21: about 9.5 points on a phone.
    font_size=maxi(22,roundi(font_size*1.15))
    n.add_theme_font_size_override("font_size",font_size); n.add_theme_color_override("font_color",tint)
    n.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; n.mouse_filter=Control.MOUSE_FILTER_IGNORE
    n.custom_minimum_size.y=font_size+8
    n.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
    return n
func action(parent: Node,value: String,callback: Callable,primary: bool=false) -> Button:
    var n=Action.new(); n.text=value; n.primary=primary; n.caption_size=23
    n.custom_minimum_size=Vector2(0,TOUCH+4); parent.add_child(n)
    n.pressed.connect(func(): if not Action.was_dragged(n): callback.call())
    return n
func connect_switch(control: Switch,callback: Callable) -> void:
    control.toggled.connect(func(on):
        if Action.was_dragged(control): control.set_pressed_no_signal(not on)
        else: callback.call(on))
# The note selector: one card per design that is offered (main.gd synk_note_design_choices), each
# showing that design's own tap, hold and flick; tap a card to use it. The chosen one is outlined.
func build_note_design_selector(items: VBoxContainer) -> void:
    note_design_cards.clear()
    var panel=row(items,"Note design","SYNK mode: the look of every note. Tap a design to use it.",300)
    var captions: VBoxContainer=(panel.get_meta("control_line") as HBoxContainer).get_child(0)
    var scroll=ScrollContainer.new(); scroll.custom_minimum_size=Vector2(0,196)
    scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; captions.add_child(scroll)
    drag_strip(scroll)
    var strip=HBoxContainer.new(); strip.add_theme_constant_override("separation",14); scroll.add_child(strip)
    for key in game.synk_note_design_choices():
        var id: String=key
        var card=Button.new(); card.custom_minimum_size=Vector2(360,186); card.focus_mode=Control.FOCUS_NONE
        card.mouse_filter=Control.MOUSE_FILTER_PASS
        var box=VBoxContainer.new(); box.mouse_filter=Control.MOUSE_FILTER_IGNORE; box.position=Vector2(12,10); box.size=Vector2(336,166)
        box.add_theme_constant_override("separation",8); card.add_child(box)
        var notes=HBoxContainer.new(); notes.mouse_filter=Control.MOUSE_FILTER_IGNORE; notes.custom_minimum_size=Vector2(336,124)
        notes.add_theme_constant_override("separation",8); notes.alignment=BoxContainer.ALIGNMENT_CENTER; box.add_child(notes)
        for texture in note_design_samples(id):
            var face=TextureRect.new(); face.mouse_filter=Control.MOUSE_FILTER_IGNORE; face.texture=texture
            face.custom_minimum_size=Vector2(106,124); face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
            face.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED; notes.add_child(face)
        var name_label=label(box,game.SYNK_NOTE_DESIGNS[id],16); name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
        card.pressed.connect(func():
            if Action.was_dragged(card): return
            game.change_synk_note_design(id); refresh_note_design_cards())
        strip.add_child(card); note_design_cards[id]=card
    refresh_note_design_cards()
# A sideways row of cards (note designs, backgrounds): a finger dragged across it scrolls it, as the
# page scrolls up and down. The cards swallow touches, so the row needs its own drag (song_list_scroll.gd);
# it only takes mostly sideways drags, leaving up-and-down ones to the page.
func drag_strip(scroll: ScrollContainer) -> void:
    var drag=preload("res://scripts/song_list_scroll.gd").new(); drag.name="DragScroll"; drag.scroll=scroll
    drag.horizontal=true; scroll.add_child(drag)
    scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER
# A design's tap, hold and flick for its card: the painted designs' first frames, the flick cut to
# its pill and the arrow above it.
func note_design_samples(design: String) -> Array:
    if not design in game.SYNK_ART_NOTE_DESIGNS: return []
    var Notes=preload("res://scripts/ssrg_note_animation.gd")
    var flick=AtlasTexture.new(); flick.atlas=Notes.art_note_set(design,"flick")[0]
    # The flick's frame is a tall square: cut it to the note and its arrow.
    var image: Image=flick.atlas.get_image()
    if image.is_compressed(): image.decompress()
    flick.region=Rect2(image.get_used_rect())
    return [Notes.art_note_set(design,"tap")[0],Notes.art_note_set(design,"hold")[0],flick]
func refresh_note_design_cards() -> void:
    for key in note_design_cards:
        var chosen: bool=key==game.synk_note_design
        var box=style(Color(1,1,1,.10) if chosen else Color(1,1,1,.04),ACCENT if chosen else Color("373c55"),14)
        box.border_color=ACCENT if chosen else Color("373c55")
        box.set_border_width_all(3 if chosen else 1)
        for state in ["normal","hover","pressed","focus"]: note_design_cards[key].add_theme_stylebox_override(state,box)
# The Background picker's cards: the chosen one outlined in the accent colour.
func refresh_backdrop_cards() -> void:
    for key in backdrop_cards:
        var chosen: bool=key==game.synk_backdrop_style
        var box=style(Color(1,1,1,.10) if chosen else Color(1,1,1,.04),ACCENT if chosen else Color("373c55"),14)
        box.border_color=ACCENT if chosen else Color("373c55")
        box.set_border_width_all(3 if chosen else 1)
        for state in ["normal","hover","pressed","focus"]: backdrop_cards[key].add_theme_stylebox_override(state,box)
func row(parent: Node,title: String,hint: String,height: float=128) -> PanelContainer:
    var panel=PanelContainer.new(); parent.add_child(panel); panel.custom_minimum_size=Vector2(0,height)
    panel.add_theme_stylebox_override("panel",style(Color("141414"),Color("292c43"),18))
    var margin=MarginContainer.new(); panel.add_child(margin)
    for edge in ["left","right"]: margin.add_theme_constant_override("margin_"+edge,24)
    for edge in ["top","bottom"]: margin.add_theme_constant_override("margin_"+edge,12)
    var line=HBoxContainer.new(); margin.add_child(line); line.add_theme_constant_override("separation",20)
    var captions=VBoxContainer.new(); line.add_child(captions); captions.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    captions.size_flags_vertical=Control.SIZE_SHRINK_CENTER; captions.add_theme_constant_override("separation",6)
    label(captions,title,22)
    var sub=label(captions,hint,15,Color("bcb7ad")); sub.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    sub.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
    sub.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    panel.set_meta("control_line",line); return panel
func add_control(panel: PanelContainer,control: Control,width: float=430) -> void:
    var line: HBoxContainer=panel.get_meta("control_line"); line.add_child(control)
    control.custom_minimum_size=Vector2(width,TOUCH); control.size_flags_vertical=Control.SIZE_SHRINK_CENTER
    if control is Stepper: control.readout.add_theme_font_size_override("font_size",30)
const SECTION_TOP=TOUCH+12.0   # where a section starts, below the row of tabs
func inset(node: Control,left: float,top: float,right: float,bottom: float) -> void:
    node.set_anchors_preset(Control.PRESET_FULL_RECT)
    node.offset_left=left; node.offset_top=top; node.offset_right=-right; node.offset_bottom=-bottom
func page(category: String,key: String) -> VBoxContainer:
    if not pages.has(category):
        var wrapper=Control.new(); page_host.add_child(wrapper); inset(wrapper,20,16,20,12)
        pages[category]={"root":wrapper,"sections":{}}
        subtab_buttons[category]={}
        var tab_row=HBoxContainer.new(); wrapper.add_child(tab_row); tab_row.add_theme_constant_override("separation",10)
        tab_row.set_anchors_preset(Control.PRESET_TOP_WIDE); tab_row.offset_left=0; tab_row.offset_right=0; tab_row.offset_top=0; tab_row.offset_bottom=TOUCH+2
        for section_key in SUBPAGES[category]:
            var id: String=section_key
            var tab=action(tab_row,SUBPAGES[category][id],func(): show_section(id))
            tab.custom_minimum_size=Vector2(0,TOUCH+2); tab.size_flags_horizontal=Control.SIZE_EXPAND_FILL; tab.caption_size=24
            subtab_buttons[category][id]=tab
    var content=Control.new(); pages[category].root.add_child(content); inset(content,0,SECTION_TOP,0,0)
    var hint=label(content,SUBPAGE_HINTS[key],14,Color("bcb7ad")); inset(hint,8,0,8,0); hint.anchor_bottom=0; hint.offset_bottom=32; hint.clip_text=true
    var scroll=ScrollContainer.new(); content.add_child(scroll); inset(scroll,0,42,0,0)
    scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; scroll.scroll_deadzone=12
    var drag=preload("res://scripts/song_list_scroll.gd").new(); drag.name="DragScroll"; drag.scroll=scroll; scroll.add_child(drag)
    var rail=StyleBoxFlat.new(); rail.bg_color=Color(0,0,0,0); scroll.get_v_scroll_bar().add_theme_stylebox_override("scroll",rail)
    var grip=style(Color(.6,.55,.8,.22),Color(0,0,0,0),3)
    for state in ["grabber","grabber_highlight","grabber_pressed"]: scroll.get_v_scroll_bar().add_theme_stylebox_override(state,grip)
    scroll.get_v_scroll_bar().custom_minimum_size.x=5
    var items=VBoxContainer.new(); scroll.add_child(items); items.size_flags_horizontal=Control.SIZE_EXPAND_FILL; items.add_theme_constant_override("separation",12)
    pages[category].sections[key]={"root":content,"list":items,"scroll":scroll}
    return items
func _ready() -> void:
    mouse_filter=Control.MOUSE_FILTER_STOP
    var background=ColorRect.new(); add_child(background); background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    background.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var mat=preload("res://scripts/background_motion.gd").attach(background,preload("res://scripts/song_browser_background.gdshader"))
    mat.set_shader_parameter("ambience",Color(0.116,0.116,0.116))
    preload("res://scripts/screen_backdrop.gd").video(self,0.17,.5)  # violet stage
    canvas=Control.new(); add_child(canvas); canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
    canvas.theme=preload("res://scripts/game_theme.gd").arcade()
    resized.connect(layout); game.safe_area_changed.connect(layout)
    # Left: the way back and the four pages. Right: the page, as tall as the screen allows.
    back_button=action(canvas,"‹",game.close_lobby_settings); back_button.caption_size=38; back_button.position=Vector2(12,14); back_button.size=Vector2(92,92)
    var heading=label(canvas,"Settings",42); heading.position=Vector2(116,14); heading.size=Vector2(210,92)
    rail=Panel.new(); place(rail,canvas,12,124,312,683); rail.add_theme_stylebox_override("panel",style())
    var y=14
    for key in PAGE_NAMES:
        var n=action(rail,PAGE_NAMES[key],func(): show_page(key)); n.caption_size=25
        n.position=Vector2(14,y); n.size=Vector2(284,104); nav_buttons[key]=n; y+=114
    var scope=label(rail,"Changes save by themselves and apply to every song.",14,Color("bcb7ad")); scope.position=Vector2(24,560); scope.size=Vector2(264,110)
    scope.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    layout()
    page_host=Panel.new(); canvas.add_child(page_host); inset(page_host,340,12,12,12); page_host.add_theme_stylebox_override("panel",style())
    build_gameplay(page("gameplay","play"),page("gameplay","browsing"))
    build_audio(page("audio","timing"),page("audio","headset"))
    build_highway(page("visuals","highway")); build_notes(page("visuals","notes"))
    build_hit_effects(page("visuals","hits")); build_stage_effects(page("visuals","stage")); build_colors(page("visuals","colors"))
    build_editor(page("editor","recording"),page("editor","guides"))
    show_page("gameplay",false); refresh()
    visibility_changed.connect(func():
        if is_visible_in_tree(): animate_page())
const EDGE=12.0
var rail: Panel
func layout() -> void:
    if not canvas: return
    var available=game.safe_rect_for(self)
    # Centred on the screen: a phone held sideways keeps only its bottom edge clear (the home bar), so the
    # top keeps the same distance. The panels stand EDGE inside the canvas, which counts towards it.
    # While the game is starting this screen has no height yet: the pages must not be laid out in a sliver.
    var tall=maxf(size.y,available.end.y)
    var inset_y=maxf(available.position.y,tall-available.end.y)
    var clear=maxf(0,inset_y-EDGE*minf(available.size.x/1456.0,(tall-inset_y*2)/(819.0-EDGE*2)))
    available=Rect2(available.position.x,clear,available.size.x,maxf(1,tall-clear*2))
    var k=maxf(.1,minf(available.size.x/1456.0,available.size.y/819.0)); canvas.scale=Vector2.ONE*k
    # The design is 819 units tall and as wide as the phone allows, so nothing is lost at the sides.
    canvas.position=available.position; canvas.size=available.size/k
    rail.size.y=canvas.size.y-rail.position.y-EDGE
func show_page(key: String,animated: bool=true) -> void:
    if not pages.has(key): return
    if page_tween: page_tween.kill()
    for name in pages:
        pages[name].root.visible=name==key
        nav_buttons[name].set_selected(name==key)
    selected_page=key
    var selected: String=selected_sections.get(key,SUBPAGES[key].keys()[0])
    show_section(selected,animated)
func show_section(key: String,animated: bool=true) -> void:
    if not pages.has(selected_page) or not pages[selected_page].sections.has(key): return
    if page_tween: page_tween.kill()
    selected_sections[selected_page]=key
    for name in pages[selected_page].sections:
        var data=pages[selected_page].sections[name]
        data.root.visible=name==key; data.root.position=Vector2(0,SECTION_TOP); data.root.modulate.a=1
        subtab_buttons[selected_page][name].set_selected(name==key)
    var active=pages[selected_page].sections[key]
    pages[selected_page]["list"]=active.list; pages[selected_page]["scroll"]=active.scroll
    if animated: animate_page()
func animate_page() -> void:
    if not pages.has(selected_page) or not selected_sections.has(selected_page): return
    if page_tween: page_tween.kill()
    var root: Control=pages[selected_page].sections[selected_sections[selected_page]].root
    root.position.x=12; root.modulate.a=0
    page_tween=create_tween().set_parallel(true)
    page_tween.tween_property(root,"position:x",0,.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
    page_tween.tween_property(root,"modulate:a",1,.22)
    # Each setting row then sweeps in after the one above it.
    preload("res://scripts/ui_motion.gd").cascade.call_deferred(root,.04,.04)
func build_gameplay(items: VBoxContainer,browsing: VBoxContainer) -> void:
    note_speed_input=Stepper.new(1,10,.1,game.synk_speed_setting(),"",1)
    add_control(row(items,"Note speed","For SYNK's songs. 1.0 to 10.0; 3.0 is the standard speed. Hold − or + to move quickly."),note_speed_input)
    note_speed_input.value_changed.connect(game.change_synk_speed)
    # SYNK's own copies of the SSRG rules' settings; SSRG songs have theirs in the SSRG song list.
    var touch_sync=Stepper.new(-200,200,5,game.synk_touch_sync_ms," ms",0)
    add_control(row(items,"Touch sync","For SYNK's songs. Positive makes up for touches that arrive late."),touch_sync)
    touch_sync.value_changed.connect(game.change_synk_touch_sync)
    var x_judge=Switch.new(); add_control(row(items,"X judge","For SYNK's songs. S.PERFECT also needs your touch near the lane centre."),x_judge,180)
    x_judge.button_pressed=bool(game.prefs.get_value(game.SYNK_RULES,"x_judgement",false)); connect_switch(x_judge,game.change_synk_x_judgement)
    var no_health=Switch.new(); add_control(row(items,"Disable health","For SYNK's songs. Health stays full and you never fail."),no_health,180)
    no_health.button_pressed=game.synk_health_disabled; connect_switch(no_health,game.change_synk_health_disabled)
    var match_display=Switch.new(); add_control(row(items,"Match display refresh rate","Run at your screen's own rate (%d Hz) for the smoothest motion." % game.display_refresh_rate()),match_display,180)
    var fps=Stepper.new(30,120,30,float(game.frame_rate_setting() if game.frame_rate_setting()>0 else 60),"fps",0)
    add_control(row(items,"Frame rate limit","Used when matching the display is off."),fps)
    match_display.button_pressed=game.frame_rate_setting()<=0; fps.editable=not match_display.button_pressed
    connect_switch(match_display,func(on): fps.editable=not on; game.change_frame_rate(0 if on else roundi(fps.value)))
    fps.value_changed.connect(func(v): if not match_display.button_pressed: game.change_frame_rate(roundi(v)))
    # Highway render resolution: three choices, the current one highlighted.
    var resolution=row(items,"Highway resolution","Lower is a little softer, but smoother on phones.")
    var choices=HBoxContainer.new(); choices.add_theme_constant_override("separation",10); add_control(resolution,choices,430)
    for value in game.RENDER_SCALES:
        var scale_value: float=value
        var b=action(choices,"%d%%" % roundi(scale_value*100),func(): game.change_render_scale(scale_value))
        b.custom_minimum_size=Vector2(136,TOUCH); b.caption_size=24; render_scale_buttons[scale_value]=b
    extras_switch(items,"window_preview","Timing window preview","Show the PERFECT and GREAT zones on the line during the countdown.")
    extras_switch(items,"mirror","Mirror","Flip every chart left to right.")
    extras_switch(items,"hidden","Hidden","Notes fade out as they near the line.")
    extras_switch(items,"tilt_reverse","Reverse tilt notes","Tilt notes run down the sides and are hit by tilting the phone toward them. Turn this on if they react to the wrong side.")
    song_preview_toggle=Switch.new(); add_control(row(browsing,"Song previews","Play a short preview while browsing songs."),song_preview_toggle,180)
    song_preview_toggle.button_pressed=game.lobby.preview_enabled; connect_switch(song_preview_toggle,game.lobby.set_preview_enabled)
# A switch bound to a gameplay_extras setting. judgement maps on/off to "easy"/"normal".
func extras_switch(items: VBoxContainer,key: String,title: String,hint: String,judgement: bool=false) -> Switch:
    var control=Switch.new(); add_control(row(items,title,hint),control,180)
    var value=game.extras.settings.get(key,false)
    control.button_pressed=(str(value)=="easy") if judgement else bool(value)
    connect_switch(control,func(on): game.extras.set_setting(key,("easy" if on else "normal") if judgement else on))
    return control
func build_audio(items: VBoxContainer,headset: VBoxContainer) -> void:
    var hits=Stepper.new(0,100,10,float(game.extras.settings.hit_volume)*100,"%",0)
    add_control(row(items,"Hit sounds","A soft tick on every hit in SYNK's own songs (imported SSRG songs stay silent, as in SKD). 0% turns it off."),hits)
    hits.value_changed.connect(func(v): game.extras.set_setting("hit_volume",v/100))
    extras_switch(items,"vibration","Vibration","A short buzz on PERFECT hits and flicks.")
    var music=Stepper.new(0,100,10,game.menu_music.volume*100,"%",0)
    add_control(row(items,"Menu music","Background music on the menus. 0% turns it off."),music)
    music.value_changed.connect(func(v): game.menu_music.set_volume(v/100))
    timing_input=Stepper.new(-200,200,5,game.timing_ms," ms",0)
    add_control(row(items,"Timing offset","Positive: notes earlier. Negative: notes later. Match their arrival to the music."),timing_input)
    timing_input.value_changed.connect(game.change_audio_offset)
    bluetooth_toggle=Switch.new(); add_control(row(headset,"Bluetooth headset mode","Compensate for wireless audio delay."),bluetooth_toggle,180)
    bluetooth_toggle.button_pressed=game.bluetooth_mode; connect_switch(bluetooth_toggle,game.change_bluetooth_mode)
    bluetooth_latency_input=Stepper.new(0,600,5,game.bluetooth_latency_ms," ms",0)
    add_control(row(headset,"Extra headset delay","Enable headset mode to adjust its additional delay."),bluetooth_latency_input)
    bluetooth_latency_input.editable=game.bluetooth_mode; bluetooth_latency_input.value_changed.connect(game.change_bluetooth_latency)
    action(items,"SYNC WITH A SONG  →",game.open_song_sync,true)
    action(items,"METRONOME SYNC HELPER  →",game.open_sync_helper)
func sizing_row(items: VBoxContainer,key: String,title: String,hint: String,low: float,high: float,current: float) -> void:
    var control=Stepper.new(low,high,5,current*100,"%",0); sizing_inputs[key]=control
    add_control(row(items,title,hint),control)
    control.value_changed.connect(func(v): game.change_note_sizing(key,v/100))
# All color tabs share the full picker, with an explicit automatic/default action.
func look_color_row(items:VBoxContainer,key:String,title:String,hint:String) -> void:
    var panel=row(items,title,hint,104)
    var controls=HBoxContainer.new();controls.add_theme_constant_override("separation",12);add_control(panel,controls,412)
    var picker=ColorChip.new();picker.custom_minimum_size=Vector2(200,TOUCH);controls.add_child(picker)
    look_color_pickers[key]=picker
    picker.pressed.connect(func():if not Action.was_dragged(picker):open_look_color_picker(key,title,picker.color))
    var reset=action(controls,"AUTO",func():apply_look_color(key,""));reset.custom_minimum_size=Vector2(200,TOUCH)
    look_color_resets[key]=reset

func apply_look_color(key:String,code:String) -> void:
    if key=="hit_color":game.change_hit_look("color",code)
    else:game.change_highway_look(key,code)

func look_color_value(key:String) -> Color:
    if key=="hit_color":
        return Color(game.hit_color) if game.hit_color!="" else game.field.world.element_color("hits",game.field.world.colors[0])
    var role=key.trim_suffix("_color")
    if game.highway_colors=="theme" and game.gameplay_colors.has(role):return Color(str(game.gameplay_colors[role]))
    return Color(str(game.get(key))) if str(game.get(key))!="" else SynkGameplayColors.preview_default(game,role)

func preview_look_color(key:String,code:String) -> void:
    game.set(key,code)
    if key in ["rail_color","band_color"]:game.gameplay_colors.erase(key.trim_suffix("_color"))
    game.field.world.refresh_highway_look();refresh()

func open_look_color_picker(key:String,heading:String,start:Color) -> Control:
    var before=str(game.get(key));var role=key.trim_suffix("_color")
    var had=game.gameplay_colors.has(role);var element_before=str(game.gameplay_colors.get(role,""))
    return preload("res://scripts/color_picker_sheet.gd").open(self,heading,start,
        func(color):preview_look_color(key,color.to_html(false)),
        func(color):apply_look_color(key,color.to_html(false)),
        func():
            game.set(key,before)
            if had:game.gameplay_colors[role]=element_before
            elif key in ["rail_color","band_color"]:game.gameplay_colors.erase(role)
            game.field.world.refresh_highway_look();refresh(),game)

# A heading that starts a group of related settings on a page.
func section(items: VBoxContainer,title: String) -> void:
    var spacer=Control.new(); spacer.custom_minimum_size.y=6; items.add_child(spacer)
    var heading=label(items,title,13,ACCENT); heading.custom_minimum_size.y=26
func build_highway(items: VBoxContainer) -> void:
    var preview=preload("res://scripts/highway_look_preview.gd").new(); preview.game=game; items.add_child(preview)
    # The SSRG/SKD highway, or SYNK mode: the same stage and rules in SYNK's own artwork.
    var synk_row=row(items,"SYNK mode","SYNK's own highway, rails, judgment bar and notes on the SSRG stage.",112)
    synk_mode_switch=Switch.new();add_control(synk_row,synk_mode_switch,180)
    connect_switch(synk_mode_switch,func(on:bool): game.change_highway_look("style","synk" if on else "ssrg"))
    highway_design_row=row(items,"Highway","SYNK mode: Classic rails and judgment bar, or a Horizon floor running into a sunset glow.")
    highway_design_input=OptionButton.new()
    for key in game.SYNK_HIGHWAY_DESIGNS: highway_design_input.add_item(game.SYNK_HIGHWAY_DESIGNS[key])
    highway_design_input.add_theme_font_size_override("font_size",24)
    var highway_picker_style=style(Color(1,1,1,.06),Color("373c55"),14)
    highway_picker_style.content_margin_left=18; highway_picker_style.content_margin_right=18
    highway_design_input.add_theme_stylebox_override("normal",highway_picker_style)
    var highway_picker_focus=highway_picker_style.duplicate(); highway_picker_focus.border_color=ACCENT
    for state in ["focus","hover","pressed"]: highway_design_input.add_theme_stylebox_override(state,highway_picker_focus)
    add_control(highway_design_row,highway_design_input)
    preload("res://scripts/modal_input.gd").register(highway_design_input.get_popup())
    highway_design_input.item_selected.connect(func(index): game.change_synk_highway_design(game.SYNK_HIGHWAY_DESIGNS.keys()[index]))
    # The stage behind the highway: a row of preview cards (assets/synk_mode/backdrops/<key>.png)
    # to scroll through and tap, the chosen one outlined.
    backdrop_row=row(items,"Background","SYNK mode: the stage behind the highway. Tap a preview.",318)
    var backdrop_captions: VBoxContainer=(backdrop_row.get_meta("control_line") as HBoxContainer).get_child(0)
    var backdrop_scroll=ScrollContainer.new(); backdrop_scroll.custom_minimum_size=Vector2(0,214)
    backdrop_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    backdrop_captions.add_child(backdrop_scroll)
    drag_strip(backdrop_scroll)
    var backdrop_strip=HBoxContainer.new(); backdrop_strip.add_theme_constant_override("separation",14); backdrop_scroll.add_child(backdrop_strip)
    for key in game.SYNK_BACKDROPS:
        var id: String=key
        var card=Button.new(); card.custom_minimum_size=Vector2(236,204); card.focus_mode=Control.FOCUS_NONE
        card.mouse_filter=Control.MOUSE_FILTER_PASS
        var box=VBoxContainer.new(); box.mouse_filter=Control.MOUSE_FILTER_IGNORE; box.position=Vector2(8,8); box.size=Vector2(220,188)
        box.add_theme_constant_override("separation",6); card.add_child(box)
        var thumb=TextureRect.new(); thumb.mouse_filter=Control.MOUSE_FILTER_IGNORE; thumb.custom_minimum_size=Vector2(220,148)
        thumb.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; thumb.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
        var art_path="res://assets/synk_mode/backdrops/%s.png" % id
        if ResourceLoader.exists(art_path): thumb.texture=load(art_path)
        box.add_child(thumb)
        var name_label=label(box,game.SYNK_BACKDROPS[id],16); name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
        card.pressed.connect(func():
            if Action.was_dragged(card): return
            game.change_synk_backdrop(id); refresh_backdrop_cards())
        backdrop_strip.add_child(card); backdrop_cards[id]=card
    refresh_backdrop_cards()
    rail_design_row=row(items,"Rail design","SYNK mode: the look of the two rails beside the road.")
    rail_design_input=OptionButton.new()
    for key in game.SYNK_RAIL_DESIGNS: rail_design_input.add_item(game.SYNK_RAIL_DESIGNS[key])
    rail_design_input.add_theme_font_size_override("font_size",24)
    var rail_picker_style=style(Color(1,1,1,.06),Color("373c55"),14)
    rail_picker_style.content_margin_left=18; rail_picker_style.content_margin_right=18
    rail_design_input.add_theme_stylebox_override("normal",rail_picker_style)
    var rail_picker_focus=rail_picker_style.duplicate(); rail_picker_focus.border_color=ACCENT
    for state in ["focus","hover","pressed"]: rail_design_input.add_theme_stylebox_override(state,rail_picker_focus)
    add_control(rail_design_row,rail_design_input)
    preload("res://scripts/modal_input.gd").register(rail_design_input.get_popup())
    rail_design_input.item_selected.connect(func(index): game.change_synk_rail_design(game.SYNK_RAIL_DESIGNS.keys()[index]))
    var rings_row=row(items,"Lane rings","The rings on the judgment bar that light up in a lane as its next note comes close.",112)
    lane_rings_switch=Switch.new();add_control(rings_row,lane_rings_switch,180)
    connect_switch(lane_rings_switch,game.change_lane_rings)
    # Old SSRG look, Unified UI, Disable health and SSRG touch sync live in the SSRG screen's own settings
    # (ssrg_playables.gd open_ssrg_settings), not here.
    var modes=row(items,"Colors","Theme keeps the style's colors. Adaptive takes them from the song's artwork.",148)
    var mode_row=HBoxContainer.new(); mode_row.add_theme_constant_override("separation",12)
    add_control(modes,mode_row,440)
    for kind in ["theme","adaptive"]:
        var tile=ModeTile.new(kind); mode_row.add_child(tile); tile.custom_minimum_size=Vector2(208,120)
        tile.pressed.connect(func(): if not Action.was_dragged(tile): game.change_highway_look("colors",kind))
        color_mode_tiles[kind]=tile
    look_color_row(items,"rail_color","Rail color","Choose any color, or follow the highway style.")
    look_color_row(items,"band_color","Judgment bar color","Choose any color for the hit area, or use AUTO.")
    action(items,"RESET HIGHWAY LOOK",game.reset_highway_look)
# The colours the SSRG/SYNK stage actually uses. The others (note, trail, hit, combo, score...)
# only fed the retired highway and HUD, so they are no longer offered.
const SHOWN_COLORS = ["rail","band","track","hud"]
func build_colors(items: VBoxContainer) -> void:
    action(items,"USE CUSTOM COLORS",func(): game.change_highway_look("colors","theme"))
    var rail_hint=label(items,"Choose any color for each element. Defaults follow the theme.",15,MUTED)
    rail_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    for group in SynkGameplayColors.GROUPS:
        var keys: Array=SynkGameplayColors.GROUPS[group].keys().filter(func(k): return k in SHOWN_COLORS)
        if keys.is_empty(): continue
        section(items,group)
        for key in keys:
            var panel=row(items,SynkGameplayColors.GROUPS[group][key],"Follows the rail color." if key=="glow" else "Choose a color, or restore the theme default.",104)
            var controls=HBoxContainer.new(); controls.add_theme_constant_override("separation",12); add_control(panel,controls,412)
            var picker=ColorChip.new(); picker.custom_minimum_size=Vector2(200,TOUCH)
            controls.add_child(picker); color_pickers[key]=picker
            var heading: String=SynkGameplayColors.GROUPS[group][key]
            picker.pressed.connect(func(): if not Action.was_dragged(picker): open_color_picker(key,heading,picker.color))
            var reset=action(controls,"FOLLOW RAIL" if key=="glow" else "DEFAULT",func(): game.change_gameplay_color(key,""))
            reset.custom_minimum_size=Vector2(200,TOUCH); reset.caption_size=22; color_reset_buttons[key]=reset
    action(items,"RESET CUSTOM COLORS",game.reset_gameplay_colors)

# Opens the centred picker; the colour shows live and is saved on Done, restored on Cancel.
func open_color_picker(key: String,heading: String,start: Color) -> void:
    var had=game.gameplay_colors.has(key); var before=str(game.gameplay_colors.get(key,""))
    preload("res://scripts/color_picker_sheet.gd").open(self,heading,start,
        func(color): game.preview_gameplay_color(key,color.to_html(false)),
        func(color): game.change_gameplay_color(key,color.to_html(false)),
        func(): game.change_gameplay_color(key,before if had else ""),game)

# The colour setting's button: a rounded swatch with its hex code.
class ColorChip extends Button:
    var color=Color.WHITE:
        set(v): color=v; queue_redraw()
    func _ready() -> void:
        focus_mode=Control.FOCUS_ALL; mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
        for state in ["normal","hover","pressed","disabled","focus","hover_pressed"]: add_theme_stylebox_override(state,StyleBoxEmpty.new())
    func _draw() -> void:
        var Soft=preload("res://scripts/soft_button.gd")
        Soft.draw_plate(self,size,"quiet",1.0 if preload("res://scripts/ui_motion.gd").hovered(self) else 0.0,1.0 if is_pressed() else 0.0,0.0,disabled,16.0)
        var dot=Rect2(Vector2(12,(size.y-40)*.5),Vector2(40,40))
        var face=StyleBoxFlat.new(); face.bg_color=color if not disabled else color.darkened(.5); face.set_corner_radius_all(12)
        face.set_border_width_all(1); face.border_color=Color(1,1,1,.2)
        draw_style_box(face,dot)
        var code="#"+color.to_html(false).to_upper()
        draw_string(Soft.font_for(self),Vector2(64,size.y*.5+8),code,HORIZONTAL_ALIGNMENT_LEFT,size.x-70,22,Soft.text_color("quiet",0.0,disabled))

func build_notes(items: VBoxContainer) -> void:
    var preview=preload("res://scripts/note_appearance_preview.gd").new(); preview.game=game; items.add_child(preview)
    build_note_design_selector(items)
    sizing_row(items,"note_size","Note size","Adjust the visual size of note heads.",60,125,game.note_size)
    sizing_row(items,"trail_width","Trail width","Adjust how wide hold and slide trails are drawn.",40,200,game.trail_width)
    var trail=row(items,"Trail style","A filled band with round connectors at the points you add in the recorder.")
    trail_style_input=OptionButton.new(); trail_style_input.add_item("Neon trail"); trail_style_input.add_item("Solid ribbon")
    trail_style_input.add_theme_font_size_override("font_size",24)
    var picker_style=style(Color(1,1,1,.06),Color("373c55"),14)
    picker_style.content_margin_left=18; picker_style.content_margin_right=18
    trail_style_input.add_theme_stylebox_override("normal",picker_style)
    var focus=picker_style.duplicate(); focus.border_color=ACCENT
    for state in ["focus","hover","pressed"]: trail_style_input.add_theme_stylebox_override(state,focus)
    add_control(trail,trail_style_input)
    preload("res://scripts/modal_input.gd").register(trail_style_input.get_popup())
    trail_style_input.item_selected.connect(func(index): game.change_trail_style("solid" if index==1 else "neon"))
    var thickness=row(items,"Note thickness","SYNK mode: give the note discs a solid edge. Applies from the next song.")
    note_thickness_input=OptionButton.new()
    for name in ["Flat","Slim","Medium","Chunky"]: note_thickness_input.add_item(name)
    note_thickness_input.add_theme_font_size_override("font_size",24)
    note_thickness_input.add_theme_stylebox_override("normal",picker_style)
    for state in ["focus","hover","pressed"]: note_thickness_input.add_theme_stylebox_override(state,focus)
    add_control(thickness,note_thickness_input)
    preload("res://scripts/modal_input.gd").register(note_thickness_input.get_popup())
    note_thickness_input.item_selected.connect(func(index): game.change_note_thickness(index))
    action(items,"RESET NOTE SIZE",func():
        for control in sizing_inputs.values(): control.value=100)
func effect_row(items: VBoxContainer,key: String,hint: String) -> void:
    var control=Stepper.new(0,100,5,game.features.effect(key)*100,"%",0); effect_inputs[key]=control
    add_control(row(items,key,hint,96),control)
    control.value_changed.connect(func(v): game.features.set_effect(key,v/100))
func build_hit_effects(items: VBoxContainer) -> void:
    # The live highway keeps firing hits here, so every change shows at once.
    var preview=preload("res://scripts/hit_effect_preview.gd").new(); preview.game=game; items.add_child(preview)
    hit_style_input=OptionButton.new()
    for key in game.HIT_STYLE_NAMES: hit_style_input.add_item(game.HIT_STYLE_NAMES[key])
    hit_style_input.add_theme_font_size_override("font_size",24)
    var picker_style=style(Color(1,1,1,.06),Color("373c55"),14)
    picker_style.content_margin_left=18; picker_style.content_margin_right=18
    hit_style_input.add_theme_stylebox_override("normal",picker_style)
    var picker_focus=picker_style.duplicate(); picker_focus.border_color=ACCENT
    for state in ["focus","hover","pressed"]: hit_style_input.add_theme_stylebox_override(state,picker_focus)
    add_control(row(items,"Hit style","How hits look in SYNK songs. SSRG songs keep their own flash."),hit_style_input)
    preload("res://scripts/modal_input.gd").register(hit_style_input.get_popup())
    hit_style_input.item_selected.connect(func(index): game.change_hit_style(game.HIT_STYLE_NAMES.keys()[index]))
    hit_size_input=Stepper.new(60,160,10,game.hit_size*100,"%",0)
    add_control(row(items,"Hit size","How big each hit flash is. SSRG mode always uses SKD's own size."),hit_size_input)
    hit_size_input.value_changed.connect(func(v): game.change_hit_look("size",v/100))
    look_color_row(items,"hit_color","Hit color","Choose any color, or follow each note with AUTO.")
    effect_row(items,"Hit flashes","Set the brightness of hit flashes and impact rings.")
    action(items,"RESET HIT EFFECTS",func():
        for key in ["Hit flashes"]: effect_inputs[key].value=100
        hit_size_input.value=100; game.change_hit_look("color",""); game.change_hit_style("ssrg"))
func build_stage_effects(items: VBoxContainer) -> void:
    effect_row(items,"Lasers","Light streaks that shoot along both sides of the highway. 0% turns them off.")
    action(items,"RESET STAGE EFFECTS",func():
        for key in ["Lasers"]: effect_inputs[key].value=100)
func editor_switch(items: VBoxContainer,key: String,title: String,hint: String,value: bool,callback: Callable) -> Switch:
    var control=Switch.new(); add_control(row(items,title,hint),control,180)
    control.button_pressed=value; connect_switch(control,callback); authoring_switches[key]=control; return control
func build_editor(items: VBoxContainer,guides: VBoxContainer) -> void:
    metronome_toggle=editor_switch(guides,"metronome","Metronome","Hear every beat while editing or recording.",game.beat_clock.enabled,func(on):
        if game.beat_clock.enabled!=on: game.beat_clock.toggle())
    editor_switch(guides,"mr","MR vocal reduction","Reduce center vocals while mapping the rhythm.",game.mr.enabled,func(on):
        if game.mr.enabled!=on: game.mr.toggle())
    editor_switch(items,"ghost","Ghost guides","See your existing notes while recording a new take.",game.ghost_recording,func(on):
        if game.ghost_recording!=on: game.toggle_ghost_recording())
    editor_switch(items,"lines","Alignment lines","Show note alignment guides in the recorder.",game.note_lines,func(on):
        if game.note_lines!=on: game.toggle_note_lines())
    editor_switch(items,"laneassist","Lane assist","While you play a staircase, a touch between two lanes takes the one that continues it.",game.record_lane_assist,game.change_record_lane_assist)
    editor_switch(items,"realnotes","Realistic notes","Record and correct with the real gameplay note faces instead of flat recorder notes.",game.recorder_real_notes,func(on):
        if game.recorder_real_notes!=on: game.toggle_recorder_real_notes())
    speed_button=action(items,"RECORD SPEED  ·  "+str(game.record_speed)+"×",func():
        game.cycle_record_speed(); speed_button.text="RECORD SPEED  ·  "+str(game.record_speed)+"×")
    action(items,"RECORDER PREFERENCES  →",func(): game.recorder.show_setup(true))
func refresh() -> void:
    for key in look_color_pickers:
        look_color_pickers[key].color=look_color_value(key)
        var role=key.trim_suffix("_color")
        look_color_resets[key].set_selected(str(game.get(key))=="" and not (game.highway_colors=="theme" and game.gameplay_colors.has(role)))
    for key in color_pickers:
        var picker=color_pickers[key]
        picker.disabled=game.highway_colors=="adaptive"
        picker.color=Color.from_string(str(game.gameplay_colors[key]),Color.WHITE) if game.gameplay_colors.has(key) else SynkGameplayColors.preview_default(game,key)
        color_reset_buttons[key].disabled=picker.disabled
        color_reset_buttons[key].set_selected(not game.gameplay_colors.has(key))
    if trail_style_input: trail_style_input.select(1 if game.trail_style=="solid" else 0)
    if hit_style_input: hit_style_input.select(maxi(0,game.HIT_STYLE_NAMES.keys().find(game.hit_style)))
    if rail_design_input: rail_design_input.select(game.SYNK_RAIL_DESIGNS.keys().find(game.synk_rail_design))
    if highway_design_row: highway_design_row.visible=game.highway_style=="synk"
    if backdrop_row: backdrop_row.visible=game.highway_style=="synk"
    refresh_backdrop_cards()
    if highway_design_input: highway_design_input.select(game.SYNK_HIGHWAY_DESIGNS.keys().find(game.synk_highway_design))
    # The Horizon floor has no rails.
    if rail_design_row: rail_design_row.visible=game.highway_style=="synk" and game.synk_highway_design!="horizon"
    if note_thickness_input: note_thickness_input.select(game.note_thickness)
    refresh_note_design_cards()
    if hit_size_input: hit_size_input.sync_value(game.hit_size*100)
    for value in render_scale_buttons: render_scale_buttons[value].set_selected(is_equal_approx(value,game.render_scale()))
    for kind in style_tiles: style_tiles[kind].selected=kind==game.highway_style
    if synk_mode_switch: synk_mode_switch.set_pressed_no_signal(game.highway_style=="synk")
    if lane_rings_switch: lane_rings_switch.set_pressed_no_signal(game.lane_rings)
    for kind in color_mode_tiles: color_mode_tiles[kind].selected=kind==game.highway_colors
    if not song_preview_toggle: return
    song_preview_toggle.set_pressed_no_signal(game.lobby.preview_enabled)
    metronome_toggle.set_pressed_no_signal(game.beat_clock.enabled)
    bluetooth_toggle.set_pressed_no_signal(game.bluetooth_mode); bluetooth_latency_input.editable=game.bluetooth_mode
    note_speed_input.sync_value(game.synk_speed_setting())
    timing_input.sync_value(game.timing_ms); bluetooth_latency_input.sync_value(game.bluetooth_latency_ms)
    for key in sizing_inputs: sizing_inputs[key].sync_value(float(game.get(key))*100)
    for key in effect_inputs: effect_inputs[key].sync_value(game.features.effect(key)*100)
    authoring_switches.mr.set_pressed_no_signal(game.mr.enabled)
    authoring_switches.ghost.set_pressed_no_signal(game.ghost_recording)
    authoring_switches.lines.set_pressed_no_signal(game.note_lines)
    if authoring_switches.has("realnotes"): authoring_switches.realnotes.set_pressed_no_signal(game.recorder_real_notes)
    speed_button.text="RECORD SPEED  ·  "+str(game.record_speed)+"×"
