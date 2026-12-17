extends SceneTree
# A short autoplay of SYNK mode's Pill notes (taps, holds, flicks, slides with bends) for a video:
# Godot --path . --write-movie out.ogv --fixed-fps 60 -s godot_tests/record_pill_play.gd
func _initialize() -> void: run.call_deferred()
func run() -> void:
	root.size=Vector2i(1280,720)
	var game=load("res://scenes/main.tscn").instantiate();root.add_child(game)
	await process_frame;await process_frame
	var notes=[]
	var t=2.0
	for bar in 6:
		for i in 4: notes.append(SynkChart.note(t+i*.25,[1,4,8,11,3,9][(bar+i)%6]))
		var h=SynkChart.note(t+1.0,[6,2,10][bar%3],"hold");h.duration=.75;notes.append(h)
		notes.append(SynkChart.note(t+1.25,[10,7,3][bar%3],"flick"))
		var s=SynkChart.note(t+1.5,[2,10,4][bar%3],"slide");s.duration=1.0;s.ssrg_path=true
		var mid=[8,4,10][bar%3];var to=[4,9,7][bar%3]
		s.path=[{"offset":0.0,"lane":float([2,10,4][bar%3])},{"offset":.5,"lane":float(mid)},{"offset":1.0,"lane":float(to)}]
		s.end_lane=to;s.checkpoints=[.5];notes.append(s)
		t+=2.75
	game.highway_style="synk";game.stage_intro_enabled=false;game.synk_note_design="pill";game.synk_highway_design="classic"
	game.start_game(notes,true)
	game.field.world.refresh_highway_look()
	var start=Time.get_ticks_msec()
	while game.song_time<t+.5 and Time.get_ticks_msec()-start<120000: await process_frame
	quit(0)
