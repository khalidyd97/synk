extends RefCounted
# SYNK's cards: which ones exist, what a pack costs and holds, and what this player owns.
# Coins come only from playing songs (earn), never from real money. Everything is kept on the device in
# user://cards.json, and a pack is saved the moment it is bought: closing the app mid-opening loses nothing.
const PATH = "user://cards.json"
# TESTING: packs cost nothing and the coins never run out. The real balance is left as it is, so setting this
# to false brings the normal shop back with the coins the player had.
const ENDLESS_FOR_TESTING = true
const WELCOME = 1000         # a first look at the shop: two packs' worth
const PER_PACK = 5
const COINS_PER_NOTE = .8
const MOST_NOTES = 500       # a very long chart pays no more than this many notes
# odds are percent per card; refund is what a card you already have turns into.
const GRADES = [
	{"name": "Single", "odds": 50.0, "refund": 20, "color": Color("d9d4ca")},
	{"name": "EP", "odds": 28.0, "refund": 30, "color": Color("8fcfc2")},
	{"name": "Album", "odds": 14.0, "refund": 60, "color": Color("ff8a5b")},
	{"name": "Gold", "odds": 6.5, "refund": 200, "color": Color("ffd36a")},
	{"name": "Platinum", "odds": 1.5, "refund": 500, "color": Color("cfd8ff")},
]
const GOLD = 3
const PACKS = [
	{"id": "synk", "name": "First Press", "about": "5 SYNK cards", "price": 500, "daily": true, "colors": ["c8482b", "5b1a17", "ffb27a"]},
	{"id": "gold", "name": "Gold Press", "about": "5 SYNK cards, 1 is Gold or better", "price": 1500, "colors": ["d8a63c", "5e3d10", "fff0b8"]},
	{"id": "songs", "name": "Your Songs", "about": "5 cards from your own covers", "price": 600, "colors": ["3f5f9e", "17203f", "a9c6ff"]},
]
# id, name, grade, picture (card_face.gdshader), its three colours: ground, shade, light.
const CARDS = [
	["s01", "First Light", 0, 2, "f3c9a0", "e0785a", "fff1d6"], ["s02", "Static", 0, 4, "2b2d33", "17181c", "d9d4ca"],
	["s03", "Side B", 0, 3, "d8d0bf", "1a1a1d", "e2674a"], ["s04", "Low Tide", 0, 1, "e9e2d2", "9db8b4", "35585c"],
	["s05", "Night Bus", 0, 6, "15182a", "39406b", "f0b35a"], ["s06", "Paper Moon", 0, 0, "3a4152", "20242e", "f2ead6"],
	["s07", "Foothills", 0, 8, "e8c9a5", "7c5b4a", "f7ead2"], ["s08", "Long Way Home", 0, 9, "1c1f2b", "2f3650", "c98d6a"],
	["s09", "Loose Change", 0, 7, "2c3a37", "172220", "d9b774"], ["s10", "Open Window", 0, 5, "bcd3d6", "7fa5ad", "fbf6e6"],
	["e01", "Blue Hour", 1, 8, "6f8fc4", "1d2a4d", "f3d6c8"], ["e02", "Slow Dance", 1, 1, "f0c4bd", "c4617a", "4a1f3d"],
	["e03", "Rooftops", 1, 6, "2a1b33", "6b3a68", "ff9d7a"], ["e04", "Second Sun", 1, 2, "1f3a4a", "2f8f8a", "ffe08a"],
	["e05", "Satellite", 1, 7, "111a33", "0a0f1f", "8fd0e8"], ["e06", "Rewind", 1, 3, "e6a23c", "221a14", "f7e7c4"],
	["e07", "Confetti", 1, 4, "e8553f", "8f1f3a", "ffe3a8"], ["e08", "Spotlight", 1, 5, "24143d", "4a2580", "e7b7ff"],
	["a01", "Red Planet", 2, 0, "3d0f14", "1a0709", "ff6a3d"], ["a02", "Undertow", 2, 1, "0f2b3d", "1c6b7a", "9fe8d6"],
	["a03", "Midnight Drive", 2, 9, "120a24", "4b1a6b", "ff5f8f"], ["a04", "Skyline", 2, 6, "0d1f2b", "1f5a66", "8ff0d0"],
	["a05", "Aurora", 2, 8, "2fae8f", "0d1a2f", "c8ffe0"], ["a06", "Full Circle", 2, 7, "3a1236", "1b0819", "ffb0c8"],
	["g01", "Golden Hour", 3, 2, "7a2f12", "d8791e", "ffe9a0"], ["g02", "Encore", 3, 5, "3a2206", "a86a12", "ffe7a3"],
	["g03", "Gold Record", 3, 3, "2a1a08", "8a5a12", "ffd875"], ["g04", "Crown", 3, 7, "2b1a05", "140c03", "ffd36a"],
	["p01", "Eclipse", 4, 0, "101830", "05070d", "dfe8ff"], ["p02", "Standing Ovation", 4, 5, "1a2450", "4f63b8", "ffffff"],
]

var coins = 0
var endless = ENDLESS_FOR_TESTING
var owned: Dictionary = {}   # card id -> {"count", "grade", "first" (order it arrived), and a song card's "title" and "artist"}
var free_day = ""            # the day the free pack was last opened
var opened = 0
var path = PATH
var rng = RandomNumberGenerator.new()

func _init(at: String = PATH) -> void:
	path = at; rng.randomize(); restore()

