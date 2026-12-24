extends SceneTree
# A gem hold or slide ends on its start note's own gem, sized to cover the trail's end: wider than the
# trail, from half the start gem up to all of it, with the trail's end cut to fit under it.
var failures=0
func check(ok: bool, text: String) -> void:
	if not ok: failures+=1; push_error(text)
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var game=load("res://scenes/main.tscn").instantiate(); root.add_child(game)
	await process_frame; await process_frame
	game.start_game([SynkChart.note(2,2)],false)
	game.ssrg_playable_run=true; game.ssrg_forced_run=true; game.ssrg_lane_count=13; game.highway_style="synk"; game.synk_highway_design="horizon"
	game.field.world.refresh_highway_look(); await process_frame
	var world=game.field.world
	var hold=SynkChart.note(2,2,"hold"); hold.duration=.7
	var slide=SynkChart.note(2,3,"slide"); slide.duration=.7; slide.end_lane=8; slide.path=[{"offset":0.0,"lane":3.0},{"offset":.7,"lane":8.0}]
	var curve=slide.duplicate(true)
	for point in curve.path: point.curve=true
	for design in ["prism_circle","pill","circle","ceramic","prism"]:
		game.synk_note_design=design
		for width in [.4,1.0,2.0]:
			game.trail_width=width
			for kind in ["hold","slide","curve"]:
				var name="%s_%s_%s"%[design,kind,width]
				world.build_note_node(name,{"hold":hold,"slide":slide,"curve":curve}[kind])
				var node=world.notes[name].node
				var head=node.get_child(0); var end=node.get_node("SustainEndCap")
				var trail=node.get_children().filter(func(n): return n is MeshInstance3D and n.mesh is ArrayMesh)[0].mesh.surface_get_material(0)
				var half: float=trail.get_shader_parameter("ssrg_half_width"); var under: Vector2=trail.get_shader_parameter("end_gem")
				var gem: Vector2=world.start_gem_half(false)*end.scale.x
				check(end.mesh==head.mesh and head.scale==Vector3.ONE and end.scale.x>=.5 and end.scale.x<=1.0,"%s ends on its start gem, half to full size (%.2f)"%[name,end.scale.x])
				check(under.x<gem.x and under.y<gem.y,"%s's trail end fits under its gem"%name)
				if end.scale.x<1.0: check(gem.x>half*1.05,"%s's gem is wider than its trail"%name)
				if design in ["prism_circle","pill","circle"]: check(end.material_override==head.material_override,"%s ends on the start's own gem"%name)
	game.synk_note_design="prism_circle"; game.trail_width=1.0
	var normal: float=world.end_gem_scale(10.0,false)
	check(is_equal_approx(world.end_gem_scale(0.0,false),.5) and is_equal_approx(world.end_gem_scale(10000.0,false),1.0) and normal>=.5,"Never under half the start gem nor over all of it")
	game.audio.stop(); game.queue_free(); await process_frame
	if failures==0: print("Gem end: PASS")
	else: print("Gem end: FAILED")
	quit(failures)
