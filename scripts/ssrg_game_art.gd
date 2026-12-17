class_name SsrgGameArt
# Per-game SSRG art from a game pack (tools/make_game_pack.py --app): the game's own versions of SYNK's
# SuperStar sprites (button plates, HUD labels, result titles...), each saved at the size of the sprite
# it replaces. They are swapped into the textures already loaded from res:// with
# RenderingServer.texture_replace, so every screen that preloads a sprite shows the game's version without
# knowing about packs; restore() puts the built-in pixels back. SYNK's own charts always run on the
# built-in art (main.gd restores before a run that is not an imported song).
const CATALOG = preload("res://scripts/ssrg_game_catalog.gd")

# The game whose art is in place ("" = built-in art).
static var current: String = ""
# Unified UI (Settings): one look for every SSRG game, the SYNK gold look built into the game
# (assets/ssrg_gold, scripts/ssrg_gold_look.gd, drawn by tools/make_synk_gold_ui_pack.py). Off, each game
# shows its own art.
const UNIFIED_ID = "SYNK Unified UI"
const GOLD = preload("res://scripts/ssrg_gold_look.gd")
static var unified: bool = false
# The game last asked for, so the look can be re-applied when Unified UI is switched.
static var requested: String = ""
static func unified_ready() -> bool:
	return unified
static func reapply() -> void:
	fonts.clear()
	var game_id = requested
	restore()
	apply(game_id)
# The game's colour for a role with the built-in colour's alpha kept (for SYNK's see-through panels).
static func tint(role: String, built_in: Color) -> Color:
	var value = color(role,built_in)
	return Color(value.r,value.g,value.b,built_in.a)

# res:// path -> the loaded Texture2D (held so later loads and preloads keep getting this same object).
static var held: Dictionary = {}
# res:// path -> its built-in Image, kept to restore it.
static var originals: Dictionary = {}
# The game's theme colours by role (accent, start_text, group_text, heart_on, info), from its pack.
static var colors: Dictionary = {}

# The game's colour for a role, or SYNK's built-in (SKD) colour when the game has none.
static func color(role: String, built_in: Color) -> Color:
	var value = colors.get(role)
	return Color(value[0],value[1],value[2],value[3] if value.size() > 3 else 1.0) if value is Array and value.size() >= 3 else built_in

# Puts the game's art in place (and takes any other game's out). A game without art gets the built-in art.
static func apply(game_id: String) -> void:
	requested = game_id
	var id = CATALOG.normalize(game_id) if not game_id.is_empty() else ""
	if not id.is_empty() and unified_ready(): id = CATALOG.normalize(UNIFIED_ID)
	if id == current: return
	restore()
	requested = game_id
	if id.is_empty(): return
	if id == CATALOG.normalize(UNIFIED_ID):
		apply_gold()
		return
	colors = CATALOG.pack_colors(id)
	current = id
	var art: Dictionary = CATALOG.pack_art(id)
	if art.is_empty(): return
	var folder = CATALOG.pack_dir(id)
	for path in art:
		if not str(path).begins_with("res://assets/ssrg"): continue
		if not ResourceLoader.exists(path): continue
		var texture = load(path) as Texture2D
		var file = folder.path_join(str(art[path]))
		if texture == null or not FileAccess.file_exists(file): continue
		var image = Image.load_from_file(ProjectSettings.globalize_path(file))
		if image == null or image.is_empty(): continue
		var size = Vector2i(texture.get_width(),texture.get_height())
		if image.get_size() != size: image.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
		swap(path,texture,image)
	current = id

# The built-in SYNK gold look: every sprite in GOLD.ART swapped for its gold version, and its colours.
static func apply_gold() -> void:
	colors = GOLD.COLORS.duplicate()
	for rel in GOLD.ART:
		var path = "res://assets/" + rel
		if not ResourceLoader.exists(path) or not ResourceLoader.exists(GOLD.FOLDER + rel): continue
		var texture = load(path) as Texture2D
		var gold = load(GOLD.FOLDER + rel) as Texture2D
		if texture == null or gold == null: continue
		var image = gold.get_image()
		if image == null or image.is_empty(): continue
		if image.is_compressed(): image.decompress()
		var size = Vector2i(texture.get_width(),texture.get_height())
		if image.get_size() != size: image.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
		swap(path,texture,image)
	current = CATALOG.normalize(UNIFIED_ID)

static func swap(path: String, texture: Texture2D, image: Image) -> void:
	if not originals.has(path):
		var built_in = texture.get_image()
		if built_in == null: return
		originals[path] = built_in
	image.convert(Image.FORMAT_RGBA8)
	if originals[path].has_mipmaps(): image.generate_mipmaps()
	held[path] = texture
	RenderingServer.texture_replace(texture.get_rid(),RenderingServer.texture_2d_create(image))

