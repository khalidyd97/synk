extends SceneTree
## SKD HUD and stage batch (docs/ssrg-vs-skd-gameplay-differences.md hud-2, hud-3, hud-5, hud-6, hud-7,
## hud-8, hud-9, hud-10, hud-11, hud-13, hud-15 and hud-17). Imported SSRG songs follow SKD; SYNK's own
## charts on SSRG rules ("forced" runs) keep their look.
const Curves=preload("res://scripts/ssrg_runtime_curves.gd")
const SkdHud=preload("res://scripts/ssrg_skd_hud.gd")
const Stage=preload("res://scripts/ssrg_stage.gd")
const Art=preload("res://scripts/ssrg_presentation_art.gd")
var failures=0
var game

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func freeze(node:Node) -> void:
	node.set_process(false);node.set_physics_process(false)
	for child in node.get_children():freeze(child)

func same(a:Color,b:Color,within:float=.002) -> bool:
	return absf(a.r-b.r)<within and absf(a.g-b.g)<within and absf(a.b-b.b)<within and absf(a.a-b.a)<within

func near(a:Vector2,b:Vector2,within:float=.01) -> bool:
	return a.distance_to(b)<within

func use_run(forced:bool) -> void:
	game.ssrg_forced_run=forced;game.highway_style="ssrg"

func _initialize() -> void:run.call_deferred()

