extends RefCounted
## Source Unity legacy animation keys, including their separate incoming/outgoing tangents.
const DATA: Dictionary = preload("res://scripts/ssrg_source_curve_data.gd").CLIPS
const BEAM_RELEASE_SECONDS := .1 # alpha_out_linear length1 / Awake state speed10.
const MISS_LIFETIME_SECONDS := 1.0 # Break position/scale final keys and stopTime agree.
const SUCCESS_LIFETIME_SECONDS := .5 # Legacy authored curve end; native get_length scans key ranges.

static func word_alpha(age: float,miss: bool = false) -> float:
	if miss: return 1.0 if age<MISS_LIFETIME_SECONDS else 0.0
	if age>=SUCCESS_LIFETIME_SECONDS: return 0.0
	return float(sample("JudgementGood","float","trans/sprite","Color.a",age))

static func combo_visible(age: float,combo: int) -> bool:
	return combo>0 and age<SUCCESS_LIFETIME_SECONDS

static func beam_alpha(age: float) -> float:
	return clampf(1.0-age/BEAM_RELEASE_SECONDS,0.0,1.0)

static func sample(clip: String, type: String, path: String, attribute: String, time: float, fallback: Variant = 1.0) -> Variant:
	for track in DATA.get(clip,{}).get("tracks",[]):
		if track.type==type and track.path==path and track.attribute==attribute:
			return sample_keys(track["keys"],time)
	return fallback

static func sample_keys(keys: Array,time: float) -> Variant:
	if time<=float(keys[0][0]): return convert_value(keys[0][1])
	for i in range(1,keys.size()):
		var b: Array=keys[i]
		if time>float(b[0]): continue
		var a: Array=keys[i-1]
		if time==float(b[0]): return convert_value(b[1])
		var duration: float=float(b[0])-float(a[0])
		var t: float=(time-float(a[0]))/duration
		var av: Variant=convert_value(a[1])
		var bv: Variant=convert_value(b[1])
		if a[3] is String or b[2] is String: return av
		var outgoing: Variant=convert_value(a[3])
		var incoming: Variant=convert_value(b[2])
		return (2*t*t*t-3*t*t+1)*av+(t*t*t-2*t*t+t)*duration*outgoing+(-2*t*t*t+3*t*t)*bv+(t*t*t-t*t)*duration*incoming
	return convert_value(keys[-1][1])

static func convert_value(value: Variant) -> Variant:
	if value is Dictionary: return Vector3(float(value.x),float(value.y),float(value.z))
	return float(value)

static func judgement_scale(age: float,miss: bool = false) -> Vector2:
	var result: Vector3=sample("JudgementBreak" if miss else "JudgementGood","scale","trans","",age,Vector3.ONE)
	return Vector2(result.x,result.y)

static func judgement_alpha(age: float,miss: bool = false) -> float:
	return word_alpha(age,miss)

static func judgement_offset(age: float,miss: bool = false) -> Vector2:
	if not miss: return Vector2.ZERO
	var result: Vector3=sample("JudgementBreak","position","trans","",age,Vector3.ZERO)
	return Vector2(result.x,-result.y) # Unity up becomes Canvas down.

static func super_color(age:float) -> Color:
	# level10 Animation2429 on trans581, bound to UISpriteColor2547:
	# JudgementSuperPerfect is a looping legacy clip (WrapMode 2).
	var time=fposmod(maxf(0,age),.1666666716337204)
	return Color(float(sample("JudgementSuperPerfect","float","","Color.r",time)),float(sample("JudgementSuperPerfect","float","","Color.g",time)),float(sample("JudgementSuperPerfect","float","","Color.b",time)),1.0)

# SKD GaugeRed.anim (Animation 2802 on GaugeSiren = MainPanel/Anchor/fever_bg/gauge_bg_color_red):
# 60 Hz, WrapMode 2 (loop), UISpriteColor Color.a 0.1 -> 0.5 -> 0.1 over 0.667 s. Keys [time, value, in, out].
const GAUGE_RED_KEYS=[[0.0,0.1,1.1999999,1.1999999],[0.33333334,0.5,0.0,0.0],[0.6666667,0.1,-1.1999999,-1.1999999]]
const GAUGE_RED_SECONDS=0.6666667
# RenderFeverAndLifeGauge f57998-f579c8: siren on while CurrentLifeGaugeNormalized < 0.3334 (double 0x252DAC0).
const SIREN_LIFE_BELOW=.33340001106262207
static func siren_alpha(age:float) -> float:
	return float(sample_keys(GAUGE_RED_KEYS,fposmod(maxf(0,age),GAUGE_RED_SECONDS)))

