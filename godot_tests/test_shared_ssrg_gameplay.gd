extends SceneTree
const SsrgRulesRef = preload("res://scripts/ssrg_input_rules.gd")
var failures=0
func check(ok: bool,label: String) -> void:
	if not ok: failures+=1; push_error(label)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var game=load("res://scenes/main.tscn").instantiate(); root.add_child(game); game.recorder_skd_view=true
	await process_frame; await process_frame
	game.stage_intro_enabled=false; game.note_speed=1; game.note_size=1.0; game.recorder_note_speed=1
	var slide=SynkChart.note(4,2,"slide"); slide.duration=1; slide.end_lane=7
	slide.path=[{"offset":0.0,"lane":2.0},{"offset":.5,"lane":6.0},{"offset":1.0,"lane":7.0}]
	var notes=[SynkChart.note(3,4),slide]
	game.prefs.set_value("ssrg","speed_value",3.0)
	game.highway_style="gold"
	game.start_game(notes,true)
	game.countdown=0; game.song_time=2.0
	var world=game.field.world
	# Every SYNK song plays with SSRG rules, on every highway style, and keeps that style's look.
	check(game.ssrg_playable_run and game.ssrg_forced_run,"SYNK songs on Gold use SSRG rules")
	check(not game.uses_ssrg_gameplay() and not world.ssrg_theme.active,"Gold keeps its own stage under SSRG rules")
	check(game.live[1].note.get("ssrg_path",false),"SSRG rules use straight slide connectors on Gold")
	check(not slide.has("ssrg_path"),"Source chart remains intact")
	check(is_equal_approx(game.note_travel_seconds(),3.5/game.ssrg_note_speed()),"SSRG rules use the SSRG note speed on Gold")
	check(game.hit_good_window()==SsrgRulesRef.good_window(),"Gold uses SSRG timing windows")
	check(game.ssrg_presentation.active,"SSRG scoring stays active on Gold")
	game.ssrg_presentation._process(.016)
	check(game.ssrg_presentation.active,"SSRG scoring is not switched off by the Gold look")
	# SSRG touch zones are measured in world space, so lanes line up on every highway.
	check(game.ssrg_touch_lane(Vector3(world.note_x(6.0),.035,0.0),6.0),"Touching a lane's note on Gold hits it under SSRG rules")
	check(not game.ssrg_touch_lane(Vector3(world.note_x(9.0),.035,0.0),6.0),"Touching another lane on Gold misses under SSRG rules")
	game.paused_mode="play"; game.set_mode("paused")
	check(not game.uses_ssrg_gameplay() and game.ssrg_playable_run,"Pause keeps Gold's stage and SSRG rules")
	var gold_results={}; game.begin_finish(gold_results)
	check(not gold_results.ssrg,"SSRG rules on SYNK songs keep SYNK's results screen")
	game.finishing=false; game.set_mode("menu")
	check(not game.ssrg_playable_run and game.highway_style=="gold","Leaving play keeps the Gold style")
	game.ssrg_playable_run=true
	game.start_game(notes,true)
	game.countdown=0; game.song_time=2.0
	check(game.uses_ssrg_gameplay() and world.ssrg_theme.active,"SSRG playable uses SSRG stage")
	var previous_old_ui=game.prefs.get_value("highway","old_ssrg_ui",false)
	game.prefs.set_value("highway","old_ssrg_ui",true)
	world.refresh_highway_look()
	check(world.uses_projected_highway() and world.camera.projection==Camera3D.PROJECTION_ORTHOGONAL,"Old SSRG art retains the source 2D highway projection")
	check(world.ssrg_theme.original_stage.old_rails.all(func(rail):return rail.visible) and world.ssrg_theme.original_stage.rails.all(func(rail):return rail.visible and rail.material_override.get_shader_parameter("floor_only")),"Old SSRG mode uses the silver rails over the new UI's black road only")
	check(world.ssrg_theme.original_stage.old_rails[0].material_override.shader.resource_path.ends_with("ssrg_old_rail.gdshader"),"Old SSRG mode uses the striped silver rail")
	check(world.ssrg_theme.original_stage.old_rail_glows.all(func(rail):return rail.visible),"Old SSRG mode uses the separate source light strips")
	check(world.ssrg_theme.original_stage.old_rail_dots.all(func(dot):return dot.visible and dot.material_override.get_shader_parameter("artwork").resource_path.contains("Main_side light_R")),"Old SSRG rail dots use the extracted side-light sprite")
	check(world.ssrg_theme.original_stage.old_rails[0].mesh.get_aabb().end.z>3.0 and world.ssrg_theme.original_stage.old_rail_glows[0].mesh.get_aabb().end.z>3.0,"Old SSRG rail and light extend below the screen")
	check(world.trail_color(3)==world.trail_color(1),"Old SSRG slides use the same yellow trail as holds")
	world.ssrg_theme.original_stage.update(world)
	check(world.ssrg_theme.original_stage.old_rail_glows[0].material_override.get_shader_parameter("accent") is Color,"Old SSRG rail light receives the live rave color")
	check(world.ssrg_theme.original_stage.old_rail_dots[0].position.x<0 and world.ssrg_theme.original_stage.old_rail_dots[1].position.x>0,"Both moving dots stay on their respective rail")
	var old_cap=world.make_ssrg_cap(world,Vector3.ZERO,1)
	check(old_cap.material_override.get_shader_parameter("artwork").resource_path.contains("old_ui/normal/nb"),"Old SSRG mode loads the STAYC hold sprite")
	var old_trail_holder=Node3D.new();world.add_child(old_trail_holder)
	world.make_ribbon(old_trail_holder,slide,3)
	var old_trail=old_trail_holder.get_children().filter(func(child):return child is MeshInstance3D and child.mesh is ArrayMesh)[0]
	check(float(old_trail.mesh.surface_get_material(0).get_shader_parameter("ssrg_half_width"))*2.0<old_cap.mesh.size.x*.5,"Old SSRG slide trail fits beneath connector artwork")
	old_trail_holder.queue_free()
	old_cap.queue_free()
	game.prefs.set_value("highway","old_ssrg_ui",previous_old_ui)
	world.refresh_highway_look()
	check(game.live[1].note.get("ssrg_path",false),"SSRG slides use straight connectors")
	check(is_equal_approx(game.note_travel_seconds(),3.5),"SSRG timing remains intact")
	check(world.ssrg_theme.original_stage.receptors[0].mesh!=null,"Receptors have visible geometry")
	world.ssrg_theme.original_stage.update(world)
	check(not world.ssrg_theme.original_stage.receptors.any(func(n):return n.visible),"Receptors wait for the original projected-progress threshold")
	game.song_time=2.85; world.ssrg_theme.original_stage.update(world)
	check(world.ssrg_theme.original_stage.receptors.any(func(n):return n.visible),"Approaching notes reveal a receptor")
	game.song_time=2.9; world.ssrg_theme.original_stage.update(world)
	check(world.ssrg_theme.original_stage.receptors.any(func(n):return n.visible and is_equal_approx(float(n.material_override.get_shader_parameter("progress")),1.0)),"Original guide becomes fully visible by projected progress .8")
	check(world.ssrg_theme.original_stage.receptors[0].material_override.get_shader_parameter("artwork").resource_path.ends_with("guide_original.png"),"Guide uses APK sprite padding and ellipse position")
	var holder=Node3D.new(); world.add_child(holder)
	var head=world.make_ssrg_cap(holder,Vector3.ZERO,1)
	check(head.material_override.get_shader_parameter("artwork").resource_path.contains("note_animation/nb"),"Hold uses original animated yellow artwork")
	for i in 35: world.ssrg_theme.spawn(4,"tap",{},-999)
	check(world.ssrg_theme.hits.size()==35,"Dense hits do not evict preceding effects")
	check(world.ssrg_theme.special_frames.size()==11,"Special-event artwork remains available")
	game.paused_mode="play"; game.set_mode("paused")
	check(game.uses_ssrg_gameplay(),"Pause keeps the shared stage")
	game.set_mode("record")
	check(not game.uses_ssrg_gameplay() and game.uses_skd_recorder_surface(),"Recorder draws on the SKD surface without SKD gameplay rules")
	check(is_equal_approx(game.note_travel_seconds(),3.5/game.recorder_note_speed),"Recorder uses SKD's 3.5 s base travel")
	game.set_mode("menu")
	check(not game.uses_ssrg_gameplay(),"Menu does not inherit gameplay presentation")
	# The "ssrg" highway style: SYNK songs draw on the SSRG stage with SSRG rules.
	game.ssrg_playable_run=false; game.highway_style="ssrg"
	check(not game.uses_ssrg_gameplay(),"SSRG style stays out of the menus")
	game.start_game(notes,true)
	game.countdown=0; game.song_time=2.0
	check(game.uses_ssrg_gameplay() and world.ssrg_theme.active,"SSRG style plays SYNK songs on the SSRG stage")
	check(game.ssrg_playable_run and game.ssrg_forced_run,"SSRG style plays SYNK songs with SSRG rules")
	check(is_equal_approx(game.note_travel_seconds(),3.5/game.ssrg_note_speed()),"SSRG style uses the SSRG note speed")
	check(game.live[1].note.get("ssrg_path",false),"SSRG style uses straight SSRG connectors")
	var results={}; game.begin_finish(results)
	check(not results.ssrg,"SSRG style keeps SYNK's results screen")
	game.finishing=false; game.set_mode("menu")
	check(not game.ssrg_playable_run and not game.ssrg_forced_run and game.highway_style=="ssrg" and not world.ssrg_theme.active,"Leaving play keeps the SSRG style and drops the stage")
	# Practice plays by the same rules as the real run.
	game.start_game(notes,true,"",true)
	check(game.ssrg_playable_run and game.ssrg_forced_run,"Practice uses SSRG rules")
	game.set_mode("menu")
	game.queue_free(); await process_frame
	print("Shared SSRG gameplay failures: ",failures)
	quit(failures)
