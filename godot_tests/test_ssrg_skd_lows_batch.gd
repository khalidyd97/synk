extends SceneTree
## SKD low-impact batch (docs/ssrg-vs-skd-gameplay-differences.md notes-3, notes-5, scoring-5, audio-10/timing-6,
## extra-4, extra-5 and the combo-milestone open question). Imported SSRG songs follow SKD; SYNK's own charts on
## SSRG rules ("forced" runs) keep their look and rules.
const Import=preload("res://scripts/ssrg_import.gd")
const Main=preload("res://scripts/main.gd")
const Stage=preload("res://scripts/ssrg_stage.gd")
const PLAIN_GUIDE=preload("res://assets/ssrg/imported/guide_original.png")
var failures=0
var game

func check(ok:bool,label:String) -> void:
	if not ok:failures+=1;push_error(label)

func freeze(node:Node) -> void:
	node.set_process(false);node.set_physics_process(false)
	for child in node.get_children():freeze(child)

func use_run(forced:bool) -> void:
	game.ssrg_playable_run=true;game.ssrg_forced_run=forced;game.ssrg_lane_count=13;game.highway_style="ssrg"

func start_run(forced:bool,notes:Array) -> void:
	game.stage_intro_enabled=false;use_run(forced)
	game.start_game(notes,false);game.countdown=0;game.gameplay_start_lead=0;game.start_go_pending=false
	while game.field.world.prebuilding:game.field.world.step_prebuild()
	use_run(forced)

func guide_chart() -> Array:
	var special=SynkChart.note(4.0,0);special.ssrg_special=1;special.ssrg_order=0
	var plain=SynkChart.note(4.0,SynkChart.MAX_LANE);plain.ssrg_order=1
	return [special,plain]

func hold_chart() -> Array:
	var hold=SynkChart.note(4.0,6,"hold");hold.duration=2.0;hold.checkpoints=[.5,1.0,1.5];hold.ssrg_order=0
	hold.ssrg_orders=[{"offset":0.0,"order":0},{"offset":.5,"order":1},{"offset":1.0,"order":2},{"offset":1.5,"order":3},{"offset":2.0,"order":4}]
	return [hold]

func trail_materials(node:Node,found:Array) -> Array:
	if node is MeshInstance3D:
		var mesh:Mesh=node.mesh
		for surface in (mesh.get_surface_count() if mesh else 0):
			var material=mesh.surface_get_material(surface)
			if material is ShaderMaterial and material.shader==preload("res://scripts/solid_trail.gdshader"):found.append(material)
		if node.material_override is ShaderMaterial and node.material_override.shader==preload("res://scripts/solid_trail.gdshader"):found.append(node.material_override)
	for child in node.get_children():trail_materials(child,found)
	return found

# A SEQ chart: SEQInfo header, one 0x70-byte SEQTempo block per tempo from 0x40, then 24-byte records.
func seq_bytes(tempos:Array,records:Array,ticks:int=256) -> PackedByteArray:
	var header=maxi(0x58,0x40+tempos.size()*0x70+16)
	var bytes=PackedByteArray();bytes.resize(header+records.size()*24)
	bytes.encode_double(0x08,100.0);bytes.encode_u32(0x10,ticks);bytes.encode_s32(0x20,tempos.size());bytes.encode_u32(0x2c,records.size())
	for i in tempos.size():
		bytes.encode_s32(0x40+i*0x70,int(tempos[i][0]));bytes.encode_double(0x40+i*0x70+0x10,float(tempos[i][1]))
	for i in records.size():
		var at=header+i*24;var r:Array=records[i]
		bytes.encode_s64(at,int(r[0]));bytes.encode_u32(at+8,int(r[1]));bytes.encode_u32(at+12,int(r[2]));bytes.encode_u32(at+16,int(r[3]))
	return bytes

func note_at(chart:Dictionary,tick:int) -> Dictionary:
	for n in chart.notes:
		if int(n.ssrg_tick)==tick:return n
	return {}

func _initialize() -> void:run.call_deferred()