# SKD TargetBarAlpha.anim (Animation 2783 on TargetBarAnimObj = objects/track/bottom_eff): 60 Hz,
# WrapMode 2 (loop), UISpriteColor Color.a 1 -> 0.5 (0.05 s) -> 1 (0.1 s).
const TARGET_BAR_ALPHA_KEYS=[[0.0,1.0,-10.0,-10.0],[0.05,0.5,0.0,0.0],[0.1,1.0,10.0,10.0]]
const TARGET_BAR_ALPHA_SECONDS=0.1
static func target_bar_alpha(age:float) -> float:
	return float(sample_keys(TARGET_BAR_ALPHA_KEYS,fposmod(maxf(0,age),TARGET_BAR_ALPHA_SECONDS)))

# --- hud-5 (imported SSRG songs only): SKD fever_1..4_bg.anim, Color.a on fever_bg_color_fever1..4
# (Animation 2808/.../2803, PlayAutomatically, WrapMode 2). Fixed-time loops, not beat-synced.
const FEVER_BG_KEYS=[
	[[0.0,1.0,0.0009173154,0.0009173154],[0.06666667,1.0000612,0.0,0.0],[0.25,0.55,-0.102757454,-0.102757454],[0.45,0.99987274,0.38027763,0.0025451176],[0.5,1.0,0.0025451176,6.666667]],
	[[0.0,1.0,0.0009173154,0.0009173154],[0.06666667,1.0000612,0.0,0.0],[0.25,0.4,-0.13684857,-0.13684857],[0.45,0.99987274,0.38027763,0.0025451176],[0.5,1.0,0.0025451176,6.666667]],
	[[0.0,1.0,0.0009173154,0.0009173154],[0.06666667,1.0000612,0.0,0.0],[0.25,0.0010915995,-0.22750926,-0.22750926],[0.45,0.99987274,0.38027763,0.0025451176],[0.5,1.0,0.0025451176,6.666667]],
	[[0.0,1.0,-0.017530918,-0.017530918],[0.016666668,0.9997078,0.0,0.0],[0.083333336,0.10075568,0.0,0.0],[0.16666667,0.30039042,0.0,0.0],[0.25,0.15044574,0.0,0.0],[0.33333334,1.0,10.19465,10.19465]],
]
static func fever_bg_alpha(level:int,time:float) -> float:
	var keys:Array=FEVER_BG_KEYS[clampi(level,0,3)]
	return clampf(float(sample_keys(keys,fposmod(maxf(0,time),float(keys[-1][0])))),0.0,1.0)

# hud-9: system/rave_alpha.anim (Animation 2794 on gauge_text): alpha .4 -> 1 -> .4 over .5 s, WrapMode 2.
# FeverFx.SetFocus (0xCD4184) sets normalizedTime .5 and speed TextAnimSpeed (0,0,.5,1,2,3 by level).
const RAVE_ALPHA_KEYS=[[0.0,0.4,2.4,2.4],[0.25,1.0,0.0,0.0],[0.5,0.4,-2.4,-2.4]]
const TEXT_ANIM_SPEED=[0.0,0.0,0.5,1.0,2.0,3.0]
static func fever_text_alpha(level:int,since_focus:float) -> float:
	var speed:float=TEXT_ANIM_SPEED[clampi(level,0,5)]
	return float(sample_keys(RAVE_ALPHA_KEYS,fposmod(.25+speed*maxf(0,since_focus),.5)))

# hud-2: alpha_beat_pingpong_smooth.anim (Animation 2822/2821 on SideEffs, 2850/2768 on the side balls).
# RenderSide (0xF574A0) sets its normalizedTime to UpdateGame's beat01 every frame (2 s clip).
const SIDE_BEAT_KEYS=[[0.0,-0.00030499697,4.622928e-05,4.622928e-05],[0.75,-0.00020642245,0.0005475158,0.0005475158],[0.9166667,0.99988186,0.0,0.0],[1.0166667,0.99987763,0.0,0.0],[1.65,0.00024485588,0.0,0.0],[2.0,-0.00024026632,0.00555517,0.00555517]]
static func side_beat_alpha(beat01:float) -> float:
	return clampf(float(sample_keys(SIDE_BEAT_KEYS,fposmod(beat01,1.0)*2.0)),0.0,1.0)

