extends RefCounted
# The album art flies from the middle of the finish (finish_overlay.gd) to the results screen's cover. The
# real results cover stays hidden until the flying copy lands on it, then takes over.
const DURATION = .60

static func fly(game: Control, target: Control, finish: Control) -> void:
	if target == null or finish.cover.texture == null: return
	var source: Rect2 = finish.cover_rect(); var round_from: float = finish.ROUND
	var transform = finish.get_global_transform_with_canvas()
	var from = Rect2(transform * source.position, source.size * transform.get_scale())
	var layer = CanvasLayer.new(); layer.layer = 110; game.add_child(layer)
	var flyer = TextureRect.new(); layer.add_child(flyer); flyer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flyer.texture = finish.cover.texture; flyer.self_modulate = finish.cover.self_modulate
	flyer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; flyer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var rounded = ShaderMaterial.new(); rounded.shader = preload("res://scripts/rounded_image.gdshader"); flyer.material = rounded
	flyer.position = from.position; flyer.size = from.size
	rounded.set_shader_parameter("rect_size", from.size); rounded.set_shader_parameter("radius", from.size.x * round_from)
	target.modulate.a = 0.0
	# Wait one frame so the results layout (and the cover's final rectangle) has settled.
	await game.get_tree().process_frame
	if not is_instance_valid(target) or not is_instance_valid(flyer): return
	var to = target.get_global_rect()
	var step = func(t: float):
		if not is_instance_valid(flyer): return
		var k = t * t * (3.0 - 2.0 * t)
		# Up first, then across: it passes over the grade, not through it.
		var up = 1.0 - pow(1.0 - t, 2.6)
		flyer.size = from.size.lerp(to.size, lerpf(k, up, .5))
		var middle = Vector2(lerpf(from.get_center().x, to.get_center().x, k), lerpf(from.get_center().y, to.get_center().y, up))
		flyer.position = middle - flyer.size * .5
		rounded.set_shader_parameter("rect_size", flyer.size)
		rounded.set_shader_parameter("radius", flyer.size.x * lerpf(round_from, .2, k))
	step.call(0.0)
	var tween = flyer.create_tween()
	tween.tween_method(step, 0.0, 1.0, DURATION)
	tween.tween_callback(func():
		if is_instance_valid(target): target.modulate.a = 1.0
		layer.queue_free())