# Unified UI's font for SKD's built-in font file name, or null to keep the built-in font: Fira Sans
# for plain text (NotoSansCJKsc-DemiLight, IF_Std_Lt), Fira Sans Bold for bold text and buttons
# (NotoSans-Bold, ChakraPetch-Bold).
static var fonts: Dictionary = {}
static func font(built_in_name: String) -> Font:
	if not unified_ready(): return null
	var path = GOLD.FONT_BOLD if built_in_name.contains("Bold") else GOLD.FONT
	if not fonts.has(path): fonts[path] = load(path)
	return fonts[path]

# The SBTS skin (SSRG skin "sbts"): SuperStar BTS's judgement words, combo and score digits, rave gauge and
# labels, swapped over whatever the game pack shows for as long as an SBTS song is played (main.gd), then
# put back. Its art and list come from tools/make_sbts_art.py (scripts/ssrg_sbts_art.gd).
const SBTS = preload("res://scripts/ssrg_sbts_art.gd")
# The PLEDIS skin: SuperStar PLEDIS's same-named version of every SKD sprite (tools/make_pledis_art.py).
const PLEDIS = preload("res://scripts/ssrg_pledis_art.gd")
# The SMTOWN skin: SuperStar SMTOWN's same-named version of SKD's stage/note sprites (tools/make_smtown_art.py).
# It has no HUD art (SMTOWN draws its HUD with fonts), so its top HUD stays SKD's, like the Old skin.
const SMTOWN = preload("res://scripts/ssrg_smtown_art.gd")
const SKIN_ART = {"sbts": SBTS, "pledis": PLEDIS, "smtown": SMTOWN}
# The Old skin (the STAYC UI) has no HUD art of its own here, so its top HUD wears PLEDIS's: the score panel and
# digits (hud/, not the combo numbers), the rave gauge and its label (Fever_G_ / Fever_T_), the rave bonus
# (ui_rave_), the pause button and max combo. Its notes, track and lights stay STAYC's.
const OLD_HUD_NAMES = ["Fever_G_", "Fever_T_", "ui_rave_", "UI_pause", "UI_max"]
static var old_hud_art: Dictionary = {}
# The old UI's score panel and pause box are near black with a thin light edge (its gameplay screenshot), where
# PLEDIS's are see-through maroon: their fill is darkened, their white edge and pause bars kept.
const OLD_DARK_PANELS = ["hud/UI_max_combo.png", "presentation/UI_pause.png"]
const OLD_PANEL_DARKNESS = .3
static func darken_fill(image: Image) -> void:
	for y in image.get_height():
		for x in image.get_width():
			var pixel = image.get_pixel(x, y)
			if pixel.a <= 0.0 or minf(pixel.r, minf(pixel.g, pixel.b)) > .75: continue
			image.set_pixel(x, y, Color(pixel.r*OLD_PANEL_DARKNESS, pixel.g*OLD_PANEL_DARKNESS, pixel.b*OLD_PANEL_DARKNESS, pixel.a))
## A skin's art list (BUILT_IN, FOLDER, ART), or null for a skin with none. "skd" (the Current skin's HUD) has no
## list: its art is SKD's own HUD sprites from under Unified UI or a game pack (skd_hud_art).
static func skin_art(name: String) -> Variant:
	if SKIN_ART.has(name): return SKIN_ART[name]
	if name == "skd": return {}
	if name != "old": return null
	if old_hud_art.is_empty():
		var art: Array = []
		for rel in PLEDIS.ART:
			var file = str(rel).get_file()
			if (rel.begins_with("hud/") and not rel.begins_with("hud/combo/")) or (rel.begins_with("presentation/") and OLD_HUD_NAMES.any(func(prefix): return file.begins_with(prefix))):
				art.append(rel)
		old_hud_art = {"BUILT_IN": PLEDIS.BUILT_IN, "FOLDER": PLEDIS.FOLDER, "ART": art}
	return old_hud_art
static var skin: String = ""
static var skin_textures: Dictionary = {}   # res:// path -> the texture shown under the skin
static var skin_under: Dictionary = {}      # res:// path -> its pixels before the skin (pack or built-in)
# A skin's art made ready once (decoded, RGBA8, at its built-in sprite's size, with mipmaps where the built-in sprite
# has them):
# name -> {res:// path: Image}. Shuffle switches skins mid-song, so a switch must only hand ready images over.
static var prepared: Dictionary = {}
static func prepare_skin(name: String) -> Dictionary:
	if name == "skd": return skd_hud_art()
	if prepared.has(name) or skin_art(name) == null: return prepared.get(name,{})
	var list = skin_art(name); var ready: Dictionary = {}
	for rel in list.ART:
		var path = list.BUILT_IN + rel
		if not ResourceLoader.exists(path) or not ResourceLoader.exists(list.FOLDER + rel): continue
		var texture = load(path) as Texture2D
		var art = load(list.FOLDER + rel) as Texture2D
		if texture == null or art == null: continue
		var image = art.get_image()
		if image == null or image.is_empty(): continue
		image = image.duplicate()
		if image.is_compressed(): image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		var size = Vector2i(texture.get_width(),texture.get_height())
		if image.get_size() != size: image.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
		if name == "old" and rel in OLD_DARK_PANELS: darken_fill(image)
		var under = texture.get_image()
		if under != null and under.has_mipmaps(): image.generate_mipmaps()
		ready[path] = image
	prepared[name] = ready
	return ready
