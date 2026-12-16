extends SceneTree
# Renders SYNK's flat UI SVGs (tools/ui_source/<set>/, hand-written to one design system) to PNG for the game:
# the pause menu (assets/ssrg/pause), the SSRG song list (assets/ssrg/song_list) and its result screen
# (assets/ssrg/result), and the Games screen (assets/ssrg/games). Pictures are drawn at 2x,
# icons (icon_*, star, star_filled) at 4x so they stay sharp on phone screens. <text> is dropped: Godot's SVG renderer draws
# no text, so the game sets every label itself in Inter Tight.
#     Godot --headless --path . --script res://tools/render_ui_svgs.gd
const SETS={"res://tools/ui_source/pause/":"res://assets/ssrg/pause/","res://tools/ui_source/song_list/":"res://assets/ssrg/song_list/","res://tools/ui_source/result/":"res://assets/ssrg/result/","res://tools/ui_source/games/":"res://assets/ssrg/games/"}
func _initialize() -> void:
	var text_tag=RegEx.create_from_string("<text[^>]*>[^<]*</text>")
	for source in SETS:
		var out:String=SETS[source]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
		for file in DirAccess.get_files_at(source):
			if not file.ends_with(".svg"):continue
			var svg=text_tag.sub(FileAccess.get_file_as_string(source+file),"",true)
			var scale=4.0 if file.begins_with("icon_") or file.get_basename() in ["star","star_filled"] or file.begins_with("result_star") else 2.0
			var image=Image.new()
			if image.load_svg_from_string(svg,scale)!=OK:push_error("could not render "+file);continue
			image.save_png(out+file.get_basename()+".png")
			print("rendered ",file," ",image.get_size())
	quit(0)
