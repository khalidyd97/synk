extends SceneTree
## SKD judgement presentation and effects batch (docs/ssrg-vs-skd-gameplay-differences.md effects-1,
## effects-2, effects-3, effects-4 / hud-4, hud-1 and effects-7). Imported SSRG songs follow SKD; SYNK's
## own charts on SSRG rules ("forced" runs) keep their look.
const Curves=preload("res://scripts/ssrg_runtime_curves.gd")
const Hud=preload("res://scripts/ssrg_hud_source_data.gd")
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
	var judgement:Control=null
	for child in game.ui.get_children():
		if child.get_script()==load("res://scripts/ssrg_judgement.gd"):judgement=child
	check(judgement!=null,"The SSRG judgement display exists")
	judgement.visible=true;judgement.word.modulate.a=1.0;game.combo=12
	var unit=game.size.y/world.ssrg_canvas_height()
	var centre=Vector2(judgement.size.x*.5,judgement.size.y*.5)

	# effects-1: JudgementSuperPerfect, stepped and looping every 1/6 s, on the word and its combo digits.
	use_run(false)
	check(game.ssrg_imported_run(),"Imported run")
	judgement.displayed_grade="PERFECT"
	var grey=Color(.7941176,.7941176,.7941176,1)
	var steps=[[0.0,grey],[.03,Color(.7830189,.1772873,.1772873,1)],[.06,grey],[.08,Color(.54276806,.6886792,.25987896,1)],[.11,grey],[.13,Color(.14373444,.44725123,.8018868,1)],[.16,grey],[.03+1.0/6.0,Color(.7830189,.1772873,.1772873,1)],[.13+2.0/6.0,Color(.14373444,.44725123,.8018868,1)]]
	for step in steps:
		judgement.since_hit=float(step[0])
		check(same(judgement.super_word_tint(),step[1]),"Imported: S.PERFECT word at %.3f s is %s (got %s)" % [step[0],step[1],judgement.super_word_tint()])
		check(same(judgement.combo_tint(false),step[1]),"Imported: S.PERFECT combo digits at %.3f s follow the word" % step[0])
	check(same(judgement.combo_tint(true),Hud.SUPER_BACK_TINT),"Imported: the additive back combo digits keep their constant tint")
	use_run(true)
	check(not game.ssrg_imported_run() and game.uses_ssrg_gameplay(),"Forced run")
	judgement.since_hit=.03
	check(same(judgement.super_word_tint(),Color.WHITE),"Forced: S.PERFECT stays plain white")
	check(same(judgement.combo_tint(false),Hud.SUPER_TINT),"Forced: S.PERFECT combo digits stay the constant grey")

	# effects-2: the additive 'sprite_' copy over the S.PERFECT word, tint .361, not colour-looped.
	check(judgement.word_front!=null and judgement.word_front.material is CanvasItemMaterial and judgement.word_front.material.blend_mode==CanvasItemMaterial.BLEND_MODE_ADD,"The S.PERFECT front copy draws additively")
	check(not judgement.super_front_shown(),"Forced: no additive copy over S.PERFECT")
	use_run(false)
	check(judgement.super_front_shown(),"Imported: the additive copy is over S.PERFECT")
	check(same(Hud.SUPER_BACK_TINT,Color(.36078432,.36078432,.36078432,.36078432)),"Imported: the copy's tint is SKD's .361")
	judgement.displayed_grade="GOOD"
	check(not judgement.super_front_shown(),"Imported: no copy over the other words")

	# effects-3: PERFECT / GOOD at UI y=+60 and MISS at +45 with its sprite at -50, source widget sizes.
	judgement.since_hit=.6
	var good=judgement.word_rect()
	check(near(good.size,Vector2(180,54)*unit) and near(good.get_center(),centre-Vector2(0,60)*unit),"Imported: GOOD is 180x54 at UI y=+60 (got %s)" % good)
	judgement.displayed_grade="GREAT"
	var perfect=judgement.word_rect()
	check(near(perfect.size,Vector2(272,54)*unit) and near(perfect.get_center(),centre-Vector2(0,60)*unit),"Imported: PERFECT is 272x54 at UI y=+60 (got %s)" % perfect)
	judgement.displayed_grade="PERFECT"
	judgement.since_hit=.6
	check(near(judgement.super_word_rect().get_center(),perfect.get_center()) and near(judgement.super_word_rect().size,perfect.size),"Imported: PERFECT and S.PERFECT share one size and baseline")
	judgement.displayed_grade="MISS";judgement.word.text="MISS"
	judgement.since_hit=.5
	var miss=judgement.word_rect()
	check(near(miss.size,Vector2(192,70)*unit) and near(miss.get_center(),centre+Vector2(0,5)*unit),"Imported: MISS is 192x70, 5 units below centre (got %s)" % miss)
	judgement.since_hit=0.0
	miss=judgement.word_rect()
	check(near(miss.size,Vector2(192*2.4,70*.2)*unit) and near(miss.get_center(),centre-Vector2(0,45-50*.2)*unit),"Imported: JudgementBreak scales the sprite and its -50 offset together (got %s)" % miss)
	use_run(true)
	judgement.displayed_grade="GOOD";judgement.word.text="GOOD";judgement.since_hit=.6
	var synk_unit=minf(judgement.size.x/1280.0,judgement.size.y/720.0)
	var forced_good=judgement.word_rect()
	check(near(forced_good.get_center(),Vector2(judgement.size.x*.5,judgement.size.y*.40)) and near(forced_good.size,Vector2(180,54)*(44.0/54.0)*synk_unit),"Forced: GOOD keeps SYNK's layout (got %s)" % forced_good)
	judgement.displayed_grade="";judgement.visible=false

	# effects-4 / hud-4: bottom_eff blinks while a long note is held, in the no-card tier colour.
	use_run(false)
	game.ssrg_long_chains.clear()
	stage.update_hold_blink(world,1.0/60.0,true)
	check(not stage.hold_blink.visible,"Imported: no bar blink before a hold")
	game.ssrg_long_chains=[{"note":SynkChart.note(0,6,"hold"),"done":false}]
	stage.update_hold_blink(world,1.0/60.0,true)
	var tint:Color=stage.hold_blink.material_override.get_shader_parameter("tint")
	check(stage.hold_blink.visible and is_equal_approx(tint.a,1.0),"Imported: holding shows the blink from the clip start (alpha 1)")
	check(same(Color(tint,1),Color(.5377358,.5377358,.5377358,1)),"Imported: blink colour is CardTierColorsEff[0], SKD's no-card tier (got %s)" % tint)
	check(stage.hold_blink.material_override.shader.code.contains("blend_add"),"Imported: the blink is additive like eff_one")
	stage.update_hold_blink(world,.05,true)
	tint=stage.hold_blink.material_override.get_shader_parameter("tint")
	check(absf(tint.a-.5)<.001,"Imported: blink alpha is 0.5 at 0.05 s (got %.3f)" % tint.a)
	stage.update_hold_blink(world,.025,true)
	tint=stage.hold_blink.material_override.get_shader_parameter("tint")
	check(absf(tint.a-.6875)<.002,"Imported: blink alpha climbs back along the clip curve (got %.3f)" % tint.a)
	stage.update_hold_blink(world,.025,true)
	tint=stage.hold_blink.material_override.get_shader_parameter("tint")
	check(absf(tint.a-1.0)<.001,"Imported: the 0.1 s blink loops (got %.3f)" % tint.a)
	stage.update_hold_blink(world,.05,false)
	check(absf(float(stage.hold_blink_age)-.1)<.0001,"Imported: the blink waits while the song is paused")
	game.ssrg_long_chains.clear()
	stage.update_hold_blink(world,1.0/60.0,true)
	check(not stage.hold_blink.visible,"Imported: letting go hides the blink")
	game.ssrg_long_chains=[{"note":SynkChart.note(0,6,"hold"),"done":false}]
	stage.update_hold_blink(world,.03,true)
	check(stage.hold_blink.visible and is_equal_approx(float(stage.hold_blink_age),0.0),"Imported: a new hold rewinds the blink")
	check(stage.hold_blink.position.is_equal_approx(stage.press.position+Vector3(0,.001,0)) and stage.hold_blink.mesh==stage.press.mesh,"Imported: the blink covers the judgement band (bottom_eff, 1156x130 at y -250)")
	use_run(true)
	stage.update_hold_blink(world,1.0/60.0,true)
	check(not stage.hold_blink.visible,"Forced: holds never blink the bar")
	game.ssrg_long_chains.clear()

	# hud-1: GaugeSiren below 33.34% life, alpha 0.1 -> 0.5 -> 0.1 every 0.667 s, off once life recovers.
	use_run(false)
	var presentation=game.ssrg_presentation
	presentation.reset(100,{},1)
	presentation.life=50.0
	effect.update_siren(1.0/60.0,true)
	check(is_equal_approx(float(world.cover_material.get_shader_parameter("ssrg_siren")),0.0),"Imported: no siren at 50% life")
	presentation.life=30.0
	effect.update_siren(1.0/60.0,true)
	check(absf(float(world.cover_material.get_shader_parameter("ssrg_siren"))-.1)<.001,"Imported: the siren starts its clip at 0.1 below a third of life")
	effect.update_siren(1.0/3.0,true)
	check(absf(float(world.cover_material.get_shader_parameter("ssrg_siren"))-.5)<.002,"Imported: the siren peaks at 0.5 after a third of a second")
	effect.update_siren(1.0/3.0,true)
	check(absf(float(world.cover_material.get_shader_parameter("ssrg_siren"))-.1)<.002,"Imported: the siren is back at 0.1 after 0.667 s")
	effect.update_siren(1.0/6.0,true)
	check(absf(float(world.cover_material.get_shader_parameter("ssrg_siren"))-.35)<.002,"Imported: the siren loops along the clip curve (got %.3f)" % float(world.cover_material.get_shader_parameter("ssrg_siren")))
	presentation.life=33.0
	effect.update_siren(1.0/60.0,true)
	check(float(world.cover_material.get_shader_parameter("ssrg_siren"))>0.0,"Imported: 33% life still sounds the siren")
	presentation.life=40.0
	effect.update_siren(1.0/60.0,true)
	check(is_equal_approx(float(world.cover_material.get_shader_parameter("ssrg_siren")),0.0),"Imported: recovering life turns the siren off")
	check(world.cover_material.shader.code.contains("uniform float ssrg_siren"),"The backdrop draws the siren layer")
	use_run(true)
	presentation.life=10.0
	effect.update_siren(1.0/60.0,true)
	check(is_equal_approx(float(world.cover_material.get_shader_parameter("ssrg_siren")),0.0),"Forced: no siren at low life")
	presentation.life=100.0

	# effects-7: the miss shake moves only the gameplay layer; backgrounds stay still on screen.
	use_run(false)
	var background:Node3D=effect.background_bank[0]
	var marker=Vector3(3.0,0.0,-2.0)
	world.miss_shake_remaining=0.0;world.animate_miss_shake(1.0/60.0)
	var rest_bg=world.camera.unproject_position(background.to_global(marker))
	var rest_note=world.camera.unproject_position(marker)
	world.shake_on_miss();world.animate_miss_shake(1.0/60.0)
	check(is_equal_approx(absf(world.ssrg_shake_x),20.0*world.SSRG_UNIT),"Imported: SKD MissShakeAnimPower 20 at the start (got %.4f)" % world.ssrg_shake_x)
	check(not world.camera.unproject_position(marker).is_equal_approx(rest_note),"Imported: the highway and notes shake")
	check(world.camera.unproject_position(background.to_global(marker)).distance_to(rest_bg)<.01,"Imported: the background particles stay still")
	for i in 30:world.animate_miss_shake(1.0/60.0)
	check(is_equal_approx(world.ssrg_shake_x,0.0) and is_equal_approx(background.position.x,0.0),"Imported: the shake ends after MissShakeAnimSec 0.3 s")
	use_run(true)
	world.shake_on_miss();world.animate_miss_shake(1.0/60.0)
	check(not world.camera.unproject_position(marker).is_equal_approx(rest_note) and world.camera.unproject_position(background.to_global(marker)).distance_to(rest_bg)<.01,"SYNK songs shake the same way: the highway only")
	for i in 30:world.animate_miss_shake(1.0/60.0)
	use_run(false)

	print("SKD effects batch failures: %d" % failures)
	game.queue_free();await process_frame
	quit(failures)