func restore() -> void:
	for file in [path, path + ".bak"]:
		if not FileAccess.file_exists(file): continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
		if not data is Dictionary or not data.get("owned") is Dictionary: continue
		coins = maxi(0, int(data.get("coins", 0))); free_day = str(data.get("free_day", "")); opened = int(data.get("opened", 0))
		owned = {}
		for id in data.owned:
			var entry: Variant = data.owned[id]
			if entry is Dictionary:
				entry.count = maxi(1, int(entry.get("count", 1))); entry.grade = clampi(int(entry.get("grade", 0)), 0, GRADES.size() - 1)
				entry.first = int(entry.get("first", 0)); owned[str(id)] = entry
		return
	coins = WELCOME

func save() -> bool:
	return SynkLibrary.atomic_write(path, {"coins": coins, "free_day": free_day, "opened": opened, "owned": owned}) == OK

# --- Cards ---
static func card(id: String) -> Dictionary:
	for row in CARDS:
		if row[0] == id: return _described(row)
	return {}
static func _described(row: Array) -> Dictionary:
	return {"id": row[0], "name": row[1], "grade": row[2], "art": row[3], "colors": [Color(row[4]), Color(row[5]), Color(row[6])]}
static func all_cards() -> Array: return CARDS.map(_described)
static func of_grade(grade: int) -> Array: return all_cards().filter(func(c): return int(c.grade) == grade)
static func song_card(song: Dictionary, grade: int) -> Dictionary:
	return {"id": "song:" + str(song.id), "name": str(song.title), "artist": str(song.get("artist", "")), "grade": grade, "song": str(song.id)}
# The song cards owned, best first, then newest.
func song_cards() -> Array:
	var result: Array = []
	for id in owned:
		if not str(id).begins_with("song:"): continue
		var entry: Dictionary = owned[id]
		result.append(song_card({"id": str(id).trim_prefix("song:"), "title": entry.get("title", ""), "artist": entry.get("artist", "")}, int(entry.grade)))
	result.sort_custom(func(a, b): return int(a.grade) > int(b.grade) or (int(a.grade) == int(b.grade) and int(owned[a.id].first) > int(owned[b.id].first)))
	return result
func count(id: String) -> int: return int(owned[id].count) if owned.has(id) else 0
func collected() -> int: return CARDS.filter(func(row): return owned.has(row[0])).size()

# --- Packs ---
static func pack(id: String) -> Dictionary:
	for entry in PACKS:
		if entry.id == id: return entry
	return {}
static func today() -> String: return Time.get_date_string_from_system()
func is_free(id: String) -> bool: return bool(pack(id).get("daily", false)) and free_day != today()
func price(id: String) -> int: return 0 if is_free(id) else int(pack(id).price)
func missing(id: String) -> int: return 0 if endless else maxi(0, price(id) - coins)

func roll_grade(lowest: int = 0) -> int:
	var total = 0.0
	for g in range(lowest, GRADES.size()): total += float(GRADES[g].odds)
	var at = rng.randf() * total
	for g in range(lowest, GRADES.size()):
		at -= float(GRADES[g].odds)
		if at < 0.0: return g
	return GRADES.size() - 1

# Pays for a pack and hands over its cards, or returns nothing when it cannot be bought (too few coins, or
# too few songs for a song pack) or saved. `songs` are the ones with a cover: {"id", "title", "artist"}.
# Each card comes with "fresh" (not owned before), "better" (a song card in a higher grade) and "refund".
func open(id: String, songs: Array = []) -> Array:
	if pack(id).is_empty() or missing(id) > 0: return []
	if id == "songs" and songs.size() < PER_PACK: return []
	var before = {"coins": coins, "free_day": free_day, "opened": opened, "owned": owned.duplicate(true)}
	var was_free = is_free(id)
	if not endless: coins -= price(id)
	opened += 1
	if was_free: free_day = today()
	var pulls: Array = []
	var left = songs.duplicate()
	for i in PER_PACK:
		var grade = roll_grade(GOLD if id == "gold" and i == PER_PACK - 1 else 0)
		var pull: Dictionary
		if id == "songs": pull = song_card(left.pop_at(rng.randi_range(0, left.size() - 1)), grade)
		else:
			# No card twice in one pack while its grade has others.
			var choices = of_grade(grade)
			var unseen = choices.filter(func(c): return not pulls.any(func(p): return p.id == c.id))
			if not unseen.is_empty(): choices = unseen
			pull = choices[rng.randi_range(0, choices.size() - 1)]
		_take(pull); pulls.append(pull)
	# The best card is turned over last.
	pulls.sort_custom(func(a, b): return int(a.grade) < int(b.grade))
	if save(): return pulls
	coins = before.coins; free_day = before.free_day; opened = before.opened; owned = before.owned
	return []

func _take(pull: Dictionary) -> void:
	pull.fresh = not owned.has(pull.id); pull.better = false; pull.refund = 0
	if pull.fresh:
		owned[pull.id] = {"count": 1, "grade": pull.grade, "first": owned.size() + 1}
	else:
		var entry: Dictionary = owned[pull.id]
		entry.count = int(entry.count) + 1
		pull.better = int(pull.grade) > int(entry.grade)
		if pull.better: entry.grade = pull.grade
		elif not endless: pull.refund = int(GRADES[pull.grade].refund); coins += pull.refund
	if pull.has("song"): owned[pull.id].title = pull.name; owned[pull.id].artist = pull.artist

# --- Coins for a finished song ---
static func reward(hit: int, accuracy: float, misses: int, all_perfect: bool) -> int:
	var amount = clampi(hit, 0, MOST_NOTES) * COINS_PER_NOTE * clampf(accuracy, 0.0, 100.0) / 100.0
	if hit > 0 and misses == 0: amount *= 1.6 if all_perfect else 1.3
	return roundi(amount)
func earn(amount: int) -> int:
	if amount <= 0: return 0
	coins += amount
	if save(): return amount
	coins -= amount
	return 0
