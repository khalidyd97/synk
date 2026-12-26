extends Node
# Keeps the take being recorded on the device, so that the app being closed in the middle of it (by iOS, a
# crash or an empty battery) loses nothing. It is written a moment after every change and at once on a pause.
# The next time that chart opens in the editor, the take comes up in the take review, to keep or discard.
const EVERY = 1.0
var game: Control
var wait = 0.0
var written = 0        # hash of what is on disk
var looked = ""        # the chart already checked since the editor opened

func path() -> String: return "user://drafts/" + str(game.song.id) + "_" + game.features.current_variant + ".take"

func recording() -> bool:
	return game.recorder.active and (game.mode == "record" or (game.mode == "paused" and game.paused_mode == "record"))

func _process(delta: float) -> void:
	if recording():
		looked = ""
		wait -= delta
		if wait <= 0: wait = EVERY; write()
		return
	if game.mode != "editor": looked = ""; return
	if looked == game.recorder.key() or game.recorder.active or game.recorder.review or game.recorder.setup: return
	looked = game.recorder.key()
	offer()

func write() -> void:
	# Notes of the chart itself moved in Correct live in its draft, as in the editor.
	game.features.autosave()
	var recorder = game.recorder
	if game.capture.notes.is_empty() and recorder.takes.is_empty():
		if written != 0: clear()
		return
	var data = {"region": recorder.region, "config": recorder.config, "takes": recorder.takes, "notes": game.capture.notes}
	var now = hash(data)
	if now == written: return
	var file = FileAccess.open(path() + ".tmp", FileAccess.WRITE)
	if file == null: return
	file.store_var(data); file.close()
	if DirAccess.rename_absolute(path() + ".tmp", path()) == OK: written = now

func clear() -> void:
	written = 0
	if FileAccess.file_exists(path()): DirAccess.remove_absolute(path())

# Brings a take left behind into the take review. Returns whether there was one.
func offer() -> bool:
	if not FileAccess.file_exists(path()): return false
	var file = FileAccess.open(path(), FileAccess.READ)
	var data = file.get_var() if file else null
	if file: file.close()
	if not data is Dictionary or not data.get("region") is Vector2 or not data.get("config") is Dictionary or not data.get("takes") is Array or not SynkChart.valid(data.get("notes")):
		clear(); return false
	var recorder = game.recorder
	recorder.config = data.config; recorder.region = data.region; recorder.bank_key = recorder.key()
	recorder.provisional = false; recorder.continuing = false; recorder.highlights.clear()
	recorder.baseline = game.document.notes.duplicate(true)
	recorder.takes = data.takes
	if not data.notes.is_empty(): recorder.takes.append({"notes": recorder.prepare(data.notes), "raw": data.notes})
	if recorder.takes.is_empty(): clear(); return false
	recorder.selected_take = recorder.takes.size() - 1
	recorder.apply_take(recorder.takes[-1].notes)   # from here it is in the chart's draft
	clear()
	recorder.show_review()
	game.tell("Your last take was not finished. Keep it or discard it.")
	return true
