extends RefCounted
# Global _input listeners run before GUI controls. Explicit modal ownership keeps
# background gestures and momentum out of popups, regardless of callback order.
const GROUP="synk_input_modals"
static func register(node:Node) -> void:
	node.add_to_group(GROUP)
	if node is Window:dim_behind(node)
# A window popup (an in-game dialog) dims the whole display behind it, every edge included (not only the
# safe area): a full-screen shade on its own canvas layer, shown while the window is. Touches still reach
# the window only; the shade is only drawn.
const DIM_LAYER=120
static func dim_behind(window:Window) -> void:
	if window.has_meta("synk_dim"):return
	window.set_meta("synk_dim",true)
	window.visibility_changed.connect(func():
		var layer:CanvasLayer=window.get_meta("synk_dim_layer") if window.has_meta("synk_dim_layer") else null
		if window.visible and layer==null and window.get_parent():
			layer=CanvasLayer.new();layer.name=str(window.name)+"Dim";layer.layer=DIM_LAYER
			var shade=ColorRect.new();shade.name="Shade";shade.color=Color(0,0,0,.6);shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
			shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);layer.add_child(shade)
			window.get_parent().add_child(layer);window.set_meta("synk_dim_layer",layer)
			window.tree_exiting.connect(func():if is_instance_valid(layer):layer.queue_free())
		if layer:layer.visible=window.visible)
# The canvas layer a node draws on (0 when it is on none).
static func layer_of(node:Node) -> int:
	var at=node
	while at:
		if at is CanvasLayer:return (at as CanvasLayer).layer
		at=at.get_parent()
	return 0
static func blocked(target:Node) -> bool:
	if target==null or not target.is_inside_tree():return false
	var target_layer=layer_of(target)
	for modal in target.get_tree().get_nodes_in_group(GROUP):
		if modal.is_queued_for_deletion():continue
		var shown=false
		var viewport=modal.get_viewport()
		if modal is CanvasItem:shown=modal.is_visible_in_tree()
		elif modal is Window:
			shown=modal.visible
			if modal.get_parent():viewport=modal.get_parent().get_viewport()
		var ancestor=modal.get_parent()
		while shown and ancestor:
			if ancestor is CanvasLayer and not ancestor.visible:shown=false
			ancestor=ancestor.get_parent()
		# A modal drawn beneath the target (the pause card under Settings) does not block it.
		if shown and modal is CanvasItem and layer_of(modal)<target_layer:shown=false
		if shown and viewport==target.get_viewport() and modal!=target and not modal.is_ancestor_of(target):return true
	return false