# hud-10: ravebonus_appear / ravebonus_disapear / ravebunus_loop (on hud/Anchor/ravebonus and its
# ravebonus_num, Animation 2823 / 2828). WrapMode 0: the last key holds.
const RAVE_APPEAR_SECONDS=0.11666667
const RAVE_APPEAR_X=[[0.0,247.0,0.0,0.0],[0.11666667,568.0,0.0,0.0]]
const RAVE_APPEAR_Y=[[0.0,-110.0,0.0,0.0],[0.11666667,-140.0,0.0,0.0]]
const RAVE_APPEAR_SCALE=[[0.0,0.0,0.0,0.0],[0.11666667,1.0,0.0,0.0]]
const RAVE_APPEAR_ALPHA=[[0.0,0.0,0.0,0.0],[0.11666667,1.0,0.0,0.0]]
const RAVE_DISAPPEAR_SECONDS=0.33333334
const RAVE_DISAPPEAR_ALPHA=[[0.0,1.0,0.0,0.0],[0.33333334,0.0,0.0,0.0]]
const RAVE_LOOP_SECONDS=0.11666667
const RAVE_LOOP_X=[[0.0,-310.0,-25.714285,-25.714285],[0.11666667,-313.0,-25.714285,-25.714285]]
const RAVE_LOOP_SCALE=[[0.0,0.9,-0.85714257,-0.85714257],[0.11666667,0.8,-0.85714257,-0.85714257]]
const RAVE_LOOP_ALPHA=[[0.0,0.0,0.0,0.0],[0.11666667,1.0,0.0,0.0]]
# topscore_rave.anim (ForcePlay on TopScoreBase by PlayRaveComplete 0xF57338): the score digits' colour.
const TOPSCORE_RAVE_SECONDS=2.0
const TOPSCORE_RAVE_R=[[0.0,1.0,-6.0,-6.0],[0.16666667,0.0,-3.0,0.0],[0.33333334,0.0,0.0,0.0],[1.8333334,0.0,0.0,3.0000007],[2.0,1.0,6.0000014,6.0000014]]
const TOPSCORE_RAVE_G=[[0.0,1.0,-0.2117647,-0.2117647],[0.16666667,0.9647059,-0.2117647,-3.0],[0.33333334,0.0,0.0,0.0],[0.5,0.9647059,0.0,0.0],[0.6666667,0.0,0.0,0.0],[0.8333333,0.9647059,0.0,0.0],[1.0,0.0,0.0,0.0],[1.1666666,0.9647059,0.0,0.0],[1.3333334,0.0,0.0,0.0],[1.5,0.9647059,0.0,0.0],[1.6666666,0.0,0.0,0.0],[1.8333334,0.9647059,2.9999986,0.21176474],[2.0,1.0,0.21176474,0.21176474]]
const TOPSCORE_RAVE_B=[[0.0,1.0,0.0,0.0],[0.16666667,1.0,0.0,-3.0],[0.33333334,0.0,0.0,0.0],[0.5,1.0,0.0,0.0],[0.6666667,0.0,0.0,0.0],[0.8333333,1.0,0.0,0.0],[1.0,0.0,0.0,0.0],[1.1666666,1.0,0.0,0.0],[1.3333334,0.0,0.0,0.0],[1.5,1.0,0.0,0.0],[1.6666666,0.0,0.0,0.0],[1.8333334,1.0,2.9999986,0.0],[2.0,1.0,0.0,0.0]]
static func topscore_rave_color(age:float) -> Color:
	var t=clampf(age,0.0,TOPSCORE_RAVE_SECONDS)
	return Color(clampf(float(sample_keys(TOPSCORE_RAVE_R,t)),0,1),clampf(float(sample_keys(TOPSCORE_RAVE_G,t)),0,1),clampf(float(sample_keys(TOPSCORE_RAVE_B,t)),0,1),1.0)
# topscore_rave_added.anim (AnimationPlayAndShow on TopScoreRaveBonusBase = ravebonus_to_score): 'trans'
# position and every digit's mColor.a.
const RAVE_ADDED_SECONDS=1.2333333
const RAVE_ADDED_X=[[0.0,111.0,0.0,0.0],[0.16666667,-3.0,0.0,0.0],[0.75,-3.0,0.0,0.0],[1.1,-3.0,0.0,0.0],[1.2333333,-3.0,0.0,0.0]]
const RAVE_ADDED_Y=[[0.0,-27.0,0.0,0.0],[0.16666667,-27.0,0.0,0.0],[0.75,-1.0,0.0,0.0],[1.1,-1.0,0.0,0.0],[1.2333333,6.0,0.0,0.0]]
const RAVE_ADDED_ALPHA=[[0.0,1.0,0.0,0.0],[0.75,1.0,0.0,0.0],[1.1,1.0,0.0,0.0],[1.2333333,0.0,0.0,0.0]]

# hud-17: collect_appear / collect_num_loop (collect_event Animation 2767 and its collect_num).
const COLLECT_APPEAR_SECONDS=0.8333333
const COLLECT_APPEAR_X=[[0.0,274.0,-700.0,-1402.1505],[0.8333333,568.0,-23.942102,-700.0]]
const COLLECT_APPEAR_ALPHA=[[0.0,0.0,0.0,0.0],[0.8333333,1.0,0.0,0.0]]
const COLLECT_LOOP_SECONDS=0.11666667
const COLLECT_LOOP_X=[[0.0,-457.0,-77.14286,-77.14286],[0.11666667,-466.0,-77.14286,-77.14286]]
const COLLECT_LOOP_SCALE=[[0.0,1.1,-1.7142861,-1.7142861],[0.11666667,0.9,-1.7142861,-1.7142861]]
const COLLECT_LOOP_ALPHA=[[0.0,0.0,8.571428,8.571428],[0.11666667,1.0,8.571428,8.571428]]
static func once(keys:Array,age:float) -> float:
	return float(sample_keys(keys,clampf(age,0.0,float(keys[-1][0]))))
