extends Node
# Touch scrolling for every list and page outside gameplay, made to feel like a phone's own lists:
# the content stays under the finger, glides on after a flick, stretches a little past its ends and
# springs back, and a tap on a gliding list only stops it. One pointer owns a gesture; the maths are
# analytic, so a list moves the same at every refresh rate. Buttons under the finger are cancelled
# only after a real drag.
const MODAL=preload("res://scripts/modal_input.gd")
const CANCEL_DEVICE=-923
const GROUP="synk_touch_scrolls"
const SLOP=12.0          # how far a finger travels (canvas units, 5 pt) before a touch becomes a drag
const VELOCITY_WINDOW=100000   # the flick's speed is measured over the finger's last 0.1 s
const REST=60000         # a finger that rests this long before lifting leaves no glide
const STRETCH=.55        # how hard the list pulls back when dragged past an end (as iOS)
const SPRING=13.0        # how fast it returns (critically damped, no wobble)
const MAX_SPEED=9000.0
var scroll:ScrollContainer
var horizontal=false
var pressing=false
var dragged=false   # this touch is not a tap: it moved the list, or caught it gliding
var moving=false    # this touch has the list in hand
var pointer=-2
var start=Vector2.ZERO
var origin=0.0
var velocity=0.0
var samples:Array=[]   # [microseconds, finger position along the list]
var motion_position=0.0
# iOS's normal deceleration keeps 0.998 of the speed each millisecond.
var friction=2.0
var bounce=true
var overscroll=0.0   # how far the content sits past an end; negative above the top
var shifted=0.0
# SKD's song select (SelectMusicSlotView.Update): from the start of a drag the deceleration rate
# falls from 1 (no braking) by 0.95 per second to 0.1, or drops to 0.1 after 1.2 s; velocity is
# multiplied by rate^dt each frame. Swipes glide at first, then stop quickly. No snapping.
var skd_braking=false
var brake_time=-1.0
var last_us=0
var on_press:Callable
var on_drag:Callable
var on_release:Callable
func _ready() -> void:
	add_to_group(GROUP)
	scroll.visibility_changed.connect(func():if not scroll.is_visible_in_tree():stop())
	# The container puts its content back in place whenever it lays out; the stretch goes on top.
	scroll.sort_children.connect(func():shifted=0.0;shift_content())
func position_value() -> float:return float(scroll.scroll_horizontal if horizontal else scroll.scroll_vertical)
func limit() -> float:
	var bar=scroll.get_h_scroll_bar() if horizontal else scroll.get_v_scroll_bar()
	return maxf(0,bar.max_value-bar.page)
func set_position(value:float) -> void:
	motion_position=clampf(value,0,limit())
	if horizontal:scroll.scroll_horizontal=roundi(motion_position)
	else:scroll.scroll_vertical=roundi(motion_position)
func set_overscroll(value:float) -> void:
	overscroll=value if absf(value)>.4 else 0.0
	shift_content()
func shift_content() -> void:
	var by=-roundf(overscroll)-shifted
	if is_zero_approx(by):return
	shifted+=by
	for child in scroll.get_children():
		if child is Control and not child is ScrollBar and not child.top_level:
			if horizontal:child.position.x+=by
			else:child.position.y+=by
func page_size() -> float:return maxf(1.0,scroll.size.x if horizontal else scroll.size.y)
# Past an end the content follows the finger less and less, never further than the list's own height.
func stretched(distance:float) -> float:
	return signf(distance)*(1.0-1.0/(absf(distance)*STRETCH/page_size()+1.0))*page_size()
func unstretched(distance:float) -> float:
	var share=clampf(absf(distance)/page_size(),0.0,.95)
	return signf(distance)*(1.0/(1.0-share)-1.0)*page_size()/STRETCH
# Where the finger has pulled the list, ends included.
func pull_to(value:float) -> void:
	set_position(value)
	set_overscroll(stretched(value-motion_position) if bounce and not skd_braking else 0.0)
func stop() -> void:
	pressing=false;dragged=false;moving=false;pointer=-2;velocity=0;brake_time=-1.0;samples.clear()
	if overscroll!=0.0:set_overscroll(0.0)
func cancel_gui_press() -> void:
	var away=Vector2(-10000,-10000)
	if pointer>=0:
		var cancelled=InputEventScreenTouch.new();cancelled.device=CANCEL_DEVICE;cancelled.index=pointer;cancelled.position=away;cancelled.pressed=false;cancelled.canceled=true
		get_viewport().push_input.call_deferred(cancelled,true)
	# A phone also sends each touch as a mouse press, which is what buttons listen to.
	var motion=InputEventMouseMotion.new();motion.device=CANCEL_DEVICE;motion.button_mask=MOUSE_BUTTON_MASK_LEFT;motion.position=away;motion.global_position=away
	var up=InputEventMouseButton.new();up.device=CANCEL_DEVICE;up.button_index=MOUSE_BUTTON_LEFT;up.position=away;up.global_position=away;up.pressed=false
	get_viewport().push_input.call_deferred(motion,true);get_viewport().push_input.call_deferred(up,true)
func along(point:Vector2) -> float:return point.x if horizontal else point.y
func factor() -> float:
	var scale=scroll.get_global_transform_with_canvas().get_scale()
	return maxf(.01,absf(scale.x if horizontal else scale.y))
# The finger's speed over its last moments, not between two single events (which arrive in bunches).
func flick_speed(now:int) -> float:
	if samples.size()<2 or now-int(samples[-1][0])>REST:return 0.0
	var first=samples[0]
	for sample in samples:
		if now-int(sample[0])<=VELOCITY_WINDOW:break
		first=sample
	var time=(int(samples[-1][0])-int(first[0]))/1000000.0
	if time<.004:return 0.0
	return clampf((float(first[1])-float(samples[-1][1]))/time/factor(),-MAX_SPEED,MAX_SPEED)
