extends Node
# Keeps a popup full screen, wherever it is parented: its shade covers the whole display (the notch
# and home-bar insets too, not only the safe area), and its card fills the safe area less a small
# margin. Follows rotations and safe-area changes while the popup is shown.
#     PopupFit.attach(game, shade, card)    # either may be null
const MARGIN = 16.0   # px at an 819 px tall screen, scaled with the screen
var game: Control
var shade: Control
var card: Control

static func attach(game_node: Control, shade_node: Control, card_node: Control) -> Node:
	var fit = new(); fit.name = "PopupFit"
	fit.game = game_node; fit.shade = shade_node; fit.card = card_node
	(card_node if card_node else shade_node).add_child(fit)
	if shade_node: shade_node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	if card_node: card_node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fit.fit()
	return fit

# The game (main.gd) above any node: the first ancestor that knows the safe area.
static func find_game(node: Node) -> Control:
	var at = node
	while at:
		if at is Control and "safe_area_rect" in at: return at
		at = at.get_parent()
	return null

# A rectangle in the game's own coordinates, expressed in `node`'s parent's coordinates.
func in_parent(node: Control, rect: Rect2) -> Rect2:
	return to_parent(game, node, rect)
static func to_parent(game_node: Control, node: Control, rect: Rect2) -> Rect2:
	var local = node.get_parent().get_global_transform_with_canvas().affine_inverse() * game_node.get_global_transform_with_canvas()
	return Rect2(local * rect.position, local.basis_xform(rect.size))

# The safe area less the margin, in the game's coordinates.
static func safe_card_rect(game_node: Control) -> Rect2:
	var safe: Rect2 = game_node.safe_area_rect if game_node.safe_area_rect.has_area() else Rect2(Vector2.ZERO, game_node.size)
	var margin = MARGIN * game_node.size.y / 819.0
	return safe.grow(-margin)

func fit() -> void:
	if game == null or not is_instance_valid(game): return
	if shade and shade.is_visible_in_tree():
		var r = in_parent(shade, Rect2(Vector2.ZERO, game.size))
		shade.position = r.position; shade.size = r.size
	if card and card.is_visible_in_tree():
		var c = in_parent(card, safe_card_rect(game))
		card.position = c.position; card.size = c.size
		card.pivot_offset = card.size * .5

func _process(_delta: float) -> void:
	fit()
