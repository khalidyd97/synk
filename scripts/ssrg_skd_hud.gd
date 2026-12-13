extends RefCounted
## SKD's HUD motion for imported SSRG songs only (forced SYNK runs keep ssrg_score_hud.gd's own look).
## hud-6/8: fever and life gauges through UIGaugeNormalizedAction with tier stacking and FrameSec steps.
## hud-7: the gauge_energy_back life-loss trail.  hud-9: the Fever_T_* label pulse.
## hud-10: rave-bonus appear / disappear / per-update pulse and the rave-complete score flash.
## hud-17: the collect widget's appear and number pulse.
const CURVES=preload("res://scripts/ssrg_runtime_curves.gd")
# UIFrameAnimationGauge.FrameSec per FeverFx level (IngameScene.unity: 3436/3495 energy and fever 0 = .025,
# 3483/3318/3844/3588 fever 1..4 = .02). Animate (0x212DB0C) advances at most one frame per update.
const FRAME_SEC=[0.025,0.025,0.02,0.02,0.02,0.02]
const FRAME_COUNT=10

# UIGaugeNormalizedAction: Set 0x212DDA4, Play 0x212DDC0, SetAction 0x212DEA8, Update_ 0x212DFAC.
class GaugeAction:
	var add_full:=1.5
	var add_accel:=1.0
	var erase_full:=0.0
	var erase_accel:=1.0
	var value:=0.0
	var source:=0.0
	var delta:=0.0
	var destination:=0.0
	var start:=0.0
	var length:=0.0
	var state:=0 # 0 None, 1 Add, 2 Erase
	func _init(p_add_full:float=1.5,p_add_accel:float=1.0,p_erase_full:float=0.0,p_erase_accel:float=1.0) -> void:
		add_full=p_add_full;add_accel=p_add_accel;erase_full=p_erase_full;erase_accel=p_erase_accel
	func set_value(v:float) -> void:
		value=v;source=v;destination=v;delta=0.0;start=0.0;length=0.0;state=0
	func play(v:float,now:float) -> void:
		if is_equal_approx(destination,v) and is_equal_approx(value,v):
			if state!=0:set_value(destination)
			return
		var d:=0.0
		if state==2:
			if destination>v or value>v:d=value-v
			else:state=1;d=v-value
		elif state==1:
			if destination<v or value<v:d=v-value
			else:state=2;d=value-v
		elif destination>=v:state=2;d=destination-v
		else:state=1;d=v-destination
		set_action(v,d,now)
	func set_action(v:float,d:float,now:float) -> void:
		source=value;delta=d;destination=v
		var full:=add_full if state==1 else erase_full
		var accel:=add_accel if state==1 else erase_accel
		if d==0.0 or full==0.0 or accel==0.0:
			set_value(v);return
		start=now;length=full*d
	func update(now:float) -> void:
		if state==0:return
		var t:=now-start
		if t>=length:set_value(destination);return
		var p:=t/length
		if accel_now()!=1.0:p=pow(p,accel_now())
		value=source+p*delta if state==1 else source-p*delta
	func accel_now() -> float:
		return add_accel if state==1 else erase_accel

var tiers:Array=[]       # per FeverFx level: {action, shown, frame, delta_sum}
var back:GaugeAction     # gauge_energy_back (MonoBehaviour 3374: erase 3 s, accel .5)
var back_target:=1.0
var level:=1
var now:=0.0
var focus_age:=0.0       # time since FeverFx.SetFocus, for the rave_alpha label loop
# Rave bonus (TopRaveBonus): shown while level >= 2.
var rave_shown:=false
var rave_appear_age:=-1.0
var rave_disappear_age:=-1.0
var rave_loop_age:=-1.0
var rave_value:=0
var rave_level:=2          # the tier whose xN art the readout shows (kept while it fades out)
var rave_complete_age:=-1.0
var rave_complete_value:=0
var rave_ended:=false       # flow-2: OnEnd's HideTopRaveBonus took the readout down for good
var last_pending:=0
# Collect widget.
var collect_age:=-1.0
var collect_loop_age:=-1.0
var collect_value:=0

func _init() -> void:
	reset(1,0.0)

## RenderFeverAndLifeGaugeFirst (0xF555CC): FeverFxs above the start level hidden, the lower ones Up
## (full and shown), the start level focused at its gauge.
func reset(start_level:int,value:float) -> void:
	tiers.clear()
	for index in 6:
		tiers.append({"action":GaugeAction.new(),"shown":false,"frame":0,"delta_sum":0.0,"target":0.0})
	back=GaugeAction.new(1.5,1.0,3.0,.5)
	back.set_value(1.0);back_target=1.0
	now=0.0;level=clampi(start_level,0,5);focus_age=0.0
	for index in level:up(index)
	tiers[level].shown=true;tiers[level].action.set_value(clampf(value,0,1));tiers[level].target=clampf(value,0,1)
	rave_shown=false;rave_appear_age=-1.0;rave_disappear_age=-1.0;rave_loop_age=-1.0;rave_value=0;rave_level=2
	rave_complete_age=-1.0;rave_complete_value=0;last_pending=0;rave_ended=false
	collect_age=-1.0;collect_loop_age=-1.0;collect_value=0

## FeverFx.Up (0xCD4500): SetGauge(gauge, 1.0, force) and keep the tier on screen.
func up(index:int) -> void:
	tiers[index].shown=true;tiers[index].action.set_value(1.0);tiers[index].target=1.0