func run() -> void:
	root.size=Vector2i(1440,640)
	game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	freeze(game)
	game.ssrg_health_disabled=false
	var world=game.field.world

	# notes-3: RenderNoteGuide swaps to GuideSpecialSprite ('gem_guide 01') for a special note.
	check(Stage.GEM_GUIDE.get_size()==Vector2(212,116),"gem_guide 01 is SKD's 212x116 sprite")
	check(Stage.GEM_GUIDE!=PLAIN_GUIDE,"gem_guide 01 is its own art")
	for forced in [false,true]:
		start_run(forced,guide_chart())
		var stage=world.ssrg_theme.original_stage
		stage.configure(world);stage.visible=true;game.lane_rings=true
		game.song_time=4.0-game.note_travel_seconds()*.1
		stage.update(world)
		var special_ring:MeshInstance3D=stage.receptors[0];var plain_ring:MeshInstance3D=stage.receptors[12]
		check(special_ring.visible and plain_ring.visible,("Forced" if forced else "Imported")+": both guides show")
		var special_art=special_ring.material_override.get_shader_parameter("artwork")
		var plain_art=plain_ring.material_override.get_shader_parameter("artwork")
		check(plain_art==PLAIN_GUIDE,("Forced" if forced else "Imported")+": a plain note keeps note_guide 01")
		check(is_equal_approx(special_ring.scale.x,plain_ring.scale.x),("Forced" if forced else "Imported")+": the special guide keeps the plain guide's size")
		if forced:check(special_art==PLAIN_GUIDE,"Forced: a special note keeps SYNK's one guide")
		else:check(special_art==Stage.GEM_GUIDE,"Imported: a special note's guide is gem_guide 01")
		# The guide returns to note_guide 01 once the special note has gone.
		game.live[0].done=true;game.live_cursor=0;stage.update(world)
		game.set_mode("menu")

	# notes-5: LineCutOut cuts whole node-to-node segments (segment_reveal) on imported songs only.
	for forced in [false,true]:
		start_run(forced,hold_chart())
		var parent=Node3D.new();world.add_child(parent)
		world.make_ribbon(parent,game.live[0].note,0)
		var materials=trail_materials(parent,[])
		check(not materials.is_empty(),("Forced" if forced else "Imported")+": the hold has a solid trail")
		var reveal=materials.all(func(m):return bool(m.get_shader_parameter("segment_reveal")))
		if forced:check(materials.all(func(m):return not bool(m.get_shader_parameter("segment_reveal"))),"Forced: the trail keeps the per-row reveal cut")
		else:check(reveal,"Imported: every trail segment is revealed whole (SKD LineCutOut)")
		parent.queue_free();game.set_mode("menu")
	var shader_code:String=preload("res://scripts/solid_trail.gdshader").code
	check(shader_code.contains("segment_near=ssrg_progress(MODEL_MATRIX[3].z+max(CUSTOM0.y,CUSTOM0.w))") and shader_code.contains("if(segment_near<ssrg_reveal_from) discard;"),"The segment test uses the near node's linear progress against the 0.5 cut")

	# scoring-5: a MISS commits the pending rave bonus only at fever >= 2 (Fever), on imported songs and SYNK charts alike.
	for forced in [false,true]:
		start_run(forced,guide_chart())
		var model=game.ssrg_presentation;var rules=model.score_rules
		var run_name="Forced" if forced else "Imported"
		model.select_state(1);rules.score=1000.0;rules.pending_bonus=300.0
		model.judged("MISS")
		check(is_equal_approx(rules.pending_bonus,300.0) and is_equal_approx(rules.score,1000.0),run_name+": a MISS at Begin (1) leaves the bonus pending")
		check(rules.result_snapshot().score==1300,run_name+": the pending bonus still counts in the result")
		model.select_state(0);rules.pending_bonus=300.0;rules.score=1000.0;model.life=50.0;model.judged("MISS")
		check(is_equal_approx(rules.pending_bonus,300.0),run_name+": a MISS at LifeGauge (0) leaves the bonus pending")
		model.life=100.0;model.select_state(2);rules.pending_bonus=200.0;rules.score=1000.0;model.judged("MISS")
		check(is_zero_approx(rules.pending_bonus) and is_equal_approx(rules.score,1200.0),("Forced" if forced else "Imported")+": a MISS at Fever (2) commits the bonus")
		game.set_mode("menu")
	# SYNK mode keeps SSRG's rave rules (tiers and bonus) but draws the plain full-life look.
	var saved_style=game.highway_style
	game.stage_intro_enabled=false;use_run(true);game.highway_style="synk"
	game.start_game(guide_chart(),false);game.countdown=0;game.gameplay_start_lead=0;game.start_go_pending=false
	while game.field.world.prebuilding:game.field.world.step_prebuild()
	var synk_model=game.ssrg_presentation
	check(synk_model.state==game.START_RAVE and synk_model.visual_state<=1 and synk_model.weights.all(func(w):return is_zero_approx(float(w))),"SYNK mode: the run starts at Ultra Rave by the rules, drawn without rave")
	synk_model.select_state(3)
	check(synk_model.state==3,"SYNK mode: rave tiers above Fever are kept")
	game.highway_style=saved_style;game.set_mode("menu")

	# extra-4: tempo maps. One-tempo charts are timed exactly as before.
	var records=[[512,31,1,0],[768,0,0,0],[1536,12,0,0],[2048,6,0,0]]
	var one=Import.parse(seq_bytes([[0,120.0]],records))
	check(not one.is_empty(),"A one-tempo chart parses")
	var spt=60.0/120.0/256
	check(one.notes.all(func(n):return float(n.time)==(int(n.ssrg_tick)-512)*spt and float(n.ssrg_raw_time)==float(n.time)),"One tempo: times are (tick-start)*seconds_per_tick, unchanged")
	check(not one.source.has("tempo_map") and one.notes.all(func(n):return not n.has("ssrg_audio_start")),"One tempo: no tempo map or explicit start is added")
	check(float(one.length)==100.0-512*spt,"One tempo: length is unchanged")
	var two=Import.parse(seq_bytes([[0,120.0],[1024,60.0]],records))
	check(not two.is_empty() and two.source.has("tempo_map") and two.source.tempo_map.size()==2,"A two-tempo chart keeps its tempo map")
	check(absf(float(note_at(two,768).time)-.5)<1e-9,"Tempo change: a note before the change is timed at the opening tempo")
	check(absf(float(note_at(two,1536).time)-3.0)<1e-9,"Tempo change: a note after it runs at its own tempo (sec 4.0 - start 1.0)")
	check(absf(float(note_at(two,2048).time)-5.0)<1e-9,"Tempo change: later notes keep the new tempo")
	check(absf(float(two.length)-99.0)<1e-9,"Tempo change: length counts from the music-start event's real time")
	check(absf(Main.ssrg_audio_start_seconds(two.notes)-1.0)<.002,"Tempo change: the music-start silence is the start event's own 1.0 s")
	check(absf(Main.ssrg_audio_start_seconds(one.notes)-1.0)<.002,"One tempo: the music-start silence is unchanged (1.0 s)")
	var report=Import.report(seq_bytes([[0,120.0],[1024,60.0]],records))
	check(report.errors.is_empty() and not report.chart.is_empty(),"Tempo change: the validator accepts the chart")
	var broken=Import.parse(seq_bytes([[0,120.0],[0,60.0]],records))
	check(not broken.is_empty() and not broken.source.has("tempo_map"),"An unreadable tempo map falls back to the header tempo")

	# extra-5: the Bluetooth HUD icon follows the Bluetooth setting (GameControl.IsBluetooth) on imported songs.
	var hud=game.ui.find_child("SSRGScoreHud",true,false)
	var before=game.bluetooth_mode
	for forced in [false,true]:
		start_run(forced,guide_chart())
		game.bluetooth_mode=true
		if forced:check(not hud.shows_bluetooth(),"Forced: no Bluetooth icon")
		else:
			check(hud.shows_bluetooth(),"Imported: Bluetooth mode on shows the icon")
			game.bluetooth_mode=false;check(not hud.shows_bluetooth(),"Imported: Bluetooth mode off hides it")
		game.set_mode("menu")
	game.bluetooth_mode=before
	check(hud.BLUETOOTH_ICON.get_size()==Vector2(55,55),"icon_bluetooth is SKD's 55x55 sprite")

	# Combo milestones: SKD has none; SYNK's own charts keep the flare.
	for forced in [false,true]:
		start_run(forced,guide_chart())
		world.flare=0.0
		game.extras.on_judged(game.live[0],"PERFECT",50)
		if forced:check(world.flare>.9,"Forced: a 50 combo still flares")
		else:check(is_zero_approx(world.flare),"Imported: a 50 combo has no milestone flare")
		game.set_mode("menu")

	print("SSRG SKD lows batch failures: %d" % failures)
	quit(1 if failures else 0)
