extends Control

const UiMotion = preload("res://scripts/ui_motion.gd")
const ScreenStyle = preload("res://scripts/screen_style.gd")
const UiSound = preload("res://scripts/ui_sound.gd")
# SKD's own sound effects and result music for imported SSRG songs (batch 7, audio).
const SkdAudio = preload("res://scripts/ssrg_skd_audio.gd")
const StageIntro = preload("res://scripts/stage_intro.gd")
const ResultsScreen = preload("res://scripts/results_screen.gd")
const NeonAction = preload("res://scripts/neon_action.gd")
const ECLIPSE_COVER = preload("res://assets/lobby/eclipse_cover.png")
const CUSTOM_COVER = preload("res://assets/lobby/custom_cover.png")
const SsrgRules = preload("res://scripts/ssrg_input_rules.gd")
const SsrgSustain = preload("res://scripts/ssrg_sustain_rules.gd")
const AudioClock = preload("res://scripts/audio_clock.gd")
var cached_output_latency=-1.0
var ssrg_touch_router=preload("res://scripts/ssrg_touch_router.gd").new()
# SKD IngameView.LongL/LongR (+0x420/+0x428): up to two active long chains noted at the end of each
# frame, whose owning touch is checked for a release at the start of the next one (imported runs).
var ssrg_long_chains:Array=[]
var ssrg_contact_ids:Dictionary={}
var ssrg_contact_serial=1000000

const COMBO_ATLAS = preload("res://assets/hud/Combo_Digits_1_to_9.png")
const COMBO_ZERO = preload("res://assets/hud/Combo_Digit_0.png")
const HUD_GLOW_SHADER = preload("res://scripts/hud_glow.gdshader")
const HUD_GLOW_PAD = 0.1
const JUDGEMENT_ART = {
	"PERFECT": preload("res://assets/hud/PERFECT.png"),
	"GREAT": preload("res://assets/hud/GREAT.png"),
	"GOOD": preload("res://assets/hud/GOOD.png"),
	"MISS": preload("res://assets/hud/MISS.png")
}

var library = SynkLibrary.new()
var document = SynkChart.new()
var capture = SynkCapture.new()
var recorder: Node
var audio = AudioStreamPlayer.new()
var mr: Node
var melody: Node
var beat_clock: Node
var menu_music: AudioStreamPlayer
var extras: Node
var variants = SynkVariants.new()
var practice: Node
# The run was started by the editor's TEST FROM HERE: every way out leads back to the editor (the pause
# menu's BACK TO EDITOR, the song's end, running out of life), never to the lobby or a results screen.
var editor_test = false
var recorder_loop: Node   # Redo 2 bars and Loop (scripts/recorder_loop.gd)
var take_backup: Node     # the unfinished take, kept on the device (scripts/take_backup.gd)
var recorder_test: Node   # the recorder's Test button (scripts/recorder_test.gd); its runs are editor tests too
var practice_hud: Label
var timing_label: Label
var timing_samples: Array=[]
var performance_samples: Array=[]
var demo_stream: AudioStream
var song_metadata: Dictionary = {}
var song_cover_textures: Dictionary = {}
var song_background_textures: Dictionary = {}
var song_details_return_ssrg=false
var song_details: Control
var cover_palettes: Dictionary = {}
var metadata_queue: Array[String] = []
var metadata_worker = Thread.new()
var worker_song_id = ""
var loading_song_index = -1
var loading_open_editor = false
var song = {"id":"eclipse", "title":"Eclipse", "bpm":128.0}
# Play modes: the whole song, or one section bounded by the song's Verse 2 / Bridge marks.
const SECTION_NAMES = {"full":"Full song","verse1":"Verse 1","verse2":"Verse 2","bridge":"Bridge"}
var play_mode = "full"
var last_section = "full"
var play_range = Vector2(0,INF)
var play_finish_time = INF
# Section runs (anything but the full song) start the music early and fade it in and out.
const SECTION_LEAD_IN = 5.0
const SECTION_FADE_IN = 3.0
const SECTION_FADE_OUT = 2.5
var section_fade_in_start = -INF
var section_fade_in_end = -INF
var section_fade_out_start = INF
var saved_notes: Array = []
var saved_settings: Dictionary={}
var play_settings: Dictionary={}
var run_settings_active=false
var mode = "menu"
var paused_mode = "play"
var auto_play = false
var pause_had_audio = false
var song_time = 0.0
var visual_song_time = 0.0
var visual_clock_ready = false
var visual_clock_target = 0.0
var live: Array = []
var live_cursor = 0
var variant_decor: Array = []
var judgement_total_cache = 0
var judgement_total_size = -1
var pointers: Dictionary = {}
var score = 0
var displayed_score = 0.0
# hud-11 (imported SSRG songs): SKD RenderTopView (0xF5728C) records origin/target/start on a new score and
# RenderTopScores (0xF583D8) counts linearly over TopScoreAnimDelayTime (IngameScene.unity:56660).
const TOP_SCORE_ANIM_DELAY = 0.2
var top_score_origin = 0
var top_score_target = 0
var top_score_age = 0.0
var combo = 0
var combo_pulse = 0.0
var rank_pulse = 0.0
var shown_rank = ""
var hud_motion_time = 0.0
var hold_pulse_time = 0.0
var max_combo = 0
var earned = 0.0
var judged = 0
# Slides completed by an early lift flash at their end puck once it reaches the line: {at, note}.
var pending_end_hits: Array = []
var flash = 0.0
var flash_lane = 6
var judgement = ""
var judgement_kind = "tap"
var countdown = 0.0
var gameplay_start_lead = 0.0
const POST_COUNTDOWN_FLASH_TIME = .9
var post_countdown_flash = 0.0
var audio_handoff = 0.0   # seconds after the music starts in which notes ease onto its clock
# Imported SSRG songs run on SKD's clock (step_skd_clock): one steady frame clock for notes and touches.
var skd_drift_time = 0.0
var skd_clock_usec = 0   # when song_time last advanced, to time a touch that lands between frames
const SKD_DRIFT_LIMIT = .05   # SKD UpdateAudioSync: |audio - game| >= 0.05 s...
const SKD_DRIFT_SECONDS = .35   # ...for 21 checks in a row at SKD's 60 fps before the music is moved
var resume_countdown = 0.0
# A song starts with no 3-2-1: the first frame after the stage entrance starts it (resume keeps its 3-2-1).
var start_go_pending = false
var resume_start_audio = false
var ssrg_resume_position=-1.0
var start_position = 0.0
var timing_ms = 0.0
var ssrg_touch_sync_ms = 0.0
var ssrg_health_disabled = false
var synk_touch_sync_ms = 0.0
var synk_health_disabled = false
var bluetooth_mode = false
var bluetooth_latency_ms = 180.0
var note_speed = 1.0
# "rectangle", "circle" or "puck" (the purple glass puck); chosen in Settings.
var note_shape = "circle"
# Highway slope in degrees (Settings): low is flat and far-reaching, high looks down steeply.
var highway_angle = 35.0
var recorder_angle_slider: HSlider
var recorder_angle_label: Label
var record_overview: Control
# Highway look: "gold" or "neon", optional custom rail/band colors ("" follows the style),
# and how dark the see-through highway surface is (1 = the style's default).
# The SSRG/SKD highway, and SYNK mode: the same SSRG stage and rules in SYNK's own artwork.
const HIGHWAY_STYLES=["ssrg","synk"]
var highway_style = "ssrg"  # the SKD stage is the stock look for every song
var ssrg_presentation:Node
var ssrg_screens:Control
var ssrg_playable_run = false
var ssrg_lane_count = 13
# A SYNK song played with SSRG rules. Every SYNK play run uses them, practice and the editor's
# Test from here included, on every highway style.
var ssrg_forced_run = false
var ssrg_rules_everywhere = true  # tests of SYNK's own rules turn this off
func forces_ssrg_mode() -> bool:
	return ssrg_rules_everywhere
# The SSRG look: imported SSRG runs, and SYNK songs played with the "ssrg" highway style.
# SSRG judging and scoring rules follow ssrg_playable_run, so other styles keep their own look.
func uses_ssrg_gameplay() -> bool:
	return ((ssrg_playable_run and not ssrg_forced_run) or (highway_style in ["ssrg","synk"] and (mode in ["play","paused"] or highway_preview))) and not uses_recorder_colors()
# The chart recorder always uses SKD's recovered visual stage, while recording and while
# correcting, without enabling SKD scoring, judgment, combo, health, or gameplay input rules.
# (The classic tilted SYNK recorder and its angle slider are retired.)
var recorder_skd_view = true
func uses_skd_recorder_surface() -> bool:
	return uses_recorder_colors() and recorder_skd_view
# Recorder note faces: flat recorder notes (default) or the real gameplay note pucks.
var recorder_real_notes = false
func uses_recorder_real_notes() -> bool:
	return uses_recorder_colors() and recorder_real_notes
func toggle_recorder_real_notes() -> void:
	recorder_real_notes = not recorder_real_notes
	prefs.set_value("editor", "recorder_real_notes", recorder_real_notes); prefs.save("user://preferences.cfg")
	if field and field.world:
		field.world.clear_notes(); field.world.refresh_highway_look()
	judgement = "REAL NOTES" if recorder_real_notes else "FLAT NOTES"; flash = 1
func toggle_recorder_skd_view() -> void:
	recorder_skd_view = not recorder_skd_view
	prefs.set_value("editor", "recorder_skd_view", recorder_skd_view); prefs.save("user://preferences.cfg")
	update_recorder_skd_button()
	arrange_touches.clear()
	refresh_correct_view(); update_recorder_focus()
	judgement = "STAGE VIEW" if recorder_skd_view else "CLASSIC VIEW"; flash = 1
var recorder_skd_button: Button
func update_recorder_skd_button() -> void:
	if recorder_skd_button: recorder_skd_button.text = "Stage view: " + ("on" if recorder_skd_view else "off"); recorder_skd_button.set_selected(recorder_skd_view)
# Correct mode keeps the recording view exactly; the even, tapered spacing is retired.
func uses_even_correct_view() -> bool:
	return false
func uses_skd_stage() -> bool:
	return uses_ssrg_gameplay() or uses_skd_recorder_surface()
func old_ssrg_ui() -> bool:
	return uses_ssrg_gameplay() and not synk_mode() and ssrg_look()=="old"
# The SBTS look (SuperStar BTS): its gem notes and gold judgment bar on the SKD stage
# (assets/ssrg/sbts, cut by tools/make_sbts_art.py). SBTS's hit flashes are SKD's own frames.
func sbts_ssrg_ui() -> bool:
	return uses_ssrg_gameplay() and not synk_mode() and ssrg_look()=="sbts"
# The PLEDIS skin (SuperStar PLEDIS): SKD's stage and HUD layout drawn with PLEDIS's same-named sprites
# (SsrgGameArt.use_skin("pledis"), tools/make_pledis_art.py).
func pledis_ssrg_ui() -> bool:
	return uses_ssrg_gameplay() and not synk_mode() and ssrg_look()=="pledis"
# The SMTOWN skin (SuperStar SMTOWN): SKD's stage, notes and effects drawn with SMTOWN's same-named sprites
# (SsrgGameArt.use_skin("smtown"), tools/make_smtown_art.py). Its gameplay HUD stays SKD's: SMTOWN 3.33.1 draws
# its own HUD with fonts, so there are no HUD sprites to swap, as the Old skin borrows a HUD.
func smtown_ssrg_ui() -> bool:
	return uses_ssrg_gameplay() and not synk_mode() and ssrg_look()=="smtown"
# A skin that draws only its own game's art and ignores the colour theme (SBTS, PLEDIS, SMTOWN).
func own_art_skin() -> bool:
	return sbts_ssrg_ui() or pledis_ssrg_ui() or smtown_ssrg_ui()
# The skin whose sprites the HUD wears (SsrgGameArt.use_skin): SBTS's and PLEDIS's own, Old's PLEDIS-style top HUD,
# and for Current SKD's own HUD sprites even under Unified UI's gold or a game pack ("skd"); "" in SYNK mode.
func hud_skin() -> String:
	if synk_mode(): return ""
	if own_art_skin(): return ssrg_skin()
	return "old" if old_ssrg_ui() else "skd"
# The SBTS skin's judgment bar and touch beams follow the rave: press_board_1-5 / press line_1-5 for
# Energy and Fever (states 0 and 1), then each rave tier up to Ultra (state 5, the rainbow bar).
func sbts_rave_index() -> int:
	var presentation=ssrg_presentation
	var state:int=int(presentation.visual_state) if presentation and presentation.active else 1
	return [1,1,2,3,4,5][clampi(state,0,5)]
# The chosen SSRG skin: "sbts", "pledis", "old" (the STAYC UI), "" (Current, the SKD art) or "loop". The old look
# keeps its own saved switch. Loop wears each of the four in turn during the song (step_skin_loop).
const SSRG_LOOKS = ["smtown", "pledis", "sbts", "", "loop"]
const SSRG_LOOK_NAMES = {"sbts": "SBTS", "pledis": "PLEDIS", "smtown": "SMTOWN", "old": "Old", "": "Current", "loop": "Loop"}
# The skin as saved in the settings ("loop" included; the earlier "shuffle" reads as Loop).
func ssrg_look_setting() -> String:
	if bool(prefs.get_value("highway","old_ssrg_ui",false)): return "old"
	var look=str(prefs.get_value("highway","ssrg_look",""))
	if look=="shuffle": return "loop"
	return look if look in ["sbts","pledis","smtown","loop"] else ""
# The skin being worn now: the saved one, or Loop's current one.
func ssrg_look() -> String:
	var look=ssrg_look_setting()
	return LOOP_LOOKS[loop_index%LOOP_LOOKS.size()] if look=="loop" else look

# --- Loop skin ---------------------------------------------------------------------------------------------------------
# Every song starts on SBTS and moves to the next skin in LOOP_LOOKS every LOOP_SECONDS of song time, round and
# round. A change happens behind a short dim (LOOP_DIM at most): the stage, notes and HUD read the skin live
# (ssrg_skin(), the notes' look signature), and the HUD's sprites change a few a frame (skin_swap_budget) with the
# originals kept from the song's start (SsrgGameArt.prepare_under), so a phone never stalls on a change.
const LOOP_LOOKS = ["sbts", "pledis", "smtown", ""]
const LOOP_SECONDS = 20.0
const LOOP_DIM = .5
const LOOP_FADE_IN = .15
const LOOP_HOLD = .12
const LOOP_FADE_OUT = .22
const SKIN_SWAP_PER_FRAME = 40
var loop_index := 0
var loop_next := -1.0
var loop_layer: CanvasLayer
var loop_veil: ColorRect
var loop_tween: Tween
func loop_active() -> bool:
	return ssrg_look_setting()=="loop" and uses_ssrg_gameplay() and not synk_mode()
func skin_swap_budget() -> int:
	return SKIN_SWAP_PER_FRAME if loop_active() and mode in ["play","paused"] else -1
# A new song: back to the first skin, and the first change LOOP_SECONDS in.
func begin_skin_loop() -> void:
	loop_next=-1.0; loop_index=0
	if ssrg_look_setting()!="loop": return
	# The SBTS, PLEDIS and Old HUD art, and what it covers, made ready while the song loads (art once per session, the
	# covered pixels once per game), so no change mid-song decodes art or reads the GPU back.
	for look in ["sbts","pledis","smtown","skd"]: SsrgGameArt.prepare_skin(look); SsrgGameArt.prepare_under(look)
func step_skin_loop() -> void:
	if mode!="play" or finishing or not loop_active(): return
	if loop_next<0.0: loop_next=maxf(song_time,0.0)+LOOP_SECONDS; return
	if song_time<loop_next: return
	loop_next=song_time+LOOP_SECONDS
	loop_to((loop_index+1)%LOOP_LOOKS.size())
# The change starts with the dim; the sprites finish changing while it is darkest, then it clears.
func loop_to(index: int) -> void:
	if loop_layer==null:
		loop_layer=CanvasLayer.new(); loop_layer.name="SkinLoop"; loop_layer.layer=60; add_child(loop_layer)
		loop_veil=ColorRect.new(); loop_veil.name="Veil"; loop_veil.color=Color(0,0,0,0); loop_veil.mouse_filter=Control.MOUSE_FILTER_IGNORE
		loop_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); loop_layer.add_child(loop_veil)
	if loop_tween: loop_tween.kill()
	loop_tween=create_tween()
	loop_tween.tween_property(loop_veil,"color:a",LOOP_DIM,LOOP_FADE_IN)
	loop_tween.parallel().tween_callback(func(): apply_loop_look(index))
	loop_tween.tween_interval(LOOP_HOLD)
	loop_tween.tween_property(loop_veil,"color:a",0.0,LOOP_FADE_OUT)
func apply_loop_look(index: int) -> void:
	loop_index=index
	if field and field.world:
		field.world.refresh_highway_look()
		field.world.ssrg_animation_frame=-1
		field.world.look_signature_frame=-1
# SYNK mode: the SSRG stage, projection, timing and rules, drawn with SYNK's own highway,
# rails, judgment bar and notes (assets/synk_mode, made by tools/make_synk_mode_art.py).
# The stage art (rails, judgment bar, lane markers): SYNK mode in play, and in the recorder
# too when SYNK mode is the chosen highway, so the track looks the same while charting.
func synk_stage() -> bool:
	return synk_art()
func synk_mode() -> bool:
	return uses_ssrg_gameplay() and highway_style=="synk"
# Which art the stage, notes and effects wear: SYNK mode's own in SYNK mode play, and always
# in the recorder, which shows no SKD artwork (rails, judgment bar, lane guides, note pucks,
# hit flashes, lasers). The recorder's logic (its grid, channels and timing) is unchanged.
func synk_art() -> bool:
	return synk_mode() or uses_skd_recorder_surface()
# Which artwork the SSRG stage draws: "synk", "old" (the 2014 UI), "sbts" (SuperStar BTS) or "" (the stock SSRG art).
func ssrg_skin() -> String:
	if synk_mode(): return "synk"
	if old_ssrg_ui(): return "old"
	if sbts_ssrg_ui(): return "sbts"
	if smtown_ssrg_ui(): return "smtown"
	return "pledis" if pledis_ssrg_ui() else ""
# The note art itself: the recorder's "Realistic notes" wear SYNK mode's notes too when
# SYNK mode is the chosen highway style.
# The recorder's ghosts of the existing chart wear SYNK mode's notes too.
func note_skin() -> String:
	return "synk" if uses_recorder_colors() else ssrg_skin()
# Unified UI: every SSRG game shows the built-in SYNK gold look instead of its own.
func change_unified_ui(on: bool) -> void:
	prefs.set_value("ssrg","unified_ui",on);prefs.save("user://preferences.cfg")
	SsrgGameArt.unified=on;SsrgGameArt.reapply()
	if settings_panel:settings_panel.refresh()
func change_old_ssrg_ui(on: bool) -> void:
	change_ssrg_look("old" if on else "")
func change_ssrg_look(look: String) -> void:
	prefs.set_value("highway","old_ssrg_ui",look=="old");prefs.set_value("highway","ssrg_look",look)
	prefs.save("user://preferences.cfg")
	if look=="loop": loop_index=0; loop_next=-1.0
	if field and field.world:
		field.world.refresh_highway_look()
		field.world.ssrg_animation_frame=-1
		field.world.look_signature_frame=-1
	if settings_panel:settings_panel.refresh()
# True while a settings preview shows the live highway outside gameplay. Each visible
# preview registers itself, so switching pages never turns the stage off under another one.
var highway_preview = false
var highway_preview_users: Dictionary = {}
func set_highway_preview(on: bool, user: Object = null) -> void:
	if user:
		if on: highway_preview_users[user.get_instance_id()]=true
		else: highway_preview_users.erase(user.get_instance_id())
		on=not highway_preview_users.is_empty()
	if highway_preview==on: return
	var was_ssrg_look=uses_ssrg_gameplay()
	highway_preview=on
	# A closing preview stops the stage drawing this very frame. Otherwise it was drawn once
	# more in the look it falls back to, preparing shaders nobody was going to see.
	if not on and field and field.viewport and mode in ["menu","guide","library","editor"]:
		field.viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if uses_ssrg_gameplay()!=was_ssrg_look and field and field.world: field.world.refresh_highway_look()
func gameplay_lane_count() -> int:
	return ssrg_lane_count if ssrg_playable_run else SynkChart.LANES
# SYNK's songs play on SSRG's rules but keep their own copy of every setting of those rules, in
# Settings > Gameplay; the SSRG song list has SSRG's. Changing one never changes the other.
# The first start copies SSRG's values, so SYNK songs go on playing exactly as they did.
const SYNK_RULES = "synk_rules"
func copy_rule_settings() -> void:
	var copied=false
	for pair in [["speed_value",ssrg_speed_setting()],["x_judgement",bool(prefs.get_value("ssrg","x_judgement",false))],["touch_sync_ms",ssrg_touch_sync_ms],["disable_health",ssrg_health_disabled]]:
		if prefs.has_section_key(SYNK_RULES,pair[0]): continue
		prefs.set_value(SYNK_RULES,pair[0],pair[1]); copied=true
	if copied: prefs.save("user://preferences.cfg")
	synk_touch_sync_ms=clampf(float(prefs.get_value(SYNK_RULES,"touch_sync_ms")),-200,200)
	synk_health_disabled=bool(prefs.get_value(SYNK_RULES,"disable_health"))
	note_speed=synk_speed_setting()/3.0
# The settings of the song being played.
func run_touch_sync_ms() -> float: return ssrg_touch_sync_ms if ssrg_imported_run() else synk_touch_sync_ms
func run_health_disabled() -> bool: return ssrg_health_disabled if ssrg_imported_run() else synk_health_disabled
func ssrg_speed_setting() -> float:
	return clampf(float(prefs.get_value("ssrg","speed_value",float(prefs.get_value("ssrg","speed",1.0))*3.0)),1.0,10.0)
func ssrg_note_speed() -> float: return (synk_speed_setting() if ssrg_forced_run else ssrg_speed_setting())/3.0
const SSRG_LEAD_SECONDS = {4: 5.0, 7: 4.25, 13: 3.5}
# An imported SSRG song (not a SYNK chart played on SSRG rules): only these runs wear SKD's own
# art, HUD, sounds, popups and silent start. Their gameplay rules are shared with SYNK charts.
func ssrg_imported_run() -> bool: return ssrg_playable_run and not ssrg_forced_run
# An imported SSRG song wears its own skin, all of it: none of SYNK's look settings (Settings > Visual effects)
# or play modes reach it. While one plays, those settings read as SSRG's own look, wherever they are used: the
# variables below with a getter, workbench.gd effect() and gameplay_extras.gd play_mode(). What the player set
# is kept underneath, and the Settings page shows that even when it is opened from the pause.
func ssrg_own_look() -> bool: return ssrg_imported_run() and not menu_settings_open
func apply_note_brightness() -> void:
	RenderingServer.global_shader_parameter_set("synk_note_brightness",note_brightness)
# Gameplay rules (clock, judging, holds through pause, rave bonus) are SSRG's for every SSRG-rules run,
# SYNK charts included. ssrg_imported_run() now only picks SKD's look, sounds, popups and start flow.
# SKD's own note-size option: GameControl.NoteScaleConst in the APK is {1.0, .9, .8}, chosen by
# NoteScaleIndex (default 0, so 1.0). It multiplies NoteScaleMaximum 212x116 / 132x72. A SPEED 1
# recording measured notes at 0.99 of that full size. SKD runs use only this option, never
# SYNK's free note-size setting.
const SSRG_NOTE_SCALES = [1.0, .9, .8]
func ssrg_note_scale_index() -> int:
	return clampi(int(prefs.get_value("ssrg","note_scale_index",0)),0,SSRG_NOTE_SCALES.size()-1)
func ssrg_note_scale() -> float: return SSRG_NOTE_SCALES[ssrg_note_scale_index()]
# Imported SSRG runs use their pack's own note-size option; SYNK songs (forced SSRG runs) and
# everything else follow Settings > Visuals > Note size.
func gameplay_note_size() -> float: return ssrg_note_scale() if ssrg_playable_run and not ssrg_forced_run else note_size

# A touch on the road in SKD's canvas units. The road narrows into the distance, so a thumb straight
# above the rail's foot lies far beside the road there; SKD drops such a touch. In SYNK's own charts
# everything beside the road belongs to its outer lane.
const RAIL_TOUCH_X = 600.0
func ssrg_ui_point(point: Vector3) -> Vector2:
	var at=Vector2(point.x/field.world.SSRG_UNIT,-point.z/field.world.SSRG_UNIT-234.0)
	if ssrg_forced_run: at.x=clampf(at.x,-RAIL_TOUCH_X,RAIL_TOUCH_X)
	return at
func ssrg_touch_lane(point: Vector3, lane: float) -> bool:
	var ui_point=ssrg_ui_point(point)
	var channel=lane*12.0/float(SynkChart.MAX_LANE)
	return SsrgRules.contains_lane(ui_point,channel,ssrg_lane_count) or (roundi(channel) in [0,12] and SsrgRules.side_channel(ui_point,ssrg_lane_count)==roundi(channel))

# Optional x-axis judging (imported SSRG songs, off by default). SKD still carries an unused
# IngameView.CheckJudgementByPosition (0x143B9B8): a touch counts as on target when
# RATE_JUDGEMENT_SPERFECT_X_POS_DISTANCE (31.8 canvas units, IngameScene.unity:67366) is greater than
# |TouchTrackCenter13Positions[channel] - touch x|. With the option on, a hit timed for SUPER PERFECT
# that lands farther from its lane centre than that is graded PERFECT instead.
# Every SSRG run starts at the highest rave, Ultra Rave (5); SKD itself opens at FEVER.Begin (1).
const START_RAVE = 5
const SKD_SPERFECT_X_DISTANCE = 31.8
func ssrg_x_judgement_on() -> bool:
	return ssrg_playable_run and not auto_play and bool(prefs.get_value("ssrg" if ssrg_imported_run() else SYNK_RULES,"x_judgement",false))

func ssrg_x_judged_grade(entry: Dictionary, grade: String) -> String:
	if grade != "PERFECT" or not ssrg_x_judgement_on() or not pointers.has(entry.get("pointer",-999)): return grade
	var touch: Dictionary = pointers[entry.pointer]
	if not touch.has("ssrg_ui"): return grade
	var channel = float(entry.note.lane)*12.0/float(SynkChart.MAX_LANE)
	return grade if SKD_SPERFECT_X_DISTANCE > absf(SsrgRules.channel_center(channel)-float(touch.ssrg_ui.x)) else "GREAT"

func hit_good_window(kind: String = "tap") -> float:
	return SsrgRules.good_window() if ssrg_playable_run else (.23*extras.scale() if kind=="slide" else extras.good_window())
var ssrg_playable_previous_style = "gold"
var rail_color = "":
	get: return "" if ssrg_own_look() else rail_color
var band_color = "":
	get: return "" if ssrg_own_look() else band_color
var highway_opacity = 1.0:
	get: return 1.0 if ssrg_own_look() else highway_opacity
# "adaptive" colors notes and highway from the song's artwork; "theme" keeps the style's own colors.
var highway_colors = "adaptive":
	get: return "theme" if ssrg_own_look() else highway_colors
var gameplay_colors: Dictionary = {}:
	get: return {} if ssrg_own_look() else gameplay_colors
var rail_glow_opacity = .12
var note_size=1.0   # SSRG songs have their own: gameplay_note_size()
# How wide hold and slide trails are drawn, as a multiple of their normal width (Settings > Gameplay).
var trail_width=1.0:
	get: return 1.0 if ssrg_own_look() else trail_width
# Note and trail brightness (Settings > Visuals > Notes); below 1 tones down the neon.
const DEFAULT_NOTE_BRIGHTNESS=.8
var note_brightness=DEFAULT_NOTE_BRIGHTNESS:
	get: return DEFAULT_NOTE_BRIGHTNESS if ssrg_own_look() else note_brightness
var hold_trail_width=1.0
var trail_style="neon":
	get: return "neon" if ssrg_own_look() else trail_style
# SYNK mode: how thick the note discs look. 0 flat, 1 slim, 2 medium, 3 chunky.
var note_thickness=0:
	get: return 0 if ssrg_own_look() else note_thickness
# SYNK mode: the outline of the notes and lane markers (Settings > Visuals > Notes).
# Notes have one outline: the original art. (Other outlines were removed.)
const SYNK_NOTE_SHAPES = ["round"]
var synk_note_shape = "round"
# SYNK mode's rail design (Settings > Visual effects > Highway): key -> name in the picker.
const SYNK_RAIL_DESIGNS = {"kerb":"Kerb","hairline":"Hairline","dashes":"Dashes","beads":"Beads","chevrons":"Chevrons","glass":"Glass","beam":"Beam (first)"}
var synk_rail_design = "kerb"
# SYNK mode's highway: "classic" (rails and judgment bar) or "horizon" (Horizon floor).
const SYNK_HIGHWAY_DESIGNS = {"classic":"Classic","horizon":"Horizon floor"}
var synk_highway_design = "classic"
# SYNK mode's animated background behind the highway (synk_stage_aura.gdshader "style").
const SYNK_BACKDROPS = {"dust_only":"Dust","dust":"Dust glow","aurora":"Aurora","mist":"Mist","starfield":"Starfield","embers":"Embers","silk":"Silk","bokeh":"Bokeh","dusk":"Dusk","contours":"Contours","nebula":"Nebula","waves":"Waves","grid":"Grid","rings":"Rings","petals":"Petals","lanterns":"Lanterns","caustics":"Caustics","snow":"Snow","curtains":"Curtains","constellation":"Constellation"}
# Each one's animation number in synk_stage_aura.gdshader "style".
# The stage shader's style number for each (synk_stage_aura.gdshader; 20 and up are the calm ones).
const SYNK_BACKDROP_STYLES = {"dust_only":6,"dust":2,"aurora":3,"mist":20,"starfield":21,"embers":22,"silk":23,"bokeh":24,"dusk":25,"contours":26,"nebula":27,"waves":28,"grid":29,"rings":30,"petals":31,"lanterns":32,"caustics":33,"snow":34,"curtains":35,"constellation":36}
var synk_backdrop_style = "dust_only"
# SYNK mode's note design (Settings > Visuals > Notes): the painted disc, or a glowing bar.
const SYNK_NOTE_DESIGNS = {"disc":"Disc","glow_bar":"Bar","lens":"Lens","brackets":"Brackets","shard":"Shard","glow_disc":"Glow disc","glass":"Glass","champagne":"Champagne","pill":"Pill","circle":"Circle","ceramic":"Ceramic Crystal","prism":"Prism Glass","prism_circle":"Prism Circle"}
# Archived designs: their code and art stay, but they are not offered and a saved choice of one
# becomes the default. The note selector (Settings > Visuals > Notes) shows the rest as cards.
const SYNK_ARCHIVED_NOTE_DESIGNS = ["disc","glow_bar","lens","brackets","shard","glow_disc","glass","champagne"]
const SYNK_DEFAULT_NOTE_DESIGN = "prism_circle"
var synk_note_design = SYNK_DEFAULT_NOTE_DESIGN
func synk_note_design_choices() -> Array:
	return SYNK_NOTE_DESIGNS.keys().filter(func(key): return not key in SYNK_ARCHIVED_NOTE_DESIGNS)
# The shader's design number. The art notes are painted like the disc, so they draw as design 0.
func synk_note_design_index() -> int: return 0 if synk_art_notes() else maxi(0, SYNK_NOTE_DESIGNS.keys().find(synk_note_design))
# Art notes: Glass (deep glass with a metal rim) and Champagne (pale domed glass). Like the disc they
# are painted in SYNK's golds (amber taps, ember holds, cream flicks), so adaptive colours turn them
# too. Their frames are in assets/synk_mode/<design>/.
# Pill (tools/make_synk_pill_notes.py): SBTS-style faceted gems shaped as pills, blue taps, gold holds,
# orange flicks, with its own lane ring.
# Ceramic Crystal and Prism Glass (assets/synk_mode/source/ceramic_crystal, prism_glass): designer-made
# gem sets on Pill's layout (blue taps, gold holds, coral flicks), each with its own collar and guide.
# Prism Circle (assets/synk_mode/source/prism_circle): designer-made glass circles without a border,
# silver taps, gold holds, coral flicks. Drawn from above and laid flat on the road (synk_flat_notes).
const SYNK_ART_NOTE_DESIGNS = ["glass","champagne","pill","circle","ceramic","prism","prism_circle"]
# The gem designs: Pill, Circle (the same set as oval discs), Ceramic Crystal and Prism Glass. They share
# the wide gold hold band, the collar connectors and the gem colours; Pill, Ceramic and Prism draw the
# stadium lane mark, Circle paints its ring.
const SYNK_GEM_NOTE_DESIGNS = ["pill","circle","ceramic","prism","prism_circle"]
# Notes that lie on the road like the hit mark, leaning with their lane, instead of standing up to face
# the player (reference_note_body.gdshaderinc road_lean), and how much of the lane's lean they take.
const SYNK_FLAT_NOTE_DESIGNS = ["prism_circle"]
var synk_flat_lean = .25   # more than this and the outer lanes' circles stop looking round
func synk_note_lean() -> float: return synk_flat_lean if synk_flat_notes() else 0.0
func synk_flat_notes() -> bool: return synk_art() and synk_note_design in SYNK_FLAT_NOTE_DESIGNS
func synk_gem_notes() -> bool: return synk_note_design in SYNK_GEM_NOTE_DESIGNS
# Ceramic and Prism end their holds and slides on their own tail art (notched underneath, where the
# band comes in) at full note size, where Pill and Circle repeat the head gem.
const SYNK_TAILED_GEM_DESIGNS = ["ceramic","prism","prism_circle"]
func synk_gem_end_art() -> bool: return synk_note_design in SYNK_TAILED_GEM_DESIGNS
# Those whose gem is notched for the band: only they need tail frames, the others end on the start gem itself.
func synk_notched_gem() -> bool: return synk_note_design in ["ceramic","prism"]
# The gem designs that have their own collar and guide art in assets/synk_mode/<design>/ (Circle uses Pill's).
func synk_gem_art_folder() -> String: return synk_note_design if synk_note_design in ["pill","ceramic","prism","prism_circle"] else "pill"
func synk_art_notes() -> bool: return synk_note_design in SYNK_ART_NOTE_DESIGNS
# Every design but the disc is drawn by shader: thin hold lines, small connectors, a slim judgment bar.
func synk_drawn_note_design() -> bool: return synk_note_design != "disc" and not synk_art_notes()
# The oval rings on the judgment bar that light up in a lane as its next note comes close.
var lane_rings = true:
	get: return true if ssrg_own_look() else lane_rings
func synk_note_shape_index() -> int: return maxi(0, SYNK_NOTE_SHAPES.find(synk_note_shape))
var resume_grace = 0.0
var overdub = false
var ghost_recording=true
var ghost_button: Button
var note_lines = true
var note_lines_button: Button
var record_mark_buttons: Dictionary = {}
var dots_button: Button
# Arrange tool: tap the selected hold/slide trail to add or remove checkpoint dots.
var dots_mode = false
var countdown_ring: Control
var countdown_shown = -1
# How far (in lanes) the finger may be from the trail when a checkpoint dot is judged.
const CHECKPOINT_LANE_TOLERANCE = 2.0
# SSRG Playables judge hold and slide connectors more loosely: a wider reach (in lanes; one
# SSRG position is one lane) and a short grace after the connector passes the line.
const SSRG_CHECKPOINT_LANES = 3.2
const SSRG_CHECKPOINT_GRACE = .15
const SSRG_SLIDE_END_LANES = 4.5
var studio_mark_buttons: Dictionary = {}
var tool = "auto"
var cursor = 0.0
var zoom_seconds = 5.0
var snap_division = 4
var loop_a = 0.0
var loop_b = 8.0
var loop_enabled = false
var audition_speed = 1.0
const RECORD_SPEEDS=[1.0,.75,.5,.25,1.25,1.5]
var recorder_note_speed=1.0
var recorder_note_speed_button: Button
var record_speed: float=1.0
var record_speed_button: Button
var waveform: PackedFloat32Array = []
var prefs = ConfigFile.new()
var field: Control
signal safe_area_changed
var safe_area_rect = Rect2()
var safe_control_roots: Array = []

