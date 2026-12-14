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
# Unified UI (Settings): one look for every SSRG game, from the pack loaded into UNIFIED_ID
# (tools/make_unified_ui_pack.py). Off, or with no such pack, each game shows its own art.
const UNIFIED_ID = "SYNK Unified UI"
static var unified: bool = false
# The game last asked for, so the look can be re-applied when Unified UI is switched.
static var requested: String = ""
static func unified_ready() -> bool:
	return unified and CATALOG.has_pack(UNIFIED_ID)
static func reapply() -> void:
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
	if id.is_empty(): return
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
		if not originals.has(path):
			var built_in = texture.get_image()
			if built_in == null: continue
			originals[path] = built_in
		image.convert(Image.FORMAT_RGBA8)
		if originals[path].has_mipmaps(): image.generate_mipmaps()
		held[path] = texture
		RenderingServer.texture_replace(texture.get_rid(),RenderingServer.texture_2d_create(image))
	current = id

# Built-in art everywhere again.
static func restore() -> void:
	for path in held:
		var texture: Texture2D = held[path]
		if is_instance_valid(texture) and originals.has(path):
			RenderingServer.texture_replace(texture.get_rid(),RenderingServer.texture_2d_create(originals[path]))
	held.clear()
	colors = {}
	current = ""
	requested = ""
