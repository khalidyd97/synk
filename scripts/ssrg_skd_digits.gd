extends Control
# SKD's NumberBox (ResultScene note counts): sprite digits right-aligned at the box's right edge, 37x49 each
# with spacing -13.5 (a 23.5 step), and a 20x26 comma every three digits drawn 18 lower, with
# commaSpacingBefore -1 and commaSpacingAfter -13 (the scene's own elements sit at 0, -23.5, -47, comma
# -69.5, -76.5). Sizes are canvas pixels times `unit`.
var digits:Array=[]
var comma:Texture2D
var digit_tint:=Color.WHITE
var comma_tint:=Color.WHITE
var unit:=1.0
var value:=-1
var shown_text:=""

func setup(digit_textures:Array,comma_texture:Texture2D,tint:Color,comma_color:Color,scale_unit:float) -> void:
	digits=digit_textures;comma=comma_texture;digit_tint=tint;comma_tint=comma_color;unit=scale_unit
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_value(0)

func set_value(number:int) -> void:
	if number==value:return
	value=number;shown_text=format(number)
	queue_redraw()

func _draw() -> void:
	var x=size.x;var cy=size.y*.5
	for index in range(shown_text.length()-1,-1,-1):
		var ch=shown_text[index]
		if ch==",":
			var right=x+1.0*unit
			draw_texture_rect(comma,Rect2(Vector2(right-20.0*unit,cy+18.0*unit-13.0*unit),Vector2(20,26)*unit),false,comma_tint)
			x=right-20.0*unit+13.0*unit
		elif ch>="0" and ch<="9":
			draw_texture_rect(digits[int(ch)],Rect2(Vector2(x-37.0*unit,cy-24.5*unit),Vector2(37,49)*unit),false,digit_tint)
			x-=23.5*unit

static func format(number:int) -> String:
	var plain=str(absi(number));var out=""
	while plain.length()>3:
		out=","+plain.substr(plain.length()-3)+out;plain=plain.substr(0,plain.length()-3)
	return ("-" if number<0 else "")+plain+out