var toast_layer: CanvasLayer
var floating_text_input: CanvasLayer
var ui: Control
var lobby: Control
var cards: RefCounted       # coins and cards owned (scripts/card_store.gd)
var card_shop: Control      # scripts/card_shop.gd
var ssrg_playables: Control
# Game-wide private sign-in (on only when local/ssrg_login.json is bundled).
var app_login: CanvasLayer
var chart_library: Control
var menu_settings_open = false
var settings_layer: CanvasLayer
# Whether opening Settings hid the lobby, so closing it brings the lobby back.
var settings_hid_lobby = false
var modal: Panel
var pause_backdrop: ColorRect
var pause_layer: CanvasLayer
var pause_tween: Tween
var modal_title: Label
var modal_body: Label
# Gameplay pause: song line, progress and a note speed control under the tiles.
var pause_info: Label
var pause_progress: Control
var pause_speed: Control
var pause_speed_label: Label
var settings_panel: Control
# The finish animation that carries the combo from the stage into the results screen.
var finish_overlay: Control
var finishing = false
var finish_elapsed = 0.0
# SKD run flow for imported SSRG songs (scripts/ssrg_skd_flow.gd): pause/lobby/game-over popups, the resume
# 3-2-1, the loading view and the black fades. Tests may pin OnDelayTime's random delay (seconds; < 0 = random).
var skd_flow: CanvasLayer
var skd_start_delay_override = -1.0
# OnClose: Fade.Out(black, 0.5 s) after OnEnd, then the result (flow-2).
const SKD_FINISH_FADE = 0.5
var pending_results: Dictionary = {}
var ssrg_failed = false
var slide_tools: Control
var sync_helper: Control
var song_sync: Control
var bluetooth_toggle: Button
var bluetooth_latency_input: Control
var primary: Button
var pause_home: Button
var pause_editor_here: Button
var pause_settings: Button
var pause_restart: Button
var countdown_label: Label
var countdown_hint: Label
var actions: Control
var hud: Label
var score_panel: SynkScoreHud
var hud_shadow: TextureRect
var results_screen: Control
# Judgments in the current run, for the results breakdown.
var judgment_counts = {"PERFECT":0,"GREAT":0,"GOOD":0,"MISS":0}
var combo_hud: Control
var combo_digit_textures: Array[Texture2D] = []
var combo_art_value = -1
var combo_art_size = Vector2.ZERO
var combo_glow: ShaderMaterial
var hit_glow: ShaderMaterial
var song_hud: Label
var rank_hud: Label
var difficulty_hud: Label
var auto_play_hud: Label
var guide_button: Button
var guide_back: Button
var hit_label: Label
var hit_art: TextureRect
var pause_button: Button
var stage_intro: Control
# Tests turn this off so they can drive gameplay frames directly.
var stage_intro_enabled = true
var record_tools: Control
var record_sidebar: Panel
var studio: Panel
var status: Label
var info: Label
var title_label: Label
var play_button: Button
var snap_button: Button
var loop_button: Button
var speed_button: Button
var features: Node
var timeline: Control
var editor_tool = "select"
var song_list: ItemList
var picker: FileDialog
var updating = false
var last_play_notes: Array = []
var record_info: Label
var record_types_caption: Label
var record_help: Label
var arrange_button: Button
var kind_buttons: Array[Button] = []
var record_types: Array=["tap","hold","slide"]
var arrange_selection: Dictionary = {}
var arranging = false
var arrange_touches: Dictionary = {}

# Fira Sans (SIL Open Font Licence, assets/fonts/OFL.txt) is the game's typeface. Every screen
# builds its fonts from ThemeDB.fallback_font, so it is swapped before any of them is created.
const GAME_FONT = preload("res://assets/fonts/FiraSans-Regular.ttf")
func _enter_tree() -> void:
	ThemeDB.fallback_font=GAME_FONT

# Auto pacing lets VSync follow display refresh without a second software timer.
# A fixed software limit can still be chosen in Settings.
func display_refresh_rate() -> int:
	var rate=DisplayServer.screen_get_refresh_rate()
	return clampi(roundi(rate),30,144) if rate>0 else 60
func frame_rate_setting() -> int:
	return int(prefs.get_value("gameplay","frame_rate",0))  # 0 = match display
func apply_frame_rate() -> void:
	var chosen=frame_rate_setting()
	Engine.max_fps=0 if chosen<=0 else chosen
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
# Hit effect style (Settings > Visual effects > Hit effects).
# "ssrg" is the standard flash; "lumen" is no longer offered; the rest are SYNK's own, on SYNK songs.
const HIT_STYLES = ["ssrg","lumen","splash","lotus","hole","equalizer"]
const HIT_STYLE_NAMES = {"ssrg":"Flash","splash":"Prism Splash","lotus":"Lotus Bloom","hole":"Black Hole","equalizer":"Equalizer"}
var hit_style = "ssrg":
	get: return "ssrg" if ssrg_own_look() else hit_style
# Hit effect size (0.6-1.6) and an optional colour ("" follows the note colours).
var hit_size = 1.0:
	get: return 1.0 if ssrg_own_look() else hit_size
var hit_color = "":
	get: return "" if ssrg_own_look() else hit_color
func change_hit_look(key: String,value: Variant) -> void:
	if key=="size": hit_size=clampf(float(value),.6,1.6); prefs.set_value("effects","hit_size",hit_size)
	elif key=="color": hit_color=str(value); prefs.set_value("effects","hit_color",hit_color)
	else: return
	prefs.save("user://preferences.cfg")
	if settings_panel: settings_panel.refresh()
func change_hit_style(value: String) -> void:
	hit_style=value if value in HIT_STYLES else "ssrg"
	prefs.set_value("effects","hit_look",hit_style); prefs.save("user://preferences.cfg")
	if settings_panel: settings_panel.refresh()
# Highway render resolution (Settings): the 3D highway is drawn at 100%, 85% or 75% of the
# screen's resolution and scaled up. Lower is softer but much lighter on phone GPUs.
const RENDER_SCALES = [1.0, .85, .75]
func render_scale() -> float:
	var value=float(prefs.get_value("gameplay","render_scale",1.0))
	return value if RENDER_SCALES.has(value) else 1.0
func apply_render_scale() -> void:
	if field and field.viewport: field.viewport.scaling_3d_scale=render_scale()
func change_render_scale(value: float) -> void:
	prefs.set_value("gameplay","render_scale",value); prefs.save("user://preferences.cfg")
	apply_render_scale()
	if settings_panel: settings_panel.refresh()
func change_frame_rate(value: int) -> void:
	prefs.set_value("gameplay","frame_rate",value); prefs.save("user://preferences.cfg")
	apply_frame_rate()

# Smallest text size any menu label, field or button may use (1600x900 design units).
# Anything smaller is hard to read on a phone, so new controls are raised to this.
const MIN_TEXT_SIZE = 17
func _floor_text_size(node: Node) -> void:
	if not (node is Label or node is Button or node is LineEdit or node is RichTextLabel): return
	(func():
		if not is_instance_valid(node) or not node is Control: return
		var key = "normal_font_size" if node is RichTextLabel else "font_size"
		if node.has_theme_font_size_override(key) and node.get_theme_font_size(key) < MIN_TEXT_SIZE:
			node.add_theme_font_size_override(key, MIN_TEXT_SIZE)
	).call_deferred()
func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	get_tree().node_added.connect(_floor_text_size)
	process_priority=-10
	apply_frame_rate()
	if OS.get_name()=="iOS": NativeFilePicker.defer_system_gestures.call_deferred()
	# Start-up intro (scripts/app_intro.gd) on its own top layer, over the lobby; tap skips it.
	var intro_layer=CanvasLayer.new(); intro_layer.layer=100; add_child.call_deferred(intro_layer)
	var intro=preload("res://scripts/app_intro.gd").new(); intro_layer.add_child(intro)
	intro.finished.connect(func(): intro_layer.queue_free())
	# The lobby animates in as the intro clears, on every launch.
	intro.revealing.connect(func(): if lobby: lobby.play_launch_entrance())
	# Debug builds: a one-shot gameplay stress test, only when its trigger file exists.
	if OS.is_debug_build() and not preload("res://scripts/stress_test.gd").trigger_path().is_empty():
		var stress=preload("res://scripts/stress_test.gd").new(); stress.game=self; add_child.call_deferred(stress)
	if OS.has_feature("android"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	prefs.load("user://preferences.cfg"); timing_ms = float(prefs.get_value("audio","offset_ms",0))
	# Audio OUTPUT latency is auto-compensated by heard_position(); touch INPUT latency
	# is not measurable, so touchscreens register taps late. Start mobile with a sane
	# compensation (positive = treat the tap as earlier) instead of 0; the player can
	# retune it in Settings. Desktop/pointer input stays at 0.
	# SKD: a perfect touch lands 20 ms after the note crosses the line (Calibration 0.10 - NoteSync 0.08).
	var touch_sync_default: float = 20.0 if OS.get_name() in ["Android", "iOS"] else 0.0
	ssrg_touch_sync_ms=clampf(float(prefs.get_value("ssrg","touch_sync_ms",touch_sync_default)), -200, 200)
	ssrg_health_disabled=bool(prefs.get_value("ssrg","disable_health",false))
	bluetooth_mode=bool(prefs.get_value("audio","bluetooth_mode",false))
	slide_snap=str(prefs.get_value("editor","slide_snap","free"))
	if slide_snap not in ["free","lanes","beats"]: slide_snap="free"
	bluetooth_latency_ms=clampf(float(prefs.get_value("audio","bluetooth_latency_ms",180)),0,600)
	note_lines=bool(prefs.get_value("editor","note_lines",true))
	ghost_recording=bool(prefs.get_value("editor","ghost_recording",true))
	space_close_chords=bool(prefs.get_value("editor","space_close_chords",true))
	recorder_real_notes=bool(prefs.get_value("editor","recorder_real_notes",false))
	record_lane_assist=bool(prefs.get_value("editor","lane_assist",false))
	recorder_note_speed=clampf(snappedf(float(prefs.get_value("editor","note_speed",1.0)),.1),.1,5.0)
	record_speed=float(prefs.get_value("editor","record_speed",1.0))
	if record_speed not in RECORD_SPEEDS: record_speed=1.0
	copy_rule_settings()
	# The highway darkness setting was removed, and so was the first hit style setting ("hit_style"):
	# their saved values are not kept. The style picked now is saved as "hit_look".
	hit_style=str(prefs.get_value("effects","hit_look","ssrg"))
	if hit_style not in HIT_STYLE_NAMES: hit_style="ssrg"
	hit_size = clampf(float(prefs.get_value("effects","hit_size",1.0)),.6,1.6)
	hit_color = str(prefs.get_value("effects","hit_color",""))
	if hit_color!="" and not Color.html_is_valid(hit_color): hit_color=""
	note_shape = str(prefs.get_value("gameplay","note_shape","circle"))
	if note_shape not in ["rectangle","circle","puck"]: note_shape="rectangle"
	highway_angle = clampf(float(prefs.get_value("gameplay","highway_angle",35.0)),18.0,90.0)
	# One-time move to the SKD look; a style picked afterwards is kept.
	if not bool(prefs.get_value("highway","skd_default",false)):
		prefs.set_value("highway","style","ssrg"); prefs.set_value("highway","skd_default",true); prefs.save("user://preferences.cfg")
	highway_style = str(prefs.get_value("highway","style","ssrg"))
	if highway_style not in HIGHWAY_STYLES: highway_style="ssrg"
	rail_color = str(prefs.get_value("highway","rail_color",""))
	band_color = str(prefs.get_value("highway","band_color",""))
	highway_opacity = 1.0
	highway_colors = str(prefs.get_value("highway","colors","adaptive"))
	if highway_colors not in ["adaptive","theme"]: highway_colors="adaptive"
	var saved_colors=prefs.get_value("highway","element_colors",{})
	if saved_colors is Dictionary:
		for key in saved_colors:
			if SynkGameplayColors.valid_key(str(key)) and Color.html_is_valid(str(saved_colors[key])): gameplay_colors[str(key)]=str(saved_colors[key])
	rail_glow_opacity=clampf(float(prefs.get_value("highway","rail_glow_opacity",.12)),0,.3)
	SsrgGameArt.unified=bool(prefs.get_value("ssrg","unified_ui",false))
	note_size=clampf(float(prefs.get_value("gameplay","note_size",1.0)),.6,1.25)
	trail_width=clampf(float(prefs.get_value("gameplay","trail_width",1.0)),.4,2.0)
	note_brightness=clampf(float(prefs.get_value("gameplay","note_brightness",DEFAULT_NOTE_BRIGHTNESS)),.4,1.2)
	RenderingServer.global_shader_parameter_set("synk_note_brightness",note_brightness)
	trail_style=str(prefs.get_value("gameplay","trail_style","neon"))
	note_thickness=clampi(int(prefs.get_value("gameplay","note_thickness",0)),0,3)
	synk_note_shape=str(prefs.get_value("gameplay","synk_note_shape","round"))
	if synk_note_shape not in SYNK_NOTE_SHAPES: synk_note_shape="round"
	synk_rail_design=str(prefs.get_value("gameplay","synk_rail_design","kerb"))
	if not SYNK_RAIL_DESIGNS.has(synk_rail_design): synk_rail_design="kerb"
	synk_highway_design=str(prefs.get_value("gameplay","synk_highway_design","classic"))
	if not SYNK_HIGHWAY_DESIGNS.has(synk_highway_design): synk_highway_design="classic"
	synk_backdrop_style=str(prefs.get_value("gameplay","synk_backdrop_style","dust_only"))
	if not SYNK_BACKDROPS.has(synk_backdrop_style): synk_backdrop_style="dust_only"
	synk_note_design=str(prefs.get_value("gameplay","synk_note_design",SYNK_DEFAULT_NOTE_DESIGN))
	if not synk_note_design in synk_note_design_choices(): synk_note_design=SYNK_DEFAULT_NOTE_DESIGN
	lane_rings=bool(prefs.get_value("gameplay","lane_rings",true))
	if trail_style not in ["neon","solid"]: trail_style="neon"
	hold_trail_width=1.0
	features=load("res://scripts/workbench.gd").new(); features.game=self; add_child(features)
	song = eclipse_song()
	add_child(audio); demo_stream = SynkLibrary.synth_demo(); audio.stream = demo_stream
	mr=load("res://scripts/mr_audio.gd").new(); mr.game=self; add_child(mr); mr.set_source(demo_stream)
	melody=load("res://scripts/melody_guide.gd").new(); melody.game=self; add_child(melody); melody.set_source(demo_stream,"eclipse")
	beat_clock=load("res://scripts/beat_clock.gd").new(); beat_clock.game=self; add_child(beat_clock)
	menu_music=load("res://scripts/menu_music.gd").new(); menu_music.game=self; add_child(menu_music)
	recorder=load("res://scripts/recorder_session.gd").new(); recorder.game=self; add_child(recorder)
	practice=load("res://scripts/practice_mode.gd").new(); practice.game=self; add_child(practice)
	add_child(UiSound.new())
	var skd_audio=SkdAudio.new(); skd_audio.game=self; add_child(skd_audio)
	audio.finished.connect(_audio_finished)
	field = Control.new(); field.set_script(load("res://scripts/highway.gd")); field.game = self; add_child(field); field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	apply_render_scale()
	ui = Control.new(); ui.theme=preload("res://scripts/game_theme.gd").create(); add_child(ui); ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	apply_safe_area(); get_viewport().size_changed.connect(apply_safe_area)
	toast_layer=preload("res://scripts/toast_notifications.gd").new()
	toast_layer.game=self; add_child(toast_layer)
	# Cutout insets may arrive after immersive mode, without a window resize.
	var safe_poll=Timer.new(); safe_poll.name="SafeAreaPoll"; safe_poll.wait_time=.5; safe_poll.autostart=true
	safe_poll.timeout.connect(apply_safe_area); add_child(safe_poll)
	build_combo_digit_textures()
	build_ui()
	cards=preload("res://scripts/card_store.gd").new()
	lobby=Control.new(); lobby.set_script(load("res://scripts/lobby.gd")); lobby.game=self; lobby.theme=preload("res://scripts/game_theme.gd").arcade()
	ui.add_child(lobby); lobby.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.move_child(lobby,0)
	arrange_preview=preload("res://scripts/arrange_audio_preview.gd").new(); arrange_preview.game=self; add_child(arrange_preview)
	build_studio()
	note_arranger=preload("res://scripts/recorder_note_arranger.gd").new(); note_arranger.game=self
	record_tools.add_child(note_arranger); note_arranger.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlap_tools=preload("res://scripts/recorder_overlaps.gd").new(); overlap_tools.game=self
	record_tools.add_child(overlap_tools); overlap_tools.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	recorder_loop=preload("res://scripts/recorder_loop.gd").new(); recorder_loop.game=self; add_child(recorder_loop)
	take_backup=preload("res://scripts/take_backup.gd").new(); take_backup.game=self; add_child(take_backup)
	recorder_test=preload("res://scripts/recorder_test.gd").new(); recorder_test.game=self; add_child(recorder_test); recorder_test.build(safe_parent("SafeEndTest"))
	correct_bar=preload("res://scripts/recorder_correct_bar.gd").new(); correct_bar.game=self; record_tools.add_child(correct_bar)
	chart_library=Control.new(); chart_library.set_script(load("res://scripts/chart_library.gd")); chart_library.game=self; chart_library.theme=preload("res://scripts/game_theme.gd").arcade()
	ui.add_child(chart_library); chart_library.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.move_child(chart_library,1)
	extras=preload("res://scripts/gameplay_extras.gd").new(); extras.game=self; add_child(extras)
	variants.game=self
	settings_panel=Control.new(); settings_panel.set_script(load("res://scripts/settings_screen.gd")); settings_panel.game=self; settings_panel.theme=preload("res://scripts/game_theme.gd").arcade()
	# Its own layer, above every screen and the pause card, so it opens from anywhere.
	settings_layer=CanvasLayer.new(); settings_layer.name="SettingsOverlay"; settings_layer.layer=1005; add_child(settings_layer)
	var settings_host=Control.new(); settings_layer.add_child(settings_host); settings_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_host.mouse_filter=Control.MOUSE_FILTER_IGNORE
	settings_host.add_child(settings_panel); settings_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_panel.visible=false
	song_details=Control.new(); song_details.set_script(load("res://scripts/song_details.gd")); song_details.game=self; song_details.theme=preload("res://scripts/game_theme.gd").arcade()
	ui.add_child(song_details); song_details.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.move_child(song_details,3); song_details.visible=false
	bluetooth_toggle=settings_panel.bluetooth_toggle; bluetooth_latency_input=settings_panel.bluetooth_latency_input
	sync_helper=Control.new(); sync_helper.set_script(load("res://scripts/sync_helper.gd")); sync_helper.game=self; sync_helper.theme=preload("res://scripts/game_theme.gd").arcade()
	ui.add_child(sync_helper); sync_helper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.move_child(sync_helper,3); sync_helper.visible=false
	song_sync=Control.new(); song_sync.set_script(load("res://scripts/song_sync.gd")); song_sync.game=self; song_sync.theme=preload("res://scripts/game_theme.gd").arcade()
	ui.add_child(song_sync); song_sync.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ssrg_playables=Control.new(); ssrg_playables.set_script(load("res://scripts/ssrg_playables.gd")); ssrg_playables.game=self; ssrg_playables.theme=preload("res://scripts/game_theme.gd").arcade()
	ui.add_child(ssrg_playables); ssrg_playables.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.move_child(ssrg_playables,3); ssrg_playables.visible=false
	card_shop=preload("res://scripts/card_shop.gd").new(); card_shop.name="CardShop"; card_shop.game=self; card_shop.theme=preload("res://scripts/game_theme.gd").arcade()
	card_shop.visible=false; ui.add_child(card_shop); card_shop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.move_child(card_shop,3)
	saved_notes = library.load_chart("eclipse")
	get_window().files_dropped.connect(func(files):
		if files.size()>0 and mode in ["menu","library","editor"]:
			open_editor(); import_audio(files[0]))
	get_tree().auto_accept_quit = false
	finish_overlay=Control.new(); finish_overlay.set_script(load("res://scripts/finish_overlay.gd")); finish_overlay.game=self
	ui.add_child(finish_overlay)
	skd_flow=preload("res://scripts/ssrg_skd_flow.gd").new(); skd_flow.game=self; add_child(skd_flow)
	var ssrg_judgement=Control.new(); ssrg_judgement.set_script(load("res://scripts/ssrg_judgement.gd")); ssrg_judgement.game=self
	ui.add_child(ssrg_judgement)
	ssrg_presentation=preload("res://scripts/ssrg_presentation.gd").new(); ssrg_presentation.game=self
	add_child(ssrg_presentation)
	ssrg_screens=preload("res://scripts/ssrg_screens.gd").new(); ssrg_screens.game=self
	ui.add_child(ssrg_screens)
	var ssrg_score=preload("res://scripts/ssrg_score_hud.gd").new(); ssrg_score.game=self; ssrg_score_hud=ssrg_score
	safe_parent("SafeSSRGScoreHud").add_child(ssrg_score)
	ui.move_child(ssrg_screens,-1)
	app_login=preload("res://scripts/app_login.gd").new(); app_login.game=self; add_child(app_login)
	set_mode("menu")
	build_waveform()
	floating_text_input=preload("res://scripts/floating_text_input.gd").new()
	floating_text_input.game=self; add_child(floating_text_input)
	ensure_android_debug_flick_chart()
	ensure_new_notes_demo_chart()
	features.activate_song()
	for scope in [settings_panel,sync_helper,record_tools]: preload("res://scripts/interface_life.gd").mount(scope)
	var touch=preload("res://scripts/touch_ui.gd").new(); touch.game=self; add_child(touch)
	queue_song_metadata()

func _exit_tree() -> void:
	if not worker_song_id.is_empty(): metadata_worker.wait_to_finish()

func queue_song_metadata() -> void:
	for entry in library.songs:
		var id=str(entry.id)
		if not song_metadata.has(id) and worker_song_id!=id and not metadata_queue.has(id): metadata_queue.append(id)
	start_song_worker()

func song_entry_for_id(id: String) -> Dictionary:
	for entry in library.songs:
		if str(entry.id)==id: return entry
	return {}

func start_song_worker() -> void:
	if not worker_song_id.is_empty(): return
	if loading_song_index<0 and mode in ["play","record","paused"]: return
	var id=""
	if loading_song_index>0 and loading_song_index<=library.songs.size(): id=str(library.songs[loading_song_index-1].id)
	elif not metadata_queue.is_empty(): id=metadata_queue.pop_front()
	if id.is_empty(): return
	var entry=song_entry_for_id(id)
	if entry.is_empty(): return
	metadata_queue.erase(id)
	worker_song_id=id
	var analyze=not song_metadata.has(id)
	var audio_path="user://songs/"+str(entry.file)
	var chart_path="user://charts/"+id+".json"
	var error=metadata_worker.start(SynkLibrary.inspect_song.bind(audio_path,chart_path,id,cover_path(id),analyze))
	if error!=OK:
		worker_song_id=""
		if loading_song_index>0: loading_song_index=-1; tell("Could not start the song loader.")

func poll_song_worker() -> void:
	if worker_song_id.is_empty() or metadata_worker.is_alive(): return
	var result: Dictionary=metadata_worker.wait_to_finish()
	var id=worker_song_id; worker_song_id=""
	var selected=loading_song_index>0 and loading_song_index<=library.songs.size() and str(library.songs[loading_song_index-1].id)==id
	if selected and toast_layer: toast_layer.clear_progress()
	if result.has("error"):
		song_metadata[id]={"error":result.error}
		if chart_library: chart_library.update_card_metadata(id)
		# Covers and durations arrive after the lobby list is built; refresh that song's card.
		if lobby: lobby.update_track_card(id)
		if selected:
			loading_song_index=-1; loading_open_editor=false; tell(str(result.error))
			if lobby:
				lobby.update_selected_track()
	else:
		if not song_metadata.has(id):
			song_metadata[id]={"duration":result.duration,"waveform":result.waveform,"notes":result.notes,"note_count":result.note_count,"has_chart":result.has_chart}
			if result.has("chart_error"): song_metadata[id].chart_error=result.chart_error
			if result.has("cover") and not song_cover_textures.has(id): song_cover_textures[id]=ImageTexture.create_from_image(result.cover); cover_palettes.erase(id)
		if chart_library: chart_library.update_card_metadata(id)
		if selected:
			var entry: Dictionary=library.songs[loading_song_index-1]
			var open_studio=loading_open_editor
			loading_song_index=-1; loading_open_editor=false
			apply_song(entry,result.stream,song_metadata[id])
			if lobby: lobby.update_selected_track()
			if open_studio and mode=="library":
				set_mode("editor")
		else: result.erase("stream")
		if lobby: lobby.update_track_card(id)
	start_song_worker()

# Android returns physical display pixels; layouts use stretched scene coordinates.
func set_safe_area_pixels(display_safe: Rect2, window_pixels: Vector2) -> void:
	var available=Rect2(Vector2.ZERO,size)
	if window_pixels.x>0 and window_pixels.y>0 and display_safe.has_area():
		var clipped=display_safe.intersection(Rect2(Vector2.ZERO,window_pixels))
		if clipped.has_area(): available=Rect2(clipped.position/window_pixels*size,clipped.size/window_pixels*size)
	if safe_area_rect.is_equal_approx(available): return
	safe_area_rect=available
	refresh_safe_controls()
	safe_area_changed.emit()

func refresh_safe_controls() -> void:
	for index in range(safe_control_roots.size()-1,-1,-1):
		var root=safe_control_roots[index].get_ref()
		if root==null: safe_control_roots.remove_at(index)
		else: fit_safe_control(root,root.get_parent())

func apply_safe_area() -> void:
	# The UI, highway, backgrounds and overlays always cover the full window.
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var safe=Rect2(DisplayServer.get_display_safe_area()) if OS.has_feature("mobile") else Rect2()
	set_safe_area_pixels(safe,Vector2(DisplayServer.window_get_size()))

func safe_rect_for(parent: Control) -> Rect2:
	var bounds=safe_area_rect if safe_area_rect.has_area() else Rect2(Vector2.ZERO,size)
	var local=parent.get_global_transform_with_canvas().affine_inverse()*get_global_transform_with_canvas()
	return Rect2(local*bounds.position,local.basis_xform(bounds.size))

func fit_safe_control(target: Control,parent: Control) -> void:
	var bounds=safe_rect_for(parent)
	target.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	target.position=bounds.position; target.size=bounds.size

func safe_parent(layer_name: String,parent: Control=null) -> Control:
	if parent==null: parent=ui
	var layer=Control.new(); layer.name=layer_name; layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(layer); safe_control_roots.append(weakref(layer))
	fit_safe_control(layer,parent)
	if not parent.resized.is_connected(refresh_safe_controls): parent.resized.connect(refresh_safe_controls)
	return layer

func rect(node: Control, parent: Node, x: float, y: float, right: float, bottom: float) -> void:
	parent.add_child(node); node.anchor_left=x; node.anchor_top=y; node.anchor_right=right; node.anchor_bottom=bottom
	node.offset_left=0; node.offset_top=0; node.offset_right=0; node.offset_bottom=0

func label(parent: Node, text: String, x: float,y: float,right: float,bottom: float,font_size=22) -> Label:
	var result=Label.new(); rect(result,parent,x,y,right,bottom); result.text=text; result.add_theme_font_size_override("font_size",font_size)
	result.add_theme_color_override("font_color",Color("eee9ff")); result.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; result.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return result

# variant picks the button's role in the design system (see NeonAction.VARIANTS).
func button(parent: Node,text: String,x: float,y: float,right: float,bottom: float,action: Callable,variant: String = "secondary") -> Button:
	var result=load("res://scripts/recorder_action.gd").new() if record_tools!=null and (parent==record_tools or (aids_drawer!=null and parent==aids_drawer)) else NeonAction.new()
	result.text=text; result.caption_size=19 if variant in ["primary","record"] else 17; result.compact=true
	result.variant=variant
	if record_tools!=null and (parent==record_tools or parent==aids_drawer): result.caption_size=23
	rect(result,parent,x,y,right,bottom)
	result.pressed.connect(action)
	return result

# The Settings gear every screen carries. It opens Settings over that screen.
func settings_gear(parent: Node,x: float,y: float,right: float,bottom: float) -> Button:
	var gear=preload("res://scripts/gear_button.gd").new(); gear.accent=preload("res://scripts/arcade_style.gd").CYAN
	rect(gear,parent,x,y,right,bottom); gear.pressed.connect(open_lobby_settings)
	return gear

func pause_action(parent: Node,text: String,x: float,y: float,right: float,bottom: float,action: Callable,variant: String) -> Button:
	var result=load("res://scripts/pause_action.gd").new()
	result.text=text; result.caption_size=30; result.compact=true; result.variant=variant
	rect(result,parent,x,y,right,bottom); result.pressed.connect(action)
	return result

func build_ui() -> void:
	# Song details sit top right, leaving the left side for energy and score.
	song_hud=label(ui,"",.62,.015,.91,.105,25); song_hud.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	difficulty_hud=label(ui,"EXPERT   Lv. 12",.62,.105,.91,.15,18); difficulty_hud.add_theme_color_override("font_color",Color(1,1,1,.62)); difficulty_hud.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	# Under the score, clear of the album cover tile that sits at the top centre of the stage.
	auto_play_hud=label(safe_parent("SafeAutoPlayHud"),"AUTO PLAY  •  PREVIEW",.1,.215,.34,.26,19); auto_play_hud.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	auto_play_hud.add_theme_color_override("font_color",Color("38baff"))
	# A soft dark shadow keeps the pause button, energy and score readable over any cover.
	hud_shadow=TextureRect.new(); rect(hud_shadow,ui,-.04,-.06,.40,.28); hud_shadow.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shadow_texture=GradientTexture2D.new(); shadow_texture.width=256; shadow_texture.height=256
	shadow_texture.fill=GradientTexture2D.FILL_RADIAL; shadow_texture.fill_from=Vector2(.5,.5); shadow_texture.fill_to=Vector2(1,.5)
	var shadow_ramp=Gradient.new(); shadow_ramp.offsets=PackedFloat32Array([0.0,.55,1.0])
	shadow_ramp.colors=PackedColorArray([Color(0.003,0.003,0.003,.72),Color(0.003,0.003,0.003,.45),Color(0.003,0.003,0.003,0)])
	shadow_texture.gradient=shadow_ramp; hud_shadow.texture=shadow_texture
	hud_shadow.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; hud_shadow.stretch_mode=TextureRect.STRETCH_SCALE
	ui.move_child(hud_shadow,0)
	# Energy gauge and score stack on the left, next to the pause button.
	score_panel=SynkScoreHud.new(); rect(score_panel,safe_parent("SafeScoreHud"),.1,.025,.34,.205)
	hud=score_panel.score_label
	# The combo sits in the empty space to the right of the highway, clear of the notes.
	combo_hud=Control.new(); rect(combo_hud,ui,.765,.24,.995,.45)
	combo_hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	# Tilt notes come at the player in the triangular areas beside the highway, under the HUD.
	var tilt_overlay=preload("res://scripts/tilt_note_overlay.gd").new(); tilt_overlay.game=self; tilt_overlay.name="TiltNotes"
	rect(tilt_overlay,ui,0,0,1,1); tilt_overlay.visible=false; ui.move_child(tilt_overlay,1)
	rank_hud=label(ui,"SS",.925,.015,.99,.12,46); rank_hud.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	rank_hud.add_theme_color_override("font_color",Color("b985ff")); rank_hud.add_theme_color_override("font_outline_color",Color("5921a8")); rank_hud.add_theme_constant_override("outline_size",5)
	pause_button=button(safe_parent("SafePauseButton"),"II",.02,.025,.08,.105,toggle_pause,"nav")
	# Judgments are plain bold white text for now, so they suit any cover palette.
	hit_label=label(ui,"",.3,.25,.7,.315,40); hit_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	timing_label=label(ui,"",.3,.312,.7,.342,18); timing_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	practice_hud=label(ui,"",.33,.025,.74,.08,18); practice_hud.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var bold=FontVariation.new(); bold.base_font=ThemeDB.fallback_font; bold.variation_embolden=1.0
	hit_label.add_theme_font_override("font",bold)
	hit_label.add_theme_color_override("font_shadow_color",Color(0.006,0.006,0.006,.6)); hit_label.add_theme_constant_override("shadow_outline_size",8)
	hit_label.add_theme_constant_override("shadow_offset_x",0); hit_label.add_theme_constant_override("shadow_offset_y",2)
	# Judgments are smaller, silver and softly lit so they never fight the cover-colored combo.
	hit_art=TextureRect.new(); rect(hit_art,ui,.32,.452,.68,.552)
	hit_glow=glow_material(Color(1,1,1,.35)); hit_art.material=hit_glow
	hit_glow.set_shader_parameter("monochrome",1.0); hit_glow.set_shader_parameter("strength",.35)
	hit_art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	hit_art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hit_art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	# 3-2-1 countdown centered over the highway with a draining ring.
	countdown_ring=Control.new(); rect(countdown_ring,ui,.35,.24,.65,.59); countdown_ring.mouse_filter=Control.MOUSE_FILTER_IGNORE
	countdown_ring.draw.connect(draw_countdown_ring)
	countdown_label=label(ui,"",.35,.28,.65,.55,128); countdown_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	# Plain white numbers; a faint dark edge keeps them readable over bright highways.
	countdown_label.add_theme_color_override("font_color",Color.WHITE)
	countdown_label.add_theme_color_override("font_outline_color",Color(0,0,0,.35)); countdown_label.add_theme_constant_override("outline_size",6)
	countdown_hint=label(ui,"",.2,.57,.8,.63,22); countdown_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	countdown_hint.add_theme_color_override("font_color",Color("e8d9c2")); countdown_hint.visible=false; countdown_hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	guide_button=button(safe_parent("SafeGuideButton"),"NOTE GUIDE",.84,.16,.98,.22,func(): set_mode("guide"))
	guide_back=button(safe_parent("SafeGuideBack"),"‹  BACK",.40,.85,.60,.96,func(): set_mode("menu"),"nav")
	# Song intro sits above the HUD and below the pause/results modal.
	stage_intro=StageIntro.new(); stage_intro.game=self; ui.add_child(stage_intro)
	var play_cover=preload("res://scripts/play_cover.gd").new(); play_cover.game=self
	safe_parent("SafePlayCover").add_child(play_cover); stage_intro.play_cover=play_cover
	results_screen=ResultsScreen.new(); results_screen.game=self; results_screen.theme=preload("res://scripts/game_theme.gd").arcade(); ui.add_child(results_screen)
	# Pause: a compact card (scripts/pause_card.gd) over the dimmed stage.
	pause_layer=CanvasLayer.new();pause_layer.name="PauseOverlay";pause_layer.layer=1000;add_child(pause_layer)
	var pause_root=Control.new();pause_root.name="PauseRoot";pause_layer.add_child(pause_root)
	pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The pause card uses the menus' look (Inter Tight, sentence case, frosted card), not the gameplay theme.
	pause_root.theme=preload("res://scripts/game_theme.gd").arcade()
	pause_backdrop=ColorRect.new(); rect(pause_backdrop,pause_root,0,0,1,1); pause_backdrop.color=Color(0,0,0,.6)
	# Takes the touches outside the card, so the pause button dimmed behind it cannot be tapped by accident.
	pause_backdrop.mouse_filter=Control.MOUSE_FILTER_STOP
	modal=preload("res://scripts/pause_card.gd").new(); rect(modal,safe_parent("SafeModal",pause_root),.25,.2,.75,.8)
	preload("res://scripts/modal_input.gd").register(modal); modal.build(self)
	modal_title=modal.state_label; modal_body=modal.body; pause_info=modal.info; pause_progress=modal.progress
	pause_speed=modal.speed; pause_speed_label=modal.speed_label; pause_speed.value_changed.connect(change_pause_speed)
	pause_settings=settings_gear(modal,.885,.04,.955,.15); modal.gear=pause_settings
	primary=pause_action(modal,"PLAY",0,0,.1,.1,primary_action,"primary"); modal.primary=primary
	pause_restart=pause_action(modal,"RESTART",0,0,.1,.1,restart_from_pause,"secondary"); modal.restart=pause_restart
	pause_home=pause_action(modal,"HOME",0,0,.1,.1,return_home,"secondary"); modal.home=pause_home
	pause_editor_here=pause_action(modal,"EDITOR AT THIS POINT",0,0,.1,.1,editor_at_pause_point,"secondary"); modal.editor_here=pause_editor_here
	pause_editor_here.visible=false
	actions=Control.new(); rect(actions,safe_parent("SafeActions"),0,0,1,1); actions.mouse_filter=Control.MOUSE_FILTER_IGNORE
	button(actions,"●  RECORD NEW",.02,.91,.20,.98,start_new_recording,"record")
	button(actions,"PLAY SAVED",.22,.91,.39,.98,func(): start_game(saved_notes),"primary")
	button(actions,"AUTO PLAY",.41,.91,.58,.98,start_autoplay)
	button(actions,"CHART STUDIO / IMPORT AUDIO",.60,.91,.98,.98,open_editor)
	record_tools = Control.new();record_tools.theme=preload("res://scripts/game_theme.gd").arcade();rect(record_tools, safe_parent("SafeRecorderControls"), 0, 0, 1, 1);record_tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	record_tools.set_meta("keep_caption_size", true)



	record_left_plate = recorder_plate(Rect2(0.012, 0.135, 0.105, 0.5))
	record_types_caption = label(record_tools, "Listen for", 0.012, 0.108, 0.117, 0.134, 22);record_types_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	record_types_caption.add_theme_color_override("font_color", Color("9a968d"))
	record_right_plate = recorder_plate(Rect2(0.883, 0.135, 0.105, 0.405))
	var kinds = ["all", "tap", "hold", "slide", "flick"]
	for i in kinds.size():
		var kind = kinds[i]
		kind_buttons.append(button(record_tools, kind.to_upper(), 0.02, 0.15 + i * 0.096, 0.11, 0.228 + i * 0.096, func():
			if arranging:
				if kind == "all": delete_arrange_note()
				else: change_arrange_note_type(kind)
			else:
				if kind=="all":select_all_record_types()
				else:toggle_record_type(kind), "tool"))
		kind_buttons[-1].tooltip_text = {"all": "Enable every note type for gesture detection", "tap": "Detect taps", "hold": "Detect holds", "slide": "Detect slides", "flick": "Detect flicks"}[kind]
	button(record_tools, "STOP & REVIEW", 0.84, 0.012, 0.988, 0.122, stop_take, "record")
	# Correct mode: back to recording sits beside Stop & review; the side columns step away.
	resume_record_button = button(record_tools, "RESUME RECORDING", 0.66, 0.022, 0.83, 0.105, toggle_arrange, "tool")
	resume_record_button.tooltip_text = "Resume recording from here"; resume_record_button.visible = false
	recorder_angle_caption = label(record_tools, "Angle", 0.12, 0.035, 0.19, 0.1, 22);recorder_angle_caption.add_theme_color_override("font_color", Color("bcb7ad"))
	recorder_angle_slider=HSlider.new();rect(recorder_angle_slider,record_tools,0.20,0.018,0.40,0.118)
	recorder_angle_slider.min_value=18;recorder_angle_slider.max_value=90;recorder_angle_slider.step=1
	recorder_angle_slider.value=highway_angle
	recorder_angle_slider.tooltip_text="Recorder camera: 35° is the original view; 90° is flat overhead."
	recorder_angle_slider.value_changed.connect(change_highway_angle)
	recorder_angle_label=label(record_tools,"%d°" % roundi(highway_angle),0.405,0.035,0.465,0.1,22)
	recorder_angle_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	# Correct mode: zoom the track in to place notes more precisely.
	var zoom_caption = label(record_tools, "Zoom", 0.12, 0.018, 0.17, 0.118, 22);zoom_caption.add_theme_color_override("font_color", Color("bcb7ad"))
	var zoom_out = button(record_tools, "−", 0.172, 0.014, 0.227, 0.12, func(): change_correct_zoom(-1), "tool")
	correct_zoom_label = label(record_tools, "1×", 0.228, 0.018, 0.288, 0.118, 24);correct_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var zoom_in = button(record_tools, "+", 0.289, 0.014, 0.344, 0.12, func(): change_correct_zoom(1), "tool")
	correct_snap = bool(prefs.get_value("editor", "correct_snap", false))
	grid_free = bool(prefs.get_value("editor", "grid_free", false))
	snap_to_notes = bool(prefs.get_value("editor", "snap_to_notes", true))
	if grid_free: correct_snap = false
	correct_snap_button = button(record_tools, "", 0.35, 0.014, 0.456, 0.12, toggle_correct_snap, "tool")
	correct_snap_button.tooltip_text = "Snap on: moved notes land on the grid. Snap off: slide points still follow the grid. Grid off: nothing snaps"
	zoom_out.tooltip_text = "Zoom out: see more of the take";zoom_in.tooltip_text = "Zoom in: notes sit further apart, so moves are finer"
	correct_zoom_controls = [zoom_caption, zoom_out, correct_zoom_label, zoom_in, correct_snap_button]
	for node in correct_zoom_controls: node.visible = false
	refresh_correct_zoom()
	var side = func(i: int) -> Array: return [0.89, 0.15 + i * 0.096, 0.98, 0.228 + i * 0.096]
	var b = side.call(0);aids_toggle = button(record_tools, "AIDS  ◂", b[0], b[1], b[2], b[3], toggle_record_aids, "tool")
	b = side.call(1);arrange_button = button(record_tools, "CORRECT", b[0], b[1], b[2], b[3], toggle_arrange)
	arrange_button.tooltip_text = "Pause the music to move or correct notes, then resume recording"
	b = side.call(2);take_undo_button = button(record_tools, "UNDO", b[0], b[1], b[2], b[3], undo_record_note, "tool")
	b = side.call(3);take_redo_button = button(record_tools, "REDO", b[0], b[1], b[2], b[3], redo_record_note, "tool")
	# Correct mode: type letters or numbers and they are inserted as slides drawn in that shape.
	b = side.call(4);text_slides_button = button(record_tools, "TEXT", b[0], b[1], b[2], b[3], open_text_slides, "tool")
	text_slides_button.tooltip_text = "Insert letters or numbers as slides shaped like them"
	text_slides_field = LineEdit.new(); rect(text_slides_field, record_tools, b[0], b[1], b[0] + .001, b[1] + .001)
	text_slides_field.modulate.a = 0.0; text_slides_field.mouse_filter = Control.MOUSE_FILTER_IGNORE; text_slides_field.max_length = 24
	text_slides_field.placeholder_text = "Letters or numbers to draw as slides"
	text_slides_field.text_submitted.connect(func(value: String): insert_text_slides(value); text_slides_field.text = "")

	# The status sits between the top bar's Record/Undo/Redo/Aids (recorder_correct_bar.gd TOP_X) and Stop & review.
	record_info = label(record_tools, "", 0.692, 0.018, 0.832, 0.118, 22);record_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	record_info.add_theme_font_override("font", preload("res://scripts/arcade_style.gd").semi())
	recorder.progress = ProgressBar.new();rect(recorder.progress, record_tools, 0.12, 0.127, 0.67, 0.132)
	recorder.progress.show_percentage = false;recorder.progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track = StyleBoxFlat.new();track.bg_color = Color(1, 1, 1, 0.08);track.set_corner_radius_all(2)
	var fill = track.duplicate();fill.bg_color = Color("ff8a5b")
	recorder.progress.add_theme_stylebox_override("background", track);recorder.progress.add_theme_stylebox_override("fill", fill)
	record_overview=preload("res://scripts/song_overview.gd").new()
	record_overview.game=self;record_overview.horizontal=true;record_overview.recorder_mode=true
	rect(record_overview,record_tools,0.12,0.136,0.67,0.198)
	record_overview.rebuild()

	record_help = label(record_tools, "", 0.2, 0.92, 0.8, 0.985, 23);record_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	record_help.add_theme_color_override("font_color", Color("e6e1d7"))
	record_help.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .85)); record_help.add_theme_constant_override("shadow_outline_size", 6)

	# Recording aids, in four labelled rows of three: playback, what shows on the track,
	# placement, and the song's marks with the take's setup. Every aid is a full-size touch target.
	record_sidebar = recorder_plate(Rect2(0.1, 0.015, 0.735, 0.96));record_sidebar.get_theme_stylebox("panel").bg_color.a = .97
	aids_drawer = Control.new();rect(aids_drawer, record_tools, 0, 0, 1, 1);aids_drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A tap anywhere outside the panel closes it. In Correct mode the button that opened it is
	# hidden while it is up, so without this (and Close) there was no way back.
	var aids_outside = Control.new();rect(aids_outside, aids_drawer, 0, 0, 1, 1);aids_outside.mouse_filter = Control.MOUSE_FILTER_STOP
	aids_outside.gui_input.connect(func(event: InputEvent):
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed and aids_drawer.visible:
			aids_outside.accept_event();toggle_record_aids())
	record_sidebar.reparent(aids_drawer)
	record_sidebar.mouse_filter = Control.MOUSE_FILTER_STOP
	label(aids_drawer, "Recording aids", 0.12, 0.03, 0.6, 0.14, 30).add_theme_color_override("font_color", Color("bcb7ad"))
	var aids_close = button(aids_drawer, "CLOSE", 0.7, 0.03, 0.82, 0.14, toggle_record_aids, "surface")
	aids_close.caption_size = 25;aids_close.tooltip_text = "Close the recording aids"
	var group_top = func(g: int) -> float: return 0.15 + g * 0.2
	for g in 4:
		var heading = label(aids_drawer, ["Playback", "On the track", "Placement", "Song and take"][g], 0.123, group_top.call(g), 0.82, group_top.call(g) + 0.04, 22)
		heading.add_theme_color_override("font_color", Color("9a968d"))
	var cell = func(g: int, i: int) -> Array:
		var top = group_top.call(g) + 0.044
		return [0.12 + i * 0.238, top, 0.344 + i * 0.238, top + 0.11]
	# Both speeds are steppers: minus and plus either side of the value (tapping the value still cycles).
	var stepper = func(c: Array, down: Callable, up: Callable) -> Array:
		var minus = button(aids_drawer, "−", c[0], c[1], c[0] + 0.054, c[3], down)
		var plus = button(aids_drawer, "+", c[2] - 0.054, c[1], c[2], c[3], up)
		minus.caption_size = 26; plus.caption_size = 26
		return [minus, plus]
	# Playback: how fast the music and the notes go, and the vocals.
	var r = cell.call(0, 0);record_speed_button = button(aids_drawer, "MUSIC  " + str(record_speed) + "×", r[0] + 0.057, r[1], r[2] - 0.057, r[3], cycle_record_speed)
	record_speed_steps = stepper.call(r, func(): step_record_speed(-1), func(): step_record_speed(1))
	record_speed_button.tooltip_text = "Recording playback speed: 1×, 0.75×, 0.5×, 0.25×, 1.25×, 1.5×"
	r = cell.call(0, 1);recorder_note_speed_button = button(aids_drawer, "NOTES  %.1f×" % recorder_note_speed, r[0] + 0.057, r[1], r[2] - 0.057, r[3], cycle_recorder_note_speed)
	note_speed_steps = stepper.call(r, func(): step_recorder_note_speed(-1), func(): step_recorder_note_speed(1))
	recorder_note_speed_button.tooltip_text = "Note travel speed only. Music playback speed stays unchanged."
	refresh_speed_steppers()
	r = cell.call(0, 2);mr.register_button(button(aids_drawer, "Vocals: on", r[0], r[1], r[2], r[3], mr.toggle))
	# On the track: lines, the beat grid and waveform, and connector dots (Correct) or ghosts (Record).
	r = cell.call(1, 0);note_lines_button = button(aids_drawer, "", r[0], r[1], r[2], r[3], toggle_note_lines);update_note_lines_button()
	r = cell.call(1, 1);record_aids_button = button(aids_drawer, "", r[0], r[1], r[2], r[3], toggle_record_aids_display)
	update_record_aids_button()
	r = cell.call(1, 2);dots_button = button(aids_drawer, "", r[0], r[1], r[2], r[3], toggle_dots_mode)
	ghost_button = button(aids_drawer, "GHOST ON" if ghost_recording else "GHOST OFF", r[0], r[1], r[2], r[3], toggle_ghost_recording)
	ghost_button.tooltip_text = "Show faded existing chart notes approaching the judgment line while recording a new layer."
	# Placement: where moved and recorded notes land.
	r = cell.call(2, 0);snap_to_notes_button = button(aids_drawer, "", r[0], r[1], r[2], r[3], toggle_snap_to_notes)
	snap_to_notes_button.tooltip_text = "On: a note you move near another note's row lands on it. Off: it stays exactly where you drop it."
	update_snap_to_notes_button()
	r = cell.call(2, 1);space_chords_button = button(aids_drawer, "", r[0], r[1], r[2], r[3], toggle_space_close_chords)
	space_chords_button.tooltip_text = "Notes played together keep at least one empty lane between them: lanes 2 and 3 become 2 and 4."
	update_space_chords_button()
	r = cell.call(2, 2);melody.button = button(aids_drawer, "", r[0], r[1], r[2], r[3], melody.toggle)
	melody.button.tooltip_text = "Draws the song's melody across the lanes to follow with a finger, with a bar where each note starts. Worked out on this device, once per song."
	melody.refresh_button()
	# Song and take: mark the song's parts at the playhead, and the next take's setup.
	r = cell.call(3, 0);record_mark_buttons["verse2"] = button(aids_drawer, "", r[0], r[1], r[2], r[3], func(): mark_section("verse2", song_time))
	r = cell.call(3, 1);record_mark_buttons["bridge"] = button(aids_drawer, "", r[0], r[1], r[2], r[3], func(): mark_section("bridge", song_time))
	r = cell.call(3, 2);button(aids_drawer, "TAKE SETUP", r[0], r[1], r[2], r[3], recorder.show_setup)
	aids_drawer.visible = false

