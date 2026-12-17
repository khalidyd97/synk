extends SceneTree
# The SBTS look: SuperStar BTS gem notes, guide ring and gold judgment bar on the SKD stage.
var failures=0
func check(ok: bool,label: String) -> void:
	if not ok: failures+=1; push_error(label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var game=load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	var saved_old=game.prefs.get_value("highway","old_ssrg_ui",false)
	var saved_look=game.prefs.get_value("highway","ssrg_look","")
	game.stage_intro_enabled=false
	var notes=[SynkChart.note(3,4)]
	var hold=SynkChart.note(4,0,"hold");hold.duration=.5;notes.append(hold)
	game.ssrg_playable_run=true;game.ssrg_lane_count=13;game.highway_style="ssrg"
	game.change_ssrg_look("sbts")
	game.start_game(notes,true)
	var world=game.field.world
	world.refresh_highway_look()
	check(game.ssrg_look()=="sbts" and game.sbts_ssrg_ui() and not game.old_ssrg_ui(),"SBTS look is chosen on its own")
	check(game.SSRG_LOOKS.map(func(l):return game.SSRG_LOOK_NAMES[l])==["SMTOWN","PLEDIS","SBTS","Current","Loop"],"Four skins and Loop: SMTOWN, PLEDIS, SBTS, Current, Loop")
	check(game.ssrg_skin()=="sbts" and game.note_skin()=="sbts","SBTS look sets the note skin")
	check(world.SsrgNotes.artwork(false,true,0.0,"sbts").resource_path.contains("ssrg/sbts/tap"),"SBTS taps use the blue gem")
	check(world.SsrgNotes.artwork(true,true,0.0,"sbts").resource_path.contains("ssrg/sbts/hold"),"SBTS hold heads use the gold gem")
	check(world.SsrgNotes.artwork(true,false,0.0,"sbts").resource_path.contains("ssrg/sbts/tail"),"SBTS tails use the small gold gem")
	var stage=world.ssrg_theme.original_stage
	stage.configure(world)
	check(world.ssrg_cap_artwork(3,false,0.0,"sbts").resource_path.contains("ssrg/sbts/hold"),"SBTS slide heads use the gold hold gem")
	check(world.ssrg_cap_artwork(3,true,0.0,"sbts").resource_path.contains("ssrg/sbts/tail"),"SBTS slide ends use the small gold gem")
	check(world.ssrg_cap_artwork(3,false,0.0,"").resource_path.contains("note_animation/nb"),"Current slides keep SKD's gold head")
	var bar_art=func(): return str(stage.press.material_override.get_shader_parameter("artwork").resource_path)
	var presentation=game.ssrg_presentation
	presentation.active=true;presentation.visual_state=1;stage.configure(world)
	check(bar_art.call().ends_with("ssrg/sbts/board1.png"),"SBTS Fever bar is press_board_1")
	presentation.visual_state=5;stage.update_sbts_board(world)
	check(bar_art.call().ends_with("ssrg/sbts/board5.png"),"SBTS Ultra Rave bar is the rainbow press_board_5")
	world.ssrg_theme.update_sbts_beams(game)
	var beam_mat=world.ssrg_finger_beam_material
	check(beam_mat.get_shader_parameter("art_color") and str(beam_mat.get_shader_parameter("ssrg_beam_art").resource_path).ends_with("ssrg/sbts/beam5.png"),"SBTS Ultra Rave beams are the pink press line_5")
	presentation.visual_state=3;stage.update_sbts_board(world);world.ssrg_theme.update_sbts_beams(game)
	check(bar_art.call().ends_with("ssrg/sbts/board3.png") and str(beam_mat.get_shader_parameter("ssrg_beam_art").resource_path).ends_with("ssrg/sbts/beam3.png"),"SBTS bar and beams follow the rave level")
	check(stage.press.material_override.get_shader_parameter("base_color")==stage.SBTS_BAR_COLOR,"SBTS bar is drawn untinted")
	check(str(stage.guide_art.resource_path).ends_with("ssrg/sbts/guide.png"),"SBTS guide rings")
	check(not stage.side_effs.any(func(line):return line.visible),"SBTS hides SKD's side lines")
	check(str(stage.rails[0].material_override.get_shader_parameter("artwork").resource_path).ends_with("ssrg/sbts/rail_l.png") and str(stage.rails[1].material_override.get_shader_parameter("artwork").resource_path).ends_with("ssrg/sbts/rail_r.png"),"SBTS rails: blue-glow left, pink-glow right")
	# Theme and picked colours are ignored under the SBTS skin.
	check(world.custom_color("rail_color")==null and world.element_color("rail",Color.WHITE)==Color.WHITE,"SBTS ignores the colour theme")
	# HUD art: swapped in while an SBTS song is on screen, put back after.
	var word_tex:Texture2D=load("res://assets/ssrg/imported/Text_perpect.png")
	var before:Color=word_tex.get_image().get_pixel(136,27)
	SsrgGameArt.use_skin("sbts")
	check(SsrgGameArt.skin=="sbts" and SsrgGameArt.skin_textures.size()>100,"SBTS HUD art is swapped in")
	# Nothing in SBTS play is drawn with another skin's art: hit flashes, lasers, rave backgrounds, track glow,
	# rail balls and gauge tails are SBTS's own too.
	for rel in ["Effect_A_03.png","Effect_B_03.png","background/D-1.png","presentation/Fever_bg_2.png","presentation/card_beam.png","presentation/Main_side_light_EM.png","presentation/Fever_L_Fever_2.png"]:
		check(SsrgGameArt.skin_textures.has("res://assets/ssrg/imported/"+rel),"SBTS draws its own "+rel)
	SsrgGameArt.use_skin("")
	check(SsrgGameArt.skin=="" and word_tex.get_image().get_pixel(136,27)==before,"SBTS HUD art is put back")
	var hud=game.find_child("SSRGScoreHud",true,false)
	if hud:
		var layout=hud.hud_layout()
		check(hud.sbts_pause_rect(layout.unit).position.x<layout.unit*0.0+1.0,"SBTS pause sits in the top-left corner")
	# PLEDIS: SKD's stage and HUD with PLEDIS's same-named sprites swapped in, and its pink slide heads.
	game.change_ssrg_look("pledis")
	check(game.pledis_ssrg_ui() and game.own_art_skin() and game.ssrg_skin()=="pledis","PLEDIS skin is chosen")
	check(world.ssrg_cap_artwork(3,false,0.0,"pledis").resource_path.contains("note_animation/nb"),"PLEDIS slide heads use the gold hold note")
	check(world.custom_color("rail_color")==null,"PLEDIS ignores the colour theme")
	stage.configure(world)
	check(stage.press.material_override.get_shader_parameter("base_color")==stage.PLEDIS_BAR_COLOR,"PLEDIS bar is its mint glass")
	SsrgGameArt.use_skin("pledis")
	for rel in ["rail_original.png","judgment_Main_black_BG3.png","guide_original.png","note_animation/na1.png","Effect_A_03.png","hud/UI_score_0.png","presentation/card_beam.png"]:
		check(SsrgGameArt.skin_textures.has("res://assets/ssrg/imported/"+rel),"PLEDIS draws its own "+rel)
	SsrgGameArt.use_skin("")
	game.change_ssrg_look("old")
	check(game.old_ssrg_ui() and not game.sbts_ssrg_ui() and bool(game.prefs.get_value("highway","old_ssrg_ui",false)),"Old look replaces SBTS")
	# Old's top HUD is PLEDIS's (score panel, rave gauge and bonus, pause); its notes, track and lights stay STAYC's.
	var score_hud=game.ui.find_child("SSRGScoreHud",true,false)
	check(game.hud_skin()=="old" and score_hud!=null and score_hud.newer_hud(),"Old draws the PLEDIS-style top HUD")
	# The old UI's score panel is near black (its screenshot): Old's copy of PLEDIS's is darkened, its edge kept.
	var panel_path="res://assets/ssrg/imported/hud/UI_max_combo.png"
	var old_panel:Image=SsrgGameArt.prepare_skin("old")[panel_path];var pledis_panel:Image=SsrgGameArt.prepare_skin("pledis")[panel_path]
	var middle=Vector2i(old_panel.get_width()/2,old_panel.get_height()/2)
	check(old_panel.get_pixelv(middle).get_luminance()<pledis_panel.get_pixelv(middle).get_luminance()*.5,"Old's score panel is darker than PLEDIS's")
	SsrgGameArt.use_skin("old")
	for rel in ["hud/UI_score_0.png","hud/text_score.png","hud/UI_max_combo.png","presentation/Fever_G_BG.png","presentation/Fever_T_Energy.png","presentation/ui_rave_T.png","presentation/UI_pause.png"]:
		check(SsrgGameArt.skin_textures.has("res://assets/ssrg/imported/"+rel),"Old's HUD wears PLEDIS's "+rel)
	for rel in ["note_animation/na1.png","rail_original.png","guide_original.png","hud/combo/super_0.png","presentation/Fever_bg_1.png","presentation/card_beam.png"]:
		check(not SsrgGameArt.skin_textures.has("res://assets/ssrg/imported/"+rel),"Old keeps its own "+rel)
	SsrgGameArt.use_skin("")
	game.change_old_ssrg_ui(false)
	check(game.ssrg_look()=="" and game.ssrg_skin()=="","Turning the old look off returns to SKD")
	# Current's HUD is SKD's own even under Unified UI's gold: its HUD sprites go back to SKD's pixels, the rest
	# keep the gold.
	var was_unified=SsrgGameArt.unified
	game.change_unified_ui(true);SsrgGameArt.apply("SKDSKINTEST")
	check(game.hud_skin()=="skd","Current wears SKD's own HUD")
	var gauge_path="res://assets/ssrg/imported/hud/UI_max_combo.png"
	SsrgGameArt.use_skin("skd")
	var skd_hud=SsrgGameArt.prepare_skin("skd")
	check(not skd_hud.is_empty() and skd_hud.keys().all(func(path):return SsrgGameArt.is_hud_path(path)),"Only HUD sprites go back to SKD's (%d)" % skd_hud.size())
	check(not SsrgGameArt.is_hud_path("res://assets/ssrg/imported/hud/combo/super_0.png") and not SsrgGameArt.is_hud_path("res://assets/ssrg/imported/presentation/Fever_L_Energy.png") and SsrgGameArt.is_hud_path("res://assets/ssrg/imported/hud/text_score.png"),"Only the top HUD: not the combo numbers or rail lights")
	if SsrgGameArt.originals.has(gauge_path) and SsrgGameArt.held.has(gauge_path):
		var shown:Image=(load(gauge_path) as Texture2D).get_image();var original:Image=SsrgGameArt.originals[gauge_path]
		var at=Vector2i(original.get_width()/2,original.get_height()/2)
		check(shown.get_pixelv(at).is_equal_approx(original.get_pixelv(at)),"The score panel shows SKD's pixels under Unified UI")
	SsrgGameArt.use_skin("");game.change_unified_ui(was_unified);SsrgGameArt.restore()
	stage.configure(world)
	check(str(stage.press.material_override.get_shader_parameter("artwork").resource_path).ends_with("judgment_Main_black_BG3.png"),"SKD bar returns")
	world.ssrg_theme.update_sbts_beams(game)
	check(not beam_mat.get_shader_parameter("art_color") and str(beam_mat.get_shader_parameter("ssrg_beam_art").resource_path).ends_with("beam_original.png"),"SKD beams return")
	game.prefs.set_value("highway","old_ssrg_ui",saved_old);game.prefs.set_value("highway","ssrg_look",saved_look)
	game.prefs.save("user://preferences.cfg")
	print("SBTS look failures: ",failures)
	quit(failures)
