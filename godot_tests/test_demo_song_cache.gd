extends SceneTree
# The built-in song's audio (library.gd synth_demo) is made once and kept in user://: the kept copy
# plays exactly the samples it was made from, a damaged copy is made again, and the second launch
# reads it instead of making it.
var failures=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
	else: print("  ok: ",label)
func _initialize():run.call_deferred()
func run():
	var path:String=SynkLibrary.DEMO_CACHE
	var made:PackedByteArray=SynkLibrary.synth_demo_samples(16000,96)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var first:AudioStreamWAV=SynkLibrary.synth_demo()
	check(first.data==made and first.mix_rate==16000 and first.format==AudioStreamWAV.FORMAT_16_BITS,"Made on the first launch")
	check(FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path)==made,"Kept for the next launch")
	var start=Time.get_ticks_msec()
	var second:AudioStreamWAV=SynkLibrary.synth_demo()
	check(second.data==made,"The kept copy plays the same samples")
	check(Time.get_ticks_msec()-start<200,"Read back instead of made again")
	# A cut-short copy (an interrupted write) is made again.
	var file=FileAccess.open(path,FileAccess.WRITE); file.store_buffer(made.slice(0,1000)); file.close()
	check(SynkLibrary.synth_demo().data==made,"A damaged copy is made again")
	check(FileAccess.get_file_as_bytes(path).size()==made.size(),"and kept whole")
	print("Demo song cache failures: ",failures)
	quit(failures)