var aids_drawer: Control
var text_slides_button: Button
var text_slides_field: LineEdit
func open_text_slides() -> void:
	if not arranging: return
	# With a hold or slide selected the button shapes that note; otherwise it inserts typed text.
	if shapeable_selection():
		open_shape_picker(); return
	text_slides_field.text = ""
	floating_text_input.open_for(text_slides_field)

# A recorded hold (or slide) can be turned into a letter or number drawn by at most two slides.
func shapeable_selection() -> bool:
	return arranging and not arrange_selection.is_empty() and str(arrange_selection.note.kind) in ["hold", "slide"]

var shape_picker: Control
func open_shape_picker() -> void:
	if not shapeable_selection(): return
	if "slide" in recorder.locks():
		judgement = "SLIDES LOCKED"; flash = 1; return
	if shape_picker == null: build_shape_picker()
	shape_picker.visible = true
	UiMotion.screen(shape_picker)

func close_shape_picker() -> void:
	if shape_picker: shape_picker.visible = false

func build_shape_picker() -> void:
	var A = preload("res://scripts/arcade_style.gd")
	var Glyphs = preload("res://scripts/slide_glyphs.gd")
	shape_picker = Control.new(); rect(shape_picker, record_tools, 0, 0, 1, 1)
	shape_picker.mouse_filter = Control.MOUSE_FILTER_STOP; shape_picker.visible = false
	var dim = ColorRect.new(); dim.color = Color(A.INK, .72); rect(dim, shape_picker, 0, 0, 1, 1)
	dim.gui_input.connect(func(event: InputEvent):
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed: close_shape_picker())
	var card = Panel.new(); rect(card, shape_picker, .12, .2, .88, .8)
	# Full screen: the dim covers the whole display, the card fills the safe area.
	preload("res://scripts/popup_fit.gd").attach(self, dim, card)
	var box = StyleBoxFlat.new(); box.bg_color = Color(A.NIGHT, .96); box.set_corner_radius_all(roundi(A.CARD_RADIUS))
	box.shadow_color = Color(0, 0, 0, .5); box.shadow_size = 24
	card.add_theme_stylebox_override("panel", box)
	var heading = label(card, "Turn into a letter or number", .04, .05, .7, .18, 42)
	heading.add_theme_font_override("font", A.SERIF)
	var hint = label(card, "Pick a letter or number. The hold becomes up to two slides drawn in that shape; a short hold is lengthened so the shape stays playable.", .04, .18, .96, .31, 23)
	hint.add_theme_color_override("font_color", A.MUTED); hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button(card, "Cancel", .8, .04, .96, .17, close_shape_picker, "secondary").caption_size = 26
	var characters = Glyphs.SHAPE_ORDER
	var columns = 11
	for i in characters.length():
		var character = characters[i]
		var col = i % columns; var row_index = i / columns
		var x = .04 + col * (.92 / columns); var y = .34 + row_index * .2
		var key = button(card, character, x + .004, y, x + .92 / columns - .004, y + .17, func(): shape_selected_note(character))
		key.caption_size = 26

# Replaces the selected hold or slide with the character's slides over the same time and lane.
func shape_selected_note(character: String) -> int:
	close_shape_picker()
	if not shapeable_selection() or "slide" in recorder.locks(): return 0
	var n: Dictionary = arrange_selection.note
	if n.kind in recorder.locks() or recorder.current_pass() not in ["all", "slide"]: return 0
	var notes = preload("res://scripts/slide_glyphs.gd").shape_notes(character, float(n.time), float(n.duration), float(n.lane))
	if notes.is_empty(): return 0
	var index = int(arrange_selection.index)
	if arrange_selection.document:
		document.checkpoint()
		if index >= 0 and index < document.notes.size(): document.notes.remove_at(index)
		document.notes.append_array(notes); document.selected = -1
	else:
		if index >= 0 and index < capture.notes.size(): capture.notes.remove_at(index)
		capture.notes.append_array(notes)
	arrange_selection.clear(); arrange_touches.clear()
	commit_take_history(); refresh_arrange_controls()
	judgement = "SHAPE %s · %d SLIDE%s" % [character, notes.size(), "" if notes.size() == 1 else "S"]; flash = 1
	return notes.size()

# --- Number slides: insert 0-9 drawn by at most two slides --------------------------------------
# With nothing selected in Correct mode, Number opens a picker of the ten digits; the chosen one is
# inserted into the take as its shape (slide_glyphs.gd SHAPES: at most two slides, every stroke
# running forward in time, the second head never on top of the first), two beats tall
# (number_height) and eight lanes wide in the middle of the highway, ending just before the current position so it is on
# screen. The same shapes as Letter, which turns a recorded hold into one.
const NUMBER_DIGITS = "0123456789"
var number_picker: Control
var number_keys: Array = []   # the picker's digit keys, 0-9
func open_number_picker() -> void:
	if not arranging: return
	if "slide" in recorder.locks():
		judgement = "SLIDES LOCKED"; flash = 1; return
	if number_picker == null: build_number_picker()
	number_picker.visible = true
	UiMotion.screen(number_picker)

func close_number_picker() -> void:
	if number_picker: number_picker.visible = false

func build_number_picker() -> void:
	var A = preload("res://scripts/arcade_style.gd")
	number_picker = Control.new(); rect(number_picker, record_tools, 0, 0, 1, 1)
	number_picker.mouse_filter = Control.MOUSE_FILTER_STOP; number_picker.visible = false
	var dim = ColorRect.new(); dim.color = Color(A.INK, .72); rect(dim, number_picker, 0, 0, 1, 1)
	dim.gui_input.connect(func(event: InputEvent):
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed: close_number_picker())
	var card = Panel.new(); rect(card, number_picker, .12, .2, .88, .8)
	# Full screen: the dim covers the whole display, the card fills the safe area.
	preload("res://scripts/popup_fit.gd").attach(self, dim, card)
	var box = StyleBoxFlat.new(); box.bg_color = Color(A.NIGHT, .96); box.set_corner_radius_all(roundi(A.CARD_RADIUS))
	box.shadow_color = Color(0, 0, 0, .5); box.shadow_size = 24
	card.add_theme_stylebox_override("panel", box)
	var heading = label(card, "Insert a number", .04, .05, .7, .2, 42)
	heading.add_theme_font_override("font", A.SERIF)
	var hint = label(card, "Pick a number. It is drawn on the highway by at most two slides, ending just before the line.", .04, .22, .96, .36, 23)
	hint.add_theme_color_override("font_color", A.MUTED); hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cancel = button(card, "Cancel", .8, .04, .96, .17, close_number_picker, "secondary")
	cancel.caption_size = 26
	# The digits in two rows of five, big enough to tap and read.
	for i in NUMBER_DIGITS.length():
		var digit = NUMBER_DIGITS[i]
		var col = i % 5; var row_index = i / 5
		var x = .04 + col * (.92 / 5.0); var y = .40 + row_index * .28
		var key = button(card, digit, x + .008, y, x + .92 / 5.0 - .008, y + .25, func(): insert_number_slides(digit))
		key.caption_size = 56
		number_keys.append(key)

# Inserts the digit's slides into the take (see above); returns how many slides it added.
func insert_number_slides(digit: String) -> int:
	close_number_picker()
	if not arranging or digit.length() != 1 or digit not in NUMBER_DIGITS: return 0
	if "slide" in recorder.locks() or recorder.current_pass() not in ["all", "slide"]:
		judgement = "SLIDES LOCKED"; flash = 1; return 0
	var notes = preload("res://scripts/slide_glyphs.gd").shape_notes(digit, 0.0, number_height(), 6.0)
	if notes.is_empty(): return 0
	place_before_playhead(notes)
	capture.notes.append_array(notes)
	capture.notes.sort_custom(func(a, b): return float(a.time) < float(b.time))
	arrange_selection.clear()
	commit_take_history(); refresh_arrange_controls()
	judgement = "NUMBER %s · %d SLIDE%s" % [digit, notes.size(), "" if notes.size() == 1 else "S"]; flash = 1
	return notes.size()

# How long (tall) an inserted number is: two beats, kept between NUMBER_TIME.x and .y seconds, so
# the whole digit fits on the road at once and its top is not squashed into the far end.
const NUMBER_TIME = Vector2(.8, 1.1)
func number_height() -> float:
	return clampf(2.0 * 60.0 / maxf(30.0, float(chart_bpm())), NUMBER_TIME.x, NUMBER_TIME.y)

# Moves notes built from time 0 so they end just before the current position (on screen, above
# the line in Correct mode), inside the take's range and the song.
func place_before_playhead(notes: Array) -> void:
	var span = 0.0
	for n in notes: span = maxf(span, float(n.time) + float(n.duration))
	var start = maxf(0.0, song_time - span - .15)
	if recorder.use_range and recorder.region.y > recorder.region.x:
		start = clampf(start, recorder.region.x, maxf(recorder.region.x, recorder.region.y - span))
	start = minf(start, maxf(0.0, length() - span - .02))
	for n in notes: n.time = float(n.time) + start

# Inserts the text as letter/number shaped slides into the take, ending just before the
# current position so the new slides are on screen. Each character is three beats tall and
# eight lanes wide, with a beat between characters.
func insert_text_slides(text: String) -> int:
	var Glyphs = preload("res://scripts/slide_glyphs.gd")
	var cleaned = Glyphs.clean(text)
	if cleaned.is_empty() or not arranging: return 0
	if "slide" in recorder.locks():
		judgement = "SLIDES LOCKED"; flash = 1; return 0
	var beat = 60.0 / maxf(30.0, float(chart_bpm()))
	var notes = Glyphs.build(cleaned, 0.0, beat * 3.0, 6.0, 8.0, beat)
	if notes.is_empty(): return 0
	place_before_playhead(notes)
	capture.notes.append_array(notes)
	arrange_selection.clear()
	commit_take_history(); refresh_arrange_controls()
	judgement = "TEXT · %d SLIDES" % notes.size(); flash = 1
	return notes.size()
var record_right_plate: Panel
var record_left_plate: Panel
var resume_record_button: Button
var correct_bar: Control
var ssrg_score_hud: Control   # SYNK mode's combo lines up under its BEST
var recorder_angle_caption: Label
# While a take is running (not correcting, aids closed) the recorder shows only what you need
# to play: note types, Correct, Stop & review, status and the lanes. Setup-only controls
# (angle, seek strip, empty Undo/Redo) come back when you correct or open the aids.
func update_recorder_focus() -> void:
	if record_tools == null or aids_drawer == null: return
	var focus = mode == "record" and not arranging and not aids_drawer.visible
	# SKD's recovered camera is fixed, so the angle slider belongs to the classic view only.
	for node in [recorder_angle_caption, recorder_angle_slider, recorder_angle_label]:
		if node:node.visible=not focus and not recorder_skd_view
	# The take overview stays up during an active take too, not only while correcting.
	if record_overview:record_overview.visible=true
	# Record and Correct mode share one set of side buttons (recorder_correct_bar.gd), so nothing
	# moves when you switch: the older record-mode buttons and plates stay hidden.
	var correcting = mode == "record" and arranging
	for node in kind_buttons: if node.visible: node.visible = false
	for node in [record_left_plate, record_right_plate, aids_toggle, arrange_button, take_undo_button, take_redo_button, resume_record_button]:
		if node.visible: node.visible = false
	if record_types_caption:
		record_types_caption.visible = not aids_drawer.visible
		record_types_caption.text = "Change to" if correcting else "Listen for"
	for node in correct_zoom_controls: node.visible = correcting
	text_slides_button.visible = false; text_slides_field.visible = true
	# Guidance until the first note lands; after that the lanes speak for themselves.
	record_help.visible = not focus or capture.notes.is_empty()

var record_aids_enabled = false
var record_aids_button: Button
func toggle_record_aids_display() -> void :
	record_aids_enabled = not record_aids_enabled
	prefs.set_value("editor", "record_aids", record_aids_enabled);prefs.save("user://preferences.cfg")
	update_record_aids_button()
func update_record_aids_button() -> void :
	if record_aids_button: record_aids_button.text = "GRID & WAVE: " + ("ON" if record_aids_enabled else "OFF");record_aids_button.set_selected(record_aids_enabled)
var aids_toggle: Button
func toggle_record_aids() -> void :
	aids_drawer.visible = not aids_drawer.visible
	aids_toggle.text = "AIDS  ▸" if aids_drawer.visible else "AIDS  ◂"
	aids_toggle.set_selected(aids_drawer.visible)
func recorder_plate(bounds: Rect2) -> Panel:
	var panel=Panel.new(); rect(panel,record_tools,bounds.position.x,bounds.position.y,bounds.end.x,bounds.end.y)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var plate=StyleBoxFlat.new(); plate.bg_color=Color(0.05,0.05,0.06,.82)
	plate.border_color=Color(1,1,1,.07); plate.set_border_width_all(1); plate.set_corner_radius_all(24)
	panel.add_theme_stylebox_override("panel",plate); return panel

func set_mode(value: String,animate_transition:bool=true) -> void:
	var was_ssrg_look=uses_ssrg_gameplay()
	if ssrg_playable_run and value not in ["play","paused"]:
		# Leaving a song: Android Back quitting returns, and after an imported one the player's frame rate.
		if ssrg_imported_run(): apply_frame_rate()
		get_tree().set_quit_on_go_back(true)
		ssrg_playable_run=false; ssrg_forced_run=false; apply_note_brightness()
		highway_style=ssrg_playable_previous_style if ssrg_playable_previous_style in HIGHWAY_STYLES else "ssrg"
		if field and field.world: field.world.refresh_highway_look()
	if value!=mode and animate_transition:
		# Menus slide forward and back by depth; entering or leaving the stage dissolves.
		var depth={"menu":0,"guide":1,"library":1,"editor":2,"results":3}
		if value in ["play","record","paused"] or mode in ["play","record","paused"]: UiMotion.transition(self,.24,0)
		else: UiMotion.transition(self,.38,-1 if int(depth.get(value,1))<int(depth.get(mode,1)) else 1)
	if value in ["play","record"] and loading_song_index>0:
		loading_song_index=-1; loading_open_editor=false
	# Moving between menu screens gets a soft whoosh; gameplay screens stay silent.
	if value!=mode and value in ["menu","library","editor","guide"]: UiSound.play(self,"transition")
	if value!="record" and arrange_preview: arrange_preview.stop()
	mode=value; menu_settings_open=false
	if settings_panel and settings_panel.visible: settings_panel.visible=false
	# The "ssrg" highway style only applies in gameplay, so entering or leaving it swaps the stage.
	if uses_ssrg_gameplay()!=was_ssrg_look and field and field.world: field.world.refresh_highway_look()
	if field and field.world:
		field.world.apply_camera()
		field.world.refresh_highway_look()
		field.world.face_ssrg_billboards()
	if value in ["menu","library","editor","record"]: run_settings_active=false
	if practice and value in ["menu","editor","library","record"]: practice.active=false
	if value in ["menu","editor","library","record"]:
		editor_test=false
		if recorder_test: recorder_test.active=false
	# Leaving the finish for anything but its results ends it immediately.
	finishing=false
	if finish_overlay and value!="results": finish_overlay.stop()
	if field: field.modulate.a=1.0
	if audio: update_section_volume()
	if mode in ["menu","library","editor"]: start_song_worker()
	# flow-3/-4/-6: an imported song pauses under SKD's dimmed popups (ssrg_skd_flow.gd), not SYNK's card.
	var skd_popups=mode=="paused" and ssrg_imported_run()
	studio.visible=mode=="editor"; modal.visible=mode=="paused" and not skd_popups
	if mode!="results": results_screen.visible=false
	lobby.visible=mode=="menu"
	if ssrg_playables: ssrg_playables.visible=false
	if card_shop: card_shop.visible=false
	chart_library.visible=mode=="library"
	if song_details: song_details.visible=false
	pause_backdrop.visible=mode=="paused" and not skd_popups
	pause_layer.visible=mode=="paused" and not skd_popups
	actions.visible=false; record_tools.visible=mode=="record"
	hud.visible=mode in ["play","paused"]; score_panel.visible=hud.visible and not uses_ssrg_gameplay(); hud_shadow.visible=score_panel.visible; hit_label.visible=mode in ["play","record"]; pause_button.visible=mode in ["play","record","paused"]
	hit_art.visible=false
	combo_hud.visible=mode in ["play","paused"] and combo>0
	# The right side of the gameplay screen stays clear of text.
	song_hud.visible=false; song_hud.text=str(song.title)+"\n"+str(chart_bpm())+" BPM / CUSTOM" if song.id!="eclipse" else "Eclipse\nSYNK Originals / EXPERT"
	song_hud.text=str(song.title)+"\n"+album_name(song)
	difficulty_hud.visible=false; difficulty_hud.text="EXPERT   Lv. 12" if song.id=="eclipse" else str(chart_bpm())+" BPM"
	auto_play_hud.visible=auto_play and mode in ["play","paused"]
	# The rank is shown on the results screen, not during play.
	rank_hud.visible=false
	guide_button.visible=false; guide_back.visible=mode=="guide"
	pause_home.visible=mode=="paused"; pause_restart.visible=mode=="paused"
	settings_panel.visible=false; sync_helper.visible=false
	# The same size everywhere; the recorder pause card matches the gameplay one minus note speed.
	pause_button.anchor_right=.095; pause_button.anchor_bottom=.125; pause_button.caption_size=22
	if mode=="paused": modal.present()
	else: pause_editor_here.visible=false
	if mode=="menu":
		lobby.show_gateway()
		lobby.refresh()
		lobby.play_entrance()
	if mode=="library":
		# Becoming visible above already brought it up to date when it was stale: once is enough.
		if chart_library.refreshed_frame!=Engine.get_process_frames(): chart_library.refresh(false)
		UiMotion.screen(chart_library)
	if mode=="editor":
		features.recover()
		refresh_editor()
		UiMotion.screen(studio)
	if mr: mr.sync_mode()

# Settings opens from every screen and covers it; BACK returns to that screen.
func open_lobby_settings() -> void:
	if settings_panel.visible: return
	if mode in ["play","record"]: return  # running gameplay pauses first, then Settings opens from the pause card
	UiMotion.transition(self)
	menu_settings_open=true
	settings_hid_lobby=mode=="menu" and lobby.visible
	if settings_hid_lobby: lobby.visible=false
	settings_panel.refresh(); settings_panel.visible=true
	UiMotion.screen(settings_panel)

func close_lobby_settings() -> void:
	UiMotion.back(self)
	menu_settings_open=false
	settings_panel.visible=false
	if mode=="paused": pause_speed.sync_value(pause_speed_setting())
	if mode=="menu" and settings_hid_lobby and not ssrg_playables.visible and not card_shop.visible and not sync_helper.visible:
		lobby.visible=true
		UiMotion.reveal(lobby)

# SSRG Playables replaces the lobby while it is open; BACK returns to it.
func open_ssrg_playables() -> void:
	if mode!="menu": return
	UiMotion.transition(self)
	lobby.visible=false
	# Hidden lobby videos would keep decoding behind the screen; pause them while it is open.
	for video in [lobby.home_video,lobby.background_video]:
		if video: video.paused=true
	ssrg_playables.open()
	UiMotion.screen(ssrg_playables)

func close_ssrg_playables() -> void:
	UiMotion.back(self)
	ssrg_playables.visible=false
	if mode=="menu":
		lobby.visible=true
		var video=lobby.home_video if lobby.gateway and lobby.gateway.visible else lobby.background_video
		if video: video.paused=false
		UiMotion.reveal(lobby)

# The card shop replaces the lobby while it is open; BACK returns to it.
func open_card_shop() -> void:
	if mode!="menu" or card_shop.visible: return
	UiMotion.transition(self)
	lobby.visible=false
	card_shop.open()

func close_card_shop() -> void:
	UiMotion.back(self)
	card_shop.visible=false
	if mode=="menu":
		lobby.visible=true
		lobby.refresh_home()
		UiMotion.reveal(lobby)

# Coins for a song played to its end: more for more notes, better accuracy, and no misses.
func pay_for_song() -> int:
	if auto_play or practice.active or (extras and extras.replaying): return 0
	var hit=live.filter(func(e): return bool(e.get("note_hit",false))).size()
	var perfect=int(judgment_counts.get("GREAT",0))+int(judgment_counts.get("GOOD",0))==0
	return cards.earn(preload("res://scripts/card_store.gd").reward(hit,accuracy(),int(judgment_counts.get("MISS",0)),perfect))

# The audio sync helper replaces the settings page while it is open; BACK or SAVE return to it.
func open_sync_helper() -> void:
	if not menu_settings_open: return
	UiMotion.transition(self)
	settings_panel.visible=false
	sync_helper.open()
	UiMotion.reveal(sync_helper)

# Song sync: tune the headset delay while Eclipse plays on the real highway (song_sync.gd).
func open_song_sync() -> void:
	if mode!="menu": return
	if document.dirty: tell("Save or RELOAD your chart before syncing."); return
	sync_helper.player.stop(); sync_helper.visible=false
	settings_panel.visible=false; menu_settings_open=false
	ui.move_child(song_sync,ui.get_child_count()-1)
	song_sync.begin()

func end_song_sync(previous_song: Dictionary,previous_stream: AudioStream) -> void:
	audio.stop(); audio.stream_paused=false; pointers.clear(); live.clear()
	countdown=0; resume_countdown=0; song_time=0; flash=0
	field.world.clear_notes(); field.world.clear_hit_effects()
	if previous_stream: apply_song(previous_song,previous_stream)
	else: apply_song(eclipse_song(),demo_stream)
	set_mode("menu")
	open_lobby_settings()

func close_sync_helper() -> void:
	UiMotion.back(self)
	sync_helper.visible=false
	if menu_settings_open:
		settings_panel.visible=true
		UiMotion.reveal(settings_panel)

# Chart Studio slide shaping: smooth into a soft curve, snap onto lanes, or reset to a plain sweep.
func reshape_slide(action: String) -> void:
	var n: Dictionary=document.selection()
	if n.is_empty() or n.kind!="slide": return
	document.checkpoint()
	match action:
		"smooth": n.path=SynkCapture.smooth_path(n)
		"snap": n.path=SynkCapture.snap_path(SynkCapture.sample_path(n),float(n.duration))
		"reset": n.path=[]
	if not n.path.is_empty():
		n.path[0].lane=float(n.lane); n.path[-1].lane=float(roundi(float(n.path[-1].lane)))
		n.end_lane=int(n.path[-1].lane)
	refresh_editor()

func change_note_speed(value: float) -> void:
	note_speed=value
	prefs.set_value("gameplay","note_speed",value); prefs.save("user://preferences.cfg")

# The note speed in Settings: 1.0-10.0 in 0.1 steps, where 3.0 is the standard speed (note_speed
# 1x). SYNK songs only; note_speed is kept in step for the previews.
func synk_speed_setting() -> float: return clampf(float(prefs.get_value(SYNK_RULES,"speed_value",3.0)),1.0,10.0)
func change_synk_speed(value: float) -> void:
	var speed=clampf(snappedf(value,.1),1.0,10.0)
	note_speed=speed/3.0
	prefs.set_value(SYNK_RULES,"speed_value",speed); prefs.save("user://preferences.cfg")
# The speed the pause menu changes: the one of the song being played.
func pause_speed_setting() -> float: return ssrg_speed_setting() if ssrg_imported_run() else synk_speed_setting()
func change_pause_speed(value: float) -> void:
	if ssrg_imported_run(): ssrg_playables.change_speed(snappedf(value,.1)-ssrg_speed_setting())
	else: change_synk_speed(value)

