extends SceneTree
# Settings > Visuals > Notes with SYNK mode's Pill design: every setting on the page is changed
# through its own control, then a frame of play is drawn with it. Screenshots go to
# recordings/pill/settings_<name>.png. Every setting is put back afterwards.
var failures=0
func check(ok: bool,message: String) -> void:
	if not ok: failures+=1; push_error(message)
func _initialize() -> void: run.call_deferred()
func shot(name: String) -> void:
	# Screenshots only with a real renderer (run it with Godot directly); the suite runs headless.
	await process_frame
	if DisplayServer.get_name()=="headless": return
	await create_timer(1.0).timeout; await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://recordings/pill/settings_"+name+".png")

func play_frame(g, name: String) -> void:
	# Taps, a hold, a flick and a bent slide with a connector, frozen mid-highway.
	var notes=[SynkChart.note(4.0,2),SynkChart.note(4.3,9,"flick")]
	var hold=SynkChart.note(4.15,6,"hold"); hold.duration=.8; notes.append(hold)
	var slide=SynkChart.note(4.6,3,"slide"); slide.duration=1.0; slide.ssrg_path=true; slide.end_lane=8; slide.checkpoints=[.5]
	slide.path=[{"offset":0.0,"lane":3.0},{"offset":.5,"lane":10.0},{"offset":1.0,"lane":8.0}]
	notes.append(slide)
	g.start_game(notes,true); g.field.world.refresh_highway_look()
	# Autoplay until the hold is held and the slide is on its way in.
	var start=Time.get_ticks_msec()
	while g.song_time<4.45 and Time.get_ticks_msec()-start<20000: await process_frame
	check(g.song_time>=4.45,name+": the song plays")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://recordings/pill/settings_"+name+".png")
	g.set_mode("menu"); await process_frame

func run() -> void:
	AudioServer.set_bus_mute(0,true)
	root.size=Vector2i(1280,720)
	var g=load("res://scenes/main.tscn").instantiate(); root.add_child(g); await process_frame
	await create_timer(2.0).timeout   # past the loading screen
	g.stage_intro_enabled=false; g.highway_style="synk"; g.synk_highway_design="classic"
	var before={"design":g.synk_note_design,"size":g.note_size,"trail":g.trail_style,"thickness":g.note_thickness}
	var s=g.settings_panel
	g.open_lobby_settings(); s.show_page("visuals",false); s.show_section("notes",false); await process_frame

	# Note design: Pill, Circle, Ceramic Crystal and Prism Glass are offered (the rest are archived), as cards; tapping one applies at once.
	check(g.synk_note_design_choices()==["pill","circle","ceramic","prism","prism_circle"],"Pill, Circle, Ceramic, Prism and Prism Circle are offered")
	check(s.note_design_cards.keys()==["pill","circle","ceramic","prism","prism_circle"],"The note selector shows a card for each")
	s.note_design_cards.circle.pressed.emit()
	check(g.synk_note_design=="circle" and g.synk_gem_notes(),"Tapping the Circle card applies it")
	g.change_synk_note_design("glass")
	check(g.synk_note_design=="prism_circle" and g.synk_flat_notes()==g.synk_art(),"An archived design falls back to Prism Circle, which lies on the road")
	s.note_design_cards.pill.pressed.emit()
	check(g.synk_note_design=="pill" and g.synk_art_notes(),"Tapping the Pill card applies it")
	await process_frame
	var preview=null
	for child in s.pages.visuals.sections.notes.list.get_children():
		if child.get_script()==preload("res://scripts/note_appearance_preview.gd"): preview=child
	check(preview!=null and preview.heads[0].texture.resource_path.ends_with("pill/tap1.png"),"The preview shows the Pill notes")
	await shot("page_pill")

	# Note size, through its stepper: smallest and largest.
	for value in [60,125]:
		s.sizing_inputs.note_size.value=value; await process_frame
		check(is_equal_approx(g.note_size,value/100.0),"Note size %d%% applies" % value)
		await shot("page_size_%d" % value)
		g.close_lobby_settings(); await play_frame(g,"play_size_%d" % value); g.open_lobby_settings(); s.show_page("visuals",false); s.show_section("notes",false)
	s.sizing_inputs.note_size.value=100; await process_frame

	# Trail style: both choices.
	for index in 2:
		s.trail_style_input.select(index); s.trail_style_input.item_selected.emit(index)
		check(g.trail_style==("solid" if index==1 else "neon"),"Trail style %d applies" % index)
		g.close_lobby_settings(); await play_frame(g,"play_trail_%s" % g.trail_style); g.open_lobby_settings(); s.show_page("visuals",false); s.show_section("notes",false)

	# Note thickness: every level.
	for level in 4:
		s.note_thickness_input.select(level); s.note_thickness_input.item_selected.emit(level)
		check(g.note_thickness==level,"Note thickness %d applies" % level)
		if level in [0,3]:
			g.close_lobby_settings(); await play_frame(g,"play_thickness_%d" % level); g.open_lobby_settings(); s.show_page("visuals",false); s.show_section("notes",false)

	# Put everything back.
	g.change_synk_note_design(before.design); g.change_note_sizing("note_size",before.size)
	g.change_trail_style(before.trail); g.change_note_thickness(before.thickness)
	g.close_lobby_settings()
	print("PASS" if failures==0 else "FAIL %d" % failures)
	quit(1 if failures else 0)