func run() -> void:
	root.size=Vector2i(1440,640)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.ssrg_playable_run=true;game.ssrg_lane_count=13;game.highway_style="ssrg";game.set_mode("play");game.countdown=0
	freeze(game)
	var world=game.field.world;var effect=world.ssrg_theme;var stage=effect.original_stage
	world.refresh_highway_look();world.apply_camera()
	var presentation=game.ssrg_presentation
	var hud=game.ui.find_child("SSRGScoreHud",true,false)
	check(hud!=null,"The SSRG score HUD exists")

	# hud-3: SetCardTierColor at the no-card index 0 (IngameScene.unity CardTierColors*[0]).
	use_run(false);check(game.ssrg_imported_run(),"Imported run")
	stage.configure(world)
	check(same(stage.press.material_override.get_shader_parameter("base_color"),Color8(255,220,65,149)),"Imported: BottomBar is gold like SYNK's own songs (user choice over SKD's no-card grey)")
	check(stage.track_glows.size()==2 and stage.track_glows.all(func(g): return g.visible),"Imported: TrackGlowL/R are drawn")
	check(stage.track_glows.all(func(g): return same(g.material_override.get_shader_parameter("tint"),Color(.5188679,.5188679,.5188679,.03529412))),"Imported: track glows take CardTierColorsGlow[0]")
	check(stage.get("sides")==null and stage.find_child("SideLeft",true,false)==null,"Imported: no side_l/side_r wedge (their UVs sample an empty atlas area)")
	# side_l_eff / side_r_eff are UIPolySprite wedges along the rails, not crossing 1136x20 bars.
	var line_points:PackedVector3Array=stage.side_effs[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var canvas_points:Array=[]
	for point in line_points:canvas_points.append(Vector2(point.x/world.SSRG_UNIT,-point.z/world.SSRG_UNIT-234.0))
	var expect_left=[Vector2(-921.9,-454.8),Vector2(-871.8,-608.8),Vector2(-7.7,288.1),Vector2(2.0,280.7)]
	check(expect_left.all(func(c): return canvas_points.any(func(p): return p.distance_to(c)<1.0)),"Imported: the left side line has SKD's four canvas corners")
	var right_points:PackedVector3Array=stage.side_effs[1].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(right_points.size()==line_points.size() and range(line_points.size()).all(func(i): return is_equal_approx(right_points[i].x,-line_points[i].x) and is_equal_approx(right_points[i].z,line_points[i].z)),"Imported: the right side line mirrors the left")
	check(canvas_points.all(func(p): return p.x<3.0),"Imported: the left side line never crosses to the right half (no X)")
	var glow_mesh:ArrayMesh=stage.track_glows[1].mesh
	var glow_box=glow_mesh.get_aabb()
	check(is_equal_approx(glow_box.size.x,570*world.SSRG_UNIT) and is_equal_approx(glow_box.size.z,346*world.SSRG_UNIT),"Imported: a track glow is the 570x346 'card beam'")
	check(is_equal_approx(glow_box.position.x,0.0) and is_equal_approx(glow_box.end.z,-(-320+234)*world.SSRG_UNIT),"Imported: the right glow's bottom-left pivot sits at (0,-320)")
	check(stage.find_child("*gold*",true,false)==null,"Imported: no bottom_gold layer (index 0 is not gold)")
	use_run(true);check(not game.ssrg_imported_run() and game.uses_ssrg_gameplay(),"Forced run")
	stage.configure(world)
	check(stage.press.material_override.get_shader_parameter("base_color").is_equal_approx(Color8(255,220,65,149)),"Forced: BottomBar keeps SYNK's gold")
	check(stage.track_glows.all(func(g): return not g.visible) and stage.side_effs.all(func(g): return not g.visible),"Forced: no track glows or side lines")

	# hud-2: side balls on RenderSide's triangle wave and the beat-flashing side lines.
	var start=stage.side_ball_pose(0,0.0)
	var low=pow(.45,2.0)
	check(near(start[0],Vector2(-529.9617*low+23*(.5+.5*low),282-492*low-.5*(.5+.5*low))) and is_equal_approx(start[1],.5+.5*low),"Left ball starts at y01 .45 (accel .2025) through Side2dSetting")
	var bottom_left=stage.side_ball_pose(0,5.0)
	check(near(bottom_left[0],Vector2(-529.9617+23,-210.5)) and is_equal_approx(bottom_left[1],1.0),"Left ball reaches the rail bottom at half its 10 s period, full size")
	var bottom_right=stage.side_ball_pose(1,7.5)
	check(near(bottom_right[0],Vector2(529.9617,-210.5)) and is_equal_approx(bottom_right[1],1.0),"Right ball reaches the rail bottom at half its 15 s period")
	check(near(stage.side_ball_pose(0,10.0)[0],start[0]),"The left ball loops every 10 s")
	check(Curves.side_beat_alpha(0.0)<.01 and Curves.side_beat_alpha(.48)>.99 and Curves.side_beat_alpha(.9)<.01,"alpha_beat_pingpong_smooth runs at normalizedTime beat01")
	use_run(false);stage.configure(world)
	check(stage.side_balls.all(func(b): return b.visible) and stage.side_effs.all(func(b): return b.visible),"Imported: side balls and side lines are drawn")
	check(stage.side_balls[0].material_override.get_shader_parameter("artwork")==Art.TEXTURES.Main_side_light_EM,"Imported: the ball is SideBallSprNames[0] Main_side light_EM")
	game.hud_motion_time=stage.side_ball_start+5.0;stage.update_side(world)
	check(stage.side_balls[0].position.is_equal_approx(Vector3((-529.9617+23)*world.SSRG_UNIT,.16,-(-210.5+234)*world.SSRG_UNIT)) and is_equal_approx(stage.side_balls[0].scale.x,1.0),"Imported: update_side moves and scales the ball")
	var line_tint:Color=stage.side_effs[0].material_override.get_shader_parameter("tint")
	check(Vector3(line_tint.r,line_tint.g,line_tint.b).is_equal_approx(Vector3(.5377358,.5377358,.5377358)),"Imported: SideEffs take the CardTierColorsEff[0] RGB")
	use_run(true);stage.configure(world)
	check(stage.side_balls.all(func(b): return not b.visible),"Forced: no side balls")

	# hud-13: no SYNK-only entrance veil, under-bar halo or four-pass assembly for imported songs.
	game.stage_intro.visible=true;game.stage_intro.load_time=0.0;game.stage_intro.elapsed=0.0
	use_run(false);stage.configure(world);stage.update_entrance(world)
	check(not stage.entrance_shadow.visible and not stage.press_glow.visible,"Imported: no entrance veil and no below-bar halo")
	check(is_equal_approx(float(stage.rails[0].material_override.get_shader_parameter("rail_entrance")),1.0) and is_equal_approx(float(stage.press.material_override.get_shader_parameter("entrance")),1.0),"Imported: the stage is present while the intro still runs")
	use_run(true);stage.configure(world);stage.update_entrance(world)
	check(stage.entrance_shadow.visible and stage.press_glow.visible,"Forced: veil and halo stay")
	check(float(stage.rails[0].material_override.get_shader_parameter("rail_entrance"))<.01,"Forced: the stage still assembles during the intro")
	game.stage_intro.visible=false

	# hud-5: fixed-time fever_N_bg loops and a linear fade; hud-15: static photo.
	check(is_equal_approx(Curves.fever_bg_alpha(0,.25),.55) and is_equal_approx(Curves.fever_bg_alpha(1,.25),.4) and Curves.fever_bg_alpha(2,.25)<.01,"fever_1..3_bg dip to .55 / .4 / ~0 at .25 s")
	check(absf(Curves.fever_bg_alpha(3,.0833333)-.1008)<.002 and absf(Curves.fever_bg_alpha(3,.1666667)-.3004)<.002 and is_equal_approx(Curves.fever_bg_alpha(0,.75),.55),"fever_4_bg flickers 1/.10/.30/.15/1 over .333 s; the clips loop")
	use_run(false);game.set_mode("play")
	presentation.reset(100,{},1);presentation.select_state(2);presentation._process(.25)
	check(is_equal_approx(float(presentation.bg_weights[0]),.25),"Imported: fever background fades in linearly over 1 s")
	effect.refresh();effect._process(.016)
	var cover:ShaderMaterial=world.cover_material
	check(cover.get_shader_parameter("skd_fever_clips")==true and cover.get_shader_parameter("static_photo")==true,"Imported: SKD fever clips and a static song background")
	var pulse:Vector4=cover.get_shader_parameter("ssrg_fever_pulse")
	check(is_equal_approx(pulse.x,Curves.fever_bg_alpha(0,game.hud_motion_time)),"Imported: the fever_1 layer gets its own clip alpha")
	use_run(true);effect.refresh();effect._process(.016)
	check(cover.get_shader_parameter("skd_fever_clips")==false and cover.get_shader_parameter("static_photo")==false,"Forced: beat-synced pulse and breathing zoom stay")
	presentation.reset(100,{},1);presentation.select_state(2);presentation._process(.25)
	check(is_equal_approx(float(presentation.bg_weights[0]),float(presentation.weights[0])),"Forced: background weights stay SYNK's smoothstep blend")

	# hud-6 / hud-8: UIGaugeNormalizedAction rises linearly over delta*1.5 s, falls instantly; tier stacking.
	var model=SkdHud.new();model.reset(1,0.0)
	check(model.shown(0) and is_equal_approx(model.gauge_value(0),1.0) and model.shown(1) and not model.shown(2),"RenderFeverAndLifeGaugeFirst: energy full and shown, level 1 focused")
	model.advance(.1,1,.3,1.0);model.advance(.15,1,.3,1.0)
	check(is_equal_approx(model.gauge_value(1),.1),"A rise of .3 takes .45 s, linearly")
	model.advance(.3,1,.3,1.0)
	check(is_equal_approx(model.gauge_value(1),.3),"The rise ends exactly on the target")
	model.advance(.016,1,.05,1.0)
	check(is_equal_approx(model.gauge_value(1),.05),"A fall is instant (Erase length 0)")
	model.advance(.016,2,0.0,1.0)
	check(model.shown(1) and is_equal_approx(model.gauge_value(1),1.0) and model.shown(2) and is_equal_approx(model.gauge_value(2),0.0),"FeverFx.Up: the lower tier stays full under the new tier")
	model.advance(.016,4,0.0,1.0)
	check(model.shown(2) and model.shown(3) and is_equal_approx(model.gauge_value(3),1.0),"Skipping levels fills every tier climbed")
	model.advance(.016,2,.2,1.0)
	check(not model.shown(3) and not model.shown(4) and is_equal_approx(model.gauge_value(2),.2),"FeverFx.Hide on a level-down; the focused tier drops at once")
	var frames=SkdHud.new();frames.reset(2,.5)
	frames.advance(1.0/60.0,2,.5,1.0)
	check(frames.frame(2)==0,"One 60 Hz update is under FrameSec .02")
	frames.advance(1.0/60.0,2,.5,1.0)
	check(frames.frame(2)==1,"The next update advances one frame")
	for i in 18:frames.advance(1.0/60.0,2,.5,1.0)
	check(frames.frame(2)==0,"A 10-frame cycle takes ~.33 s at 60 Hz")
	use_run(false);presentation.reset(100,{},1);presentation.select_state(5);presentation._process(.016)
	var layout=hud.hud_layout()
	check(hud.uses_skd_hud() and is_equal_approx(hud.gauge_rect_for(layout.origin,layout.unit).size.y,16*layout.unit),"Imported: the gauge stays 282x16 in Ultra")
	for key in ["Fever_L_Energy","Fever_L_Fever_0","Fever_L_Fever_1","Fever_L_Fever_2","Fever_L_Fever_3","Fever_L_Fever_4"]:
		check(Art.TEXTURES.has(key) and Art.TEXTURES[key].get_size()==Vector2(43,109),"Tail glow art %s is the 43x109 SKD sprite" % key)
	use_run(true);presentation.reset(100,{},5);presentation._process(.5)
	check(not hud.uses_skd_hud() and hud.gauge_rect_for(layout.origin,layout.unit).size.y>16*layout.unit,"Forced: the Ultra gauge keeps SYNK's taller frame")

	# hud-7: gauge_energy_back erases over 3 s per full bar with accel .5 in the energy state.
	var trail=SkdHud.new();trail.reset(1,0.0)
	trail.advance(.016,0,.7,.7)
	check(is_equal_approx(trail.back.value,1.0),"The trail starts where life was")
	trail.advance(.225,0,.7,.7)
	check(is_equal_approx(trail.back.value,1.0-sqrt(.25)*.3),"It drains with ActionAccelErase .5 over 3 s x the lost life")
	trail.advance(1.0,0,.7,.7)
	check(is_equal_approx(trail.back.value,.7),"It ends on the life left")
	trail.advance(.016,1,0.0,1.0)
	check(is_equal_approx(trail.back.value,1.0),"Fever states force the trail full")

	# hud-9: Fever_T_* 228x42 at .9, right edge 284.5; rave_alpha at TextAnimSpeed 0,0,.5,1,2,3.
	check(hud.SKD_LABEL_RECT.size.is_equal_approx(Vector2(205.2,37.8)) and is_equal_approx(hud.SKD_LABEL_RECT.end.x,284.5),"The label is the native sprite at .9 with a right pivot")
	check(is_equal_approx(Curves.fever_text_alpha(0,.3),1.0) and is_equal_approx(Curves.fever_text_alpha(1,.3),1.0),"Levels 0/1 hold the label at full alpha")
	check(is_equal_approx(Curves.fever_text_alpha(3,.25),.4) and is_equal_approx(Curves.fever_text_alpha(5,1.0/12.0),.4) and is_equal_approx(Curves.fever_text_alpha(2,.5),.4),"Faster pulse per tier (speed .5/1/3)")

	# hud-10: rave-bonus appear / pulse / disappear and the rave-complete flash.
	var rave=SkdHud.new();rave.reset(1,0.0)
	rave.advance(.016,2,0.0,1.0);rave.advance_rave(0.0,0,0)
	var pose=rave.rave_root()
	check(rave.rave_shown and near(pose[0],Vector2(247,-110)) and is_equal_approx(pose[1],0.0) and is_equal_approx(pose[2],0.0),"ShowTopRaveBonus at level 2: ravebonus_appear starts at (247,-110), scale 0")
	rave.advance_rave(.11666667,0,0);pose=rave.rave_root()
	check(near(pose[0],Vector2(568,-140)) and is_equal_approx(pose[1],1.0) and is_equal_approx(pose[2],1.0),"...and lands on (568,-140) after .117 s")
	rave.advance_rave(0.0,250,0)
	var number=rave.rave_number()
	check(is_equal_approx(number[0],-310.0) and is_equal_approx(number[1],.9) and is_equal_approx(number[2],0.0),"SetTopRaveBonus replays ravebunus_loop")
	rave.advance_rave(.11666667,250,0);number=rave.rave_number()
	check(is_equal_approx(number[1],.8) and is_equal_approx(number[2],1.0),"The pulse settles at scale .8 in .117 s")
	rave.advance(.016,1,0.0,1.0);rave.advance_rave(0.0,0,250)
	check(rave.rave_visible() and not rave.rave_shown and rave.rave_complete_age>=0.0,"HideTopRaveBonus fades it and PlayRaveComplete starts on the payout")
	rave.advance_rave(.16666667,0,250)
	check(absf(rave.rave_root()[2]-.5)<.01,"ravebonus_disapear is a .333 s fade")
	check(same(rave.score_tint(),Color(0,.9647059,1,1),.01),"topscore_rave flashes the score cyan")
	rave.advance_rave(.16666667,0,250)
	check(not rave.rave_visible() and same(rave.score_tint(),Color(0,0,0,1),.01),"...then dark, alternating every .167 s")

	# hud-11: linear 0.2 s count ending on the target.
	use_run(false);game.score=0;game.displayed_score=0.0;game.top_score_target=0;game.top_score_age=1.0
	game.score=1000;game.advance_displayed_score(0.0)
	check(is_equal_approx(game.displayed_score,0.0),"Imported: the count starts from the shown value")
	game.advance_displayed_score(.1)
	check(is_equal_approx(game.displayed_score,500.0),"Imported: it is linear over TopScoreAnimDelayTime .2 s")
	game.advance_displayed_score(.1)
	check(is_equal_approx(game.displayed_score,1000.0),"Imported: it ends exactly on the target")
	use_run(true);game.displayed_score=0.0;game.top_score_target=0;game.advance_displayed_score(0.0);game.advance_displayed_score(.1)
	check(is_equal_approx(game.displayed_score,500.0),"SYNK songs count up the same way")

	# hud-17: no BEST, SKD mission/collect widgets for imported runs.
	use_run(false);presentation.reset(100,{},1);presentation._process(0.0)
	check(hud.uses_skd_hud(),"Imported: SKD extras (no BEST readout)")
	for key in ["UI_max_0","UI_max_9","UI_max_plus","collect_icon","ui_mission_0","ui_mission_com"]:check(Art.TEXTURES.has(key),"Art %s is imported" % key)
	var collect=SkdHud.new();collect.reset(1,0.0)
	collect.advance_collect(0.0,1)
	check(is_equal_approx(Curves.once(Curves.COLLECT_APPEAR_X,collect.collect_age),274.0) and is_equal_approx(collect.collect_loop_age,0.0),"A collect plays collect_appear from x 274 and the number pulse")
	collect.advance_collect(.8333333,1)
	check(is_equal_approx(Curves.once(Curves.COLLECT_APPEAR_X,collect.collect_age),568.0),"collect_appear lands at x 568")
	use_run(true);presentation._process(0.0)
	check(not hud.uses_skd_hud(),"Forced: SYNK's source extras with BEST stay")

	game.queue_free();await process_frame
	print("SSRG SKD HUD batch failures: ",failures);quit(failures)