func change_highway_angle(value: float) -> void:
	highway_angle=clampf(value,18.0,90.0)
	prefs.set_value("gameplay","highway_angle",highway_angle); prefs.save("user://preferences.cfg")
	if recorder_angle_slider: recorder_angle_slider.set_value_no_signal(highway_angle)
	if recorder_angle_label: recorder_angle_label.text="%d°" % roundi(highway_angle)
	if field and field.world: field.world.apply_camera()

func change_highway_look(key: String,value: Variant) -> void:
	match key:
		"style": highway_style = str(value) if str(value) in HIGHWAY_STYLES else "ssrg"; value = highway_style
		"rail_color": rail_color = str(value); value = rail_color
		"band_color": band_color = str(value); value = band_color
		"opacity": highway_opacity = clampf(float(value),.3,1.6); value = highway_opacity
		"colors": highway_colors = str(value) if str(value) in ["adaptive","theme"] else "adaptive"; value = highway_colors
		_: return
	# Choosing a rail/band swatch replaces that element's color from the Colors tab.
	if key in ["rail_color","band_color"]:
		gameplay_colors.erase("rail" if key=="rail_color" else "band")
		prefs.set_value("highway","element_colors",gameplay_colors)
	prefs.set_value("highway",key,value); prefs.save("user://preferences.cfg")
	if key in ["colors","style"]: apply_stage_cover()
	if key=="style":
		# A new style swaps the note artwork: rebuild the notes and their animation frames.
		field.world.ssrg_animation_frame=-1; field.world.look_signature_frame=-1
	field.world.refresh_highway_look()
	if settings_panel: settings_panel.refresh()

# While the colour picker is open: show a colour without saving it.
func preview_gameplay_color(key: String,code: String) -> void:
	if not SynkGameplayColors.valid_key(key) or (code!="" and not Color.html_is_valid(code)): return
	if code=="": gameplay_colors.erase(key)
	else: gameplay_colors[key]=code
	apply_stage_cover()
	if field and field.world: field.world.refresh_highway_look()
func change_gameplay_color(key: String,code: String) -> void:
	if not SynkGameplayColors.valid_key(key) or (code!="" and not Color.html_is_valid(code)): return
	if code=="": gameplay_colors.erase(key)
	else: gameplay_colors[key]=code
	prefs.set_value("highway","element_colors",gameplay_colors); prefs.save("user://preferences.cfg")
	apply_stage_cover()
	if settings_panel: settings_panel.refresh()

func change_rail_glow_opacity(value: float) -> void:
	rail_glow_opacity=clampf(value,0,.3)
	prefs.set_value("highway","rail_glow_opacity",rail_glow_opacity); prefs.save("user://preferences.cfg")
	field.world.refresh_highway_look()

func reset_gameplay_colors() -> void:
	gameplay_colors.clear(); rail_glow_opacity=.12
	prefs.set_value("highway","element_colors",{}); prefs.set_value("highway","rail_glow_opacity",.12); prefs.save("user://preferences.cfg")
	apply_stage_cover()
	if settings_panel: settings_panel.refresh()

func reset_highway_look() -> void:
	for key in ["style","rail_color","band_color","opacity","colors"]: prefs.set_value("highway",key,null)
	highway_style = "ssrg"; rail_color = ""; band_color = ""; highway_opacity = 1.0; highway_colors = "adaptive"
	prefs.save("user://preferences.cfg")
	apply_stage_cover()
	field.world.refresh_highway_look()
	if settings_panel: settings_panel.refresh()

# Circle and puck are both round artwork notes; they share sizes and placement.
func round_notes() -> bool: return note_shape in ["circle","puck"]
func change_note_brightness(value: float) -> void:
	note_brightness=clampf(value,.4,1.2)
	RenderingServer.global_shader_parameter_set("synk_note_brightness",note_brightness)
	prefs.set_value("gameplay","note_brightness",note_brightness)
	prefs.save("user://preferences.cfg")

func change_lane_rings(on: bool) -> void:
	lane_rings=on; prefs.set_value("gameplay","lane_rings",on); prefs.save("user://preferences.cfg")

func change_note_thickness(level: int) -> void:
	note_thickness=clampi(level,0,3); prefs.set_value("gameplay","note_thickness",note_thickness); prefs.save("user://preferences.cfg")

func change_synk_note_shape(kind: String) -> void:
	synk_note_shape=kind if kind in SYNK_NOTE_SHAPES else "round"
	prefs.set_value("gameplay","synk_note_shape",synk_note_shape); prefs.save("user://preferences.cfg")
	field.world.clear_notes(); field.world.refresh_highway_look()
	if settings_panel: settings_panel.refresh()

func change_synk_highway_design(kind: String) -> void:
	synk_highway_design=kind if SYNK_HIGHWAY_DESIGNS.has(kind) else "classic"
	prefs.set_value("gameplay","synk_highway_design",synk_highway_design); prefs.save("user://preferences.cfg")
	if field and field.world: field.world.refresh_highway_look()
	if settings_panel: settings_panel.refresh()

func change_synk_note_design(kind: String) -> void:
	synk_note_design=kind if kind in synk_note_design_choices() else SYNK_DEFAULT_NOTE_DESIGN
	prefs.set_value("gameplay","synk_note_design",synk_note_design); prefs.save("user://preferences.cfg")
	field.world.clear_notes(); field.world.refresh_highway_look()
	if settings_panel: settings_panel.refresh()

func change_synk_backdrop(kind: String) -> void:
	synk_backdrop_style=kind if SYNK_BACKDROPS.has(kind) else "dust_only"
	prefs.set_value("gameplay","synk_backdrop_style",synk_backdrop_style); prefs.save("user://preferences.cfg")
	if settings_panel: settings_panel.refresh()

func change_synk_rail_design(kind: String) -> void:
	synk_rail_design=kind if SYNK_RAIL_DESIGNS.has(kind) else "kerb"
	prefs.set_value("gameplay","synk_rail_design",synk_rail_design); prefs.save("user://preferences.cfg")
	if field and field.world: field.world.refresh_highway_look()
	if settings_panel: settings_panel.refresh()

func change_note_shape(kind: String) -> void:
	note_shape=kind
	prefs.set_value("gameplay","note_shape",kind); prefs.save("user://preferences.cfg")
	field.world.clear_notes()
	settings_panel.refresh()

func change_trail_style(style: String) -> void:
	if style not in ["neon","solid"]: return
	trail_style=style; prefs.set_value("gameplay","trail_style",style); prefs.save("user://preferences.cfg")
	if field and field.world: field.world.clear_notes()
	if settings_panel: settings_panel.refresh()

func change_note_sizing(key: String,value: float) -> void:
	if not is_finite(value): return
	if key=="note_size": note_size=clampf(value,.6,1.25); value=note_size
	elif key=="trail_width": trail_width=clampf(value,.4,2.0); value=trail_width
	else: return
	prefs.set_value("gameplay",key,value); prefs.save("user://preferences.cfg")
	if field and field.world: field.world.clear_notes()

# to_lobby: the game-over screen's LOBBY (SKD OnClickLobby, DoEvent(2) = Lobby scene) goes to the lobby; without it
# an imported song returns to its game's song list (game-over MUSIC SELECT, OnClickSelectMusic DoEvent(3)).
# Test from here's EDITOR AT THIS POINT: back to the editor with its playhead where the test was
# paused, so the note just played is right there to fix (BACK TO EDITOR keeps the point the test
# began). A pause before that point, in the lead-in, keeps it too.
func editor_at_pause_point() -> void:
	if mode!="paused" or not editor_test: return
	if recorder_test.active: recorder_test.leave(song_time); return
	var paused_at=song_time
	var from=cursor
	return_home()
	if mode=="editor" and paused_at>from: seek_to(paused_at)

func return_home(to_lobby: bool = false) -> void:
	if mode!="paused": return
	if paused_mode=="record":
		stop_take(); return
	if recorder_test.active: recorder_test.leave(); return
	var return_to_editor=practice.active or editor_test
	# SSRG Playables go back to their own song list.
	var imported_ssrg=ssrg_playable_run and not ssrg_forced_run
	if pause_tween and pause_tween.is_running(): pause_tween.kill()
	if paused_mode=="record" and not capture.notes.is_empty():
		document.checkpoint(); document.notes.append_array(capture.notes.duplicate(true))
		document.dirty=true
	audio.stop(); audio.stream_paused=false; audio.pitch_scale=1
	arranging=false; arrange_touches.clear(); arrange_selection.clear(); arrange_button.text="CORRECT"
	pointers.clear(); capture.gestures.clear(); live.clear()
	countdown=0; resume_countdown=0; song_time=0; flash=0
	set_mode("editor" if return_to_editor else "menu")
	modal.scale=Vector2.ONE; modal.modulate.a=1
	if imported_ssrg and not return_to_editor:
		if to_lobby:
			# Same as the result screen's LOBBY: un-pause the lobby video that open_ssrg_playables paused.
			ssrg_playables.return_game=""; close_ssrg_playables()
		else:
			# Back to the song list of the game this song is from, never the list of games.
			if ssrg_playables.return_game=="": ssrg_playables.return_game=preload("res://scripts/ssrg_game_catalog.gd").category(song)
			open_ssrg_playables()

# Thin song progress bar with elapsed and total time.
func restart_from_pause() -> void:
	if mode!="paused": return
	if pause_tween and pause_tween.is_running(): pause_tween.kill()
	modal.scale=Vector2.ONE; modal.modulate.a=1
	resume_countdown=0
	ssrg_resume_position=-1.0
	if practice.active: practice.restart()
	elif paused_mode=="record":
		cursor=start_position
		record_here()
	# Test from here restarts from the same point in the editor, not from the top of the song.
	elif recorder_test.active: recorder_test.restart()
	elif editor_test: ssrg_failed=false; test_editor_here()
	else:
		ssrg_failed=false
		start_game(last_play_notes,auto_play,last_section)

func primary_action() -> void:
	if menu_settings_open and settings_panel.visible: close_lobby_settings()
	elif mode=="paused":
		if ssrg_failed:restart_from_pause()
		else:toggle_pause()
	elif mode=="results":
		if practice.active: practice.restart()
		else: start_game(last_play_notes,auto_play,last_section)
	else: start_game(saved_notes)

func start_autoplay() -> void:
	var notes=baseline_notes()
	if notes.is_empty():
		modal_body.text="This song has no chart yet. Record or add notes in Chart Studio, then save it to preview with Auto Play."
		return
	start_game(notes,true)

func baseline_notes() -> Array:
	return saved_notes if features.chart_exists() else []

# Phone review fixture: a dense Lv 30 chart that makes the flick silhouette easy
# to inspect at real approach speed. It is installed once on Android and then
# behaves like an ordinary editable chart without being overwritten.
func flick_test_chart() -> Array:
	var notes:Array=[]
	var beat=60.0/128.0
	for i in 180:
		var at=3.0+float(i)*beat*.5
		var lane=posmod(i*5+floori(float(i)/8.0)*2,SynkChart.LANES)
		var kind="flick" if i%5!=4 else "tap"
		if i%20==15:kind="slide"
		elif i%20==19:kind="hold"
		var note=SynkChart.note(at,lane,kind)
		if kind=="flick":note.direction=0
		elif kind in ["hold","slide"]:
			note.duration=beat*1.5
			note.end_lane=clampi(lane+(3 if (i/20)%2==0 else -3),0,SynkChart.MAX_LANE)
			if kind=="slide":note.path=[{"offset":0.0,"lane":float(lane)},{"offset":note.duration,"lane":float(note.end_lane)}]
		notes.append(note)
	return notes

func ensure_android_debug_flick_chart() -> void:
	if OS.get_name()!="Android":return
	var path="user://charts/eclipse_lv30.json"
	if not FileAccess.file_exists(path):
		var settings={"bpm":128.0,"beat_offset":0.0,"verse2":-1.0,"bridge":-1.0,"bookmarks":[]}
		var payload={"version":SynkChart.FORMAT_VERSION,"song_id":"eclipse","chart_name":"lv30","title":"Eclipse · Flick Test","bpm":128.0,"beat_offset":0.0,"chart_settings":settings,"notes":flick_test_chart()}
		SynkLibrary.atomic_write(path,payload)
	if not bool(prefs.get_value("debug","flick_lv30_selected",false)):
		prefs.set_value("charts","eclipse","lv30")
		prefs.set_value("debug","flick_lv30_selected",true)
		prefs.save("user://preferences.cfg")

# A playable chart with every new note type (note_variants.gd), seeded once as an Eclipse
# chart: Lv 29, or the highest free level when the player already has a Lv 29. A later
# version of the demo replaces only its own file, never a chart the player made.
const NEW_NOTES_DEMO_TITLE = "Eclipse · New Notes Demo"
const NEW_NOTES_DEMO_VERSION = 2   # 2: tilt notes
# A second seeded Eclipse chart, all about tilt notes (SynkVariantSamples.tilt_chart): Lv 28, or
# the highest free level under it. Seeded after the demo, so Eclipse opens on it.
const TILT_CHART_TITLE = "Eclipse · Tilt Notes"
const TILT_CHART_VERSION = 1
func ensure_new_notes_demo_chart(any_platform: bool = false) -> void:
	if not any_platform and OS.get_name() not in ["Android","iOS"]: return
	seed_eclipse_chart(NEW_NOTES_DEMO_TITLE,"new_notes_demo",NEW_NOTES_DEMO_VERSION,29,func(): return SynkVariantSamples.all_in_one().notes)
	seed_eclipse_chart(TILT_CHART_TITLE,"tilt_chart",TILT_CHART_VERSION,28,func(): return SynkVariantSamples.tilt_chart().notes)

# Writes a built-in Eclipse chart once per version: into the highest level from top down that is
# free or already holds this chart (by title), never over a chart the player made.
func seed_eclipse_chart(title: String, key: String, version: int, top: int, notes: Callable) -> void:
	if int(prefs.get_value("debug",key+"_version",0))>=version: return
	var Levels=preload("res://scripts/chart_levels.gd")
	var slot=""
	for level in range(top,0,-1):
		var path=Levels.chart_path("eclipse",Levels.key(level))
		if not FileAccess.file_exists(path): slot=Levels.key(level); break
		var raw=JSON.parse_string(FileAccess.get_file_as_string(path))
		if raw is Dictionary and str(raw.get("title",""))==title: slot=Levels.key(level); break
	if slot.is_empty(): return
	var settings={"bpm":128.0,"beat_offset":0.0,"verse2":-1.0,"bridge":-1.0,"bookmarks":[]}
	var payload={"version":SynkChart.FORMAT_VERSION,"song_id":"eclipse","chart_name":slot,"title":title,"bpm":128.0,"beat_offset":0.0,"chart_settings":settings,"notes":notes.call()}
	if SynkLibrary.atomic_write(Levels.chart_path("eclipse",slot),payload)!=OK: return
	prefs.set_value("charts","eclipse",slot)
	prefs.set_value("debug",key+"_version",version)
	prefs.set_value("debug",key+"_slot",slot)
	prefs.save("user://preferences.cfg")

func audio_time() -> float:
	if audio.stream_paused:return maxf(0,audio.get_playback_position())
	return AudioClock.heard_position(audio.get_playback_position(),AudioServer.get_time_since_last_mix(),output_latency(),audio.pitch_scale)
func refresh_output_latency() -> void:
	cached_output_latency=maxf(0,AudioServer.get_output_latency())
func output_latency() -> float:
	if cached_output_latency<0:refresh_output_latency()
	return cached_output_latency
func effective_timing_ms() -> float: return timing_ms-(bluetooth_latency_ms if bluetooth_mode else 0.0)
func chart_time() -> float: return maxf(0,audio_time()+effective_timing_ms()/1000.0)
func ssrg_touch_time(sampled_clock:float) -> float:
	# SKD keeps device/user touch calibration separate from chart/audio sync.
	# Positive values compensate late touch delivery by moving its judgment
	# timestamp earlier; judgment windows themselves never change.
	return sampled_clock-run_touch_sync_ms()/1000.0
func apply_timing_change(previous_ms: float) -> void:
	if mode in ["play","paused","record"] and countdown==0 and (audio.playing or (mode=="paused" and pause_had_audio)):
		song_time=maxf(0,song_time+(effective_timing_ms()-previous_ms)/1000.0)
		visual_song_time=song_time
		visual_clock_ready=false

func change_audio_offset(value: float) -> void:
	var previous=effective_timing_ms()
	timing_ms=value
	apply_timing_change(previous)
	prefs.set_value("audio","offset_ms",value); prefs.save("user://preferences.cfg")

func change_ssrg_touch_sync(value:float) -> void:
	ssrg_touch_sync_ms=clampf(snappedf(value,5.0),-200,200)
	prefs.set_value("ssrg","touch_sync_ms",ssrg_touch_sync_ms);prefs.save("user://preferences.cfg")

func change_ssrg_health_disabled(value:bool) -> void:
	ssrg_health_disabled=value
	prefs.set_value("ssrg","disable_health",value);prefs.save("user://preferences.cfg")
	if value:refill_life()
func refill_life() -> void:
	if not ssrg_presentation:return
	ssrg_presentation.life=100.0
	if ssrg_presentation.state==0:ssrg_presentation.select_state(1)

# The same settings for SYNK's own songs (Settings > Gameplay).
func change_synk_touch_sync(value: float) -> void:
	synk_touch_sync_ms=clampf(snappedf(value,5.0),-200,200)
	prefs.set_value(SYNK_RULES,"touch_sync_ms",synk_touch_sync_ms);prefs.save("user://preferences.cfg")
func change_synk_health_disabled(value: bool) -> void:
	synk_health_disabled=value
	prefs.set_value(SYNK_RULES,"disable_health",value);prefs.save("user://preferences.cfg")
	if value:refill_life()
func change_synk_x_judgement(value: bool) -> void:
	prefs.set_value(SYNK_RULES,"x_judgement",value);prefs.save("user://preferences.cfg")

func toggle_note_lines() -> void:
	note_lines=not note_lines; update_note_lines_button()
	prefs.set_value("editor","note_lines",note_lines); prefs.save("user://preferences.cfg")

func update_note_lines_button() -> void:
	note_lines_button.text="LINES: ON" if note_lines else "LINES: OFF"
	note_lines_button.set_selected(note_lines)

func change_bluetooth_mode(value: bool) -> void:
	var previous=effective_timing_ms()
	bluetooth_mode=value
	bluetooth_latency_input.editable=value
	apply_timing_change(previous)
	prefs.set_value("audio","bluetooth_mode",value); prefs.save("user://preferences.cfg")

func change_bluetooth_latency(value: float) -> void:
	var previous=effective_timing_ms()
	bluetooth_latency_ms=value
	apply_timing_change(previous)
	prefs.set_value("audio","bluetooth_latency_ms",value); prefs.save("user://preferences.cfg")
# SKD (IngameView.UpdateGame / UpdateAudioSync 0x1445190): the sequencer, advanced by frame time, is
# the one clock that moves the notes and judges the touches, so a note moves at a constant speed and
# a touch that looks on time is on time. The music follows it: only when it has been 0.05 s or more
# off for 0.35 s in a row (21 frames at SKD's 60 fps; SYNK runs at the screen's rate) is the music
# moved onto the clock. Imported SSRG songs play this way.
func step_skd_clock(heard: float, delta: float) -> void:
	skd_clock_usec=Time.get_ticks_usec()
	if not visual_clock_ready:
		# Music just started or resumed: hold the notes until it is heard, then run from there.
		if heard<song_time-.001:visual_song_time=song_time;return
		song_time=heard;visual_clock_ready=true;skd_drift_time=0.0
		return
	song_time+=maxf(0,delta)*maxf(0,audio.pitch_scale)
	if not audio.playing or audio.stream_paused:skd_drift_time=0.0;return
	var error=heard-song_time
	skd_drift_time=skd_drift_time+maxf(0,delta) if absf(error)>=SKD_DRIFT_LIMIT else 0.0
	if skd_drift_time>=SKD_DRIFT_SECONDS-.001:
		skd_drift_time=0.0
		audio.seek(maxf(0,audio.get_playback_position()-error))

# The game clock at this moment: a touch that arrives between frames is timed past the last step.
func skd_clock_now() -> float:
	var since=float(Time.get_ticks_usec()-skd_clock_usec)/1000000.0
	return song_time+clampf(since,0.0,.05)*maxf(0,audio.pitch_scale)

func smooth_visual_time(target: float,delta: float) -> void:
	var step=maxf(0,delta)*maxf(0,audio.pitch_scale)
	# Detect discontinuities in the audio sample itself, not accumulated phase error.
	# A temporarily stale mixer sample must never pull an approaching note backward.
	var seek_limit=maxf(.25,step*4+.1)
	if not visual_clock_ready or absf(target-visual_clock_target)>seek_limit:
		visual_song_time=target; visual_clock_target=target; visual_clock_ready=true; return
	visual_clock_target=target
	visual_song_time=AudioClock.visual_step(visual_song_time,target,delta,audio.pitch_scale)
func uses_recorder_colors() -> bool:
	return mode=="record" or (mode=="paused" and paused_mode=="record") or (recorder!=null and recorder.reviewing_audio)

func authoring_lane_gap() -> float:
	# The outer part of the sprite is a soft glow. Separate the visible bodies,
	# keeping near-simultaneous notes close without forcing their centers together.
	# Measured on the surface the notes are drawn on (SKD sprites and spacing in the recorder).
	var world=field.world
	var width=world.SSRG_NOTE_SIZE.x if uses_skd_stage() else world.NOTE_WIDTH
	var step=absf(world.lane_world_x(1.0)-world.lane_world_x(0.0)) if uses_skd_stage() else world.lane_step()
	return (width*note_size*.55+.08)/step

# Space close chords (recording aids): notes played together keep at least one empty
# lane between them, so a chord in lanes 2 and 3 records as 2 and 4 (2, 3, 4 as 2, 4, 6).
# The note that just landed is the one that moves, unless an edge forces the other.
const CLOSE_CHORD_GAP = 2.0
var space_close_chords = true
var space_chords_button: Button
func chord_lane_gap() -> float:
	return maxf(authoring_lane_gap(), CLOSE_CHORD_GAP) if space_close_chords else authoring_lane_gap()
func toggle_space_close_chords() -> void:
	space_close_chords = not space_close_chords
	prefs.set_value("editor", "space_close_chords", space_close_chords); prefs.save("user://preferences.cfg")
	update_space_chords_button()
# Correct mode: a moved note near another note's row (within 0.1 s) lands on that row.
var snap_to_notes = true
var snap_to_notes_button: Button
func toggle_snap_to_notes() -> void:
	snap_to_notes = not snap_to_notes
	prefs.set_value("editor", "snap_to_notes", snap_to_notes); prefs.save("user://preferences.cfg")
	update_snap_to_notes_button()
func update_snap_to_notes_button() -> void:
	if snap_to_notes_button: snap_to_notes_button.text = "Snap to notes: " + ("on" if snap_to_notes else "off"); snap_to_notes_button.set_selected(snap_to_notes)
func update_space_chords_button() -> void:
	if space_chords_button: space_chords_button.text = "Space close chords: " + ("on" if space_close_chords else "off"); space_chords_button.set_selected(space_close_chords)

func space_authored_notes(incoming: Array,fixed: Array) -> bool:
	var resolved=true
	for note in incoming:
		if not SynkNoteSpacing.place(note,incoming,fixed,authoring_lane_gap()).resolved: resolved=false
	if not resolved: tell("This chord is too crowded to separate. Move a note or reduce its size.")
	return resolved

# The chart's music-start event time (SEQ seconds) from the importer's raw ticks: notes keep ssrg_tick and
# ssrg_raw_time=(tick-start_tick)*seconds_per_tick, so two notes give seconds_per_tick and start_tick. -1 when a chart
# lacks them, or when a note lies before the music start (such a chart keeps SYNK's own approach).
# Tempo-change charts imported since extra-4 carry the start time itself (ssrg_audio_start); every older import
# converted ticks with one tempo, so its raw times stay linear in ticks.
static func ssrg_audio_start_seconds(notes:Array) -> float:
	var first={};var last={}
	for n in notes:
		if not (n is Dictionary and n.has("ssrg_tick") and n.has("ssrg_raw_time")):continue
		if float(n.ssrg_raw_time)<0.0:return -1.0
		if n.has("ssrg_audio_start"):return maxf(0.0,snappedf(float(n.ssrg_audio_start),.001))
		if first.is_empty() or int(n.ssrg_tick)<int(first.ssrg_tick):first=n
		if last.is_empty() or int(n.ssrg_tick)>int(last.ssrg_tick):last=n
	if first.is_empty() or int(last.ssrg_tick)==int(first.ssrg_tick):return -1.0
	var per_tick=(float(last.ssrg_raw_time)-float(first.ssrg_raw_time))/float(int(last.ssrg_tick)-int(first.ssrg_tick))
	if per_tick<=0.0:return -1.0
	return maxf(0.0,snappedf(float(first.ssrg_tick)*per_tick-float(first.ssrg_raw_time),.001))

func note_travel_seconds() -> float:
	# SKD IngameView.SetNoteSpeed: the lead time depends on difficulty (Easy 5.0 s, Normal 4.25 s,
	# Hard 3.5 s; SKD's difficulty is the key count). SKD has no speed option; SYNK's SPEED scales it,
	# and its default 3.0 gives SKD's own times.
	if ssrg_playable_run: return (float(SSRG_LEAD_SECONDS.get(ssrg_lane_count,3.5)) if not ssrg_forced_run else 3.5)/ssrg_note_speed()
	# Correct mode's zoom spreads the notes further apart along the track.
	if uses_recorder_colors(): return (3.5 if recorder_skd_view else 2.6)/recorder_note_speed/(correct_zoom if arranging else 1.0)
	return 3.5/note_speed

# Correct mode zoom: how far apart notes sit along the track, for finer moves.
const CORRECT_ZOOMS = [1.0, 1.5, 2.0, 3.0, 4.0]
var correct_zoom = 1.0
var correct_zoom_label: Label
var correct_zoom_controls: Array = []
func change_correct_zoom(step: int) -> void:
	var index = clampi(CORRECT_ZOOMS.find(correct_zoom) + step, 0, CORRECT_ZOOMS.size() - 1)
	correct_zoom = CORRECT_ZOOMS[index]
	refresh_correct_zoom()
	if field and field.world: field.world.clear_notes()
# Correct mode: moved notes land on the recorder's grid (its subdivision of the beat).
var correct_snap = false
# Recording aid: a touch that lands between two lanes continues the staircase being played.
var record_lane_assist = false
func change_record_lane_assist(on: bool) -> void:
	record_lane_assist = on
	prefs.set_value("editor", "lane_assist", on);prefs.save("user://preferences.cfg")
# Grid off: nothing in correct mode snaps. Moved notes go exactly where they are dropped
# (no pull to the grid or to other notes) and slide points take any time and any spot
# between lanes, also on the SKD surface.
var grid_free = false
var correct_snap_button: Button
# The snap button cycles Snap on -> Snap off -> Grid off.
func toggle_correct_snap() -> void:
	if correct_snap: correct_snap = false; grid_free = false
	elif not grid_free: grid_free = true
	else: grid_free = false; correct_snap = true
	save_grid_choice()
func save_grid_choice() -> void:
	prefs.set_value("editor", "correct_snap", correct_snap);prefs.set_value("editor", "grid_free", grid_free);prefs.save("user://preferences.cfg")
	refresh_correct_zoom();refresh_arrange_controls()
func recorder_grid_step() -> float:
	return 60.0 / maxf(1.0, float(chart_bpm())) / maxf(1.0, float(recorder.division))
func snap_to_recorder_grid(at: float) -> float:
	return chart_offset() + snappedf(at - chart_offset(), recorder_grid_step())
# Step entry (correct mode): a tap on an empty lane places a tap note at the line, on the
# recorder's grid, and the take moves one grid step on. Patterns such as stairs are tapped in
# without having to play them in time.
var step_entry = false
func toggle_step_entry() -> void:
	step_entry = not step_entry
	if step_entry: arrange_selection.clear()
	refresh_arrange_controls()
func step_entry_advance(steps: int) -> void:
	if not arranging: return
	song_time = clampf(snap_to_recorder_grid(song_time) + steps * recorder_grid_step(), 0, length())
	visual_song_time = song_time;visual_clock_ready = false
	refresh_arrange_controls()
func step_entry_place(lane_value: float) -> void:
	if not arranging or not step_entry: return
	if "tap" in recorder.locks() or recorder.current_pass() not in ["all", "tap"]: tell("Taps can't be added in this pass.");return
	var at = snap_to_recorder_grid(song_time)
	if recorder.active and (at < recorder.region.x - 0.001 or at > recorder.region.y + 0.001): tell("That is outside the part you are recording.");return
	var lane = clampi(roundi(lane_value), 0, SynkChart.MAX_LANE)
	for other in capture.notes:
		if absf(float(other.time) - at) < 0.002 and int(other.lane) == lane: step_entry_advance(1);return
	capture.notes.append(SynkChart.note(at, lane))
	capture.notes.sort_custom(func(a, b): return float(a.time) < float(b.time))
	commit_take_history()
	if overlap_tools: overlap_tools.refresh()
	step_entry_advance(1)

# Correct mode's nudge buttons: the selected note one grid step earlier or later (landing on
# the grid on the first press), or one lane left or right.
# The Stage FX picker (stage_fx_picker.gd) over everything: on_pick gets the chosen scene ("" for Off).
var stage_fx_picker: Control
func open_stage_fx_picker(current: String, on_pick: Callable) -> void:
	if stage_fx_picker and is_instance_valid(stage_fx_picker): return
	var layer = CanvasLayer.new(); layer.layer = 90; add_child(layer)
	stage_fx_picker = preload("res://scripts/stage_fx_picker.gd").new(); layer.add_child(stage_fx_picker)
	stage_fx_picker.setup(current)
	stage_fx_picker.picked.connect(on_pick)

# Timed Stage FX (wild_scenes.gd timed, the chart's stage_fx): while a song plays, the one whose
# stretch the song is in runs as a held scene (highway_3d.gd go_wild), easing out at its end. A
# note's own Stage FX takes over for its moment; the timed one starts again once that has ended.
var timed_fx_entry: Dictionary = {}
func update_timed_fx() -> void:
	if not field or not field.world: return
	var world = field.world
	var list: Array = SynkWildScenes.timed(chart_config())
	var now: int = SynkWildScenes.timed_at(list, song_time) if countdown <= 0 else -1
	# The running one has reached its end (or another has begun): let it ease out.
	if not timed_fx_entry.is_empty() and (now < 0 or str(timed_fx_entry.period) != str(list[now])):
		timed_fx_entry.done = true; timed_fx_entry = {}
	if now < 0: return
	var period: Dictionary = list[now]
	if timed_fx_entry.is_empty(): timed_fx_entry = {"period": period, "done": false, "started": true}
	if world.wild_age < 0.0:
		timed_fx_entry.note = {"kind": "hold", "time": song_time, "duration": maxf(.05, float(period.end) - song_time), "lane": -1}
		world.go_wild(str(period.scene), -1.0, timed_fx_entry)

# Correct mode: gives the selected note (take or chart) a Stage FX scene, or "" to clear it.
func set_arrange_wild(scene: String) -> void:
	if not arranging or arrange_selection.is_empty(): return
	var n: Dictionary = arrange_selection.note
	if n.kind in recorder.locks() or SynkWildScenes.of(n) == scene: return
	var in_document = bool(arrange_selection.get("document", false))
	if in_document: document.checkpoint()
	SynkWildScenes.apply(n, scene)
	if in_document: document.dirty = true
	refresh_arrange_controls();commit_take_history()

# Correct mode: steps the selected note (take or chart) through the "go wild" scenes: none, Glow,
# Pulse, Prism, Supernova, Storm, then none again (wild_scenes.gd).
func toggle_arrange_wild() -> void:
	if not arranging or arrange_selection.is_empty(): return
	var n: Dictionary = arrange_selection.note
	if n.kind in recorder.locks(): return
	var in_document = bool(arrange_selection.get("document", false))
	if in_document: document.checkpoint()
	SynkWildScenes.apply(n, SynkWildScenes.next(SynkWildScenes.of(n)))
	if in_document: document.dirty = true
	refresh_arrange_controls();commit_take_history()

func nudge_arrange_note(steps: int, lanes: int) -> void:
	if not arranging or arrange_selection.is_empty(): return
	var n: Dictionary = arrange_selection.note
	if n.kind in recorder.locks(): return
	# With one point of a slide picked, the buttons move that point.
	if note_arranger and note_arranger.nudge_picked(steps, lanes): return
	var in_document = bool(arrange_selection.get("document", false))
	if in_document: document.checkpoint()
	if steps != 0:
		var step = recorder_grid_step()
		var along = (float(n.time) - chart_offset()) / step
		var row = floorf(along + 0.02) + 1.0 if steps > 0 else ceilf(along - 0.02) - 1.0
		var earliest = recorder.region.x if recorder.active and not in_document else 0.0
		n.time = clampf(chart_offset() + row * step, earliest, maxf(earliest, maxf(0, length() - float(n.duration))))
	if lanes != 0:
		var new_lane = clampi(int(n.lane) + lanes, 0, SynkChart.MAX_LANE)
		var change = new_lane - int(n.lane)
		n.lane = new_lane;n.end_lane = clampi(int(n.end_lane) + change, 0, SynkChart.MAX_LANE)
		for point in n.get("path", []): point.lane = clampf(float(point.lane) + change, 0, SynkChart.MAX_LANE)
	if in_document: document.dirty = true
	refresh_arrange_controls();commit_take_history()

func refresh_correct_zoom() -> void:
	if correct_zoom_label == null: return
	if correct_snap_button: correct_snap_button.text = "GRID: OFF" if grid_free else ("SNAP: ON" if correct_snap else "SNAP: OFF");correct_snap_button.set_selected(correct_snap)
	correct_zoom_label.text = ("%d×" if is_equal_approx(correct_zoom, roundf(correct_zoom)) else "%.1f×") % correct_zoom
	correct_zoom_controls[1].disabled = correct_zoom <= CORRECT_ZOOMS[0]
	correct_zoom_controls[3].disabled = correct_zoom >= CORRECT_ZOOMS[-1]

func cycle_recorder_note_speed() -> void:
	recorder_note_speed=snappedf(recorder_note_speed+.1,.1)
	if recorder_note_speed>5.0: recorder_note_speed=.1
	apply_recorder_note_speed()
# The minus and plus buttons beside each speed: one step at a time, stopping at the ends.
var note_speed_steps: Array = []
var record_speed_steps: Array = []
func step_recorder_note_speed(direction: int) -> void:
	recorder_note_speed=clampf(snappedf(recorder_note_speed+.1*direction,.1),.1,5.0)
	apply_recorder_note_speed()
func apply_recorder_note_speed() -> void:
	recorder_note_speed_button.text="NOTES  %.1f×" % recorder_note_speed
	prefs.set_value("editor","note_speed",recorder_note_speed); prefs.save("user://preferences.cfg")
	field.world.clear_notes()
	refresh_speed_steppers()
func step_record_speed(direction: int) -> void:
	var ordered=RECORD_SPEEDS.duplicate(); ordered.sort()
	record_speed=float(ordered[clampi(ordered.find(record_speed)+direction,0,ordered.size()-1)])
	apply_record_speed()
func refresh_speed_steppers() -> void:
	if note_speed_steps.size()==2:
		note_speed_steps[0].disabled=recorder_note_speed<=.1+.001; note_speed_steps[1].disabled=recorder_note_speed>=5.0-.001
	if record_speed_steps.size()==2:
		record_speed_steps[0].disabled=record_speed<=RECORD_SPEEDS.min()+.001; record_speed_steps[1].disabled=record_speed>=RECORD_SPEEDS.max()-.001
func length() -> float: return audio.stream.get_length()
# Score: fixed points per judgement, not divided by the chart's note count, times a combo
# multiplier that rises 0.1x for every full 100 combo (x1.1 at 100, x1.2 at 200, ...),
# capped at x2.0. A miss resets the combo and so the multiplier. SSRG runs have no combo
# multiplier: every 100 combo earns nothing extra there.
const NOTE_POINTS = {"PERFECT": 1000, "GREAT": 800, "GOOD": 500}
func combo_multiplier() -> float:
	if ssrg_playable_run: return 1.0
	return minf(2.0, 1.0 + .1 * floori(combo / 100.0))
func add_points(grade: String) -> void:
	if ssrg_playable_run and ssrg_presentation and ssrg_presentation.active:
		score=ssrg_presentation.score_rules.add(grade,ssrg_presentation.state)
		return
	score += roundi(NOTE_POINTS.get(grade, 0) * combo_multiplier())
