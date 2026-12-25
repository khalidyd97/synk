extends SceneTree
# The notes move by the engine's frame time, so that must always add up to real time. Godot's delta
# smoothing counts at least one frame of the refresh rate it settled on, so when a phone's screen
# goes from 60 to 120 Hz (an iPhone showing the volume bar or a notification) every frame counted
# double and the song ran ahead. It is off (project.godot); this changes the rate while running.
var failures = 0
var total = 0.0
var since = 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: run.call_deferred()
func _process(delta: float) -> bool:
	total += delta
	return false
func measure(seconds: float) -> float:
	await process_frame
	total = 0.0; since = Time.get_ticks_usec()
	await create_timer(seconds, true, false, true).timeout
	return total / (float(Time.get_ticks_usec() - since) / 1000000.0)
func run() -> void:
	check(not bool(ProjectSettings.get_setting("application/run/delta_smoothing", true)), "Delta smoothing is off in the project")
	check(not OS.delta_smoothing, "Delta smoothing is off in the running game")
	Engine.max_fps = 60
	await measure(5.5)   # long enough for the smoothing, if it were on, to settle on 60
	for rate in [120, 60, 120]:
		Engine.max_fps = rate
		var speed = await measure(1.0)
		check(absf(speed - 1.0) < .06, "At %d frames a second the game runs at normal speed (%.2fx)" % [rate, speed])
	print("Steady speed failures: ", failures); quit(failures)