func handle(id:int,point:Vector2,down:bool,up:bool,cancelled:bool=false) -> void:
	if not scroll.is_visible_in_tree() or MODAL.blocked(scroll):stop();return
	var now=Time.get_ticks_usec()
	if down:
		if pressing or not scroll.get_global_rect().has_point(point):return
		var bar=scroll.get_h_scroll_bar() if horizontal else scroll.get_v_scroll_bar()
		if bar.is_visible_in_tree() and bar.get_global_rect().has_point(point):stop();return
		if on_press.is_valid():on_press.call()
		var gliding=absf(velocity)>60.0 or absf(overscroll)>8.0
		pressing=true;dragged=false;moving=false;pointer=id;start=point
		if absf(position_value()-motion_position)>1.0:motion_position=position_value()
		origin=motion_position+unstretched(overscroll);velocity=0;samples=[[now,along(point)]];last_us=now
		# A finger put down on a gliding list catches it: that touch is not a tap on a row.
		if gliding:dragged=true;brake_time=0.0;cancel_gui_press()
		return
	if not pressing or id!=pointer:return
	if up or cancelled:
		if cancelled:velocity=0
		elif skd_braking:
			if now-int(samples[-1][0])>90000:velocity=0
		else:velocity=flick_speed(now) if moving else 0.0
		if overscroll!=0.0 and signf(velocity)!=signf(overscroll):velocity=0
		if moving:get_viewport().set_input_as_handled()
		pressing=false;pointer=-2
		if on_release.is_valid():on_release.call()
		return
	var distance=point-start
	var primary=distance.x if horizontal else distance.y
	var secondary=distance.y if horizontal else distance.x
	if not moving:
		if absf(primary)<=SLOP or absf(primary)<absf(secondary)*.8 or limit()<=0:return
		dragged=true;moving=true;cancel_gui_press();brake_time=0.0
		# The first few units only told a drag from a tap; the list sets off from where it is.
		origin+=signf(primary)*SLOP/factor()
		# A list inside a page (or the other way round): only the one that moves keeps the finger.
		for other in get_tree().get_nodes_in_group(GROUP):
			if other!=self and other.pressing:other.stop()
		if on_drag.is_valid():on_drag.call()
	pull_to(origin-primary/factor())
	if skd_braking:
		# motion-4: SKD's ScrollRect smooths the drag velocity by lerp(v, new, dt*10).
		var dt=maxf(.001,(now-last_us)/1000000.0)
		var movement=float(samples[-1][1])-along(point)
		velocity=lerpf(velocity,clampf(movement/factor()/dt,-6000,6000),minf(1.0,dt*10.0))
	last_us=now;samples.append([now,along(point)])
	while samples.size()>2 and now-int(samples[1][0])>VELOCITY_WINDOW:samples.pop_front()
	get_viewport().set_input_as_handled()
func _input(event:InputEvent) -> void:
	if event.device==CANCEL_DEVICE:return
	if scroll==null or not scroll.is_visible_in_tree() or MODAL.blocked(scroll):stop();return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT]:
		if scroll.get_global_rect().has_point(event.position):stop()
		return
	if event is InputEventScreenTouch:handle(event.index,event.position,event.pressed,not event.pressed,event.canceled)
	elif event is InputEventScreenDrag:handle(event.index,event.position,false,false)
	elif event is InputEventMouseButton and event.device!=-1 and event.button_index==MOUSE_BUTTON_LEFT:handle(-1,event.position,event.pressed,not event.pressed)
	elif event is InputEventMouseMotion and event.device!=-1:handle(-1,event.position,false,false)
func _process(delta:float) -> void:
	if scroll==null:return
	if not scroll.is_visible_in_tree() or MODAL.blocked(scroll):
		if pressing or velocity!=0.0 or overscroll!=0.0:stop()
		return
	if skd_braking and brake_time>=0:brake_time+=delta
	if pressing:return
	# Something else moved the list (a page opened, a row brought into view): the glide is over.
	if absf(position_value()-motion_position)>1.0:velocity=0.0;motion_position=position_value()
	if overscroll!=0.0:
		# A critically damped spring brings the end of the list back, carrying the speed it arrived with.
		var decay=exp(-SPRING*delta);var pull=velocity+SPRING*overscroll
		var next=(overscroll+pull*delta)*decay
		velocity=(velocity-SPRING*pull*delta)*decay
		if signf(next)!=signf(overscroll) or (absf(next)<.5 and absf(velocity)<20.0):next=0.0;velocity=0.0
		set_overscroll(next);return
	# motion-4: SKD's list stops below 1 px/s; SYNK's own lists below 8.
	if absf(velocity)<(1.0 if skd_braking else 8.0):velocity=0.0;return
	if skd_braking:
		var rate=.1 if brake_time<0 or brake_time>1.2 else maxf(.1,1.0-.95*brake_time)
		velocity*=pow(rate,delta)
		var moved=motion_position+velocity*delta
		set_position(moved)
		if moved<0 or moved>limit():velocity=0
		return
	var decay=exp(-friction*delta)
	var requested=motion_position+velocity*(1.0-decay)/friction
	set_position(requested);velocity*=decay
	if requested<0 or requested>limit():
		velocity=clampf(velocity,-3000,3000)
		if bounce:set_overscroll(clampf(requested-motion_position,-40,40))
		else:velocity=0