func accuracy() -> float: return 100.0 if judged==0 else float(earned)/judged*100
# Retire completed notes once; keep long sustains active until their tails finish.
func first_live_index() -> int:
	while live_cursor<live.size() and live[live_cursor].done: live_cursor+=1
	return live_cursor

func total_judgements() -> int:
	if judgement_total_size!=live.size():
		judgement_total_cache=0
		for entry in live:
			if SynkVariants.counted(entry.note): judgement_total_cache+=1
			else: continue
			if entry.note.kind=="hold" or (ssrg_playable_run and entry.note.kind=="slide"): judgement_total_cache+=1
			judgement_total_cache+=entry.note.get("checkpoints",[]).size()
		judgement_total_size=live.size()
	return judgement_total_cache

# Checkpoint dots: when one reaches the bar, the finger must be over the trail's lane.
# Returns false if the hold or slide broke on a missed dot.
func process_checkpoints(entry: Dictionary, finger_lane: float, automated: bool) -> bool:
	if ssrg_playable_run and not automated:
		update_ssrg_sustain(entry)
		return not entry.done or not entry.has("missed_at")
	var checks: Array=entry.note.get("checkpoints",[])
	while int(entry.get("checks_done",0))<checks.size():
		var index=int(entry.get("checks_done",0))
		var at=float(entry.note.time)+float(checks[index])
		if song_time<at: break
		var lane=SynkChart.lane_at(entry.note,at)
		if ssrg_playable_run and not automated:
			if song_time>=at+SsrgRules.good_window(true):
				judge(entry,-1);return false
			if pointers.has(entry.pointer) and ssrg_touch_lane(pointers[entry.pointer].world,lane):
				entry.checks_done=index+1;pass_checkpoint(entry,lane,absf(song_time-at));continue
			if song_time<at+SsrgRules.good_window(true): break
			judge(entry,-1);return false
		var tolerance=SSRG_CHECKPOINT_LANES if ssrg_playable_run else CHECKPOINT_LANE_TOLERANCE
		if automated or absf(finger_lane-lane)<=tolerance:
			entry.checks_done=index+1; pass_checkpoint(entry,lane)
		# SSRG Playables: a finger still on its way gets a moment to reach the connector.
		elif ssrg_playable_run and song_time<at+SSRG_CHECKPOINT_GRACE: break
		else: entry.checks_done=index+1; judge(entry,-1); return false
	return true

func pass_checkpoint(entry: Dictionary, lane: float, error: float = 0.0, source_grade: String = "") -> void:
	var grade=source_grade if not source_grade.is_empty() else (SsrgSustain.node_grade(error,false,str(entry.get("sustain_grade","GOOD"))) if ssrg_playable_run else "PERFECT")
	if ssrg_playable_run:entry.sustain_grade=grade
	var weight=1.0 if grade=="PERFECT" else (.8 if grade=="GREAT" else .5)
	performance_samples.append({"time":song_time,"weight":weight,"amount":1})
	if ssrg_playable_run:field.world.ssrg_theme.node_hit(entry,lane)
	else:field.world.spawn_hit(lane,str(entry.note.kind))
	judged+=1; earned+=weight; judgment_counts[grade]+=1
	combo+=1; combo_pulse=1.0; max_combo=maxi(combo,max_combo)
	judgement=grade; flash=1; flash_lane=roundi(lane)
	add_points(grade)
	if ssrg_playable_run and ssrg_presentation:ssrg_presentation.judged(grade,entry.note)

func forfeit_checkpoints(entry: Dictionary) -> void:
	# A missed or broken note also misses any dots it had not reached.
	var remaining=entry.note.get("checkpoints",[]).size()-int(entry.get("checks_done",0))
	if remaining<=0: return
	entry.checks_done=entry.note.checkpoints.size()
	judged+=remaining; judgment_counts.MISS+=remaining
	for offset in entry.note.checkpoints.slice(entry.note.checkpoints.size()-remaining):
		performance_samples.append({"time":float(entry.note.time)+float(offset),"weight":0.0,"amount":1})
func rank_name() -> String:
	var a=accuracy(); return "SS" if a>=98 else ("S" if a>=95 else ("A" if a>=90 else ("B" if a>=80 else "C")))

# section is a play mode ("full", "verse1", "verse2", "bridge"); empty uses the lobby's choice.
# Draws every word and digit the gameplay HUD can show once, nearly transparent, behind the
# loading card, so the font has the glyphs cached before the first PERFECT or score change.
const HUD_GLYPHS = "PERFECT GREAT GOOD MISS EARLY LATE ON TIME ms 0123456789,.%+-x READY"
func warm_hud_text() -> void:
	var targets = [hit_label, timing_label, hud, auto_play_hud]
	var saved: Array = []
	for label_node in targets:
		if label_node == null: continue
		saved.append([label_node, label_node.text, label_node.visible, label_node.modulate])
		label_node.text = HUD_GLYPHS; label_node.visible = true; label_node.modulate = Color(1, 1, 1, .01)
	for i in 3: await get_tree().process_frame
	for item in saved:
		if not is_instance_valid(item[0]): continue
		# Restore only if gameplay hasn't already replaced the warm-up text.
		if item[0].text == HUD_GLYPHS: item[0].text = item[1]
		item[0].visible = item[2]; item[0].modulate = item[3]