## FeverFx.Hide (0xCD46D8): SetGauge(0) and Stop.
func hide(index:int) -> void:
	tiers[index].shown=false;tiers[index].action.set_value(0.0);tiers[index].target=0.0;tiers[index].frame=0;tiers[index].delta_sum=0.0

## One HUD update. value is the current tier's gauge (life at level 0), life01 the life fraction.
func advance(delta:float,new_level:int,value:float,life01:float) -> void:
	now+=delta;focus_age+=delta
	new_level=clampi(new_level,0,5)
	if new_level>level:
		for index in range(level,new_level):up(index)
		tiers[new_level].shown=true;focus_age=0.0
	elif new_level<level:
		for index in range(new_level+1,level+1):hide(index)
		tiers[new_level].shown=true;focus_age=0.0
	level=new_level
	# SetGauge runs when the gauge changes (on a judgement); a repeated Play of the same value would restart
	# the action from its current value every frame.
	value=clampf(value,0,1)
	if not is_equal_approx(float(tiers[level].target),value):
		tiers[level].target=value;tiers[level].action.play(value,now)
	# RenderGauges (0xF582DC) updates every tier from 0 to FeverLevel.
	for index in level+1:
		var tier:Dictionary=tiers[index]
		tier.action.update(now)
		tier.delta_sum=float(tier.delta_sum)+delta
		if tier.delta_sum>=FRAME_SEC[index]:
			tier.frame=(int(tier.frame)+1)%FRAME_COUNT;tier.delta_sum=0.0
	# hud-7, RenderFeverAndLifeGauge f578e8-f57970: the trail follows life in the energy state and is
	# forced full otherwise.
	if level==0:
		if not is_equal_approx(back_target,clampf(life01,0,1)):
			back_target=clampf(life01,0,1);back.play(back_target,now)
	elif back.value<1.0 or back_target<1.0:back.set_value(1.0);back_target=1.0
	back.update(now)

func gauge_value(index:int) -> float:
	return float(tiers[index].action.value)
func shown(index:int) -> bool:
	return bool(tiers[index].shown)
func frame(index:int) -> int:
	return int(tiers[index].frame)
func text_alpha() -> float:
	return CURVES.fever_text_alpha(level,focus_age)

## hud-10: ShowTopRaveBonus (0xF579DC) / HideTopRaveBonus (0xF57A9C) / SetTopRaveBonus (0xF587A8) /
## PlayRaveComplete (0xF57338). pending is the unpaid rave bonus, awarded the last settled amount.
func advance_rave(delta:float,pending:int,awarded:int) -> void:
	var want:=level>=2 and not rave_ended
	if want and not rave_shown:
		rave_shown=true;rave_appear_age=0.0;rave_disappear_age=-1.0
	elif not want and rave_shown:
		rave_shown=false;rave_disappear_age=0.0
	if rave_shown:rave_level=level
	if rave_shown and pending!=rave_value:
		rave_value=pending;rave_loop_age=0.0
	if last_pending>0 and pending<last_pending and awarded>0:
		rave_complete_age=0.0;rave_complete_value=awarded
	last_pending=pending
	for key in ["rave_appear_age","rave_disappear_age","rave_loop_age","rave_complete_age"]:
		if float(get(key))>=0.0:set(key,float(get(key))+delta)
	if rave_disappear_age>=CURVES.RAVE_DISAPPEAR_SECONDS:rave_disappear_age=-1.0
	if rave_complete_age>CURVES.TOPSCORE_RAVE_SECONDS:rave_complete_age=-1.0
## flow-2, OnEnd 0x1444D84 -> HideTopRaveBonus(false) 0xF57A9C: when the readout is shown it plays its
## disappear animation (AnimationPlayAndShow); it does not come back for the rest of the run.
func end_rave() -> void:
	rave_ended=true
	if rave_shown:rave_shown=false;rave_disappear_age=0.0
func rave_visible() -> bool:
	return rave_shown or rave_disappear_age>=0.0
## The ravebonus root: [position (Unity anchor units), scale, alpha].
func rave_root() -> Array:
	if rave_disappear_age>=0.0 and not rave_shown:
		return [Vector2(568,-140),1.0,CURVES.once(CURVES.RAVE_DISAPPEAR_ALPHA,rave_disappear_age)]
	var age=rave_appear_age if rave_appear_age>=0.0 else 99.0
	return [Vector2(CURVES.once(CURVES.RAVE_APPEAR_X,age),CURVES.once(CURVES.RAVE_APPEAR_Y,age)),CURVES.once(CURVES.RAVE_APPEAR_SCALE,age),CURVES.once(CURVES.RAVE_APPEAR_ALPHA,age)]
## ravebonus_num: [x (Unity, parent-local), scale, alpha]. Rest pose (-315, .8, 1) until the first update.
func rave_number() -> Array:
	if rave_loop_age<0.0:return [-315.0,.8,1.0]
	return [CURVES.once(CURVES.RAVE_LOOP_X,rave_loop_age),CURVES.once(CURVES.RAVE_LOOP_SCALE,rave_loop_age),CURVES.once(CURVES.RAVE_LOOP_ALPHA,rave_loop_age)]
func score_tint() -> Color:
	return CURVES.topscore_rave_color(rave_complete_age) if rave_complete_age>=0.0 else Color.WHITE

func advance_collect(delta:float,collected:int) -> void:
	if collected>0 and collected!=collect_value:
		if collect_age<0.0:collect_age=0.0
		collect_loop_age=0.0
	collect_value=collected
	if collect_age>=0.0:collect_age+=delta
	if collect_loop_age>=0.0:collect_loop_age+=delta