# The pixels each skinned sprite shows without the skin (the game pack's or built-in art), read back from the GPU once
# per game ("<current>|<path>") and kept: a readback stalls a phone, so a skin change mid-song must not do one.
static var under_cache: Dictionary = {}
# Pending sprite changes of a skin change, done a few a frame when a budget is given: [path, Image, applies skin].
static var swap_queue: Array = []
# Sprites whose restore is still queued: path -> the pixels they go back to.
static var restoring: Dictionary = {}
static func under_image(texture: Texture2D, path: String) -> Image:
	if restoring.has(path): return restoring[path]
	if skin_textures.has(path): return skin_under[path]
	var key = current + "|" + path
	if not under_cache.has(key): under_cache[key] = texture.get_image()
	return under_cache[key]
# Reads back (once per game) what every sprite of a skin covers, so a later change needs no readback.
static func prepare_under(name: String) -> void:
	for path in prepare_skin(name):
		var texture = load(path) as Texture2D
		if texture: under_image(texture, path)
static func swapping() -> bool: return not swap_queue.is_empty()
## Puts a skin's sprites in place ("" puts the plain art back). With a budget, at most that many sprites change
## per call (the HUD calls this every frame), so a change mid-song is spread over a few frames.
static func use_skin(name: String, budget: int = -1) -> void:
	if skin_art(name) == null: name = ""
	if name != skin:
		for path in skin_textures:
			restoring[path] = skin_under[path]; swap_queue.append([path, skin_under[path], false])
		skin_textures.clear(); skin_under.clear()
		# A skin change before the last one finished: its sprites not yet in place need nothing undone.
		swap_queue = swap_queue.filter(func(job): return not job[2])
		skin = name
		if skin != "":
			var ready = prepare_skin(skin)
			for path in ready: swap_queue.append([path, ready[path], true])
	var done = 0
	while not swap_queue.is_empty() and (budget < 0 or done < budget):
		var job: Array = swap_queue.pop_front(); done += 1
		var texture = load(job[0]) as Texture2D
		if texture == null: continue
		if not job[2]:
			restoring.erase(job[0])
			RenderingServer.texture_replace(texture.get_rid(), RenderingServer.texture_2d_create(job[1]))
			continue
		var under = under_image(texture, job[0])
		if under == null: continue
		var image: Image = job[1]
		if under.has_mipmaps() and not image.has_mipmaps(): image.generate_mipmaps()
		skin_textures[job[0]] = texture; skin_under[job[0]] = under
		RenderingServer.texture_replace(texture.get_rid(), RenderingServer.texture_2d_create(image))
static func clear_skin() -> void:
	use_skin("")

# The Current skin's top HUD is SKD's own (its gameplay): under Unified UI's gold or a game pack's art, the top
# HUD's sprites (is_hud_path) go back to SKD's pixels, kept in originals when the pack put its art in. Other sprites
# keep the pack's art. Per game: "skd|<current>" -> {path: Image}.
static func is_hud_path(path: String) -> bool:
	var rel = path.trim_prefix("res://assets/ssrg/imported/")
	if rel == path: return false
	var file = rel.get_file()
	# The top HUD only: not the combo numbers and judgement words mid-screen (hud/combo/, Text_perpect_super) or
	# the rail lights (Fever_L_), which keep the pack's art.
	if rel.begins_with("hud/"): return not rel.begins_with("hud/combo/") and not file.begins_with("Text_perpect")
	return rel.begins_with("presentation/") and OLD_HUD_NAMES.any(func(prefix): return file.begins_with(prefix))
static func skd_hud_art() -> Dictionary:
	var key = "skd|" + current
	if not prepared.has(key):
		var ready: Dictionary = {}
		for path in held:
			if is_hud_path(path) and originals.has(path): ready[path] = originals[path]
		prepared[key] = ready
	return prepared[key]

# Built-in art everywhere again.
static func restore() -> void:
	clear_skin()
	for path in held:
		var texture: Texture2D = held[path]
		if is_instance_valid(texture) and originals.has(path):
			RenderingServer.texture_replace(texture.get_rid(),RenderingServer.texture_2d_create(originals[path]))
	held.clear()
	colors = {}
	current = ""
	requested = ""