func start_game(notes: Array,automated: bool = false,section: String = "",is_practice: bool=false) -> void:
	# SSRG mode: the SYNK song is judged, scored and sped like an imported SSRG run. The editor's
	# Test from here and practice play exactly like the real game, so they get the same run.
	if (not ssrg_playable_run or ssrg_forced_run) and forces_ssrg_mode():
		ssrg_playable_run=true; ssrg_forced_run=true; ssrg_lane_count=13; ssrg_playable_previous_style=highway_style
	# An imported song plays with its game's own art (game pack); everything else on the built-in art.
	if ssrg_imported_run(): SsrgGameArt.apply(preload("res://scripts/ssrg_game_catalog.gd").category(song))
	else: SsrgGameArt.restore()
	apply_note_brightness()
	# Loop skin: each song starts on the first skin (after the game's art, which the skins' sprites cover).
	begin_skin_loop()
	# Mirror and other note modifiers apply to real runs; a replay reuses the exact notes it recorded.
	if extras:
		if not extras.replay_pending and not automated: notes=extras.apply_mods(notes)
		extras.begin_run(notes,extras.replay_pending)
	if lobby and not is_practice: lobby.remember_played(str(song.id))
	if mode in ["editor","record"] or is_practice: play_settings=document.settings.duplicate(true)
	elif not run_settings_active: play_settings=saved_settings.duplicate(true)
	run_settings_active=true
	practice.active=is_practice; timing_samples.clear(); performance_samples.clear(); timing_label.text=""
	audio.stop(); audio.pitch_scale=1; pointers.clear(); live.clear()
	refresh_output_latency()
	ssrg_touch_router.reset();ssrg_long_chains.clear()
	ssrg_contact_ids.clear();ssrg_contact_serial=1000000
	live_cursor=0; judgement_total_size=-1
	timed_fx_entry={}
	field.world.clear_hit_effects()
	field.world.clear_notes()
	auto_play=automated
	visual_clock_ready=false
	resume_countdown=0
	ssrg_resume_position=-1.0
	arranging=false; arrange_touches.clear(); arrange_selection.clear(); arrange_button.text="CORRECT"
	last_section=section if not section.is_empty() else play_mode
	if not section_available(last_section): last_section="full"
	play_range=section_range(last_section)
	pending_end_hits.clear()
	var sorted=notes.duplicate(true); sorted.sort_custom(func(a,b): return a.time<b.time)
	sorted=sorted.filter(func(n): return float(n.time)>=play_range.x-.001 and float(n.time)<play_range.y)
	# Flicks are up-only: normalize every flick's direction here so both the swipe
	# judgement (which reads note.direction) and the drawn arrow agree.
	for n in sorted:
		if n.kind=="flick": n.direction=0
	if ssrg_playable_run:
		preload("res://scripts/ssrg_presentation.gd").apply_events(sorted,song.get("ssrg_presentation",{}))
		for n in sorted:
			if n.kind=="slide":
				n.ssrg_path=true
			if n.kind=="flick" and int(n.direction)==2: n.direction=0
	last_play_notes=sorted.duplicate(true)
	# A section ends at its boundary, or once its last note (and hold tail) has passed.
	play_finish_time=INF
	if play_range.y<INF:
		var last_end=play_range.x
		for n in sorted: last_end=maxf(last_end,float(n.time)+float(n.duration))
		play_finish_time=minf(length(),maxf(play_range.y,last_end+.6))
	# Sections lead in with up to 5 s of music before their first beat. Notes before the
	# section are already filtered out above, so the lead-in shows an empty highway.
	var lead_in=0.0 if last_section=="full" else minf(SECTION_LEAD_IN,play_range.x)
	section_fade_in_start=-INF; section_fade_in_end=-INF; section_fade_out_start=INF
	if last_section!="full":
		section_fade_in_start=play_range.x-lead_in
		section_fade_in_end=section_fade_in_start+(SECTION_FADE_IN if lead_in>0 else 1.5)
		# The bridge plays out to the song's end; other sections fade after their last note.
		if last_section!="bridge" and play_finish_time<length():
			play_finish_time=minf(length(),play_finish_time+SECTION_FADE_OUT)
			section_fade_out_start=play_finish_time-SECTION_FADE_OUT
	variants.reset(); variant_decor.clear()
	for n in sorted:
		# Chart-only markers (a lane-shift warning) are drawn but never judged.
		if n.get("decor",false): variant_decor.append({"note":n,"started":false,"done":false,"pointer":-999,"error":0.0,"key":"decor"+str(variant_decor.size())}); continue
		live.append({"note":n,"started":false,"done":false,"pointer":-999,"error":0.0,"key":"play"+str(live.size())})
	variants.tilt_in_chart=live.any(func(e): return SynkVariants.untouched(e.note))
	total_judgements()
	# Keep chart/audio timestamps intact. After the hidden countdown, advance
	# through a silent approach so even a note at time zero travels in fully.
	start_position=play_range.x-lead_in
	var first_note_time=float(sorted[0].time) if not sorted.is_empty() else start_position
	top_score_origin=0; top_score_target=0; top_score_age=TOP_SCORE_ANIM_DELAY
	score=0; displayed_score=0; combo=0; combo_pulse=0; rank_pulse=0; shown_rank="SS"; hold_pulse_time=0; max_combo=0; earned=0; judged=0; ssrg_failed=false; score_panel.energy=.5; score_panel.shown_energy=.5; judgment_counts={"PERFECT":0,"GREAT":0,"GOOD":0,"MISS":0}; start_position=play_range.x-lead_in
	# Imported SSRG songs start straight after the stage entrance; SYNK's own charts keep their 3-2-1.
	if ssrg_imported_run(): countdown=0; song_time=start_position; judgement=""; flash=0
	else: countdown=3; song_time=start_position-3; judgement="READY"; flash=1
	post_countdown_flash=0.0; start_go_pending=ssrg_imported_run()
	# SSRG's shipped timing windows for imported songs and SYNK charts alike.
	SsrgRules.use_skd_config(ssrg_playable_run)
	# Back pauses a song instead of leaving the app. SKD paces 60 fps through the display; Godot's
	# max_fps is a sleep timer that drifts against a 120 Hz screen (uneven frames, late taps), so
	# imported songs keep the screen's own rate, like SYNK charts.
	if ssrg_playable_run: get_tree().set_quit_on_go_back(false)
	update_section_volume()
	# A restart only replays the stage entrance; coming from a menu shows the loading card first.
	# flow-13: SKD's retry reloads the whole IngameLoading scene, so an imported song shows its loading view again.
	var restarting=mode in ["play","paused"] and not ssrg_imported_run()
	set_mode("play")
	if ssrg_playable_run and ssrg_presentation:ssrg_presentation.reset(total_judgements(),song.get("ssrg_presentation",{}),START_RAVE)
	gameplay_start_lead=maxf(2.0,note_travel_seconds()-(first_note_time-start_position))
	# audio-10/timing-6: SKD's sequencer starts at 0 (IngameView.Reset Sequencer.set_Tick(0); GameFireRun Play(0)) and
	# UpdateViewNotes starts the song when it reaches the chart's music-start event, so an imported song's silence
	# before the music is that event's own time (0 s in 2,417 of the 2,442 charts in the YG, FNC, P-NATION and TSS imports), not SYNK's approach.
	if ssrg_imported_run() and lead_in<=0.0 and start_position<=0.0:
		var skd_lead=ssrg_audio_start_seconds(sorted)
		if skd_lead>=0.0:gameplay_start_lead=skd_lead
	audio_handoff=0.0
	song_time=start_position-gameplay_start_lead-countdown
	apply_stage_cover()
	# Build every note of the chart now (behind the loading card); play only shows and hides them.
	field.world.begin_prebuild()
	var cover_id := str(song.id)
	var cover := cover_texture_for_id(cover_id)
	var tint := Color.WHITE if cover_id=="eclipse" or has_custom_cover(cover_id) else cover_tint_for_id(cover_id)
	if stage_intro_enabled:
		# Compile every gameplay shader behind the loading card, not mid-song.
		if not restarting: field.world.prewarm(); warm_hud_text()
		field.world.prefill_hits()
		stage_intro.begin(cover,tint,str(song.title),intro_details(),restarting)
		# Behind the loading card, prepare the stage's shaders a frame at a time.
		if not restarting: field.world.begin_warmup()
		judgement=""
	else:
		if field.world.ssrg_theme.road_hits(): field.world.prefill_hits()
		stage_intro.show_gameplay_cover(cover,tint)
	for banner in [song_hud,difficulty_hud]:
		banner.modulate.a=0
		banner.scale=Vector2(.96,.96)
		var entrance=create_tween().set_parallel(true)
		entrance.tween_property(banner,"modulate:a",1.0,.35).set_ease(Tween.EASE_OUT)
		entrance.tween_property(banner,"scale",Vector2.ONE,.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func section_gain() -> float:
	if mode not in ["play","paused"] or last_section=="full": return 1.0
	var fade_in=clampf((song_time-section_fade_in_start)/maxf(.01,section_fade_in_end-section_fade_in_start),0,1)
	var fade_out=1.0-clampf((song_time-section_fade_out_start)/SECTION_FADE_OUT,0,1)
	return minf(fade_in,fade_out)

func update_section_volume() -> void:
	audio.volume_db=linear_to_db(maxf(.0001,section_gain()))

func apply_stage_cover() -> void:
	# The song's cover glows behind the highway during play and recording.
	var id=str(song.id)
	field.world.set_cover(stage_backdrop_for_id(id),Color.WHITE,not has_background(id) and has_album_art(id))
	# The recorder takes the cover's colours too when SYNK mode is the chosen highway, as in play.
	var palette=cover_palette_for_id(str(song.id)) if highway_colors=="adaptive" and (not uses_recorder_colors() or synk_stage()) else SynkCoverPalette.fallback()
	if highway_style in preload("res://scripts/concept_highway.gd").STYLES and not uses_recorder_colors() and not ssrg_playable_run and not palette.from_cover:
		palette=preload("res://scripts/concept_highway.gd").palette(highway_style)
	palette=palette.duplicate(true)
	palette.notes=palette.notes.duplicate()
	palette.notes.append(palette.notes[1])
	for i in 4: palette.notes[i]=SynkGameplayColors.resolve(self,["tap","hold","flick","slide"][i],palette.notes[i])
	field.world.apply_palette(palette)
	# The combo counter runs through the same colors: tap at the top, sustained, then flick.
	combo_glow.set_shader_parameter("use_gradient",true)
	combo_glow.set_shader_parameter("gradient_top",SynkGameplayColors.resolve(self,"combo",palette.notes[0].lightened(.15)))
	combo_glow.set_shader_parameter("gradient_middle",SynkGameplayColors.resolve(self,"combo",palette.notes[1]))
	combo_glow.set_shader_parameter("gradient_bottom",SynkGameplayColors.resolve(self,"combo",palette.notes[2]))
	combo_glow.set_shader_parameter("glow_color",SynkGameplayColors.resolve(self,"combo",palette.notes[1]))
	hit_label.add_theme_color_override("font_color",SynkGameplayColors.resolve(self,"judgment",Color("eee9ff")))
	hud.add_theme_color_override("font_color",SynkGameplayColors.resolve(self,"score",SynkScoreHud.TEXT_COLOR))
	score_panel.energy_color=SynkGameplayColors.resolve(self,"energy",SynkScoreHud.ENERGY_FILL)
	var hud_color=SynkGameplayColors.resolve(self,"hud",Color("eee9ff"))
	for label in [song_hud,difficulty_hud,practice_hud]: label.add_theme_color_override("font_color",hud_color)
	for child in score_panel.get_children():
		if child is Label and child!=hud: child.add_theme_color_override("font_color",SynkGameplayColors.resolve(self,"hud",SynkScoreHud.TEXT_COLOR))
	rank_hud.add_theme_color_override("font_color",SynkGameplayColors.resolve(self,"hud",Color("b985ff")))
	auto_play_hud.add_theme_color_override("font_color",SynkGameplayColors.resolve(self,"hud",Color("38baff")))

# Gameplay colors come from the song's real cover art; placeholder covers keep the house palette.
func cover_palette_for_id(id: String) -> Dictionary:
	if cover_palettes.has(id): return cover_palettes[id]
	var palette=SynkCoverPalette.fallback()
	if id=="eclipse" or has_custom_cover(id):
		var texture=cover_texture_for_id(id)
		if texture: palette=SynkCoverPalette.from_image(texture.get_image())
	cover_palettes[id]=palette
	return palette

# Scores read with thousands separators: 0, 12,480, 1,000,000.
func advance_displayed_score(delta: float) -> void:
	if ssrg_playable_run: update_top_score(delta); return
	displayed_score=lerpf(displayed_score,float(score),clampf(delta*11.0,0,1))
	if absf(displayed_score-score)<1.0: displayed_score=score

# hud-11: origin + (target-origin)*Clamp01(age/0.2), ending exactly on the target (every SSRG-rules run).
func update_top_score(delta: float) -> void:
	if score != top_score_target:
		top_score_origin = roundi(displayed_score); top_score_target = score; top_score_age = 0.0
	else: top_score_age += delta
	displayed_score = lerpf(float(top_score_origin), float(top_score_target), clampf(top_score_age/TOP_SCORE_ANIM_DELAY, 0.0, 1.0))
	if top_score_age >= TOP_SCORE_ANIM_DELAY: displayed_score = float(top_score_target)

static func format_score(value: int) -> String:
	var digits=str(absi(value))
	var grouped=""
	for i in digits.length():
		if i>0 and (digits.length()-i)%3==0: grouped+=","
		grouped+=digits[i]
	return ("-" if value<0 else "")+grouped

func countdown_color(number: int) -> Color:
	return SynkGameplayColors.resolve(self,"countdown",[Color("ff7ad9"),Color("a36aff"),Color("38baff")][clampi(number-1,0,2)])

func post_countdown_flash_progress() -> float:
	return clampf(1.0-post_countdown_flash/POST_COUNTDOWN_FLASH_TIME,0.0,1.0) if post_countdown_flash>0.0 else 1.0

func draw_countdown_ring() -> void:
	var remaining=resume_countdown if resume_countdown>0 else countdown
	var number=ceili(remaining)
	if number<=0: return
	var fraction=remaining-floorf(remaining-.0001) if remaining>0 else 0.0
	var center=countdown_ring.size*.5
	var radius=minf(countdown_ring.size.x,countdown_ring.size.y)*.36
	var color=countdown_color(number)
	countdown_ring.draw_arc(center,radius,0,TAU,64,Color(1,1,1,.10),6.0,true)
	# The ring drains clockwise over the second, with a soft glow under it.
	var sweep=TAU*clampf(fraction,0.0,1.0)
	for layer in [[14.0,.10],[9.0,.18],[5.0,.95]]:
		countdown_ring.draw_arc(center,radius,-PI*.5,-PI*.5+sweep,64,Color(color,layer[1]),layer[0],true)

func intro_details() -> String:
	var difficulty=preload("res://scripts/chart_levels.gd").label(features.current_variant).to_upper()
	var section="" if last_section=="full" else SECTION_NAMES[last_section]+"   •   "
	return "%s%s   •   %d BPM%s" % [section,difficulty,roundi(float(chart_bpm())),"   •   AUTO PLAY" if auto_play else ""]

# --- song config and sections ---
func eclipse_song() -> Dictionary:
	# The built-in track keeps its edits (title, album, section marks) in preferences.
	var entry={"id":"eclipse","title":"Eclipse","bpm":128.0,"album":"SYNK Originals"}
	entry.merge(prefs.get_value("songs","eclipse",{}),true)
	return entry

func album_name(entry: Dictionary) -> String:
	var album=str(entry.get("album","")).strip_edges()
	if not album.is_empty(): return album
	return "SYNK Originals" if entry.get("id")=="eclipse" else "Imported music"

func save_song_config() -> void:
	if song.id=="eclipse":
		# Keep legacy timing values untouched as migration defaults for older charts.
		var edits=prefs.get_value("songs","eclipse",{}).duplicate(true)
		for key in ["title","album","artist","track"]:
			if song.has(key): edits[key]=song[key]
		prefs.set_value("songs","eclipse",edits); prefs.save("user://preferences.cfg")
	else: library.atomic_write("user://songs/library.json",library.songs)

func chart_config() -> Dictionary:
	if run_settings_active: return play_settings
	if mode in ["menu","library"]: return saved_settings
	return document.settings
func chart_bpm() -> float: return float(chart_config().get("bpm",song.get("bpm",128.0)))
func chart_offset() -> float: return float(chart_config().get("beat_offset",0.0))
func section_mark(name: String) -> float:
	return float(chart_config().get(name,-1.0))

func section_range(section: String) -> Vector2:
	var verse2=section_mark("verse2"); var bridge=section_mark("bridge")
	match section:
		"verse1": return Vector2(0,verse2)
		"verse2": return Vector2(verse2,bridge if bridge>verse2 else INF)
		"bridge": return Vector2(bridge,INF)
	return Vector2(0,INF)

func section_available(section: String) -> bool:
	match section:
		"verse1","verse2": return section_mark("verse2")>0
		"bridge": return section_mark("bridge")>0
	return true

func set_play_mode(section: String) -> void:
	play_mode=section if section_available(section) else "full"

func format_clock(seconds: float) -> String:
	return "%d:%04.1f" % [int(seconds)/60,fmod(seconds,60.0)]

func mark_section(name: String, at: float) -> void:
	# Marking again near the same spot clears the mark.
	at=clampf(at,0,length())
	if absf(section_mark(name)-at)<.25: features.set_chart_value(name,-1.0); tell(SECTION_NAMES[name]+" mark cleared for this chart.")
	else: features.set_chart_value(name,snappedf(at,.01)); tell(SECTION_NAMES[name]+" starts at "+format_clock(at)+" in this chart.")
	features.autosave()
	if not section_available(play_mode): play_mode="full"
	refresh_section_marks()

func refresh_section_marks() -> void:
	for name in ["verse2","bridge"]:
		var at=section_mark(name)
		var text="◆  "+SECTION_NAMES[name]+("  "+format_clock(at) if at>0 else "")
		for buttons in [record_mark_buttons,studio_mark_buttons]:
			if buttons.has(name): buttons[name].text=text; buttons[name].set_selected(at>0)

func start_new_recording() -> void:
	if document.dirty:
		set_mode("editor"); tell("Save or reload your edits before starting a new chart."); return
	document.load_notes([]); document.dirty=true; cursor=0; record_here()

func record_here() -> void :
	audio.stop();audio.stream_paused = false;audio.pitch_scale = record_speed;capture.notes.clear();capture.gestures.clear();pointers.clear();tool = "auto"
	visual_clock_ready = false
	resume_countdown = 0
	arranging = false;arrange_touches.clear();arrange_selection.clear();arrange_button.text = "CORRECT"
	overdub = true;start_position = clampf(cursor, 0, maxf(0, length() - 0.02));countdown = 3;song_time = start_position - 3;set_mode("record")
	recorder.begin()
	ready_point = chart_empty_point()
	reset_take_history()
	apply_stage_cover()
	refresh_arrange_controls()
	refresh_section_marks()
	if record_overview:record_overview.rebuild()

func seek_recording_to(value: float) -> void:
	if mode!="record":return
	var first=recorder.region.x if recorder.active else 0.0
	var last=recorder.region.y if recorder.active else length()
	var target=clampf(value,first,maxf(first,last-.001))
	if not arranging:
		recorder.seal_gestures()
		commit_take_history()
		toggle_arrange()
	song_time=target;visual_song_time=target;visual_clock_ready=false;cursor=target
	if record_overview:record_overview.queue_redraw()

func stop_take() -> void :
	if mode != "record" and not (mode == "paused" and paused_mode == "record"): return
	if recorder.setup: recorder.setup.queue_free();recorder.setup = null
	if recorder.finish(): return
	audio.stop();audio.stream_paused = false;audio.pitch_scale = 1;capture.gestures.clear()
	arranging = false;arrange_touches.clear();arrange_selection.clear();arrange_button.text = "CORRECT"
	cursor = clampf(song_time, 0, length());set_mode("editor")
	if not recorder.takes.is_empty():
		recorder.apply_take(recorder.takes[recorder.selected_take].notes)
		take_backup.clear()   # the take is in the chart's draft now
		recorder.show_review()

func cycle_record_speed() -> void:
	record_speed=float(RECORD_SPEEDS[(RECORD_SPEEDS.find(record_speed)+1)%RECORD_SPEEDS.size()])
	apply_record_speed()
func apply_record_speed() -> void:
	if mode=="record" or (mode=="paused" and paused_mode=="record"): audio.pitch_scale=record_speed
	record_speed_button.caption_text="MUSIC  "+str(record_speed)+"×"
	record_speed_button.text=record_speed_button.caption_text
	record_speed_button.caption.text=record_speed_button.caption_text
	prefs.set_value("editor","record_speed",record_speed); prefs.save("user://preferences.cfg")
	refresh_speed_steppers()

func toggle_pause(animate_transition:bool=true) -> void:
	if finishing: return
	if mode=="paused" and ssrg_failed:return
	# Song sync has no pause menu: BACK leaves it without saving.
	if song_sync and song_sync.active and mode=="play": song_sync.finish(false); return
	if mode in ["play","record"]:
		# flow-12/audio-6: SKD OnPauseButton (0x144547C) plays INGAME_SFX.PAUSE (cardselect) before the popup; the
		# Back key reaches the same handler (OnBack 0x14358F0). A focus-loss pause (animate_transition false) is not a press.
		if animate_transition and mode=="play" and ssrg_imported_run(): SkdAudio.play(self,"pause")
		resume_countdown=0
		if ssrg_playable_run and mode=="play" and song_time>=0 and countdown<=0 and gameplay_start_lead<=0:
			ssrg_resume_position=clampf(song_time-effective_timing_ms()/1000.0,0,maxf(0,length()-.02))
		if mode=="record": recorder.seal_gestures(); commit_take_history()
		paused_mode=mode; pause_had_audio=audio.playing; audio.stream_paused=true
		# flow-14: SKD's manual Pause() only stops the clock and the music; Touches, TouchTrackInfo, LongL/LongR
		# and the long-note touch flags stay, so an imported song keeps its held fingers and holds.
		if not (ssrg_playable_run and mode=="play"):
			pointers.clear(); capture.gestures.clear()
			ssrg_touch_router.reset();ssrg_long_chains.clear()
			ssrg_contact_ids.clear()
			for entry in live:
				if entry.started and not entry.done: entry.pointer=-999
		if skd_flow: skd_flow.lobby_check=false
		set_mode("paused",animate_transition); modal_body.text=""
		if pause_tween and pause_tween.is_running(): pause_tween.kill()
		modal.pivot_offset=modal.size*.5; modal.scale=Vector2(.86,.86); modal.modulate.a=0
		pause_backdrop.modulate.a=1
		pause_tween=create_tween().set_parallel(true)
		pause_tween.tween_property(modal,"scale",Vector2.ONE,.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pause_tween.tween_property(modal,"modulate:a",1.0,.18)
	elif mode=="paused":
		refresh_output_latency()
		if pause_tween and pause_tween.is_running(): pause_tween.kill()
		if paused_mode=="record" and arranging:
			set_mode("record"); modal.scale=Vector2.ONE; modal.modulate.a=1; return
		if paused_mode=="record":
			# On from where it was paused, wherever the chart's other notes are.
			begin_resume_lead(maxf(song_time,recorder.record_from),recorder.resume_lead)
			start_position=clampf(song_time-effective_timing_ms()/1000.0,0,maxf(0,length()-.02))
			audio.stop()
		resume_start_audio=not pause_had_audio
		if paused_mode=="record": resume_start_audio=true
		# audio-3: SKD OnClickResume (0x14454D4) plays RESUMEBEEP once on the press (PlaySfx(6) at 0x1445570); the one
		# 3.5 s clip carries the three beeps at 0, 1 and 2 s, so imported songs get no per-digit 'count' and no 'go'.
		if paused_mode=="play" and ssrg_imported_run(): SkdAudio.play(self,"resumebeep")
		countdown=0; resume_countdown=3.0; judgement=""; flash=0
		set_mode(paused_mode)
		modal.scale=Vector2.ONE; modal.modulate.a=1

func toggle_arrange() -> void :
	if mode != "record": return
	arrange_preview.stop();recorder_beam_touches.clear()
	arranging = not arranging;arrange_touches.clear();arrange_selection.clear();capture.gestures.clear()
	step_entry = false
	arrange_button.text = "RECORD" if arranging else "CORRECT"
	refresh_correct_view()
	refresh_arrange_controls()
	if arranging:
		countdown = 0;audio.stream_paused = true
		# Stopped during the run-up: the line is where recording was about to go on.
		if recorder.record_from > song_time: song_time = recorder.record_from;visual_song_time = song_time;visual_clock_ready = false
		recorder.record_from = -1.0
	else:
		# Pick up where the corrections left off, not at the end of the recorded notes.
		record_from_line(maxf(0.0, song_time), recorder.resume_lead)

# Plays the music from `lead` seconds before `at` and records from `at` on.
func record_from_line(at: float, lead: float) -> void:
	begin_resume_lead(at, lead)
	var playback_time = clampf(song_time - effective_timing_ms() / 1000.0, 0, maxf(0, length() - 0.02))
	if audio.playing: audio.seek(playback_time);audio.stream_paused = false
	else: audio.play(playback_time)

# Swaps between the SKD recording surface and the even Correct-mode view.
func refresh_correct_view() -> void:
	if field == null or field.world == null: return
	field.sync_projection_style(); field.world.apply_camera(); field.world.refresh_highway_look()

func refresh_arrange_controls() -> void :
	kind_buttons[0].text = "DELETE" if arranging else "ALL"
	var kinds = ["all", "tap", "hold", "slide", "flick"]
	for i in kind_buttons.size(): kind_buttons[i].set_selected( not arranging and (record_types.size()==4 if i==0 else kinds[i] in record_types))
	for kind_button in kind_buttons: kind_button.disabled = arranging and arrange_selection.is_empty()
	if not arranging and recorder.current_pass() != "all": kind_buttons[0].disabled = true
	for i in range(1, kind_buttons.size()):
		if kinds[i] in recorder.locks() or (recorder.current_pass() != "all" and kinds[i] != recorder.current_pass()): kind_buttons[i].disabled = true
	dots_button.visible = arranging
	if text_slides_button: text_slides_button.text = "SHAPE" if shapeable_selection() else "TEXT"
	if shape_picker and not shapeable_selection(): close_shape_picker()
	if number_picker and not arranging: close_number_picker()
	ghost_button.visible = not arranging;ghost_button.set_selected(ghost_recording)
	dots_button.text = "●  CONNECTOR: ON" if dots_mode else "●  CONNECTOR: OFF"
	dots_button.set_selected(dots_mode)
	# One short line for what you can do right now.
	if arranging and note_arranger and note_arranger.edit_mode == "draw" and not dots_mode:
		record_help.text = "Trace the new slide on the road with one finger, then lift." if arrange_selection.is_empty() else "Trace the slide again with one finger, then lift."
	elif arranging and dots_mode:
		var dots_note: Dictionary = arrange_selection.get("note", {})
		if dots_note.is_empty() or dots_note.kind not in ["hold", "slide"]: record_help.text = "Select a hold or slide, then tap its trail to add a connector."
		else: record_help.text = "Tap the trail to add or remove a connector (%d now)." % dots_note.get("checkpoints", []).size()
	elif arranging and correct_bar and correct_bar.copy_help() != "":
		record_help.text = correct_bar.copy_help()
	elif arranging:
		if arrange_selection.is_empty():
			var copied = correct_bar.clipboard.size() if correct_bar else 0
			record_help.text = "%d note%s copied. Scroll to a new place and tap Paste here." % [copied, "" if copied == 1 else "s"] if copied > 0 else "Tap a note to select it. Drag empty space to scroll."
			if step_entry: record_help.text = "Step entry: tap a lane to place a note at the line. Each tap moves one grid step on."
		else:
			var n: Dictionary = arrange_selection.note
			if n.kind in ["hold", "slide"]:
				var how = "Drag to move it." if note_arranger and note_arranger.edit_mode == "move" else "Drag a point, or drag the trail to add one."
				if note_arranger and note_arranger.picked_help() != "": record_help.text = note_arranger.picked_help()
				else: record_help.text = "%s, %.2f–%.2f s. %s" % [str(n.kind).capitalize(), float(n.time), float(n.time) + float(n.duration), how]
			else: record_help.text = "%s, lane %d, %.2f s. Drag to move it." % [str(n.kind).capitalize(), int(n.lane) + 1, float(n.time)]
	else:
		record_help.text = "Play the notes on the lanes. Listening for %s." % ", ".join(record_types.map(func(kind):return str(kind)))

func select_all_record_types() -> void:
	record_types=["tap","hold","slide","flick"].filter(func(kind):return kind not in recorder.locks())
	if record_types.is_empty():return
	tool=recorder.capture_tool();judgement="ALL TYPES";flash=1;refresh_arrange_controls()
func toggle_record_type(kind:String) -> void:
	if kind in recorder.locks():return
	if kind in record_types:
		if record_types.size()<=1:return
		record_types.erase(kind)
	else:record_types.append(kind)
	tool=recorder.capture_tool();judgement="DETECT %s" % ", ".join(record_types.map(func(value):return str(value).to_upper()))
	flash=1;refresh_arrange_controls()

func toggle_ghost_recording() -> void :
	ghost_recording = not ghost_recording
	ghost_button.text = "GHOST ON" if ghost_recording else "GHOST OFF"
	prefs.set_value("editor", "ghost_recording", ghost_recording);prefs.save("user://preferences.cfg")
	refresh_arrange_controls()

func undo_record_note() -> void :
	commit_take_history()
	if take_undo.is_empty(): return
	take_redo.append(take_state);restore_take(take_undo.pop_back())
	judgement = "UNDO";flash = 1

func delete_arrange_note() -> void :
	if not arranging or arrange_selection.is_empty(): return
	if arrange_selection.note.kind in recorder.locks(): return
	# With one point of a slide picked, Delete removes that point, not the slide.
	if note_arranger and note_arranger.picked().get("kind", "") == "point": note_arranger.delete_selected_point();return
	var index = int(arrange_selection.index)
	if arrange_selection.document:
		document.selected = index
		document.delete()
	elif index >= 0 and index < capture.notes.size(): capture.notes.remove_at(index)
	arrange_selection.clear();arrange_touches.clear()
	refresh_arrange_controls();commit_take_history()

func change_arrange_note_type(kind: String) -> void :
	if not arranging or arrange_selection.is_empty() or kind not in SynkChart.TYPES: return
	var n: Dictionary = arrange_selection.note
	if n.kind in recorder.locks() or kind in recorder.locks() or (recorder.current_pass() != "all" and kind != recorder.current_pass()): return
	if n.kind == kind: return
	if arrange_selection.document:
		document.selected = int(arrange_selection.index)
		document.convert(kind, 60.0 / float(chart_bpm()), length())
	else:
		n.kind = kind
		if kind in ["tap", "flick"]:
			n.duration = 0.0;n.path = [];n.end_lane = n.lane;n.erase("checkpoints")
		else:
			n.duration = maxf(0.04, float(n.duration) if float(n.duration) > 0 else 60.0 / float(chart_bpm()))
			if kind == "hold": n.path = [];n.end_lane = n.lane
		n.time = clampf(float(n.time), 0, maxf(0, length() - float(n.duration)))
		if kind == "flick" and int(n.direction) == 2: n.direction = 0
	refresh_arrange_controls();commit_take_history()

# `height` is the surface the touch is measured on: the track, or the trail's height when the
# finger is on a hold or slide (far up the track the difference is large).
func stage_time_at(p: Vector2, height: float = 0.0) -> float:
	var point=p*Vector2(field.viewport.size)
	var origin=field.world.camera.project_ray_origin(point)
	var direction=field.world.camera.project_ray_normal(point)
	var hit=Plane(Vector3.UP,height).intersects_ray(origin,direction)
	if hit!=null: hit=field.world.unwarp_point(hit)
	return song_time+hit.z/field.world.travel_speed() if hit!=null else song_time

func outside_highway(p: Vector2) -> bool:
	var point=p*Vector2(field.viewport.size)
	var far_left=field.project(-.5,1)
	var near_left=field.project(-.5,0)
	var far_right=field.project(SynkChart.MAX_LANE+.5,1)
	var near_right=field.project(SynkChart.MAX_LANE+.5,0)
	if point.y<far_left.y: return true
	var depth=clampf((point.y-far_left.y)/maxf(1,near_left.y-far_left.y),0,1)
	var left_edge=lerpf(far_left.x,near_left.x,depth)
	var right_edge=lerpf(far_right.x,near_right.x,depth)
	return point.x<left_edge-12 or point.x>right_edge+12

func toggle_dots_mode() -> void :
	dots_mode = not dots_mode
	refresh_arrange_controls()

func toggle_checkpoint(n: Dictionary, at: float, in_document: bool) -> bool:
	# Adds a dot at this time on the trail, or removes the dot already there.
	var offset=at-float(n.time)
	if n.kind not in ["hold","slide"] or offset<=.02 or offset>=float(n.duration)-.02: return false
	if in_document: document.checkpoint()
	var checks: Array=n.get("checkpoints",[]).duplicate()
	for i in checks.size():
		# Only a tap right on an existing connector removes it; anywhere else adds one.
		if absf(float(checks[i])-offset)<.03:
			var removed_offset=float(checks[i])
			checks.remove_at(i)
			if checks.is_empty(): n.erase("checkpoints")
			else: n.checkpoints=checks
			if n.kind=="slide":
				for point_index in range(1,n.path.size()-1):
					if absf(float(n.path[point_index].offset)-removed_offset)>.01: continue
					var before:Dictionary=n.path[point_index-1];var point:Dictionary=n.path[point_index];var after:Dictionary=n.path[point_index+1]
					var fraction=(float(point.offset)-float(before.offset))/maxf(.001,float(after.offset)-float(before.offset))
					if absf(float(point.lane)-lerpf(float(before.lane),float(after.lane),fraction))<.02:
						n.path.remove_at(point_index)
					break
			return true
	checks.append(snappedf(offset,.001)); checks.sort()
	n.checkpoints=checks
	if n.kind=="slide" and n.path.size()>=2:
		var exists=false
		for point in n.path:
			if absf(float(point.offset)-offset)<.01: exists=true;break
		if not exists:
			var index=n.path.size()
			for i in n.path.size():
				if float(n.path[i].offset)>offset:index=i;break
			n.path.insert(index,{"offset":snappedf(offset,.001),"lane":SynkChart.lane_at(n,at)})
	return true

func add_point_at(p: Vector2) -> void :
	var selected_note: Dictionary = arrange_selection.note
	# Measure the tap where it lands on the trail itself (any depth on the highway),
	# not projected onto the lane pad, so far parts of a slide accept connectors too.
	var lane = arrange_lane_at(p)
	var at = stage_time_at(p, field.world.trail_height())
	var snapped = snap_slide_time(at)
	var offset = snapped - float(selected_note.time)
	if offset > .02 and offset < float(selected_note.duration) - .02: at = snapped
	if absf(lane - SynkChart.lane_at(selected_note, at)) <= 2.0 and toggle_checkpoint(selected_note, at, bool(arrange_selection.document)):
		if arrange_selection.document: document.dirty = true
	refresh_arrange_controls();commit_take_history()

func arrange_lane_at(p: Vector2) -> float:
	var world=field.world; var point=p*Vector2(field.viewport.size)
	var hit=Plane(Vector3.UP,world.trail_height()).intersects_ray(world.camera.project_ray_origin(point),world.camera.project_ray_normal(point))
	# Undo the SKD projection, then use the surface's own lane spacing.
	return world.world_lane(world.unwarp_point(hit).x) if hit!=null else world.CENTER_LANE

# Distance between two normalised screen points, in screen heights. Plain normalised
# distance undercounts sideways gaps on a wide screen, so a neighbour in the next lane
# could win over the note under the finger.
func arrange_screen_gap(a: Vector2, b: Vector2) -> float:
	var size = Vector2(field.viewport.size)
	return ((a - b) * Vector2(size.x / maxf(1.0, size.y), 1.0)).length()

# Seconds to scroll for a drag of dy (normalised screen height), so notes follow the finger.
func arrange_scroll_seconds(dy: float) -> float:
	var world = field.world; var height = maxf(1.0, float(field.viewport.size.y))
	var near = world.camera.unproject_position(world.warp_point(Vector3.ZERO)).y
	var far = world.camera.unproject_position(world.warp_point(Vector3(0, 0, -world.TRACK_LENGTH))).y
	var span = absf(near - far) / height
	return dy * note_travel_seconds() / span if span > .05 else dy * note_travel_seconds() * 1.3

func arrange_note_distance(n: Dictionary, p: Vector2) -> float:
	var start = float(n.time); var finish = start + float(n.duration)
	if start > song_time or song_time - finish > note_travel_seconds(): return INF
	var world = field.world; var camera = world.camera; var viewport_size = Vector2(field.viewport.size)
	var origin = Vector3(0, 0, (start - song_time) * world.travel_speed())
	var best = INF
	if song_time - start <= note_travel_seconds():
		var head = Vector3(world.note_x(float(n.lane)), 0.2, origin.z)
		if world.depth_visible(head.z) and not camera.is_position_behind(head): best = arrange_screen_gap(p, camera.unproject_position(world.warp_point(head)) / viewport_size)
	if n.kind not in ["hold", "slide"] or float(n.duration) <= 0: return best

	var centers = world.trail_centers(n, clampi(ceili(float(n.duration) * 32), 16, 256), true)
	var sides = world.trail_sides(centers)
	var half_width = world.TRAIL_HALF * 0.65 * world.TRAIL_THICKNESS
	var pointer = p * viewport_size
	for i in centers.size() - 1:
		var a: Vector3 = centers[i] + origin; var b: Vector3 = centers[i + 1] + origin
		if not world.depth_visible(maxf(a.z, b.z)) or minf(a.z, b.z) > world.JUDGMENT_DEPTH: continue
		if camera.is_position_behind(a) or camera.is_position_behind(b): continue
		# Measure on screen where the SKD projection actually draws the ribbon.
		var screen_a = camera.unproject_position(world.warp_point(a)); var screen_b = camera.unproject_position(world.warp_point(b))
		var polygon = PackedVector2Array([camera.unproject_position(world.warp_point(a - sides[i] * half_width)), camera.unproject_position(world.warp_point(b - sides[i + 1] * half_width)), camera.unproject_position(world.warp_point(b + sides[i + 1] * half_width)), camera.unproject_position(world.warp_point(a + sides[i] * half_width))])
		var distance = pointer.distance_to(Geometry2D.get_closest_point_to_segment(pointer, screen_a, screen_b))
		var inside = Geometry2D.is_point_in_polygon(pointer, polygon)
		var edge_distance = INF
		for edge in 4: edge_distance = minf(edge_distance, pointer.distance_to(Geometry2D.get_closest_point_to_segment(pointer, polygon[edge], polygon[(edge + 1) % 4])))
		if inside or edge_distance <= 12: best = minf(best, minf(0.085, distance / viewport_size.y))
	if trail_style == "solid":
		var hit = Plane(Vector3.UP, world.trail_height() + 0.015).intersects_ray(camera.project_ray_origin(pointer), camera.project_ray_normal(pointer))
		if hit != null:
			hit = world.unwarp_point(hit)
			for offset in world.solid_trail_offsets(n):
				var center = Vector3(world.note_x(SynkChart.lane_at(n, start + offset)), world.trail_height() + 0.015, (start + offset - song_time) * world.travel_speed())
				if camera.is_position_behind(center) or not world.depth_visible(center.z) or center.z > world.JUDGMENT_DEPTH: continue
				if Vector2(hit.x - center.x, hit.z - center.z).length() <= half_width * 1.5:
					best = minf(best, minf(0.085, arrange_screen_gap(p, camera.unproject_position(world.warp_point(center)) / viewport_size)))
	return best

func arrange_pointer_event(id: int, p: Vector2, began: bool, ended: bool, canceled: bool) -> void :
	if note_arranger and note_arranger.handle_event(id, p, began, ended, canceled): return


	var points_note: Dictionary = arrange_selection.get("note", {})
	if began and dots_mode and not points_note.is_empty() and points_note.kind in ["hold", "slide"]:
		arrange_touches[id] = {"kind": "points", "start_p": p, "start_y": p.y, "start_time": song_time, "moved": false}
		return
	if arrange_touches.has(id) and arrange_touches[id].kind == "points":
		var points_touch: Dictionary = arrange_touches[id]
		if not points_touch.moved and p.distance_to(points_touch.start_p) > 0.03: points_touch.moved = true
		if points_touch.moved:
			song_time = clampf(float(points_touch.start_time) + arrange_scroll_seconds(float(points_touch.start_y) - p.y), 0, length())
		if ended and not canceled and not points_touch.moved and not outside_highway(p): add_point_at(p)
		if ended or canceled: arrange_touches.erase(id)
		return
	if began:
		if outside_highway(p):

			arrange_touches[id] = {"kind": "scroll", "start_y": p.y, "start_time": song_time}
			return
		var selected: Dictionary = {}
		var closest = 0.09
		var sources = [capture.notes, document.notes]
		for source_index in sources.size():
			var source: Array = sources[source_index]
			for note_index in source.size():
				var n: Dictionary = source[note_index]
				if n.kind in recorder.locks(): continue
				var distance = arrange_note_distance(n, p)
				if distance < closest: closest = distance;selected = {"note": n, "document": source_index == 1, "index": note_index}
		# Dragging empty highway scrolls the take and keeps the selection, so a long slide
		# can be followed while it is edited; a plain tap on empty highway deselects.
		if selected.is_empty(): arrange_touches[id] = {"kind": "scroll", "start_y": p.y, "start_time": song_time, "start_p": p, "tap_clears": true}
		else:
			arrange_selection = selected
			refresh_arrange_controls()
			# A hold or slide is touched where its trail lies, a little above the road.
			var height: float = field.world.trail_height() if selected.note.kind in ["hold", "slide"] else 0.0
			arrange_touches[id] = {"kind": "note", "note": selected.note, "document": selected.document, "changed": false, "start_time": float(selected.note.time), "start_lane": float(selected.note.lane), "touch_time": stage_time_at(p, height), "height": height, "touch_lane": arrange_lane_at(p), "start_p": p, "gesture": ""}
	if canceled or ended:
		var finished: Dictionary = arrange_touches.get(id, {})
		if ended and not canceled and finished.get("tap_clears", false) and p.distance_to(finished.start_p) < 0.012:
			if not arrange_selection.is_empty(): arrange_selection.clear();refresh_arrange_controls()
			elif step_entry and not outside_highway(p): step_entry_place(arrange_lane_at(p))
		arrange_touches.erase(id);commit_take_history();return
	if not arrange_touches.has(id): return
	var touch: Dictionary = arrange_touches[id]
	if touch.kind == "scroll":
		song_time = clampf(float(touch.start_time) + arrange_scroll_seconds(float(touch.start_y) - p.y), 0, length())
	elif touch.kind == "note":
		var n: Dictionary = touch.note


		if touch.gesture == "":
			var delta: Vector2 = p - touch.start_p
			if delta.length() < 0.012: return
			var offset = float(touch.touch_time) - float(n.time)
			var on_trail = n.kind in ["hold", "slide"] and offset > 0.06 and offset < float(n.duration) - 0.06
			var bend_allowed = (n.kind == "slide" or ("slide" not in recorder.locks() and recorder.current_pass() in ["all", "slide"])) and (note_arranger == null or note_arranger.edit_mode != "move")
			touch.gesture = "bend" if on_trail and bend_allowed else "move"
			if touch.gesture == "bend": begin_trail_bend(touch, n, minf(offset, float(n.duration)))
		if touch.gesture == "bend":
			var lane = clampf(float(touch.bend_lane) + arrange_lane_at(p) - float(touch.touch_lane), 0, SynkChart.MAX_LANE)
			var point: Dictionary = n.path[int(touch.bend_index)]
			point.lane = snap_slide_lane(lane)
			var old_offset=float(point.offset)
			var bend_index=int(touch.bend_index)
			var raw_offset=float(touch.bend_offset)+stage_time_at(p,float(touch.height))-float(touch.touch_time)
			raw_offset=snap_slide_time(float(n.time)+raw_offset)-float(n.time)
			point.offset=clampf(raw_offset,float(n.path[bend_index-1].offset)+.005,float(n.path[bend_index+1].offset)-.005)
			SynkChart.sync_connectors(n)
			refresh_arrange_controls();return
		var target_time = stage_time_at(p, float(touch.height)) - float(touch.touch_time) + float(touch.start_time)

		if absf(target_time - float(touch.start_time)) > 0.001:
			target_time = snap_recorder_move(target_time, minf(song_time, maxf(0, length() - float(n.duration))), n)
			if correct_snap: target_time = snap_to_recorder_grid(target_time)
		# Grid off: the note follows the finger freely, between lanes too. Otherwise whole lanes.
		var lane_shift = arrange_lane_at(p) - float(touch.touch_lane)
		var new_lane: float = clampf(float(touch.start_lane) + lane_shift, 0, SynkChart.MAX_LANE) if grid_free else float(clampi(int(touch.start_lane) + clampi(roundi(lane_shift), - SynkChart.MAX_LANE, SynkChart.MAX_LANE), 0, SynkChart.MAX_LANE))
		if not touch.changed and (absf(float(n.time) - target_time) > 0.001 or absf(float(n.lane) - new_lane) > 0.001):
			if touch.document: document.checkpoint()
			touch.changed = true
		# A take note dragged out of the punch range would be dropped when the take is stopped.
		var earliest = recorder.region.x if recorder.active and not touch.document else 0.0
		n.time = clampf(target_time, earliest, maxf(earliest, minf(song_time, maxf(0, length() - float(n.duration)))))
		var change: float = new_lane - float(n.lane)
		if grid_free:
			n.lane = new_lane; n.end_lane = clampf(float(n.end_lane) + change, 0, SynkChart.MAX_LANE)
			# A take note placed by hand keeps its exact spot when the take is reviewed.
			if touch.changed and not touch.document: n.free_placed = true
		else:
			n.lane = int(new_lane); n.end_lane = clampi(int(n.end_lane) + int(change), 0, SynkChart.MAX_LANE)
		for point in n.path: point.lane = clampf(float(point.lane) + change, 0, SynkChart.MAX_LANE)
		if touch.changed: refresh_arrange_controls()

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_RESUMED and OS.get_name()=="iOS": NativeFilePicker.defer_system_gestures()
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		if features and mode=="editor": features.autosave()
		if mode in ["play","record"]: toggle_pause(false)
		if take_backup and take_backup.recording(): take_backup.write()
		elif mode=="editor" and audio!=null: stop_audition()
	# Android Back in a song works as in SKD: it pauses play, and resumes from the pause
	# menu (a failed run's menu stays until a button is chosen).
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and ssrg_playable_run and not finishing:
		if mode=="play" or (mode=="paused" and not ssrg_failed): toggle_pause()
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		if document.dirty: set_mode("editor"); tell("Save your draft or RELOAD to discard edits before closing.")
		else: get_tree().quit()

func _process(delta: float) -> void:
	if mode=="record" and not arranging and ready_point>=0 and countdown<=0 and resume_countdown<=0:
		var remaining=ready_point-song_time
		var run_up: bool=recorder.record_from>=0
		if remaining>0: judgement=("RECORDING IN %.1f s" if run_up else "CHART ENDS IN %.1f s") % remaining; flash=1
		else: ready_point=-1; recorder.record_from=-1.0; judgement="RECORDING" if run_up else "EMPTY CHART · RECORD"; flash=1
	poll_song_worker()
	hud_motion_time+=delta if mode=="play" else 0.0
	if mode!="paused": flash=maxf(0,flash-delta*2.5)
	if mode!="paused": combo_pulse=maxf(0,combo_pulse-delta*4.0)
	if mode!="paused": rank_pulse=maxf(0,rank_pulse-delta*3.5)
	resume_grace=maxf(0,resume_grace-delta)
	if mode=="play": variants.process()
	step_skin_loop()
	if finishing: advance_finish(delta)
	elif mode in ["play","record"] and not arranging:
		if mode=="play" and (stage_intro.running() or field.world.prebuilding):
			# Hold the countdown until the stage has entered and every note is built.
			visual_song_time=song_time; visual_clock_ready=false
		elif resume_countdown>0:
			resume_countdown=maxf(0,resume_countdown-delta)
			# Resume the music early by the device's output delay, as the song start does (gameplay_start_lead
			# below), so it is heard exactly as the count ends. Starting it at the end leaves the audio clock
			# that much behind the paused notes, and they would stop for it (about 0.15 s on iPhone).
			var resume_head=output_latency()
			if resume_countdown>0 and ssrg_playable_run and ssrg_resume_position>=0 and resume_head>0 and resume_countdown<=resume_head:
				audio.stream_paused=false
				audio.play(clampf(ssrg_resume_position+resume_head-resume_countdown,0,maxf(0,length()-.02)))
				ssrg_resume_position=-1.0; visual_clock_ready=false
			if resume_countdown==0:
				if ssrg_playable_run and ssrg_resume_position>=0:
					audio.play(ssrg_resume_position);ssrg_resume_position=-1.0
					visual_clock_ready=false
				elif resume_start_audio and not (mode=="play" and gameplay_start_lead>0): audio.play(start_position)
				if not ssrg_imported_run(): UiSound.play(self,"go")
				# Holds lost on pause get a moment to be grabbed again; SSRG-rules runs keep theirs (flow-14).
				audio.stream_paused=false; resume_grace=0.0 if ssrg_playable_run else .35
		elif start_go_pending and mode=="play":
			# No 3-2-1 and no countdown lane sweep or stage scan: the silent approach (or the
			# music, when the first note leaves no approach) starts right away.
			start_go_pending=false
			audio.stream_paused=false
			if gameplay_start_lead<=0:audio.play(start_position)
			if extras: extras.on_song_start()
		elif countdown>0:
			countdown=maxf(0,countdown-delta); song_time=start_position-countdown-(gameplay_start_lead if mode=="play" else 0.0)
			visual_song_time=song_time; visual_clock_ready=false
			judgement="READY "+str(ceili(countdown)); flash=1
			if countdown==0:
				audio.stream_paused=false
				if mode=="play" and ssrg_playable_run:post_countdown_flash=POST_COUNTDOWN_FLASH_TIME
				if mode!="play" or (gameplay_start_lead<=0 and post_countdown_flash<=0):audio.play(start_position)
				UiSound.play(self,"go")
				if extras and mode=="play": extras.on_song_start()
		elif mode=="play" and post_countdown_flash>0:
			post_countdown_flash=maxf(0.0,post_countdown_flash-delta)
			visual_song_time=song_time;visual_clock_ready=false
		elif mode=="play" and gameplay_start_lead>0:
			gameplay_start_lead=maxf(0,gameplay_start_lead-delta)
			song_time=start_position-gameplay_start_lead
			# Start the music early by the device's output delay, from the matching point, so
			# the first heard sample lands exactly as the silent approach ends. Starting it at
			# the end instead leaves the audio clock behind the notes, and they would stop
			# for that delay (about 0.15 s on iPhone) before moving on with the music.
			var head=output_latency()
			if not audio.playing and head>0 and gameplay_start_lead<=head:
				audio.stream_paused=false;audio.play(maxf(0,start_position+head-gameplay_start_lead))
			smooth_visual_time(song_time,delta)
			if auto_play:update_autoplay()
			else:update_game()
			if gameplay_start_lead==0:
				if not audio.playing:audio.stream_paused=false;audio.play(start_position)
				audio_handoff=1.0
		else:
			var heard=chart_time()
			if mode=="play" and ssrg_playable_run:
				step_skd_clock(heard,delta)
			elif mode=="play" and audio_handoff>0 and heard<song_time:
				# The music has started but still reports a slightly earlier spot (device output
				# delay). Keep the notes moving, a little slower, until it catches up, instead
				# of freezing them in place.
				audio_handoff=maxf(0,audio_handoff-delta)
				song_time+=maxf(0,delta)*maxf(0,audio.pitch_scale)*.6
			else:
				audio_handoff=0.0
				song_time=maxf(song_time,heard)
			if mode=="play" and ssrg_playable_run: visual_song_time=song_time
			else: smooth_visual_time(song_time,delta)
			update_section_volume()
			if mode=="play":
				if auto_play: update_autoplay()
				else: update_game()
				if song_time>=play_finish_time: audio.stop(); _audio_finished()
	elif mode in ["play","record"] and resume_countdown>0:
		resume_countdown=maxf(0,resume_countdown-delta)
		if resume_countdown==0: resume_grace=.35
	if mode=="play" and not finishing: update_timed_fx()
	var intro_running=mode in ["play","paused"] and stage_intro.running()
	var counting=mode in ["play","record"] and (countdown>0 or resume_countdown>0)
	if ssrg_playable_run and field and field.world and field.world.ssrg_theme:
		# Colored lane swipes belong only to a fresh song start. Pause/resume keeps
		# its clean 3-2-1 and never replays the stage-opening choreography.
		field.world.ssrg_theme.update_countdown_sweep(countdown if mode=="play" and countdown>0 and not intro_running else 0.0)
	practice_hud.visible=practice.active and mode in ["play","paused"]
	practice_hud.text="PRACTICE · %s× · %s%d" % [str(practice.speed),"LOOP " if practice.repeat_enabled else "TAKE ",practice.round_number]
	# SKD shows only the grade sprite and combo, no early/late or ms text (judgement-9), so imported
	# songs hide the timing label; SYNK's own charts keep it.
	timing_label.visible=mode=="play" and not auto_play and not counting and flash>0 and not finishing and not ssrg_imported_run()
	timing_label.modulate.a=clampf(flash,0,1)
	var active_hold=mode=="play" and not counting and has_active_hold()
	hold_pulse_time=hold_pulse_time+delta if active_hold else 0.0
	var hold_pulse=(0.5+0.5*sin(hold_pulse_time*TAU*2.0))*.55 if active_hold else 0.0
	var displayed_pulse=maxf(combo_pulse,hold_pulse)
	align_gameplay_hud()
	combo_hud.pivot_offset=combo_hud.size*.5
	combo_hud.scale=Vector2.ONE
	combo_hud.modulate=Color.WHITE.lerp(Color("fff0ff"),displayed_pulse)
	combo_glow.set_shader_parameter("boost",displayed_pulse)
	# flow-5: an imported song's resume 3-2-1 is SKD's pause_continue (ssrg_skd_flow.gd), not this label.
	countdown_label.visible=counting and not intro_running and not (ssrg_imported_run() and resume_countdown>0)
	countdown_ring.visible=false  # no ring around the countdown
	if countdown_hint:
		countdown_hint.visible=countdown_label.visible and mode=="record"
		if countdown_hint.visible:
			var from=recorder.region.x if recorder.active else maxf(0,song_time)
			countdown_hint.text="Recording resumes" if resume_countdown>0 else "Recording from %.2f s" % from
	if counting and not intro_running:
		var number=ceili(resume_countdown if resume_countdown>0 else countdown)
		if number!=countdown_shown and number>0:
			countdown_shown=number
			if not (ssrg_imported_run() and mode=="play"): UiSound.play(self,"count")
	else: countdown_shown=-1
	# The HUD fades in as the loading card clears the stationary highway.
	var hud_alpha=stage_intro.entrance() if intro_running else 1.0
	for hud_item in [song_hud,difficulty_hud,auto_play_hud]: hud_item.self_modulate.a=hud_alpha
	if finishing and not ssrg_imported_run(): hud_alpha*=1.0-clampf(finish_elapsed/.35,0,1)
	score_panel.modulate.a=hud_alpha; hud_shadow.modulate.a=hud_alpha
	if mode in ["play","paused"]:
		var section_end=minf(play_range.y,length())
		score_panel.progress=clampf((song_time-play_range.x)/maxf(.01,section_end-play_range.x),0.0,1.0)
	if intro_running: pause_button.visible=false
	elif mode in ["play","record","paused"]: pause_button.visible=true
	if counting:
		var remaining=resume_countdown if resume_countdown>0 else countdown
		countdown_label.text=str(ceili(remaining))
		countdown_label.pivot_offset=countdown_label.size*.5
		countdown_label.scale=Vector2.ONE*(1.0+fmod(remaining,1.0)*.2)
	# SSRG Playables show their own centre judgement and combo (ssrg_judgement.gd).
	combo_hud.visible=mode in ["play","paused"] and not counting and combo>0 and not finishing and not uses_ssrg_gameplay()
	hit_label.visible=mode in ["play","record"] and not counting and not uses_ssrg_gameplay()
	if mode=="editor" and audio.playing:
		cursor=clampf(chart_time(),0,length())
		if not recorder.reviewing_audio and loop_enabled and loop_b>loop_a+.1 and cursor>=loop_b: audio.play(loop_a); cursor=loop_a
		studio.refresh_playing(); refresh_transport()
	if mode=="play": advance_displayed_score(delta)
	hud.text=format_score(roundi(displayed_score))
	# The score counter glows gold while a combo multiplier is active, brighter as it climbs.
	var boost=clampf((combo_multiplier()-1.0)/1.0,0.0,1.0) if mode in ["play","paused"] else 0.0
	var score_color=Color.WHITE.lerp(Color("ffd257"),.35+.65*boost) if boost>0 else Color.WHITE
	if hud.get_theme_color("font_color")!=score_color:hud.add_theme_color_override("font_color",score_color)
	var current_rank=rank_name()
	if current_rank!=shown_rank:
		if mode=="play" and judged>0: rank_pulse=1.0
		shown_rank=current_rank
	rank_hud.text=current_rank
	rank_hud.pivot_offset=rank_hud.size*.5
	rank_hud.scale=Vector2.ONE*(1.0+rank_pulse*.22)
	rank_hud.modulate=Color.WHITE.lerp(Color("fff1ff"),rank_pulse)
	if auto_play_hud.visible and mode=="play": auto_play_hud.modulate.a=.78+.22*sin(hud_motion_time*2.2)
	else: auto_play_hud.modulate.a=1.0
	if combo_art_value!=combo or combo_art_size!=combo_hud.size: update_combo_art()
	var note_word="note" if capture.notes.size()==1 else "notes"
	record_info.text=("Correcting  %.1f s\n%d %s" if arranging else "●  Recording  %.1f s\n%d %s · %s") % ([maxf(0,song_time),capture.notes.size(),note_word] if arranging else [maxf(0,song_time),capture.notes.size(),note_word,tool.capitalize()])
	record_info.add_theme_color_override("font_color", Color("f4f1ea") if arranging else Color("ff8a70"))
	update_recorder_focus()
	if mode=="record" and recorder.active:
		if song_time<recorder.region.x and countdown==0: record_info.text="Pre-roll · listen\nRecording starts at %.2f s" % recorder.region.x
		elif recorder.looping(): record_info.text+=" · Take %d" % (recorder.takes.size()+1)
		elif recorder_loop.bars>0 and not arranging: record_info.text+=" · Loop"
	var show_hit_art=false
	hit_art.visible=show_hit_art
	if show_hit_art:
		if hit_art.texture!=JUDGEMENT_ART[judgement]:
			hit_art.texture=JUDGEMENT_ART[judgement]
			hit_glow.set_shader_parameter("reach_scale",glow_reach(hit_art.texture))
		hit_glow.set_shader_parameter("boost",0.0 if active_hold else flash)
		hit_art.modulate.a=.6 if judgement=="MISS" else .85
		hit_art.pivot_offset=hit_art.size*.5
		hit_art.scale=Vector2.ONE*(1.0+(0.0 if active_hold else flash*.04))
	# The finish and the results never show the last judgment.
	var play_judgement=mode=="play" and not finishing and JUDGEMENT_ART.has(judgement)
	hit_label.visible=(mode=="record" or play_judgement) and not counting and not uses_ssrg_gameplay()
	hit_label.text=judgement
	if play_judgement:
		# The last judgment stays readable; each hit gives it a small pop.
		hit_label.modulate.a=.6 if judgement=="MISS" else .92
		hit_label.pivot_offset=hit_label.size*.5
		hit_label.scale=Vector2.ONE*(1.0+(0.0 if active_hold else flash*.06))
	else:
		hit_label.modulate.a=flash; hit_label.scale=Vector2.ONE

func has_active_hold() -> bool:
	for live_index in range(first_live_index(),live.size()):
		if ssrg_failed:break
		var entry: Dictionary=live[live_index]
		if float(entry.note.time)>song_time+.23: break
		if entry.done or not entry.started or entry.note.kind!="hold": continue
		if auto_play or pointers.has(entry.pointer): return true
	return false

func align_gameplay_hud() -> void:
	var screen_center=field.get_global_transform_with_canvas()*field.project(field.world.CENTER_LANE,0)
	var center_x=(ui.get_global_transform_with_canvas().affine_inverse()*screen_center).x
	for element in [hit_art,hit_label]:
		element.position.x=center_x-element.size.x*.5
	var highway_center=field.get_global_transform_with_canvas()*((field.project(field.world.CENTER_LANE,0)+field.project(field.world.CENTER_LANE,1))*.5)
	var countdown_center=ui.get_global_transform_with_canvas().affine_inverse()*highway_center
	for element in [countdown_label,countdown_ring]:
		element.position=countdown_center-element.size*.5

# The live combo display (scripts/combo_view.gd): punches on every hit, glows in its tier
# colour, and fills a bar toward the next milestone.
var combo_view: Control
var multiplier_step=0
func update_combo_art() -> void:
	# Each new score multiplier step (every 100 combo, up to x2.0) also lights up the highway.
	var step=0 if ssrg_playable_run else mini(10,floori(combo/100.0))
	if step>multiplier_step and mode=="play":
		field.world.multiplier_wave(); UiSound.play(self,"bonus")
	multiplier_step=step
	combo_art_value=combo; combo_art_size=combo_hud.size
	if combo_view==null:
		for child in combo_hud.get_children(): child.queue_free()
		combo_view=preload("res://scripts/combo_view.gd").new(); combo_view.name="ComboView"
		combo_hud.add_child(combo_view); combo_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	combo_view.multiplier_enabled=not ssrg_playable_run
	combo_view.set_combo(combo)

func build_combo_digit_textures() -> void:
	combo_digit_textures.clear()
	var cell_width=float(COMBO_ATLAS.get_width())/3.0
	var cell_height=float(COMBO_ATLAS.get_height())/3.0
	combo_digit_textures.append(COMBO_ZERO)
	# Digits are cut into standalone textures so the glow shader samples only one digit's pixels.
	var atlas_image=COMBO_ATLAS.get_image()
	for value in range(1,10):
		var cell=value-1
		var region=Rect2i(Vector2i(int(cell%3*cell_width),int(floori(float(cell)/3.0)*cell_height)),Vector2i(int(cell_width),int(cell_height)))
		combo_digit_textures.append(ImageTexture.create_from_image(atlas_image.get_region(region)))
	combo_glow=glow_material(Color("b46bff"))
	combo_glow.set_shader_parameter("reach_scale",glow_reach(COMBO_ZERO))

func glow_material(color: Color) -> ShaderMaterial:
	var material=ShaderMaterial.new(); material.shader=HUD_GLOW_SHADER
	material.set_shader_parameter("glow_color",color)
	material.set_shader_parameter("pad",HUD_GLOW_PAD)
	return material

func glow_reach(texture: Texture2D) -> Vector2:
	# Equal glow width on every side, measured in the art's shorter dimension.
	var shortest=float(mini(texture.get_width(),texture.get_height()))
	return Vector2(shortest/texture.get_width(),shortest/texture.get_height())

func _unhandled_input(event: InputEvent) -> void:
	if floating_text_input and floating_text_input.handle_input(event): return
	# The Stage FX picker is open over the editor or recorder: nothing reaches the stage beneath it,
	# and Escape (or Android Back) closes it.
	if stage_fx_picker and is_instance_valid(stage_fx_picker):
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE: stage_fx_picker.close(false)
		return
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device==-1: return
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		if recorder.setup:
			recorder.setup.queue_free(); recorder.setup=null; return
		if recorder.review: recorder.keep(); return
		if menu_settings_open and settings_panel.visible: close_lobby_settings()
		elif mode=="menu" and ssrg_playables.visible:ssrg_playables.back()
		elif mode=="menu" and card_shop.visible: card_shop.back()
		elif mode=="menu" and sync_helper.visible: sync_helper.close()
		elif mode=="menu" and menu_settings_open: close_lobby_settings()
		elif mode=="guide": set_mode("menu")
		elif song_details.visible: close_song_details()
		elif mode=="library": set_mode("menu")
		elif mode=="editor":
			if not studio.handles_back(): close_editor()
		elif ssrg_screens.handles_back(): ssrg_screens.back()
		else: toggle_pause()
	# flow-14: fingers held through an imported song's pause still report their moves and releases (queued
	# for the run's next update, as SKD keeps its Touches); new touches meanwhile belong to the popup.
	var held_through_pause=ssrg_playable_run and not finishing and not auto_play and not ssrg_failed and (mode=="paused" and paused_mode=="play" or mode=="play" and resume_countdown>0)
	if held_through_pause:
		if (event is InputEventScreenTouch and not event.pressed) or event is InputEventScreenDrag:
			if ssrg_contact_ids.has(event.index):
				if event is InputEventScreenTouch: pointer_event(event.index,event.position/size,false,true,event.canceled)
				else: pointer_event(event.index,event.position/size,false,false,false)
		elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and ssrg_contact_ids.has(-1):
			pointer_event(-1,event.position/size,false,true,false)
		return
	if mode not in ["play","record"] or finishing or countdown>0 or resume_countdown>0 or (mode=="play" and auto_play): return
	if event is InputEventScreenTouch: pointer_event(event.index,event.position/size,event.pressed,not event.pressed,event.canceled)
	elif event is InputEventScreenDrag: pointer_event(event.index,event.position/size,false,false,false)
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT: pointer_event(-1,event.position/size,event.pressed,not event.pressed,false)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): pointer_event(-1,event.position/size,false,false,false)

# Share of the screen's height, from the top, below which a new touch is taken for a resting palm
# while recording.
const RECORD_PALM_EDGE = .96
func pointer_event(id: int,p: Vector2,began: bool,ended: bool,canceled: bool,from_replay: bool=false) -> void:
	if mode=="play" and auto_play: return
	# During a replay, real touches are ignored; the recorded ones arrive with from_replay.
	if mode=="play" and extras and extras.replaying and not from_replay: return
	var input_time=chart_time() if mode=="play" and audio.playing and not audio.stream_paused and not from_replay else song_time
	# Imported SSRG songs: the touch is timed on the clock the notes are drawn with (SKD).
	if ssrg_playable_run and mode=="play" and audio.playing and not audio.stream_paused and not from_replay and visual_clock_ready:input_time=skd_clock_now()
	if ssrg_playable_run:input_time=ssrg_touch_time(input_time)
	if extras and not from_replay: extras.record_input(id,p,began,ended,canceled,input_time if ssrg_playable_run else song_time)
	if mode=="record" and arranging:
		arrange_pointer_event(id,p,began,ended,canceled)
		if ended or canceled:
			if arrange_touches.is_empty(): arrange_preview.stop()
		elif arrange_touches.has(id):
			var touch: Dictionary=arrange_touches[id]
			if touch.kind!="handle":
				var preview_at=song_time
				if touch.kind=="note": preview_at=float(touch.note.time)+clampf(float(touch.touch_time)-float(touch.start_time),0,float(touch.note.duration))
				arrange_preview.request(preview_at)
		return
	var touch_world=field.touch_world_position(p)
	# Palm guard: the heel of a hand resting on the screen's bottom edge never records a note.
	var on_bottom_edge = p.y > RECORD_PALM_EDGE
	p = field.input_position(p)
	if mode=="record":
		if not recorder.can_capture(song_time): return
		if began and not on_bottom_edge:
			capture.minimum_lane_gap=chord_lane_gap()
			capture.onset_bounds=recorder.region
			capture.lane_assist=record_lane_assist
			capture.cancel_covered=recorder.cancel_covered
			capture.cover_gap=authoring_lane_gap()
			capture.begin(id,song_time,p,recorder.capture_tool(),recorder.spacing_blockers(),recorder.allowed_types())
		capture.move(id,song_time,p)
		if ended:
			var n=capture.end(id,song_time,p,canceled)
			if n.is_empty() and capture.last_covered: judgement="CANCELED · NOTE UNDER IT"; flash=1; return
			if not n.is_empty() and not recorder.writable(n): capture.notes.erase(n); return
			if not n.is_empty():
				commit_take_history()
				judgement=n.kind.to_upper()+" RECORDED"; flash=1; flash_lane=int(n.end_lane)
				if not capture.last_spacing_resolved: tell("This chord is too crowded to separate. Move a note or reduce its size.")
		return
	if ssrg_playable_run:
		var physical_id=id
		if began:
			var previous=int(ssrg_contact_ids.get(physical_id,physical_id))
			if pointers.has(previous) and not pointers[previous].get("ssrg_ended",false):
				pointers[previous].ssrg_phase=4;pointers[previous].ssrg_ended=true;pointers[previous].ssrg_canceled=true
			# Keep a queued release alive when Android reuses its finger index
			# for another press before the next gameplay update.
			if pointers.has(id):
				ssrg_contact_serial+=1;id=ssrg_contact_serial
				while pointers.has(id):ssrg_contact_serial+=1;id=ssrg_contact_serial
			ssrg_contact_ids[physical_id]=id
		else:id=int(ssrg_contact_ids.get(physical_id,physical_id))
		if began:
			ssrg_contact_serial+=1
			pointers[id]={"start":p,"position":p,"world":touch_world,"ssrg_pending_begin":true,"ssrg_press_time":input_time,"ssrg_begin_world":touch_world,"ssrg_identity":ssrg_contact_serial}
		if pointers.has(id):
			pointers[id].position=p;pointers[id].world=touch_world
			pointers[id].ssrg_event_time=input_time
			pointers[id].ssrg_phase=4 if canceled else (0 if pointers[id].get("ssrg_pending_begin",false) else (3 if ended else 1))
			pointers[id].ssrg_ended=ended or canceled
			pointers[id].ssrg_canceled=canceled
		if ended or canceled:ssrg_contact_ids.erase(physical_id)
		# Judge the complete touch batch in the gameplay update, not halfway
		# through two crossing fingers' movement events.
		return
	if began:
		pointers[id]={"start":p,"position":p,"world":touch_world}
		# Taps anywhere on the lower highway count; the grade comes only from timing at the judgement bar.
		if ssrg_playable_run or p.y>=.35:
			var nearest: Dictionary={}; var best=(SsrgRules.good_window()+.001 if ssrg_playable_run else .231); var best_gap=INF
			# Where the finger is across the judgement bar, in world units: notes are hit by touching
			# the note itself (its drawn width), whatever lane it is in.
			var world=field.world; var touch_x=world.lane_world_x(SynkCapture.lane(p.x)); var reach=world.note_reach()
			for live_index in range(first_live_index(),live.size()):
				var entry: Dictionary=live[live_index]
				if float(entry.note.time)>song_time+(SsrgRules.good_window() if ssrg_playable_run else .23): break
				if entry.done or SynkVariants.untouched(entry.note): continue
				var n: Dictionary=entry.note
				if entry.started:
					if not ssrg_playable_run and entry.pointer==-999 and absf(touch_x-world.note_x(SynkChart.lane_at(n,song_time)))<=reach: entry.pointer=id
					continue
				var error=absf(song_time-float(n.time))
				var timing_limit=hit_good_window(str(n.kind))
				var gap=absf(touch_x-world.note_x(float(n.lane)))
				var touching=ssrg_touch_lane(touch_world,float(n.lane)) if ssrg_playable_run else gap<=reach*(1.4 if n.kind=="slide" else 1.0)
				if not touching or error>timing_limit: continue
				# Best timing wins; between notes timed alike (a chord), the one under the finger.
				if error<best-.001 or (absf(error-best)<=.001 and gap<best_gap): best=error; best_gap=gap; nearest=entry
			if nearest.is_empty() and not ssrg_playable_run and bool(extras.settings.touch_assist):
				# Touch assist: accept a touch a little beyond the note's edge when nothing else is hit.
				for live_index in range(first_live_index(),live.size()):
					var entry: Dictionary=live[live_index]
					if float(entry.note.time)>song_time+.23: break
					if entry.done or entry.started: continue
					var n: Dictionary=entry.note
					var error=absf(song_time-float(n.time))
					if error<=minf(best,extras.good_window()) and absf(touch_x-world.note_x(float(n.lane)))<=reach*1.6: best=error; nearest=entry
			if not nearest.is_empty():
				nearest.started=true; nearest.pointer=id; nearest.error=best; nearest.timing_error=song_time-float(nearest.note.time)
				if nearest.note.kind=="tap": judge(nearest,best)
				elif nearest.note.kind=="hold": judge(nearest,best,false)
				elif nearest.note.kind=="slide":
					if ssrg_playable_run: judge(nearest,best,false)
					else: field.world.spawn_hit(SynkChart.lane_at(nearest.note,song_time),"slide",0,nearest,id)
	if pointers.has(id):
		pointers[id].position=p; pointers[id].world=touch_world
	if ended:
		# Process final swipe motion before removing the finger.
		update_game()
		for live_index in range(first_live_index(),live.size()):
			var entry: Dictionary=live[live_index]
			if entry.done or entry.pointer!=id or entry.note.kind!="hold": continue
			var hold_end=float(entry.note.time)+float(entry.note.duration)
			# Letting go a little early still completes the hold; the score keeps the head's accuracy.
			var correct_lane=not ssrg_playable_run or ssrg_touch_lane(touch_world,SynkChart.lane_at(entry.note,hold_end))
			judge(entry,tail_error(entry) if not canceled and correct_lane and song_time>=hold_end-tail_grace(entry) else -1)
		for live_index in range(first_live_index(),live.size()):
			var entry: Dictionary=live[live_index]
			if entry.done or entry.pointer!=id or entry.note.kind!="slide": continue
			var end_time=float(entry.note.time)+float(entry.note.duration)
			var lane_error=absf(SynkCapture.lane(p.x)-SynkChart.lane_at(entry.note,end_time))
			var end_lanes=SSRG_SLIDE_END_LANES if ssrg_playable_run else SLIDE_END_LANES
			var end_touch=ssrg_touch_lane(touch_world,SynkChart.lane_at(entry.note,end_time)) if ssrg_playable_run else lane_error<=end_lanes and p.y>=(.25 if uses_ssrg_gameplay() else .4)
			if not canceled and end_touch and song_time>=end_time-tail_grace(entry) and song_time<=end_time+.30:
				judge(entry,absf(song_time-end_time) if ssrg_playable_run else float(entry.error))
		pointers.erase(id)
		if canceled:
			for live_index in range(first_live_index(),live.size()):
				var entry: Dictionary=live[live_index]
				if entry.pointer==id and not entry.done: judge(entry,-1)

func update_autoplay() -> void:
	for live_index in range(first_live_index(),live.size()):
		var entry: Dictionary=live[live_index]
		if float(entry.note.time)>song_time: break
		if entry.done: continue
		var n: Dictionary=entry.note
		if not entry.started and song_time>=float(n.time):
			entry.started=true
			if n.kind=="hold": judge(entry,0.0,false)
			elif n.kind=="slide":
				if ssrg_playable_run: judge(entry,0.0,false)
				else: field.world.spawn_hit(SynkChart.lane_at(n,song_time),"slide",0,entry)
			elif n.kind in ["tap","flick"]: judge(entry,0.0)
		if entry.started and not entry.done:
			if SynkVariants.own_sustain(n): variants.autoplay(entry)
			else:
				if ssrg_playable_run and n.kind in ["hold","slide"]:update_ssrg_held_ticks(entry)
				process_checkpoints(entry,0.0,true)
		if entry.started and not entry.done and song_time>=float(n.time)+float(n.duration):
			judge(entry,0.0)

# Hold and slide ends: a release this early still completes the note (20% of its length,
# between 0.2 and 0.45 s), and the end is scored by how well the head was hit, never worse
# than GREAT, so a clean start isn't lost to a slightly early lift.
const SLIDE_END_LANES = 3.5
func tail_grace(entry: Dictionary) -> float:
	if ssrg_playable_run: return SsrgRules.early_release_window()
	return clampf(float(entry.note.duration)*.2,.2,.45)*extras.scale()
func tail_error(entry: Dictionary) -> float:
	if ssrg_playable_run: return absf(song_time-float(entry.note.time)-float(entry.note.duration))
	return minf(float(entry.get("error",0.0)),extras.great_window())

func count_unstarted_tail(entry: Dictionary) -> void:
	if entry.note.kind=="hold" or (ssrg_playable_run and entry.note.kind=="slide"):
		judged+=1
		if ssrg_playable_run:
			judgment_counts.MISS+=1
			performance_samples.append({"time":float(entry.note.time)+float(entry.note.duration),"weight":0.0,"amount":1})

func prepare_ssrg_input() -> void:
	var candidates:Array=[]
	var travel=note_travel_seconds()
	for touch in pointers.values():touch.ssrg_sustain_active=false
	for i in range(first_live_index(),live.size()):
		var entry:Dictionary=live[i]
		if float(entry.note.time)>song_time+SsrgRules.HEAD_WINDOW:break
		if entry.done or SynkVariants.untouched(entry.note):continue
		var sustain=bool(entry.started) and entry.note.kind in ["hold","slide"] and SynkVariants.of(entry.note)!="pulse"
		if bool(entry.started) and SynkVariants.of(entry.note)=="pulse" and variants.next_pulse_tick(entry).is_empty():continue
		var contact_owner=ssrg_sustain_owner(entry) if sustain else int(entry.pointer)
		if sustain and pointers.has(contact_owner):pointers[contact_owner].ssrg_sustain_active=true
		var next=SsrgSustain.next_node(entry.note,int(entry.get("checks_done",0))) if sustain else {"time":float(entry.note.time),"is_end":false}
		if bool(entry.started) and SynkVariants.of(entry.note)=="pulse":next={"time":float(variants.next_pulse_tick(entry).time),"is_end":false}
		if not sustain and absf(song_time-float(next.time))>SsrgRules.HEAD_WINDOW:
			var pending_press=false
			for touch in pointers.values():
				if touch.get("ssrg_pending_begin",false) and absf(float(touch.ssrg_press_time)-float(next.time))<=SsrgRules.HEAD_WINDOW:pending_press=true;break
			if not pending_press:continue
		var channel=roundi(SynkChart.lane_at(entry.note,float(next.time))*12.0/float(SynkChart.MAX_LANE))
		var geometry=ssrg_touch_router.node_geometry(channel,float(next.time),song_time,travel,sustain)
		geometry.merge({"channel":channel,"at":float(next.time),"travel":travel,"token":str(entry.key)+":"+(str(entry.get("checks_done",0)) if sustain else "head"),"sustain":sustain,"owner":contact_owner,"eligible":absf(song_time-float(next.time))<SsrgRules.MIDDLE_WINDOW})
		candidates.append(geometry)
	for touch in pointers.values():
		var point:Vector3=touch.ssrg_begin_world if touch.get("ssrg_pending_begin",false) and not touch.get("ssrg_canceled",false) else touch.world
		touch.ssrg_ui=ssrg_ui_point(point)
		# A finger that strays off the road while it holds a middle lane keeps that lane, as in SKD.
		if not touch.get("ssrg_pending_begin",false) and int(touch.get("ssrg_channel",-1)) not in [0,1,11,12]:touch.ssrg_ui.x=point.x/field.world.SSRG_UNIT
	ssrg_touch_router.skd_rules=ssrg_playable_run   # SSRG release rules for imported songs and SYNK charts alike
	ssrg_touch_router.rail_reach=ssrg_forced_run
	ssrg_touch_router.route(pointers,candidates,ssrg_lane_count,Vector2i(Engine.get_process_frames(),roundi(song_time*1000000)))

func ssrg_sustain_owner(entry:Dictionary) -> int:
	var owner=int(entry.get("pointer",-999))
	if pointers.has(owner):return owner
	owner=int(entry.get("sustain_last_pointer",-999))
	if pointers.has(owner) and int(pointers[owner].get("ssrg_identity",0))==int(entry.get("sustain_last_identity",-1)) and not pointers[owner].get("ssrg_ended",false):return owner
	return -999

func remember_ssrg_contact(entry:Dictionary,id:int) -> void:
	if not pointers.has(id):return
	entry.sustain_last_pointer=id
	entry.sustain_last_identity=int(pointers[id].get("ssrg_identity",0))
	entry.ssrg_effect_x=float(pointers[id].world.x)

func update_ssrg_sustain(entry: Dictionary) -> void:
	# The last successful finger controls moving autoaim. The shared channel
	# winner judges nodes, at most once per channel per gameplay frame.
	var next=SsrgSustain.next_node(entry.note,int(entry.get("checks_done",0)))
	var lane=SynkChart.lane_at(entry.note,float(next.time))
	var channel=roundi(lane*12.0/float(SynkChart.MAX_LANE))
	var track=ssrg_touch_router.track(channel)
	var chosen=int(track.pointer)
	var state=int(track.state)
	var owner=int(entry.pointer)
	# Lost deliberately clears the shared track's current owner, as in SSRG.
	# Retain contact identity separately for our existing owned-tail-release path.
	if pointers.has(owner):remember_ssrg_contact(entry,owner)
	var release_owner=owner if pointers.has(owner) else int(entry.get("sustain_last_pointer",-999))
	if pointers.has(release_owner) and int(pointers[release_owner].get("ssrg_identity",0))!=int(entry.get("sustain_last_identity",0)):release_owner=-999
	var own_release=false
	if next.is_end and pointers.has(release_owner):
		var contact:Dictionary=pointers[release_owner]
		if contact.get("ssrg_ended",false):
			entry.ssrg_release_at=float(contact.get("ssrg_event_time",song_time))
			entry.ssrg_release_lane=SynkCapture.lane(contact.position.x)
			entry.ssrg_release_canceled=bool(contact.get("ssrg_canceled",false))
		var aim:Dictionary=contact.get("ssrg_aim",{})
		var aimed_here=int(contact.get("ssrg_channel",-1))==channel and bool(aim.get("sustain",false)) and int(aim.get("owner",-999))==release_owner and str(aim.get("token","")).begins_with(str(entry.key)+":")
		# ContainsTrack already resolved this owned finger through the long-note
		# rectangle. Do not reject that same aim with a narrower raw lane recheck.
		# SKD treats Canceled like Ended (UpdateInputParse 0x144290C-0x1442944; release flag 0x1445070):
		# in imported runs a cancelled owner touch can complete the end like a lift (judgement-6).
		# A finger holding the lane beside the rail from the rail itself lifts there too.
		var from_rail=bool(contact.get("ssrg_rail",false)) and int(contact.get("ssrg_channel",-1))==channel
		own_release=contact.get("ssrg_ended",false) and (ssrg_touch_lane(contact.world,lane) or aimed_here or from_rail)
		if own_release:state=SsrgSustain.TrackState.ENDED;chosen=release_owner
	var was_contact=bool(entry.get("ssrg_contact",true))
	entry.ssrg_contact=pointers.has(owner) and not pointers[owner].get("ssrg_ended",false) and (int(pointers[owner].get("ssrg_channel",-1))==channel or ssrg_touch_lane(pointers[owner].world,SynkChart.lane_at(entry.note,song_time)))
	if entry.ssrg_contact and not was_contact:field.world.ssrg_theme.resume_sustain(entry)
	var judged_at=float(pointers[release_owner].ssrg_event_time) if own_release else (float(track.get("event_time",song_time)) if state==SsrgSustain.TrackState.ENDED else song_time)
	var action=SsrgSustain.action(judged_at,float(next.time),bool(next.is_end),state,false,note_travel_seconds(),bool(entry.get("sustain_released",false)),own_release)
	if action=="miss":judge(entry,-1);return
	var gate=str(channel)+":release:"+str(release_owner) if own_release else channel
	if action!="hit" or not ssrg_touch_router.consume(gate):return
	var released=state==SsrgSustain.TrackState.ENDED
	var history=bool(entry.get("sustain_penalty",false))
	var grade=SsrgSustain.node_grade(absf(judged_at-float(next.time)),bool(next.is_end),str(entry.get("sustain_grade","GOOD")),released,history)
	entry.sustain_rate=SsrgSustain.node_rate(float(entry.get("sustain_rate",.1)),released,history)
	if released:entry.sustain_released=true
	# SKD keeps IsReleasedEvenOnce (sustain_penalty) for the rest of the chain but clears IsReleased
	# when a later node is judged on a held track (UpdateNoteJudgement 0x1443504).
	elif history:entry.sustain_released=false
	entry.pointer=-999 if state==SsrgSustain.TrackState.LOST else chosen
	set_ssrg_long_touch(entry,int(entry.pointer))
	if pointers.has(chosen):remember_ssrg_contact(entry,chosen)
	if next.is_end:
		judge(entry,absf(judged_at-float(next.time)),true,grade)
		return
	entry.checks_done=int(entry.get("checks_done",0))+1
	pass_checkpoint(entry,lane,absf(song_time-float(next.time)),grade)

func advance_ssrg_sustain(entry:Dictionary) -> void:
	update_ssrg_held_ticks(entry)
	# Source UpdateViewNotes sweeps linked Note objects. A newly eligible next
	# channel can judge in this update; a consumed channel still stops the sweep.
	var remaining=entry.note.get("checkpoints",[]).size()-int(entry.get("checks_done",0))+1
	for step in maxi(1,remaining):
		var previous=int(entry.get("checks_done",0))
		update_ssrg_sustain(entry)
		if entry.done or int(entry.get("checks_done",0))==previous:break
		# Source UpdateViewNotes immediately exposes the next linked node after
		# a successful crossing. Re-route the same physical contacts without
		# clearing this frame's consumed-channel gates.
		prepare_ssrg_input()

func update_ssrg_held_ticks(entry:Dictionary) -> void:
	var previous=float(entry.get("ssrg_tick_at",song_time))
	entry.ssrg_tick_at=song_time
	if not auto_play:
		# SKD UpdateLongTouch (0x14437C4, loop 0x1443834-0x14438A4) credits a chain while ANY touch sits
		# on a BEGAN/MOVED/HELD track, not only the chain's own finger, and does not skip special notes
		# (judgement-7). Imported ticks award nothing, so this only keeps the credit timing as in SKD.
		if not ssrg_touch_on_active_track():return
	# Native ComboDivision is seconds-per-beat / 6. Keep fractional credit
	# per chain; these sustain ticks add combo/score, not new judgment grades.
	var division=60.0/maxf(1,chart_bpm())/6.0
	var credit=float(entry.get("ssrg_tick_credit",0.0))+maxf(0,song_time-previous)/division
	if credit<=1.0:entry.ssrg_tick_credit=credit;return
	var count=floori(credit);entry.ssrg_tick_credit=credit-count
	# SKD UpdateViewNotes gates ComboCount, ScoreData.AddScore and CalcLifeAndFeverState on Note.IsFirst
	# ([sp+0x2c] from Note+0x4D at 0x14404E8), which Note.SetJudgement clears (0x2455124) on the note's
	# first judgement. A held chain's ticks therefore add no combo, score, fever or life in SKD: combo
	# grows only from judged nodes (each slide connector is judged on its own). The tick credit is kept
	# so the timing stays as SKD's ComboDivision, but nothing is awarded for it. SYNK's own charts
	# follow SSRG here too: holding adds no combo or score.

# SKD UpdateLongTouch's touch test: some touch's channel (autoaim, else origin) is BEGAN/MOVED/HELD.
func ssrg_touch_on_active_track() -> bool:
	for touch in pointers.values():
		var channel=int(touch.get("ssrg_channel",-1))
		if channel>=0 and ssrg_touch_router.track(channel).state in [SsrgSustain.TrackState.BEGAN,SsrgSustain.TrackState.MOVED,SsrgSustain.TrackState.HELD]:return true
	return false

# SKD LongNoteInfo.Touch: the touch on the track that judged the chain's last node (null on a LOST track).
func set_ssrg_long_touch(entry:Dictionary,id:int) -> void:
	entry.ssrg_long_touch=id if pointers.has(id) else -999
	entry.ssrg_long_identity=int(pointers[id].get("ssrg_identity",0)) if pointers.has(id) else -1

# judgement-2 (imported runs). SKD UpdateGame, after UpdateInput (0x1445068-0x1445084 and
# 0x14450A8-0x14450C4): when the owning touch of LongL/LongR is Ended or Canceled, LongNoteInfo gets
# IsReleased and IsReleasedEvenOnce (strh 0x101 at +0x2E). IsReleasedEvenOnce is never cleared, so a
# chain grabbed again mid-way is GOOD at rate 0.1 from then on (UpdateNoteJudgement 0x14434E0-0x14435BC).
func flag_ssrg_released_chains() -> void:
	for entry in ssrg_long_chains:
		if entry.done:continue
		var id=int(entry.get("ssrg_long_touch",-999))
		if not pointers.has(id) or int(pointers[id].get("ssrg_identity",0))!=int(entry.get("ssrg_long_identity",-1)):continue
		if pointers[id].get("ssrg_ended",false):entry.sustain_released=true;entry.sustain_penalty=true
	ssrg_long_chains.clear()

# SKD UpdateViewNotes 0x144059C-0x14405BC / 0x14410EC: LongL then LongR take the first two started,
# successfully judged long chains, but only in a frame where UpdateLongTouch found a touch on an
# active track (it returns -1 otherwise). Chains are taken in chart order of their heads.
func track_ssrg_long_chains() -> void:
	ssrg_long_chains.clear()
	if not ssrg_touch_on_active_track():return
	for i in range(first_live_index(),live.size()):
		var entry:Dictionary=live[i]
		if float(entry.note.time)>song_time:break
		if entry.done or not entry.started or not entry.get("note_hit",false) or entry.note.kind not in ["hold","slide"]:continue
		ssrg_long_chains.append(entry)
		if ssrg_long_chains.size()==2:break

# SKD Bomb (SpecialType 2) and items (Note.GetItemLevel 0x2454FDC > 0: ItemLv1 3, ItemLv2 4).
# CollectEvent (0) and Superstar (1) judge like ordinary notes.
const SKD_ITEM_MIN_RATE = .1
func ssrg_skd_item(note:Dictionary) -> bool:
	return int(note.get("ssrg_special",-1)) in [2,3,4]

# judgement-4 (imported runs). SKD UpdateViewNotes 0x143FFC0-0x1440060: an untouched Bomb or item is
# judged S-PERFECT (SetJudgement rate 0, judge 3) once SecCali + 0.1 x SEC_JUDGEMENT_REAR < sec,
# i.e. 20 ms after its time. It counts a combo and score like a hit; no touch timing is recorded.
func auto_judge_ssrg_specials() -> void:
	var after=SKD_ITEM_MIN_RATE*SsrgRules.HEAD_WINDOW
	for i in range(first_live_index(),live.size()):
		var entry:Dictionary=live[i]
		if float(entry.note.time)+after>=song_time:break
		if entry.done or entry.started or not ssrg_skd_item(entry.note):continue
		entry.started=true;entry.pointer=-999;entry.error=0.0;entry.timing_logged=true
		judge(entry,0.0,entry.note.kind not in ["hold","slide"],"PERFECT")

func process_ssrg_press_events() -> void:
	var imported=ssrg_playable_run   # SKD's press rules for SYNK charts too
	var presses:Array=[]
	for id in pointers:
		var touch:Dictionary=pointers[id]
		if touch.get("ssrg_pending_begin",false) and not touch.get("ssrg_canceled",false) and not touch.get("ssrg_head_consumed",false):
			presses.append({"id":id,"at":float(touch.ssrg_press_time),"order":presses.size()})
	presses.sort_custom(func(a,b):return a.at<b.at if a.at!=b.at else a.order<b.order)
	for press in presses:
		var touch:Dictionary=pointers[press.id]
		touch.ssrg_head_consumed=true
		var channel=int(touch.get("ssrg_channel",-1))
		if channel<0:continue
		# A pulse hold on this channel takes the press as its next tick.
		if variants.take_pulse_press(channel,float(press.at),int(press.id)):ssrg_touch_router.consume(channel);continue
		var best:Dictionary={};var best_error=INF
		for i in range(first_live_index(),live.size()):
			var entry:Dictionary=live[i]
			if float(entry.note.time)>float(press.at)+SsrgRules.HEAD_WINDOW:break
			if entry.done or entry.started or SynkVariants.untouched(entry.note) or roundi(float(entry.note.lane)*12.0/float(SynkChart.MAX_LANE))!=channel:continue
			var error=absf(float(press.at)-float(entry.note.time))
			if error>SsrgRules.good_window():continue
			if imported:
				# SKD UpdateNoteJudgement 0x1443460-0x1443490: a Bomb or item takes a touch only at rate
				# >= 0.1; otherwise it returns without consuming the channel (judgement-4).
				if ssrg_skd_item(entry.note) and SsrgRules.rate(error)<SKD_ITEM_MIN_RATE:continue
				# SKD UpdateViewNotes walks the notes in order; the first one with rate > 0 takes the
				# press and consumes the channel (0x1443304-0x1443324, 0x1443578) (judgement-3).
				best_error=error;best=entry;break
			if error<best_error:best_error=error;best=entry
		if best.is_empty():continue
		best.started=true;best.pointer=int(press.id);best.error=best_error;best.timing_error=float(press.at)-float(best.note.time)
		ssrg_touch_router.consume(channel)
		# A flick is judged once the finger swipes the arrow's way (update_game), not on the press.
		if best.note.kind=="flick": continue
		judge(best,best_error,best.note.kind not in ["hold","slide"])

# --- Flick judging -----------------------------------------------------------------------
# A flick is an upward swipe. It is meant to be easy to make with a thumb and playable in
# fast runs, so:
#   - a short swipe counts (FLICK_DISTANCE of the screen height), at up to 45 degrees;
#   - a finger that lifts early still scores if it was clearly going up;
#   - a finger that stays down can hit the next flick by swiping again, or by simply
#     carrying on upward, without a new press;
#   - a flick that was pressed on time but never swiped is a GOOD, not a miss.
const FLICK_DISTANCE = .03        # upward travel that makes a flick, as a share of the screen height
const FLICK_SLOPE = 1.0           # upward travel must be at least this many times the sideways travel
const FLICK_LIFT_DISTANCE = .012  # ... and what is enough when the finger has already lifted
const FLICK_LIFT_SLOPE = .6
const FLICK_STROKE_AGE = .18      # seconds a stroke has to cover FLICK_DISTANCE in (a drift is not a flick)
const FLICK_SWEEP_EARLY = .09     # a finger already swiping may take a flick this long before its time
# Each finger remembers where its current upward stroke began: the lowest point it has been
# at lately. Moving down, or dawdling, starts a new stroke.
func track_flick_strokes() -> void:
	for id in pointers:
		var p: Dictionary = pointers[id]
		var mark: Dictionary = p.get("flick_mark", {})
		if mark.is_empty() or p.position.y > mark.at.y or song_time - float(mark.time) > FLICK_STROKE_AGE:
			p.flick_mark = {"at": p.position, "time": song_time}
func flick_stroke_done(p: Dictionary) -> bool:
	var mark: Dictionary = p.get("flick_mark", {})
	if mark.is_empty(): return false
	var up: float = mark.at.y - p.position.y
	return up >= FLICK_DISTANCE and up > absf(p.position.x - mark.at.x) * FLICK_SLOPE
# Whether a finger is over this lane or the one beside it.
func flick_finger_near(p: Dictionary, lane: float) -> bool:
	if not ssrg_playable_run: return absf(SynkCapture.lane(p.position.x) - lane) <= 1.2
	var press: Vector3 = p.get("ssrg_begin_world", p.world)
	var point = Vector3(p.world.x, press.y, press.z)
	for near in [lane, lane - 1.0, lane + 1.0]:
		if near >= 0 and near <= SynkChart.MAX_LANE and ssrg_touch_lane(point, near): return true
	return false
# A finger already on the screen that has just made an upward stroke at this flick.
func flick_sweeper(n: Dictionary) -> int:
	for id in pointers:
		var p: Dictionary = pointers[id]
		if p.get("ssrg_ended", false) or p.get("ssrg_canceled", false): continue
		if flick_stroke_done(p) and flick_finger_near(p, float(n.lane)): return int(id)
	return -1

func update_game() -> void:
	track_flick_strokes()
	var imported=ssrg_playable_run   # SKD's judging rules for SYNK charts too
	if ssrg_playable_run:
		prepare_ssrg_input()
		# SYNK charts follow SSRG's long-note release rule too: once a hold or slide's finger lets go,
		# the rest of that chain is GOOD.
		flag_ssrg_released_chains()
		if imported:
			auto_judge_ssrg_specials()
		process_ssrg_press_events()
	var head_targets:Dictionary={}
	if ssrg_playable_run:
		# Prefer the note nearest the recorded press, not an older note whose
		# wide late window happens to precede it in a dense section.
		for i in range(first_live_index(),live.size()):
			var candidate:Dictionary=live[i]
			if float(candidate.note.time)>song_time+SsrgRules.HEAD_WINDOW:break
			if candidate.done or candidate.started:continue
			var channel=roundi(float(candidate.note.lane)*12.0/float(SynkChart.MAX_LANE))
			var track=ssrg_touch_router.track(channel)
			var eligible=candidate.note.kind in ["hold","slide"] and track.state==SsrgSustain.TrackState.MOVED
			if not eligible:continue
			var at=float(track.get("event_time",song_time)) if track.state==SsrgSustain.TrackState.BEGAN else song_time
			var error=absf(at-float(candidate.note.time))
			if error>SsrgRules.good_window():continue
			if imported and ssrg_skd_item(candidate.note) and SsrgRules.rate(error)<SKD_ITEM_MIN_RATE:continue
			# Imported songs: SKD's first note in order wins (judgement-3); SYNK's charts keep the nearest.
			if not head_targets.has(channel) or (not imported and error<float(head_targets[channel].error)):head_targets[channel]={"key":candidate.key,"error":error}
	for i in range(pending_end_hits.size()-1,-1,-1):
		var pending: Dictionary=pending_end_hits[i]
		if song_time<float(pending.at): continue
		field.world.spawn_hit(SynkChart.lane_at(pending.note,float(pending.at)),"slide")
		pending_end_hits.remove_at(i)
	for live_index in range(first_live_index(),live.size()):
		var entry: Dictionary=live[live_index]
		if float(entry.note.time)>song_time+(SsrgRules.good_window() if ssrg_playable_run else .23): break
		if entry.done: continue
		var n: Dictionary=entry.note
		if not entry.started:
			# Tilt notes are hit by tilting the phone, never by a touch.
			if variants.update_tilt(entry): continue
			# Chains and sweeps: a finger that is down and swiping takes this flick without a new press.
			if n.kind=="flick" and not n.has("flick_dir") and not auto_play and song_time>=float(n.time)-FLICK_SWEEP_EARLY and song_time<=float(n.time)+hit_good_window("flick"):
				var sweeper=flick_sweeper(n)
				if sweeper>=0:
					entry.started=true;entry.pointer=sweeper;entry.error=absf(song_time-float(n.time));entry.timing_error=song_time-float(n.time)
					pointers[sweeper].flick_mark={"at":pointers[sweeper].position,"time":song_time}
					judge(entry,float(entry.error))
					continue
			if ssrg_playable_run:
				var channel=roundi(float(n.lane)*12.0/float(SynkChart.MAX_LANE))
				var track=ssrg_touch_router.track(channel)
				var eligible=n.kind in ["hold","slide"] and track.state==SsrgSustain.TrackState.MOVED
				var judged_at=float(track.get("event_time",song_time)) if track.state==SsrgSustain.TrackState.BEGAN else song_time
				var error=absf(judged_at-float(n.time))
				if eligible and error<=SsrgRules.good_window() and head_targets.get(channel,{}).get("key","")==entry.key and ssrg_touch_router.consume(channel):
					entry.started=true;entry.pointer=int(track.pointer);entry.error=error;entry.timing_error=judged_at-float(n.time)
					judge(entry,error,n.kind not in ["hold","slide"])
					continue
			# Android can deliver an on-time touch after the gameplay frame has crossed
			# the note. Keep SKD's grade thresholds, but do not retire an unresolved tap
			# or flick before its complete judgment window has elapsed.
			var auto_miss_delay=SsrgRules.good_window() if ssrg_playable_run and n.kind in ["tap","flick"] else hit_good_window(str(n.kind))
			# Positive touch sync stamps a delayed event earlier. Give the input queue the
			# same allowance so a valid calibrated press cannot lose a race to auto-miss.
			if ssrg_playable_run: auto_miss_delay+=maxf(run_touch_sync_ms(),0.0)/1000.0
			if song_time>=float(n.time)+auto_miss_delay:
				judge(entry,-1)
				count_unstarted_tail(entry)
			continue
		if entry.pointer==-999 and resume_grace>0: continue
		if variants.update_started(entry): continue
		if ssrg_playable_run and n.kind in ["hold","slide"]:
			advance_ssrg_sustain(entry);continue
		if not pointers.has(entry.pointer):
			# A flick that was pressed on time but whose finger is gone before it swiped is a GOOD.
			if n.kind=="flick" and not auto_play: judge(entry,float(entry.error),true,"GOOD")
			else: judge(entry,-1)
			continue
		var p: Dictionary=pointers[entry.pointer]
		if n.kind=="flick":
			var displacement: Vector2=p.position-p.start
			# Flicks are up-only and must be a hard upward flick: a clear upward move that
			# clearly dominates any sideways motion. A left/right (or shallow diagonal) swipe
			# does not register.
			var up: float = -displacement.y
			var lifted: bool = ssrg_playable_run and p.get("ssrg_ended",false)
			var swiped: bool = up>=FLICK_DISTANCE and up>absf(displacement.x)*FLICK_SLOPE
			# A quick flick often leaves the screen before it has gone far: going clearly up is enough.
			if not swiped and lifted: swiped = up>=FLICK_LIFT_DISTANCE and up>absf(displacement.x)*FLICK_LIFT_SLOPE
			# Directional flicks go their arrow's way instead.
			if n.has("flick_dir"): swiped = SynkVariants.flick_swiped(displacement,str(n.flick_dir),lifted)
			# ... and a clear swipe the wrong way is a miss.
			if n.has("flick_dir") and not swiped and displacement.length()>=FLICK_DISTANCE*1.5:
				judge(entry,-1); continue
			if swiped:
				# The next flick needs a stroke of its own.
				p.flick_mark={"at":p.position,"time":song_time}
				judge(entry,float(entry.error))
			elif lifted or song_time>float(n.time)+(hit_good_window("flick") if ssrg_playable_run else extras.good_window()):
				# Pressed on time, never swiped: a GOOD rather than a miss.
				judge(entry,float(entry.error),true,"GOOD")
		elif n.kind in ["hold","slide"] and not process_checkpoints(entry,SynkCapture.lane(p.position.x),false):
			continue
		elif n.kind=="slide":
			var end_time=float(n.time)+float(n.duration)
			if song_time>=end_time-(0.0 if ssrg_playable_run else .045):
				var lane_error=absf(SynkCapture.lane(p.position.x)-SynkChart.lane_at(n,end_time))
				var end_lanes=SSRG_SLIDE_END_LANES if ssrg_playable_run else SLIDE_END_LANES
				var end_touch=ssrg_touch_lane(p.world,SynkChart.lane_at(n,end_time)) if ssrg_playable_run else lane_error<=end_lanes and p.position.y>=(.25 if uses_ssrg_gameplay() else .4)
				if end_touch: judge(entry,tail_error(entry))
				elif song_time>end_time+.30: judge(entry,-1)
		elif n.kind=="hold":
			var hold_end=float(n.time)+float(n.duration)
			if song_time>=hold_end-(0.0 if ssrg_playable_run else .045):
				if not ssrg_playable_run or ssrg_touch_lane(p.world,SynkChart.lane_at(n,hold_end)): judge(entry,tail_error(entry))
				elif song_time>hold_end+SsrgRules.good_window():judge(entry,-1)

	if ssrg_playable_run:track_ssrg_long_chains()
	if ssrg_playable_run:
		for id in pointers.keys():
			var touch:Dictionary=pointers[id]
			if touch.get("ssrg_ended",false):
				if touch.get("ssrg_pending_begin",false):ssrg_touch_router.parse(int(id),touch,int(touch.get("ssrg_channel",-1)),4 if touch.get("ssrg_canceled",false) else 3)
				for entry in live:
					if not entry.done and entry.get("pointer",-999)==id:entry.pointer=-999;entry.ssrg_contact=false
				pointers.erase(id)
			else:touch.ssrg_phase=2;touch.ssrg_pending_begin=false

func judge(entry: Dictionary,error: float,complete: bool = true,source_grade: String = "",effects:bool = true) -> void:
	if variants.judge_bonus(entry,error): return
	var grade=source_grade if not source_grade.is_empty() else (SsrgRules.grade(error) if ssrg_playable_run else ("MISS" if error<0 else ("PERFECT" if error<=extras.perfect_window() else ("GREAT" if error<=extras.great_window() else "GOOD"))))
	if grade=="MISS": error=-1
	# Note heads judged on timing only (no forced grade): the optional x-axis check can lower S.PERFECT.
	if source_grade.is_empty() and error>=0: grade=ssrg_x_judged_grade(entry,grade)
	if OS.is_debug_build() and ssrg_playable_run and error<0 and entry.note.kind=="slide":
		var next=SsrgSustain.next_node(entry.note,int(entry.get("checks_done",0)))
		print("SSRG_SLIDE_MISS ",JSON.stringify({"time":song_time,"head":entry.note.time,"started":entry.started,"next":next.time,"end":next.is_end,"checks_done":entry.get("checks_done",0),"owner":entry.pointer,"last_owner":entry.get("sustain_last_pointer",-999),"release_at":entry.get("ssrg_release_at",-1),"release_lane":entry.get("ssrg_release_lane",-1),"release_canceled":entry.get("ssrg_release_canceled",false),"contacts":pointers.size()}))
	var at=float(entry.note.time)
	if (entry.note.kind=="hold" or (ssrg_playable_run and entry.note.kind=="slide")) and entry.get("note_hit",false): at=minf(song_time,float(entry.note.time)+float(entry.note.duration))
	performance_samples.append({"time":at,"weight":0.0 if error<0 else (1.0 if grade=="PERFECT" else (.8 if grade=="GREAT" else .5)),"amount":1})
	if error>=0:
		entry.note_hit=true
		if ssrg_playable_run and entry.note.kind in ["hold","slide"]:
			remember_ssrg_contact(entry,int(entry.pointer))
			if not complete:set_ssrg_long_touch(entry,int(entry.pointer))
		if not complete and field.world.notes.has(str(entry.key)): field.world.notes[str(entry.key)].head_hit=true
	if error<0: timing_label.text=""
	if error>=0 and not auto_play and not entry.get("timing_logged",false):
		entry.timing_logged=true
		var ms=float(entry.get("timing_error",song_time-float(entry.note.time)))*1000
		timing_samples.append({"time":float(entry.note.time),"ms":ms})
		timing_label.text="ON TIME" if absf(ms)<=10 else ("EARLY %d ms" if ms<0 else "LATE %d ms") % roundi(absf(ms))
		timing_label.add_theme_color_override("font_color",Color("65dcff") if ms<0 else Color("ff82d2"))
	var end_at=float(entry.note.time)+float(entry.note.duration)
	if ssrg_playable_run and error>=0 and complete and entry.note.kind in ["hold","slide"]:
		# SKD keeps lighting a finger still held on the scored end until that note has slid just past the line
		# (Note.End at Pos01 1.025).
		entry.ssrg_effect_until=end_at+.025*note_travel_seconds()
	# An early lift completes a slide before its end reaches the line; flashing then would land
	# on the head's flash, so the end flashes on its own puck when it gets there.
	if effects and ssrg_playable_run and error>=0 and complete and entry.note.kind in ["hold","slide"] and not entry.note.has("ssrg_special"):
		field.world.ssrg_theme.node_hit(entry,SynkChart.lane_at(entry.note,end_at))
	elif effects and error>=0 and complete and entry.note.kind=="slide" and song_time<end_at: pending_end_hits.append({"at":end_at,"note":entry.note})
	elif effects and error>=0 and SynkVariants.untouched(entry.note): pass   # a tilt note bursts beside the road (tilt_note_overlay.gd)
	elif effects and error>=0: field.world.spawn_hit(SynkChart.lane_at(entry.note,song_time),("special" if ssrg_playable_run and entry.note.has("ssrg_special") else str(entry.note.kind)),int(entry.note.direction),entry if entry.note.kind in ["hold","slide"] and not complete else {},int(entry.get("pointer",-999)))
	elif effects: field.world.shake_on_miss()
	if error<0 and entry.note.kind in ["slide","hold"]:
		entry.missed_at=song_time
		entry.missed_visual_time=field.world.render_time()
	judgement_kind = str(entry.note.kind)
	entry.done=complete; judged+=1; flash=1; flash_lane=roundi(SynkChart.lane_at(entry.note,song_time))
	# Energy is a performance gauge only: hits refill it, misses drain it, the song never fails.
	if error<0: judgement="MISS"; combo=0; combo_pulse=0; forfeit_checkpoints(entry); score_panel.energy=maxf(0,score_panel.energy-.08)
	else:
		combo+=1; combo_pulse=1.0; max_combo=maxi(combo,max_combo)
		score_panel.energy=minf(1,score_panel.energy+(.02 if grade=="PERFECT" else (.012 if grade=="GREAT" else .004)))
		if grade=="PERFECT": judgement="PERFECT"; earned+=1
		elif grade=="GREAT": judgement="GREAT"; earned+=.8
		else: judgement="GOOD"; earned+=.5
	judgment_counts[judgement]+=1
	if ssrg_playable_run and error>=0 and not complete:
		entry.sustain_grade=judgement;entry.sustain_rate=SsrgRules.rate(error);entry.ssrg_contact=true;entry.ssrg_tick_at=song_time
		# A head the x-axis option lowered to PERFECT carries a PERFECT rate into its long note.
		if judgement=="GREAT" and entry.sustain_rate>=SsrgRules.SUPER_PERFECT_RATE: entry.sustain_rate=SsrgRules.SUPER_PERFECT_RATE-.001
	if error>=0:
		add_points(judgement)
		if stage_intro and stage_intro.play_cover:stage_intro.play_cover.on_note_hit(judgement)
	if ssrg_playable_run and ssrg_presentation and (effects or judgement!="MISS"):ssrg_presentation.judged(judgement,entry.note)
	if effects and extras: extras.on_judged(entry,judgement,combo)
	# A note marked "go wild" in the editor sets the stage off when it is hit (once per note).
	if effects and judgement!="MISS" and SynkWildScenes.of(entry.note)!="" and not entry.get("wild_fired",false):
		entry.wild_fired=true; field.world.go_wild(SynkWildScenes.of(entry.note),float(entry.note.lane),entry)
	variants.after_judged(entry,judgement)
	if effects and ssrg_playable_run and ssrg_presentation and judgement=="MISS" and ssrg_presentation.life<=0 and not run_health_disabled() and not practice.active and not editor_test:ssrg_game_over()

func ssrg_game_over() -> void:
	if run_health_disabled() or ssrg_failed or finishing or mode!="play":return
	ssrg_failed=true;audio.stream_paused=true;pointers.clear();ssrg_touch_router.reset();ssrg_contact_ids.clear()
	paused_mode="play";set_mode("paused",false)
	# audio-4: SKD ShowGameOverPopup (0x1438878) plays the Game_Over voice only with a member voice card
	# (VoiceControl.IsVoiceUse); SYNK has none, so its fallback INGAME_SFX.GAMEOVER (PlaySfx(9) at 0x1438958) plays.
	if ssrg_imported_run(): SkdAudio.play(self,"gameover")

func _audio_finished() -> void:
	if mode=="record": stop_take()
	elif mode=="play":
		if song_sync and song_sync.active: song_sync.restart(); return
		if practice.finish_round(): return
		# Test from here ends back in the editor, with no results screen.
		if recorder_test.active: recorder_test.finished(); return
		if editor_test: back_to_editor(); return
		# Resolve an eligible final hold/slide tail at terminal chart time before
		# unresolved notes are converted to misses and the result is frozen.
		if ssrg_playable_run and not ssrg_failed:update_game()
		for entry in live:
			if not entry.done:
				judge(entry,-1)
				if not entry.started: count_unstarted_tail(entry)
		var ssrg_result:Dictionary={};var final_rave_delay=0.0
		if ssrg_playable_run and ssrg_presentation:
			# The 3 s wait shows the rave bonus landing; SYNK mode draws no rave, so it goes straight on.
			if ssrg_presentation.score_rules.current_pending_bonus()>0 and ssrg_presentation.rave_enabled():final_rave_delay=3.0
			score=ssrg_presentation.score_rules.settle()
			ssrg_result=ssrg_presentation.score_rules.result_snapshot()
		var chart_key=(str(song.id)+JSON.stringify(live.map(func(e):return e.note))).sha256_text()
		if ssrg_playable_run:chart_key+="|ssrg-score-v2"
		var previous_best=int(prefs.get_value("scores",chart_key,0))
		var best=previous_best
		if not auto_play and not practice.active:
			best=maxi(score,best); prefs.set_value("scores",chart_key,best); prefs.save("user://preferences.cfg")
			if score>=previous_best:
				prefs.set_value("score_ranks",chart_key,rank_name()); prefs.save("user://preferences.cfg")
		var coins_earned=pay_for_song()
		var stats: Dictionary={}
		if extras:
			if not auto_play and not practice.active and not extras.replaying: stats=extras.record_result(chart_key,judgment_counts,live.size())
			else: stats=extras.stats_for(chart_key)
			extras.finish_run()
		var tinted=song.id!="eclipse" and not has_custom_cover(str(song.id))
		begin_finish({"stats":stats,"coins":coins_earned,"replay":extras and extras.has_replay() and not auto_play,"mods":extras.mods_text() if extras else "","cover":cover_texture_for_id(str(song.id)),"tint":cover_tint_for_id(str(song.id)) if tinted else Color.WHITE,
			"title":str(song.title),"details":intro_details(),"rank":rank_name(),"score":score,"accuracy":accuracy(),"max_combo":max_combo,
			"counts":judgment_counts.duplicate(),"best":best,"previous_best":previous_best,"new_best":not auto_play and not practice.active and score>previous_best,"auto_play":auto_play,"practice":practice.active,"timing":timing_samples.duplicate(true),
			"song_id":str(song.id),"artist":str(song.artist) if str(song.get("artist","")).strip_edges()!="" else album_name(song),"difficulty":preload("res://scripts/chart_levels.gd").label(features.current_variant),"bpm":chart_bpm(),"notes_total":live.size(),"notes_hit":live.filter(func(e): return bool(e.get("note_hit",false))).size(),
			"performance":performance_samples.duplicate(true),"range_start":play_range.x,"range_end":minf(length(),play_range.y),
			"plain_score":int(ssrg_result.get("plain_score",score)),"rave_bonus":int(ssrg_result.get("rave_bonus",0)),"final_life":float(ssrg_presentation.life) if ssrg_playable_run and ssrg_presentation else 100.0,"final_fever":int(ssrg_presentation.state) if ssrg_playable_run and ssrg_presentation else 0,"final_rave_delay":final_rave_delay})
	elif mode=="editor":
		if recorder.reviewing_audio: recorder.stop_preview(); refresh_transport()
		elif loop_enabled and loop_b>loop_a+.1: audio.play(loop_a); cursor=loop_a
		else: cursor=length(); refresh_transport()

# The finish: gameplay stops, the HUD fades, the camera pulls back and the finish overlay
# carries the combo counter to the middle; the results screen then takes over beneath it.
func begin_finish(results: Dictionary) -> void:
	if finishing: return
	# SSRG mode keeps SYNK's own results screen; its retry starts the SYNK song again.
	results["ssrg"]=ssrg_playable_run and not ssrg_forced_run
	results["ssrg_lane_count"]=ssrg_lane_count
	results["ssrg_style"]=ssrg_playable_previous_style
	pending_results=results
	finishing=true; finish_elapsed=-float(results.get("final_rave_delay",0.0))
	audio.stop(); pointers.clear()
	field.world.clear_notes(); field.world.clear_hit_effects()
	if results.ssrg:
		# flow-2: SKD's OnEnd shows no combo or banner overlay. A pending rave bonus is applied (the score
		# counts up via RenderTopView), PlayRaveComplete plays and HideTopRaveBonus takes the readout down
		# during the 3 s wait; then OnClose fades to black over 0.5 s and the result follows.
		if float(results.get("final_rave_delay",0.0))>0 and ssrg_presentation: ssrg_presentation.skd_hud.end_rave()
		return
	# The cover goes on from where it is on the stage; the results screen lends its background at once.
	var stage_cover=stage_intro.play_cover
	var at:Rect2=stage_cover.target_rect(); var to_overlay=finish_overlay.get_global_transform_with_canvas().affine_inverse()*stage_cover.get_global_transform_with_canvas()
	var shown=stage_cover.art.texture!=null and stage_cover.song_id==str(song.id)
	var art:Texture2D=stage_cover.art.texture if shown else results.get("cover",ECLIPSE_COVER)
	var tint:Color=stage_cover.art.self_modulate if shown else results.get("tint",Color.WHITE)
	finish_overlay.begin(to_overlay*at,art,tint,combo,max_combo,finish_overlay.banner_for(judgment_counts,auto_play),field.world.colors[0],float(results.get("final_rave_delay",0.0)))
	results_screen.prepare(str(results.get("song_id",song.id)))
	if finish_overlay.praise: UiSound.play(self,"bonus")

func advance_finish(delta: float) -> void:
	finish_elapsed+=delta
	if pending_results.get("ssrg",false):
		# The stage stays as it is under OnClose's black fade (drawn by ssrg_skd_flow.gd).
		if finish_elapsed>=SKD_FINISH_FADE and mode=="play": show_pending_results()
		return
	# The stage gives way to the song's blurred cover; it is never faded to black.
	finish_overlay.advance(delta)
	results_screen.show_background(finish_overlay.background())
	field.modulate.a=1.0-.5*clampf(finish_elapsed/.7,0,1)
	if finish_overlay.elapsed>=finish_overlay.results_at and mode=="play": show_pending_results()

func show_pending_results() -> void:
	# The album art flies from its gameplay spot onto the results cover (measured before play ends).
	var imported_result=pending_results.get("ssrg",false)
	# An imported song arrives from black (flow-2), so its cover has nothing to fly from.
	if not imported_result: preload("res://scripts/cover_flight.gd").fly(self,results_screen.card,finish_overlay)
	# No dissolve: SKD's result opens at once (ResultScene.OnOpen: Fade.Close() with no duration), and
	# SYNK's background is already there.
	set_mode("results",false)
	if pending_results.get("ssrg",false):ssrg_screens.show_results(pending_results)
	else:results_screen.show_results(pending_results)
	# The new results card owns its typography after the finish transition.
	finish_overlay.stop()


func build_studio() -> void:
	studio=Panel.new(); studio.set_script(load("res://scripts/chart_editor.gd")); studio.game=self; studio.theme=preload("res://scripts/game_theme.gd").arcade()
	rect(studio,ui,0,0,1,1)
	picker=FileDialog.new(); add_child(picker); picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE; picker.access=FileDialog.ACCESS_FILESYSTEM; picker.use_native_dialog=true
	picker.filters=PackedStringArray(["*.mp3,*.wav,*.ogg;Audio;audio/mpeg,audio/wav,audio/ogg"]); picker.file_selected.connect(import_audio)
	refresh_library()

func open_editor() -> void:
	stop_audition()
	if not document.dirty and document.notes.is_empty(): document.load_notes(baseline_notes())
	set_mode("library")

func delete_chart(id: String) -> void:
	library.delete_chart(id)
	if song_metadata.has(id):
		song_metadata[id].has_chart=false; song_metadata[id].notes=[]; song_metadata[id].note_count=0
	if str(song.id)==id and features.current_variant=="original":
		features.load_variant()
	tell("Chart deleted.")
	chart_library.refresh(); lobby.refresh()

func delete_song(id: String) -> void:
	if id=="eclipse": return
	if str(song.id)==id:
		# Leave the deleted song first; unsaved edits to it go with it.
		document.dirty=false; select_song(0)
	if library.delete_song(id)!=OK: tell("Could not delete this song."); return
	song_metadata.erase(id); song_cover_textures.erase(id)
	tell("Song deleted.")
	chart_library.refresh(); lobby.refresh()

func open_chart(index: int) -> void:
	if select_song(index,true):
		set_mode("editor")
	elif loading_song_index==index: chart_library.set_message("Loading audio and chart information…")

func close_editor() -> void:
	stop_audition()
	if document.dirty:
		if features.autosave()!=OK: tell("Could not store the draft. SAVE before leaving."); return
		document.dirty=false
	set_mode("library")

func tell(message: String,kind: String="auto") -> void:
	# Keep the last message available to chart operations without duplicate inline UI.
	if status: status.text=message; status.hide()
	if toast_layer: toast_layer.notify(message,kind)

func refresh_library() -> void:
	if chart_library: chart_library.refresh()

func choose_audio() -> void:
	if document.dirty:
		save_editor()
		if document.dirty: return
	stop_audition()
	if NativeFilePicker.open(false,func(paths): import_audio(paths[0])): return
	if OS.get_name()=="iOS":
		picker.access=FileDialog.ACCESS_USERDATA; picker.current_dir="user://"
		tell("In the Files app, copy music into On My iPhone → SYNK, then choose it here.")
	picker.popup_centered_ratio(.8)

func cover_path(id: String) -> String:
	return "user://covers/"+id+".png"

func has_custom_cover(id: String) -> bool:
	return FileAccess.file_exists(cover_path(id))

func cover_texture_for_id(id: String) -> Texture2D:
	if id=="eclipse" and not has_custom_cover(id): return ECLIPSE_COVER
	if song_cover_textures.has(id): return song_cover_textures[id]
	# A saved cover can be shown before the song's details finish loading.
	if has_custom_cover(id):
		var image=Image.new()
		if image.load(ProjectSettings.globalize_path(cover_path(id)))==OK:
			song_cover_textures[id]=ImageTexture.create_from_image(image)
			return song_cover_textures[id]
	return CUSTOM_COVER

func cover_tint_for_id(id: String) -> Color:
	return Color.from_hsv(float(posmod(id.hash(),360))/360.0,.18,1.0)

# --- song details: album art and gameplay background ---
func has_album_art(id: String) -> bool: return id=="eclipse" or has_custom_cover(id)
func background_path(id: String) -> String: return "user://backgrounds/"+id+".png"
func has_background(id: String) -> bool: return FileAccess.file_exists(background_path(id))

func background_texture_for_id(id: String) -> Texture2D:
	if song_background_textures.has(id): return song_background_textures[id]
	if not has_background(id): return null
	var image=Image.new()
	if image.load(ProjectSettings.globalize_path(background_path(id)))!=OK: return null
	song_background_textures[id]=ImageTexture.create_from_image(image)
	return song_background_textures[id]

# Behind the highway: the song's gameplay background, else its album art, else plain black (null).
func stage_backdrop_for_id(id: String) -> Texture2D:
	if has_background(id): return background_texture_for_id(id)
	if has_album_art(id): return cover_texture_for_id(id)
	return null

# Reads a picked PNG/JPG; returns an Image, or a message explaining why it can't be used.
func load_picked_image(path: String) -> Variant:
	var file=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>12*1024*1024: return "Choose a PNG or JPG image under 12 MB."
	var data=file.get_buffer(file.get_length()); file.close()
	var image=Image.new()
	if image.load_png_from_buffer(data)!=OK and image.load_jpg_from_buffer(data)!=OK:
		return "Choose a valid PNG or JPG image."
	if image.get_width()<64 or image.get_height()<64: return "Choose an image at least 64 × 64 pixels."
	image.convert(Image.FORMAT_RGBA8)
	return image

# Album art is stored square (center crop) at 512 px. Returns "" on success.
func save_cover_image(id: String,source: Image) -> String:
	var image=source.duplicate() as Image
	var square=mini(image.get_width(),image.get_height())
	image=image.get_region(Rect2i((image.get_width()-square)/2,(image.get_height()-square)/2,square,square))
	image.resize(512,512,Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute("user://covers")
	if image.save_png(cover_path(id))!=OK: return "Could not save album art on this device."
	song_cover_textures[id]=ImageTexture.create_from_image(image)
	cover_palettes.erase(id)
	return ""

func remove_cover(id: String) -> void:
	if has_custom_cover(id): DirAccess.remove_absolute(ProjectSettings.globalize_path(cover_path(id)))
	song_cover_textures.erase(id); cover_palettes.erase(id)

# Gameplay backgrounds keep their shape, scaled down to at most 1920 px on the long side.
func save_background_image(id: String,source: Image) -> String:
	var image=source.duplicate() as Image
	var longest=maxi(image.get_width(),image.get_height())
	if longest>1920:
		var k=1920.0/longest
		image.resize(maxi(1,roundi(image.get_width()*k)),maxi(1,roundi(image.get_height()*k)),Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute("user://backgrounds")
	if image.save_png(background_path(id))!=OK: return "Could not save the background on this device."
	song_background_textures[id]=ImageTexture.create_from_image(image)
	return ""

func remove_background(id: String) -> void:
	if has_background(id): DirAccess.remove_absolute(ProjectSettings.globalize_path(background_path(id)))
	song_background_textures.erase(id)

func song_details_entry(id: String) -> Dictionary:
	if id=="eclipse": return eclipse_song()
	for entry in library.songs:
		if str(entry.id)==id: return entry
	return {}

# Saves title, artist, album and track number for any song, playing or not.
func update_song_details(id: String,fields: Dictionary) -> void:
	var entry: Dictionary=song.duplicate() if str(song.id)==id else song_details_entry(id)
	if entry.is_empty(): return
	var title_text=str(fields.get("title","")).strip_edges()
	if not title_text.is_empty(): entry.title=title_text
	for key in ["artist","album"]: entry[key]=str(fields.get(key,"")).strip_edges()
	var track=int(fields.get("track",0))
	if track>0: entry.track=track
	else: entry.erase("track")
	if id=="eclipse":
		var edits=prefs.get_value("songs","eclipse",{}).duplicate(true)
		for key in ["title","album","artist"]: edits[key]=entry[key]
		if entry.has("track"): edits.track=entry.track
		else: edits.erase("track")
		prefs.set_value("songs","eclipse",edits); prefs.save("user://preferences.cfg")
	else:
		for i in library.songs.size():
			if str(library.songs[i].id)==id: library.songs[i]=entry
		library.atomic_write("user://songs/library.json",library.songs)
	if str(song.id)==id:
		for key in ["title","artist","album"]: song[key]=entry[key]
		if entry.has("track"): song.track=entry.track
		else: song.erase("track")
		refresh_editor()
	refresh_library(); lobby.refresh()

# Song details open from the Chart Studio song list and return there.
func open_song_details(id: String) -> void:
	if (mode!="library" and not (mode=="menu" and ssrg_playables.visible)) or song_details_entry(id).is_empty(): return
	song_details_return_ssrg=ssrg_playables.visible
	if song_details_return_ssrg:ssrg_playables.stop_preview();ssrg_playables.hide()
	UiMotion.transition(self)
	chart_library.visible=false
	song_details.open(id); song_details.visible=true
	UiMotion.screen(song_details)

func open_chart_history(id: String,level: String) -> void:
	if mode!="library": return
	var view=load("res://scripts/chart_history.gd").new(); view.game=self; view.song_id=id; view.level=level
	ui.add_child(view); view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func close_song_details() -> void:
	UiMotion.back(self)
	song_details.visible=false
	if song_details_return_ssrg and mode=="menu":
		ssrg_playables.show();ssrg_playables.refresh_songs();UiMotion.reveal(ssrg_playables)
	song_details_return_ssrg=false
	if mode=="library":
		chart_library.visible=true
		UiMotion.reveal(chart_library)

func import_audio(path: String) -> void:
	if document.dirty:
		save_editor()
		if document.dirty: return
	loading_song_index=-1; loading_open_editor=false
	stop_audition(); tell("Importing audio…")
	var result=library.import_song(path)
	if result.is_empty(): tell(library.message); return
	if song_metadata.get(str(result.song.id),{}).has("error"): song_metadata.erase(str(result.song.id))
	if result.get("cover") is Image and not has_custom_cover(str(result.song.id)): save_cover_image(str(result.song.id),result.cover)
	apply_song(result.song,result.stream); refresh_library(); set_mode("editor")
	tell("Audio imported.")

func select_song(index: int, open_studio: bool = false) -> bool:
	if document.dirty: tell("Save or RELOAD before changing songs."); return false
	if index==0:
		loading_song_index=-1; loading_open_editor=false
		apply_song(eclipse_song(),demo_stream)
		return true
	if index<1 or index>library.songs.size(): return false
	var entry: Dictionary=library.songs[index-1]
	if str(entry.id)==str(song.id) and audio.stream!=null:
		loading_song_index=-1; loading_open_editor=false; return true
	loading_song_index=index; loading_open_editor=open_studio
	if song_metadata.has(str(entry.id)) and song_metadata[str(entry.id)].has("error"):
		song_metadata.erase(str(entry.id))
	start_song_worker()
	return false

func apply_song(entry: Dictionary,stream: AudioStream, prepared: Dictionary = {}) -> void:
	stop_audition(); song=entry; audio.stream=stream; cursor=0; loop_a=0; loop_b=minf(8,length()); loop_enabled=false
	mr.set_source(stream); melody.set_source(stream,str(entry.id))
	var metadata=prepared if not prepared.is_empty() else song_metadata.get(str(song.id),{})
	saved_notes=metadata.notes.duplicate(true) if metadata.has("notes") else library.load_chart(song.id)
	document.load_notes(baseline_notes())
	if metadata.has("waveform"): waveform=metadata.waveform
	else: build_waveform()
	if not song_metadata.has(str(song.id)):
		song_metadata[str(song.id)]={"duration":length(),"waveform":waveform,"notes":saved_notes.duplicate(true),"note_count":saved_notes.size(),"has_chart":library.has_chart(str(song.id))}
	if chart_library:
		chart_library.update_selection()
		chart_library.update_card_metadata(str(song.id))
	features.activate_song()
	refresh_editor()
	if metadata.has("chart_error"): tell(str(metadata.chart_error))
	if not library.message.is_empty(): tell(library.message)

func save_editor() -> void:
	stop_audition()
	var sorted=document.notes.duplicate(true); sorted.sort_custom(func(a,b):return a.time<b.time)
	if features.save_chart(sorted)!=OK: tell("Could not save. Your draft is still here; check storage."); return
	saved_notes=sorted; saved_settings=document.settings.duplicate(true); document.dirty=false
	if song_metadata.has(str(song.id)):
		song_metadata[str(song.id)].notes=sorted.duplicate(true)
		song_metadata[str(song.id)].note_count=sorted.size()
		song_metadata[str(song.id)].has_chart=true
	refresh_editor(); refresh_library()
	tell("Chart saved.")

func refresh_editor() -> void:
	title_label.text=preload("res://scripts/lobby.gd").display_title(str(song.title))+("  •  unsaved" if document.dirty else "")
	refresh_section_marks()
	studio.refresh_inspector()
	studio.refresh_playing()
	snap_button.text="Snap off" if snap_division==0 else "Snap "+studio.snap_label(snap_division)
	loop_button.set_selected(loop_enabled)
	speed_button.text=str(audition_speed).trim_suffix(".0")+"×"; speed_button.set_selected(audition_speed!=1.0); refresh_transport()
func refresh_transport() -> void:
	play_button.text="PAUSE" if audio.playing else "PLAY"; play_button.icon_kind="pause" if audio.playing else "play"
func seek_to(time: float) -> void:
	cursor=clampf(time,0,maxf(0,length()-.001))
	if timeline and mode=="editor": timeline.reveal_time(cursor)
	if audio.playing: audio.seek(cursor)
	refresh_editor()
func toggle_audition() -> void:
	if audio.playing: stop_audition()
	else: audio.pitch_scale=audition_speed; audio.play(clampf(cursor,0,maxf(0,length()-.001)))
	refresh_editor()
func stop_audition() -> void: audio.stop(); audio.stream_paused=false; audio.pitch_scale=1
func nudge(direction: int,lane: int) -> void:
	var n=document.selection()
	if n.is_empty(): return
	document.checkpoint(); document.move_note(float(n.time)+direction*(.01 if snap_division==0 else 60.0/chart_bpm()/snap_division),int(n.lane)+lane,length()); refresh_editor()
func resize_note(direction: int) -> void:
	var n=document.selection()
	if not n.is_empty(): document.resize(float(n.duration)+direction*60.0/chart_bpm()/4,length()); refresh_editor()
func duplicate_note() -> void:
	var n=document.selection()
	if n.is_empty(): return
	document.checkpoint(); n=n.duplicate(true); n.time=minf(maxf(0,length()-float(n.duration)),float(n.time)+60.0/chart_bpm()); space_authored_notes([n],document.notes); document.notes.append(n); document.selected=document.notes.size()-1; refresh_editor()

func build_waveform() -> void:
	waveform=SynkLibrary.waveform_for_stream(audio.stream)

func test_editor_here() -> void:
	var from=maxf(0,cursor-2.0*60.0/float(chart_bpm()))
	var notes=document.notes.filter(func(n): return float(n.time)>=from)
	start_game(notes,false,"full")
	editor_test=true
	start_position=from
	if ssrg_playable_run and ssrg_presentation:ssrg_presentation.reset(total_judgements(),song.get("ssrg_presentation",{}),START_RAVE)
	gameplay_start_lead=maxf(2.0,note_travel_seconds()-(float(notes[0].time)-from)) if not notes.is_empty() else 2.0
	song_time=from-gameplay_start_lead-countdown
	visual_song_time=song_time; visual_clock_ready=false

# Leaves a Test from here run (or any run) straight for the editor, as the pause menu's BACK TO EDITOR does.
func back_to_editor() -> void:
	if pause_tween and pause_tween.is_running(): pause_tween.kill()
	audio.stop(); audio.stream_paused=false; audio.pitch_scale=1
	pointers.clear(); live.clear()
	countdown=0; resume_countdown=0; song_time=0; flash=0
	set_mode("editor")
	modal.scale=Vector2.ONE; modal.modulate.a=1

func chart_empty_point() -> float:
	var last = -1.0
	for source in [document.notes, capture.notes]:
		for n in source:
			var end_time = float(n.time) + float(n.get("duration", 0.0))
			last = maxf(last, end_time)
	return last if last >= 0.0 else song_time


func snap_recorder_move(at: float, latest: float, moving: Dictionary = {}) -> float:
	var result = clampf(at, 0, maxf(0, latest))
	if grid_free or not snap_to_notes: return result
	var closest = 0.1

	for source in [document.notes, capture.notes]:
		for other in source:
			if is_same(other, moving): continue
			var rows = [float(other.time)]
			if other.kind in ["hold", "slide"]: rows.append(float(other.time) + float(other.duration))
			for row in rows:
				if row < 0 or row > latest: continue
				var distance = absf(at - row)
				if distance < closest:
					closest = distance;result = row
	return result


# The run-up: the music comes in `lead` seconds early, and what is played before the line is not
# recorded, so playing along with it adds nothing. A lead of 0 starts right at the line.
func begin_resume_lead(at: float, lead: float) -> float:
	ready_point = maxf(at, recorder.region.x if recorder.active else 0.0)
	var target = maxf(0.0, ready_point - lead)
	recorder.record_from = ready_point if target < ready_point else -1.0
	song_time = target;visual_song_time = target;visual_clock_ready = false
	return target


func take_snapshot_notes(source: Array, previous: Array) -> Array:


	var result: Array = []
	for i in source.size():
		if i < previous.size() and source[i] == previous[i]: result.append(previous[i])
		else: result.append(source[i].duplicate(true))
	return result


func take_snapshot() -> Dictionary:
	return {"capture": take_snapshot_notes(capture.notes, take_state.get("capture", [])), "document": take_snapshot_notes(document.notes, take_state.get("document", []))}


func reset_take_history() -> void :
	take_undo.clear();take_redo.clear();take_state = take_snapshot();refresh_take_history_buttons()


func commit_take_history() -> void :
	var now = take_snapshot()
	if take_state.is_empty() or now == take_state: take_state = now;return
	take_undo.append(take_state);take_redo.clear();take_state = now
	if take_undo.size() > 200: take_undo.pop_front()
	refresh_take_history_buttons()


func restore_take(state: Dictionary) -> void :
	var kept = arrange_selection.duplicate()
	capture.notes = state.capture.duplicate(true)
	if JSON.stringify(state.document) != JSON.stringify(document.notes):
		document.notes = state.document.duplicate(true);document.selected = -1;document.dirty = true
	take_state = state.duplicate(true)
	arrange_selection = {};arrange_touches.clear()
	# The note being worked on stays selected through undo and redo.
	if arranging and not kept.is_empty():
		var list: Array = document.notes if kept.get("document", false) else capture.notes
		var index = int(kept.get("index", -1))
		if index >= 0 and index < list.size() and list[index].kind in ["hold", "slide"] and kept.note.kind in ["hold", "slide"] and float(list[index].time) < float(kept.note.time) + float(kept.note.duration) and float(list[index].time) + float(list[index].duration) > float(kept.note.time):
			arrange_selection = {"note": list[index], "document": kept.get("document", false), "index": index}
	refresh_arrange_controls();refresh_take_history_buttons()


func redo_record_note() -> void :
	if take_redo.is_empty(): return
	take_undo.append(take_state);restore_take(take_redo.pop_back())
	judgement = "REDO";flash = 1


func refresh_take_history_buttons() -> void :
	if take_undo_button: take_undo_button.disabled = take_undo.is_empty()
	if take_redo_button: take_redo_button.disabled = take_redo.is_empty()


var note_arranger: Control
var overlap_tools: Control

var arrange_preview: Node

var recorder_beam_touches: Dictionary = {}

var take_undo: Array = []

var take_redo: Array = []

var take_state: Dictionary = {}

var take_undo_button: Button

var take_redo_button: Button

var ready_point = -1.0

# Slide design snapping: "free" (0.05-lane steps), "lanes" (whole lanes) or "beats"
# (whole lanes and sixteenth-note timing). Remembered between sessions.
var slide_snap = "free"
func cycle_slide_snap() -> void:
	# The SKD surface has one grid: the button turns it on and off.
	if uses_skd_recorder_surface():
		grid_free = not grid_free
		if grid_free: correct_snap = false
		save_grid_choice();return
	var order = ["free", "lanes", "beats"]
	slide_snap = order[(order.find(slide_snap) + 1) % order.size()]
	prefs.set_value("editor", "slide_snap", slide_snap);prefs.save("user://preferences.cfg")
	refresh_arrange_controls()
func snap_slide_lane(lane: float) -> float:
	# SKD charts address discrete channels; fractional lanes are a SYNK-only authoring aid.
	if grid_free: return clampf(lane, 0, SynkChart.MAX_LANE)
	return clampf(roundf(lane) if uses_skd_recorder_surface() or slide_snap != "free" else snappedf(lane, 0.05), 0, SynkChart.MAX_LANE)
func snap_slide_time(at: float) -> float:
	if grid_free: return at
	if not uses_skd_recorder_surface() and slide_snap != "beats": return at
	# A source slide is a sequence of chart-tick nodes. Use the recorder's visible
	# grid division so the authored connector and the displayed beat line are identical.
	var division=maxf(1.0,float(recorder.division)) if uses_skd_recorder_surface() and recorder else 4.0
	var step = 60.0 / maxf(1.0, chart_bpm()) / division
	return chart_offset() + snappedf(at - chart_offset(), step)
func begin_trail_bend(touch: Dictionary, n: Dictionary, offset: float) -> void :
	if touch.document: document.checkpoint()
	if n.kind == "hold": n.kind = "slide";n.path = [];n.end_lane = n.lane
	n.ssrg_path=true
	if n.path.size() < 2:
		n.path = [{"offset": 0.0, "lane": float(n.lane)}, {"offset": float(n.duration), "lane": float(n.end_lane)}]
	var index = -1
	for i in range(1, n.path.size()-1):
		if absf(float(n.path[i].offset) - offset) <= 0.08: index = i;break
	if index < 0:
		var lane = SynkChart.lane_at(n, float(n.time) + offset)
		index = n.path.size()
		for i in n.path.size():
			if float(n.path[i].offset) > offset: index = i;break
		n.path.insert(index, {"offset": snappedf(offset, 0.001), "lane": lane})
	SynkChart.sync_connectors(n)
	touch.bend_index = index;touch.bend_lane = float(n.path[index].lane);touch.bend_offset = float(n.path[index].offset);touch.changed = true
	# The point stays picked afterwards, so the buttons can fine-tune it.
	if note_arranger: note_arranger.pick_point(n, index)

