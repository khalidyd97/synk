extends SceneTree
# Stage FX shader copies (wild_scenes.gd shader_with, highway_3d.gd stage_fx_shader): the stage and
# the Horizon road play with a copy of their shader holding just the scene playing (or none), made
# only for the scenes the chart uses and prepared behind the loading card; until a copy is prepared,
# and anywhere but play, they keep the shader with every scene. (The pictures they draw are compared
# with godot_tests/check_stage_fx_shaders.gd, which needs a window.)
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func run():
	var stage_shader:Shader=preload("res://scripts/synk_stage_aura.gdshader")
	var road_shader:Shader=preload("res://scripts/synk_horizon_floor.gdshader")

	# The scenes a chart uses: its notes' and its timed ones, once each, and -1 for none playing.
	var notes:Array=[SynkChart.note(1.0,6),SynkChart.note(2.0,6),SynkChart.note(3.0,4),SynkChart.note(4.0,5)]
	notes[0].wild="confetti";notes[1].wild="confetti";notes[2].wild=true
	var config={"stage_fx":[{"scene":"haze","start":0.0,"end":2.0},{"scene":"confetti","start":3.0,"end":4.0}]}
	var used=SynkWildScenes.used(notes,config)
	var expected=[-1,SynkWildScenes.index("confetti"),SynkWildScenes.index("prism"),SynkWildScenes.index("haze")]
	used.sort();expected.sort()
	check(used==expected,"A chart's scenes are its notes' and timed ones, once each, with none playing (%s)" % [used])

	# A copy has its scene built in, just after render_mode, and is made once.
	var copy=SynkWildScenes.shader_with(stage_shader,SynkWildScenes.index("confetti"))
	var lines=copy.code.split("\n")
	check(lines[1].begins_with("render_mode") and lines[2]=="#define WILD_SCENE %d" % SynkWildScenes.index("confetti"),"A copy has its scene built in after render_mode")
	check(SynkWildScenes.shader_with(stage_shader,SynkWildScenes.index("confetti"))==copy,"A copy is made once and kept")
	check(SynkWildScenes.shader_with(road_shader,-1).code.contains("#define WILD_NONE\n"),"The copy for none playing leaves every scene out")
	check(copy.code.replace("#define WILD_SCENE %d\n" % SynkWildScenes.index("confetti"),"")==stage_shader.code,"A copy is otherwise the shader itself")
	for base in [stage_shader,road_shader]:
		check(base.code.contains("#ifdef WILD_SCENE\nconst int wild_scene = WILD_SCENE;\n#else\nuniform int wild_scene = 2;\n#endif"),"%s takes a built-in scene" % base.resource_path.get_file())
		check(base.code.contains("#ifndef WILD_NONE"),"%s leaves the scenes out for none" % base.resource_path.get_file())

	# In play.
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	game.stage_intro_enabled=false
	game.highway_style="synk";game.synk_highway_design="horizon"
	var world=game.field.world
	check(world.stage_fx_shader(stage_shader)==stage_shader,"Out of play the stage keeps the shader with every scene")
	var chart:Array=[]
	for i in 12: chart.append(SynkChart.note(2.0+i*.5,4+i%4))
	chart[3].wild="confetti";chart[6].wild="lightning"
	game.start_game(chart,true)
	for i in 4: await process_frame
	world.stage_fx_ready.clear()
	check(world.stage_fx_shader(stage_shader)==stage_shader,"In play, nothing prepared: the shader with every scene")
	# The loading card's warm-up prepares the copies for this chart's scenes (and the shader itself).
	var pieces:Array=world.stage_fx_warm_pieces()
	var shaders:Array=pieces.map(func(m): return m.shader)
	var wanted:Array=[stage_shader,road_shader]
	for scene in [-1,SynkWildScenes.index("confetti"),SynkWildScenes.index("lightning")]:
		wanted.append(SynkWildScenes.shader_with(stage_shader,scene));wanted.append(SynkWildScenes.shader_with(road_shader,scene))
	check(wanted.all(func(s): return shaders.has(s)) and shaders.size()==wanted.size(),"The warm-up prepares the copies for the chart's scenes on the stage and the road (%d)" % shaders.size())
	check(not shaders.has(SynkWildScenes.shader_with(stage_shader,SynkWildScenes.index("haze"))),"Scenes the chart does not use are not prepared")
	check(world.stage_fx_ready.is_empty(),"A copy counts as prepared only once it has been drawn")
	world.begin_warmup(false)
	var steps=0
	while world.warming and steps<500: world.step_warmup();steps+=1
	world.end_warmup()
	var key="%s|%d" % [stage_shader.resource_path,SynkWildScenes.index("confetti")]
	check(world.stage_fx_ready.has(key) and world.stage_fx_ready.has("%s|-1" % road_shader.resource_path),"Drawn by the warm-up, the copies are prepared")
	# The stage swaps to the copy for what plays.
	world.wild_age=-1.0
	for i in 3: await process_frame
	var stage_mat:ShaderMaterial=world.cover_backdrop.material_override
	check(stage_mat.shader==SynkWildScenes.shader_with(stage_shader,-1),"With no scene playing the stage draws with the copy with none")
	var floor_mat:ShaderMaterial=world.ssrg_theme.original_stage.horizon_floor.material_override
	check(floor_mat.shader==SynkWildScenes.shader_with(road_shader,-1),"So does the Horizon road")
	world.go_wild("confetti",6.0,{})
	for i in 2: await process_frame
	check(stage_mat.shader==SynkWildScenes.shader_with(stage_shader,SynkWildScenes.index("confetti")) and floor_mat.shader==SynkWildScenes.shader_with(road_shader,SynkWildScenes.index("confetti")),"A scene playing swaps in its own copy")
	check(stage_mat.get_shader_parameter("wild")>0.0 and floor_mat.get_shader_parameter("wild")>0.0,"Its settings carry over to the copy")
	world.go_wild("haze",6.0,{})
	for i in 2: await process_frame
	check(stage_mat.shader==stage_shader,"A scene with no copy prepared plays on the shader with every scene")
	# Leaving play: back to the shader with every scene (the recorder and previews pick from it).
	world.wild_age=-1.0
	game.mode="menu"
	check(world.stage_fx_shader(stage_shader)==stage_shader,"Out of play again: the shader with every scene")
	game.queue_free();await process_frame
	print("FAILURES: %d" % failures)
	quit(failures)
