extends "res://scripts/settings_action.gd"
# A chart editor button: an icon (editor_glyphs.gd) with its caption beside or under it, or either alone.
const Glyphs = preload("res://scripts/editor_glyphs.gd")
var icon_kind = ""
var stacked = false
var icon_size = 32.0
var icon_color = Color(0, 0, 0, 0)   # its own colour until the button is selected
var subtitle_text = ""                # a small second line
var bare = false                     # no plate unless selected

func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	super._ready()

func _draw() -> void:
	var Soft = preload("res://scripts/soft_button.gd")
	var role = "primary" if primary else ("quiet" if bare else "surface")
	var pressing = 1.0 if is_pressed() and not disabled else touch * .6
	Soft.draw_plate(self, size, role, engagement, pressing, amount, disabled, minf(24.0, size.y * .5))
	var tint = Soft.text_color(role, amount, disabled); var font = Soft.font_for(self)
	var drop = Vector2(0, 2 * pressing - 1)
	if icon_kind.is_empty():
		preload("res://scripts/ui_icons.gd").draw_caption(self, Rect2(drop, size), text, font, caption_size, tint); return
	var shown = preload("res://scripts/ui_icons.gd").menu_case(text)
	var mark = tint if icon_color.a == 0.0 or disabled else icon_color.lerp(tint, amount)
	var wide = font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, caption_size).x
	if shown.is_empty(): Glyphs.icon(self, icon_kind, size * .5 + drop, icon_size, mark)
	elif stacked:
		Glyphs.icon(self, icon_kind, Vector2(size.x * .5, size.y * .36) + drop, icon_size, mark)
		draw_string(font, Vector2((size.x - wide) * .5, size.y * .86) + drop, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, caption_size, tint)
	else:
		var left = (size.x - wide - icon_size - 12) * .5
		var lift = 12.0 if not subtitle_text.strip_edges().is_empty() else 0.0
		Glyphs.icon(self, icon_kind, Vector2(left + icon_size * .5, size.y * .5 - lift) + drop, icon_size, mark)
		draw_string(font, Vector2(left + icon_size + 12, size.y * .5 - lift + font.get_ascent(caption_size) * .36) + drop, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, caption_size, tint)
		if lift > 0.0: draw_string(font, Vector2(6, size.y * .84) + drop, subtitle_text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 12, 17, Color(tint, .65))
