extends SceneTree
# Lists every texture on screen during autoplay with an own-art skin (SBTS, or PLEDIS with -- pledis) that is not
# that game's art: a texture counts as the skin's when it lives under res://assets/ssrg/<skin>/ or is one of the
# sprites SsrgGameArt.use_skin swaps for the skin's version. Run windowed: ... --script res://godot_tests/audit_sbts_art.gd
var seen := {}
func _initialize() -> void: run.call_deferred()
func run() -> void:
	AudioServer.set_bus_mute(0,true)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	var saved_old=game.prefs.get_value("highway","old_ssrg_ui",false)
	var saved_look=game.prefs.get_value("highway","ssrg_look","")
	var skin=OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size()>0 else "sbts"
	game.prefs.set_value("highway","old_ssrg_ui",false);game.prefs.set_value("highway","ssrg_look",skin)
	game.stage_intro_enabled=false
	var notes=[]
	for i in 60:
		var n=SynkChart.note(2.0+i*.2,[0,4,8,12][i%4])
		if i%5==2: n.kind="hold";n.duration=.6
		notes.append(n)
	var s=SynkChart.note(4.1,0,"slide");s.duration=.8;s.end_lane=8;s.ssrg_path=true
	s.path=[{"offset":0.0,"lane":0.0},{"offset":.4,"lane":4.0},{"offset":.8,"lane":8.0}]
	notes.append(s);notes.sort_custom(func(a,b):return a.time<b.time)
	game.ssrg_playable_run=true;game.ssrg_lane_count=4;game.highway_style="ssrg"
	game.field.world.refresh_highway_look()
	game.start_game(notes,true)
	var start=Time.get_ticks_msec()
	while game.song_time<12.0 and Time.get_ticks_msec()-start<40000:
		await process_frame
		if Engine.get_process_frames()%10==0: collect(root)
	var swapped:={}
	var list=SsrgGameArt.SKIN_ART[skin]
	for rel in list.ART: swapped[list.BUILT_IN+rel]=true
	var shared:=[]
	for path in seen:
		if path.begins_with("res://assets/ssrg/%s/" % skin) or swapped.has(path): continue
		shared.append("%s   <- %s" % [path, seen[path]])
	shared.sort()
	print("NON-%s ART ON SCREEN: %d" % [skin.to_upper(), shared.size()])
	for line in shared: print("  ",line)
	game.prefs.set_value("highway","old_ssrg_ui",saved_old);game.prefs.set_value("highway","ssrg_look",saved_look)
	game.prefs.save("user://preferences.cfg")
	quit(0)

func collect(node: Node) -> void:
	if node is CanvasItem and not node.is_visible_in_tree(): return
	if node is Node3D and not node.is_visible_in_tree(): return
	var mats:=[]
	if node is GeometryInstance3D and node.material_override: mats.append(node.material_override)
	if node is MeshInstance3D and node.mesh:
		for i in node.mesh.get_surface_count():
			var m=node.get_active_material(i)
			if m: mats.append(m)
	if node is CanvasItem and node.material: mats.append(node.material)
	for m in mats:
		if m is ShaderMaterial and m.shader:
			for u in m.shader.get_shader_uniform_list():
				var v=m.get_shader_parameter(u.name)
				if v is Texture2D and v.resource_path!="": seen[v.resource_path]="%s (%s.%s)" % [node.name,m.shader.resource_path.get_file(),u.name]
		elif m is StandardMaterial3D and m.albedo_texture and m.albedo_texture.resource_path!="":
			seen[m.albedo_texture.resource_path]="%s (albedo)" % node.name
	for prop in ["texture","texture_normal"]:
		if prop in node:
			var t=node.get(prop)
			if t is Texture2D and t.resource_path!="": seen[t.resource_path]="%s (%s)" % [node.name,prop]
	for child in node.get_children(): collect(child)
