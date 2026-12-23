extends Node3D
var receptors: Array = []
var press: MeshInstance3D
var press_glow: MeshInstance3D
var hold_blink: MeshInstance3D
# notes-3 (imported SSRG songs): IngameRenderer.RenderNoteGuide (0xF56A08, f56b08-f56b44) calls Note.get_IsSpecial
# (0x2454E0C: SpecialType != Max, so collect, superstar, bomb and item notes) and sets GuideSpecialSprite (+0x2B0,
# 'gem_guide 01') instead of GuideSprite (+0x2A8, 'note_guide 01') on the same 212x116 guide widget, same place and
# alpha. The art is ingame_1_object's 'gem_guide 01' rect (866,1932,212,116). SYNK's own charts keep one guide.
const GEM_GUIDE=preload("res://assets/ssrg/imported/gem_guide_original.png")
var guide_art:Texture2D=preload("res://assets/ssrg/imported/guide_original.png")
# Seconds into TargetBarAlpha; below 0 the blink is hidden.
var hold_blink_age=-1.0
# SKD SetCardTierColor(frontTier) indexes CardTierColorsEff[frontTier+1]. SetCardInfo (0x1441AB0) passes
# the front card's tier, or -1 with no card (1441b50), so a song played without a card - as every imported
# song is - gets index 0: (.5377,.5377,.5377). f59444-f59490 keep the widget's own alpha (the clip's).
const HOLD_BLINK_TINT=Color(.5377358198165894,.5377358198165894,.5377358198165894,1)
# hud-3 (imported SSRG songs): the rest of SetCardTierColor (0xF592C4) at that same no-card index 0, from
# IngameRenderer's CardTierColors* arrays (IngameScene.unity:56340-56374). BottomBar takes CardTierColors
# (f593d0), TrackGlowL/R CardTierColorsGlow (f59408/f59430) and SideEffs the Eff RGB under their animated
# alpha. Sides (CardTierColorsDark, f59494) are not built: see build_tier_pieces. CardBottomGold (bottom_gold) is only on for index 4 (f5959c-f595a8),
# so it is never built here.
# The judgment bar is gold in the old and the new SSRG UI alike (a bar colour chosen in Settings wins).
const GOLD_BAR_COLOR=Color8(255,220,65,149)
const SBTS_BAR_COLOR=Color(1,1,1,.9)
# PLEDIS's glass bar in its gameplay recording: a translucent mint over the song's picture.
const PLEDIS_BAR_COLOR=Color8(175,228,200,160)
# The rest of that tier colour in PLEDIS's recording: its rail-edge side lines (side_l_eff / side_r_eff) flash green
# on the beat beside the green rail ball (Main_side light_EM, SideBallSprNames[0]), over a faint green track glow.
const PLEDIS_TIER_EFF=Color(.45,1.0,.62,1.0)
const PLEDIS_TIER_GLOW=Color(.45,1.0,.62,.05)
const SBTS_FLOOR_OPACITY=.45
const SBTS_GLOW_REST=.7
const SBTS_RAILS=[preload("res://assets/ssrg/sbts/rail_l.png"),preload("res://assets/ssrg/sbts/rail_r.png")]
const SBTS_GLOWS=[preload("res://assets/ssrg/sbts/glow_l.png"),preload("res://assets/ssrg/sbts/glow_r.png")]
# The SBTS skin's judgment bar: press_board_1-5, one per rave level (game.sbts_rave_index), swapped
# as the rave changes: blue-violet, blue, purple, gold and Ultra Rave's rainbow.
var sbts_board_shown=0
static func sbts_board(index: int) -> Texture2D:
	return load("res://assets/ssrg/sbts/board%d.png" % clampi(index,1,5))
# SBTS's side light pulses on the beat like SKD's side lines (side_l_eff, alpha_beat_pingpong_smooth), from a
# steady glow up to full strength.
func update_sbts_glow(world: Node3D) -> void:
	if sbts_glows.is_empty() or not sbts_glows[0].visible: return
	var game=world.game
	var beats=(world.render_time()-game.chart_offset())*game.chart_bpm()/60.0
	var flash=SOURCE_CURVES.side_beat_alpha(fposmod(beats,1.0)) if game.mode in ["play","paused"] else 0.0
	for index in sbts_glows.size():
		var mat:ShaderMaterial=sbts_glows[index].material_override
		mat.set_shader_parameter("intensity",SBTS_GLOW_REST+(1.0-SBTS_GLOW_REST)*flash)
		mat.set_shader_parameter("rail_entrance",rails[index].material_override.get_shader_parameter("rail_entrance"))
func update_sbts_board(world: Node3D) -> void:
	if sbts_board_shown==0 or not world.game.sbts_ssrg_ui(): return
	var index:int=world.game.sbts_rave_index()
	if index==sbts_board_shown: return
	sbts_board_shown=index
	press.material_override.set_shader_parameter("artwork",sbts_board(index))
	hold_blink.material_override.set_shader_parameter("artwork",sbts_board(index))
const TIER_GLOW_COLOR=Color(.5188679,.5188679,.5188679,.03529412)
const TIER_EFF_COLOR=HOLD_BLINK_TINT
# hud-2: SideBallSprNames[0] = 'Main_side light_EM' (ingame_6_eff_sa_one, additive).
const SIDE_BALL_ART=preload("res://assets/ssrg/imported/presentation/Main_side_light_EM.png")
# Side2dSetting (Perspective2dSettings 3168): TopPos (0,282), TopToBottom (-529.9617,-492)/(529.9617,-492),
# Acceleration 2. ToAcceleration(y01)=pow(y01,Acceleration) (0x2468360); SampleTopToBottom(i,a)=TopPos+TopToBottom[i]*a.
const SIDE_TOP=Vector2(0,282)
const SIDE_TO_BOTTOM=[Vector2(-529.9617,-492),Vector2(529.9617,-492)]
const SIDE_ACCELERATION=2.0
const SIDE_BALL_SECONDS=[10.0,15.0] # IngameRenderer.SideBallAnimTime_L / _R
const SIDE_BALL_OFFSET=[Vector2(23,-.5),Vector2(0,-.5)] # side_ball_l / side_ball_r inside their *_trans
var track_glows:Array=[]
var side_effs:Array=[]
var side_balls:Array=[]
var side_ball_start=0.0
var tier_stage_applied=false
const SOURCE_CURVES=preload("res://scripts/ssrg_runtime_curves.gd")
var judgment_scan: MeshInstance3D
var rails: Array = []
var rail_overlays: Array = []
var sbts_glows: Array = []
var old_rails: Array = []
var old_rail_glows: Array = []
var old_rail_dots: Array = []
var entrance_shadow: MeshInstance3D
# SYNK mode's "Horizon floor" highway (synk_horizon_floor.gdshader): a glossy floor running
# into a sunset glow, drawn in place of the rails and the judgment bar.
var horizon_floor: MeshInstance3D
const HORIZON_FLOOR_SHADER=preload("res://scripts/synk_horizon_floor.gdshader")
# The Horizon floor's edge lines, in lanes from the middle: just outside the outer lanes' notes
# and their hit marks (half a 212-unit note face past lane 6, at the chosen Note size), so the
# lane 1 and 13 marks never cross the edge line.
const HORIZON_EDGE_MARGIN = .6   # lanes past the outer notes: room for the bar to stand out beyond them
func horizon_edge(world: Node3D) -> float:
	var half_note: float=106.0*world.ssrg_art_scale()/(62.71392*(1.0+world.road_spread))
	return 6.0+half_note+HORIZON_EDGE_MARGIN
# The Horizon judgment bar's half depth at 100% note size, per note design: measured on screen so
# the bar is a little taller than the note (glow included) sitting on the line. (The Bar keeps
# its roomier .55.) The whole bar scales with Note size, like the notes and their markers.
const JUDGMENT_BAR_HALF = {"disc":1.08,"glow_bar":.55,"lens":.58,"brackets":.62,"shard":.65,"glow_disc":.98}
func judgment_bar_half(world) -> float:
	var design:String=world.game.synk_note_design if world.game.synk_art() else "disc"
	return float(JUDGMENT_BAR_HALF.get(design,1.08))*world.ssrg_art_scale()
var feedback_marks:Array=[]
var feedback_states:Dictionary={}
const TRACK_REACH = 1500.0
const RECORDER_BAND = Color(.957,.945,.918,.2)
const OLD_RAIL_TOP=Vector2(0,280)
const OLD_RAIL_BOTTOM_Y=-400.0
const OLD_RAIL_BOTTOM_X=663.0
# The share of the entrance veil that shades (ssrg_entrance_shadow.gdshader fades out by 34%).
const SHADOW_SPAN=.35
# The first row of the rail art (0 far, 1 near; z -62 of -492..86) that the rail's light copy over the
# judgment bar covers: just above the bar's top edge (z -49, SBTS -47).
const LIGHT_COPY_ROW=(492.0-62.0)/578.0
func _init() -> void :
	name = "SSRGStage"
	# Direct original UI canvas: world Z = -(UI y + 234) * UNIT.
	const UNIT = 9.75/512.0
	# A stationary veil over the distant entrance lets notes emerge gradually.
	entrance_shadow=MeshInstance3D.new();entrance_shadow.name="HighwayEntranceShadow"
	# Only the far part of the 600-unit veil shades (its fade ends at 34%), so the plane covers that
	# part alone: the rest drew a large clear area every frame.
	var shadow_plane=PlaneMesh.new();shadow_plane.size=Vector2(1440,600*SHADOW_SPAN)*UNIT
	entrance_shadow.mesh=shadow_plane
	entrance_shadow.position=Vector3(0,.3,(-514+300*SHADOW_SPAN)*UNIT)
	entrance_shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shadow_material=ShaderMaterial.new()
	shadow_material.shader=preload("res://scripts/ssrg_entrance_shadow.gdshader")
	shadow_material.set_shader_parameter("rail_art",preload("res://assets/ssrg/imported/rail_original.png"))
	shadow_material.set_shader_parameter("span",SHADOW_SPAN)
	shadow_material.render_priority=3
	entrance_shadow.material_override=shadow_material;add_child(entrance_shadow)
	for side in [-1,1]:
		# Original BottomRight-pivot sprite at (0,-320), mirrored on the right.
		var rail=MeshInstance3D.new(); var quad=QuadMesh.new()
		quad.size=Vector2(720,578)*UNIT; rail.mesh=quad
		rail.position=Vector3(side*360*UNIT,.09,-203*UNIT)
		rail.rotation_degrees.x=-90
		if side>0: rail.scale.x=-1
		var mat=ShaderMaterial.new(); mat.shader=preload("res://scripts/ssrg_stage.gdshader")
		mat.render_priority=-8
		mat.set_shader_parameter("artwork",preload("res://assets/ssrg/imported/rail_original.png"))
		mat.set_shader_parameter("along_rail",false)
		mat.set_shader_parameter("rail_side",float(side))
		rail.material_override=mat; add_child(rail); rails.append(rail)
		# SYNK mode: the rail's light again, above the judgment bar, so the rails overlay it. Only over the
		# bar's rows (from LIGHT_COPY_ROW down): above them the rail draws this light itself
		# (ssrg_stage.gdshader merge_light_above), so the copy no longer covers the whole rail again.
		var overlay=rail.duplicate() as MeshInstance3D
		overlay.name="RailOverBarLeft" if side<0 else "RailOverBarRight"
		var strip=QuadMesh.new(); strip.size=Vector2(720,578*(1.0-LIGHT_COPY_ROW))*UNIT; overlay.mesh=strip
		overlay.position=Vector3(rail.position.x,.1,(86-578*(1.0-LIGHT_COPY_ROW)*.5)*UNIT)
		overlay.material_override=mat.duplicate()
		overlay.material_override.render_priority=-5
		overlay.material_override.set_shader_parameter("rail_only",true)
		overlay.material_override.set_shader_parameter("rows",Vector2(LIGHT_COPY_ROW,1.0))
		overlay.visible=false
		add_child(overlay); rail_overlays.append(overlay)
		# The SBTS skin's side light, added over the rail (ssrg_rail_glow.gdshader), shown only in that skin.
		var sbts_glow=rail.duplicate() as MeshInstance3D
		sbts_glow.name="SbtsRailGlowLeft" if side<0 else "SbtsRailGlowRight"
		sbts_glow.position.y=.1
		var glow_mat=ShaderMaterial.new(); glow_mat.shader=preload("res://scripts/ssrg_rail_glow.gdshader")
		glow_mat.render_priority=-6
		glow_mat.set_shader_parameter("artwork",SBTS_GLOWS[0 if side<0 else 1])
		glow_mat.set_shader_parameter("rail_side",float(side))
		sbts_glow.material_override=glow_mat; sbts_glow.visible=false
		add_child(sbts_glow); sbts_glows.append(sbts_glow)
		var old_rail=make_old_rail(side,UNIT)
		add_child(old_rail);old_rails.append(old_rail)
		var old_glow=make_old_rail_glow(side,UNIT)
		add_child(old_glow);old_rail_glows.append(old_glow)
		var old_dot=make_old_rail_dot(side,UNIT)
		add_child(old_dot);old_rail_dots.append(old_dot)
	horizon_floor=MeshInstance3D.new(); horizon_floor.name="HorizonFloor"
	var floor_plane=PlaneMesh.new(); floor_plane.size=Vector2(1700,800)*UNIT
	horizon_floor.mesh=floor_plane
	# From the vanishing point (514 units up the canvas) to well below the judgment line.
	horizon_floor.position=Vector3(0,.02,-114*UNIT)
	horizon_floor.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	horizon_floor.extra_cull_margin=1000.0
	var floor_mat=ShaderMaterial.new(); floor_mat.shader=HORIZON_FLOOR_SHADER
	floor_mat.render_priority=-9
	horizon_floor.material_override=floor_mat; horizon_floor.visible=false; add_child(horizon_floor)
	press=MeshInstance3D.new(); var plane=PlaneMesh.new()
	plane.size=Vector2(1156,130)*UNIT; press.mesh=plane
	press.position=Vector3(-5*UNIT,.035,16*UNIT)
	var mat=ShaderMaterial.new(); mat.shader=preload("res://scripts/ssrg_press.gdshader")
	mat.set_shader_parameter("artwork",preload("res://assets/ssrg/imported/judgment_Main_black_BG3.png"))
	mat.set_shader_parameter("base_color",Color8(255,220,65,149)); mat.render_priority=-7
	press.material_override=mat; add_child(press)
	# effects-4 / hud-4 (imported SSRG songs only): SKD's bottom_eff over the band, shown and blinked
	# while a long note is held (update_hold_blink). It shares the band's plane.
	hold_blink=MeshInstance3D.new();hold_blink.name="JudgmentBarHoldBlink";hold_blink.mesh=plane
	hold_blink.position=press.position+Vector3(0,.001,0)
	hold_blink.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var blink_mat=ShaderMaterial.new();blink_mat.shader=preload("res://scripts/ssrg_bar_hold_blink.gdshader")
	blink_mat.set_shader_parameter("artwork",preload("res://assets/ssrg/imported/judgment_Main_black_BG3.png"))
	blink_mat.set_shader_parameter("tint",HOLD_BLINK_TINT);blink_mat.render_priority=-6
	hold_blink.material_override=blink_mat;hold_blink.visible=false;add_child(hold_blink)
	# The recording shows a continuous same-colour halo immediately below the
	# 130-unit judgment band. It is separate from the textured band face.
	press_glow=MeshInstance3D.new(); var glow_plane=PlaneMesh.new()
	glow_plane.size=Vector2(1156,32)*UNIT;press_glow.mesh=glow_plane
	press_glow.name="JudgmentBarGlow"
	# Source UI y: band bottom -315; glow centre -325. World z=-(y+234)*UNIT.
	press_glow.position=Vector3(-5*UNIT,.034,91*UNIT)
	var glow_mat=ShaderMaterial.new();glow_mat.shader=preload("res://scripts/ssrg_judgment_glow.gdshader")
	glow_mat.set_shader_parameter("glow_color",Color8(255,220,65,150));glow_mat.render_priority=-6
	press_glow.material_override=glow_mat;add_child(press_glow)
	# A one-shot horizontal scan launches from the judgment bar and climbs to the
	# highway entrance after the bar's centre-out burst.
	judgment_scan=MeshInstance3D.new();judgment_scan.name="JudgmentHighwayScan"
	# Its base is exactly the 1156-unit judgment-bar width; the shader narrows that
	# full-width glow continuously toward the highway's vanishing point.
	var scan_plane=PlaneMesh.new();scan_plane.size=Vector2(1156*UNIT,9.5)
	judgment_scan.mesh=scan_plane;judgment_scan.position=Vector3(-5*UNIT,.19,-4.6)
	judgment_scan.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var scan_mat=ShaderMaterial.new();scan_mat.shader=preload("res://scripts/ssrg_judgment_scan.gdshader")
	scan_mat.render_priority=4;scan_mat.set_shader_parameter("color",Color8(255,220,65))
	judgment_scan.material_override=scan_mat;add_child(judgment_scan)
	build_tier_pieces(UNIT)
	for lane in 13:
		var ring = MeshInstance3D.new(); var disc = QuadMesh.new();disc.size = Vector2(212.0, 116.0)*9.75/512.0   # SSRG guide sprite size
		ring.mesh = disc
		ring.name = "Receptor" + str(receptors.size() + 1);ring.position = Vector3(0, 0.2, 0);ring.visible = false
		var material = ShaderMaterial.new();material.shader = preload("res://scripts/ssrg_receptor.gdshader")
		material.set_shader_parameter("artwork",preload("res://assets/ssrg/imported/guide_original.png"))
		material.render_priority = -5
		ring.material_override = material;ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring);receptors.append(ring)
		var feedback=ring.duplicate() as MeshInstance3D
		feedback.name="TouchFeedback"+str(lane)
		feedback.material_override=material.duplicate();feedback.material_override.render_priority=5
		# Touch feedback keeps the pale outline, so its cyan (held) and amber (lost) tints read true.
		feedback.material_override.set_shader_parameter("mark_style",0)
		add_child(feedback);feedback_marks.append(feedback)

# A long tapered strip (points: top-left, top-right, bottom-left, bottom-right) cut into OLD_STRIP_SEGMENTS
# pieces along its length. As one quad its two triangles warp the across-the-rail coordinate, so a band
# drawn at a fixed share of the width (the coloured line) slid sideways and vanished as the rail narrowed.
const OLD_STRIP_SEGMENTS = 64
func tapered_strip(points:Array, unit:float, height:float) -> SurfaceTool:
	var surface=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for step in OLD_STRIP_SEGMENTS:
		var rows=[]
		for t in [float(step)/OLD_STRIP_SEGMENTS,float(step+1)/OLD_STRIP_SEGMENTS]:
			rows.append([(points[0] as Vector2).lerp(points[2],t),(points[1] as Vector2).lerp(points[3],t),t])
		for corner in [[0,0],[0,1],[1,0],[1,0],[0,1],[1,1]]:
			var row=rows[corner[0]];var point:Vector2=row[corner[1]]
			surface.set_uv(Vector2(row[2],float(corner[1])))
			surface.add_vertex(Vector3(point.x*unit,height,-(point.y+234.0)*unit))
	return surface

const OLD_RAIL_OUTER = 2.2
const OLD_RAIL_TOP_HALF = .9
func make_old_rail(side:int, unit:float) -> MeshInstance3D:
	# The 2014 rail is a broad silver strip with a narrow red line on its
	# highway-facing edge. Its center follows the recovered 2D rail boundary.
	var start=OLD_RAIL_TOP;var finish=Vector2(side*OLD_RAIL_BOTTOM_X,OLD_RAIL_BOTTOM_Y)
	var direction=(finish-start).normalized()
	var normal=Vector2(-direction.y,direction.x)
	# The 2014 rail (reference screenshot) is 1.6 times as wide as the first reconstruction: it keeps its
	# road-side edge and grows outward (outward is +normal on the right rail, -normal on the left).
	var minus=OLD_RAIL_OUTER if side<0 else 1.0
	var plus=1.0 if side<0 else OLD_RAIL_OUTER
	# In perspective the rail narrows to almost nothing where the road meets the distance (OLD_RAIL_TOP_HALF).
	var points=[start-normal*OLD_RAIL_TOP_HALF*minus,start+normal*OLD_RAIL_TOP_HALF*plus,finish-normal*30.0*minus,finish+normal*30.0*plus]
	var surface=tapered_strip(points,unit,.11)
	var rail=MeshInstance3D.new();rail.mesh=surface.commit()
	rail.name="OldRailLeft" if side<0 else "OldRailRight"
	var material=ShaderMaterial.new();material.shader=preload("res://scripts/ssrg_old_rail.gdshader")
	material.render_priority=-6
	material.set_shader_parameter("inner_at_high_uv",side<0)
	rail.material_override=material
	rail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rail.visible=false
	return rail

const OLD_GLOW_HALO = 4.0
func make_old_rail_glow(side:int, unit:float) -> MeshInstance3D:
	var centers=old_rail_light_centers(side)
	var top_center:Vector2=centers[0];var bottom_center:Vector2=centers[1]
	var normal=Vector2(-(bottom_center-top_center).normalized().y,(bottom_center-top_center).normalized().x)
	# Run on 10% past the rail's end, so the line never stops above the screen's bottom edge.
	bottom_center=top_center.lerp(bottom_center,1.1)
	# The glow round the coloured line (the rail draws the line itself), tapering with the rail: half width 3.2 at the bottom
	# with a soft halo of the same colour OLD_GLOW_HALO times wider, over the rail and past both edges.
	var points=[top_center-normal*3.2*OLD_RAIL_TOP_HALF/30.0*OLD_GLOW_HALO,top_center+normal*3.2*OLD_RAIL_TOP_HALF/30.0*OLD_GLOW_HALO,bottom_center-normal*3.2*OLD_GLOW_HALO,bottom_center+normal*3.2*OLD_GLOW_HALO]
	var surface=tapered_strip(points,unit,.12)
	var glow=MeshInstance3D.new();glow.mesh=surface.commit()
	glow.name="OldRailGlowLeft" if side<0 else "OldRailGlowRight"
	var material=ShaderMaterial.new();material.shader=preload("res://scripts/ssrg_old_rail_glow.gdshader")
	material.render_priority=-5
	material.set_shader_parameter("artwork",preload("res://assets/ssrg/old_ui/track/Main_side line_01.png"))
	material.set_shader_parameter("halo",OLD_GLOW_HALO)
	glow.material_override=material
	glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visible=false
	return glow

func old_rail_light_centers(side:int) -> Array:
	var start=OLD_RAIL_TOP;var finish=Vector2(side*OLD_RAIL_BOTTOM_X,OLD_RAIL_BOTTOM_Y)
	var normal=Vector2(-(finish-start).normalized().y,(finish-start).normalized().x)
	# In the 2014 close-up the colored line lies toward the outside third of
	# the silver rail, leaving the wider pale band on the highway-facing side.
	var inward=1.0 if side<0 else -1.0
	# The thin coloured line sits about 65% of the way from the road-side edge to the outer edge.
	var out_top=-OLD_RAIL_TOP_HALF+.65*OLD_RAIL_TOP_HALF*(1.0+OLD_RAIL_OUTER);var out_bottom=-30.0+.65*30.0*(1.0+OLD_RAIL_OUTER)
	var top_center=start-normal*inward*out_top
	var bottom_center=finish-normal*inward*out_bottom
	return [top_center,bottom_center]

func make_old_rail_dot(side:int, unit:float) -> MeshInstance3D:
	var dot=MeshInstance3D.new();var quad=QuadMesh.new()
	quad.size=Vector2(255,255)*unit;dot.mesh=quad
	dot.name="OldRailDotLeft" if side<0 else "OldRailDotRight"
	var material=ShaderMaterial.new();material.shader=preload("res://scripts/ssrg_old_rail_dot.gdshader")
	material.render_priority=-4
	material.set_shader_parameter("artwork",preload("res://assets/ssrg/old_ui/side_light/Main_side light_R.png"))
	var start=OLD_RAIL_TOP;var finish=Vector2(side*OLD_RAIL_BOTTOM_X,OLD_RAIL_BOTTOM_Y)
	material.set_shader_parameter("rail_start",Vector2(start.x*unit,-(start.y+234.0)*unit))
	material.set_shader_parameter("rail_end",Vector2(finish.x*unit,-(finish.y+234.0)*unit))
	material.set_shader_parameter("rail_half_widths",Vector2(OLD_RAIL_TOP_HALF,30.0)*unit)
	dot.material_override=material
	dot.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dot.visible=false
	return dot


# SSRG's bottom bar is 130 of 640 screen units tall, centred 250 units below the middle
# (79% to 99% down the screen). Cover that same screen band on the floor, whatever the view.
# SYNK mode's bar depth in SSRG canvas units (JUDGMENT_DEPTH in tools/make_synk_mode_art.py).
const SYNK_BAR_DEPTH = 260.0
# The Horizon road's painted judgment bars. frame: where the bar's surface lies in the image
# (far row, near row, left end on each, as shares of the image); hangs: a slab whose front edge
# hangs below the surface; sunk: set into the road instead (no front edge, shaded inside its far
# rim); maps: a rim mask (red) and height (green) for flat, unlit art, which the shader lights on the
# road. HORIZON_BAR picks the one in use.
const HORIZON_BAR_ARTS = {
	"gold": {"art": preload("res://assets/synk_mode/horizon_judgment_bar.png"),
		"frame": Vector4(265.0/724.0, 473.0/724.0, 264.0/2172.0, 61.0/2172.0), "hangs": false, "sunk": false},
	"bronze": {"art": preload("res://assets/synk_mode/horizon_judgment_bar_bronze.png"),
		"frame": Vector4(261.0/724.0, 470.0/724.0, 259.0/2172.0, 58.0/2172.0), "hangs": false, "sunk": true},
	# Flat, unlit top-down art with a rim mask and height map (maps): lit on the road by the shader.
	"inlay": {"art": preload("res://assets/synk_mode/horizon_bar/bar_albedo.png"),
		"maps": preload("res://assets/synk_mode/horizon_bar/bar_maps.png"),
		"frame": Vector4(6.0/156.0, 152.0/156.0, 1.0/2000.0, 1.0/2000.0), "hangs": false, "sunk": false},
}
const HORIZON_BAR = "inlay"
const BAR_UNIT = 9.75/512.0
const BAND_TOP = .5 + 185.0/640.0
const BAND_BOTTOM = .5 + 315.0/640.0
func update(world: Node3D) -> void :
	if not visible: return
	update_sbts_board(world)
	update_sbts_glow(world)
	if skd_tier_stage(world)!=tier_stage_applied: configure(world)
	update_entrance(world)
	update_side(world)
	if world.game.old_ssrg_ui():
		var presentation=world.game.ssrg_presentation
		var rave_color:Color=presentation.beam_color if presentation and presentation.active else Color8(255,67,88)
		# The rails glow in the rave's colour under a colour theme too; only a hand-picked rail colour wins.
		var picked=str(world.game.get("rail_color")) if world.game.get("rail_color")!=null else ""
		if picked!="":rave_color=Color.from_string(picked,rave_color)
		for rail in old_rails:
			rail.material_override.set_shader_parameter("accent",rave_color)
			rail.material_override.set_shader_parameter("motion_time",world.game.hud_motion_time)
		for rail in old_rail_glows:
			rail.material_override.set_shader_parameter("accent",rave_color)
			rail.material_override.set_shader_parameter("motion_time",world.game.hud_motion_time)
		var travel=.5+.45*sin(world.game.hud_motion_time*1.5)
		for index in old_rail_dots.size():
			var dot:MeshInstance3D=old_rail_dots[index]
			var centers=old_rail_light_centers(-1 if index==0 else 1)
			var point:Vector2=centers[0].lerp(centers[1],travel)
			dot.position=Vector3(point.x*(9.75/512.0),.16,-(point.y+234.0)*(9.75/512.0))
			dot.rotation=world.camera.rotation
			dot.material_override.set_shader_parameter("accent",rave_color)
	for receptor in receptors: receptor.hide()
	for mark in feedback_marks:mark.hide()
	var game = world.game
	if game.countdown>0 or not (game.mode == "play" or (game.mode == "paused" and game.paused_mode == "play")): return
	var now: float = world.render_time()
	update_touch_feedback(world)
	# Lane rings switched off (Settings): the judgment bar shows none.
	if not game.lane_rings: return
	var travel: float = game.note_travel_seconds()
	# Original RenderNoteGuide: fade starts at projected q=.3 and is complete
	# by q=.8. Sprite padding, not an offset hit line, places the visible ellipse.
	var targets: Dictionary = {}
	var indexed = false
	var candidates: Variant = range(game.first_live_index(), game.live.size())
	for index in candidates:
		var entry: Dictionary = game.live[index]
		if entry.done: continue
		var note: Dictionary = entry.note
		if float(note.time) > now + travel:
			if not indexed: break
			continue
		# Tilt notes are not on the road, so no lane marker waits for them.
		if entry.get("started", false) or SynkVariants.untouched(note): continue
		var at = float(note.time)
		var lane = float(note.lane)
		# Where the note is drawn: progress p from the vanishing point (0) to the line (1).
		var p: float = world.ssrg_approach(-(at-now)/travel*world.TRACK_LENGTH)
		if p < .3 or p > 1.0: continue
		var slot = clampi(roundi(lane / float(SynkChart.MAX_LANE) * (game.gameplay_lane_count()-1)), 0, game.gameplay_lane_count()-1)
		if targets.has(slot) and targets[slot].at <= at: continue
		targets[slot] = {"at": at, "lane": lane, "progress": clampf(2.0*(minf(p,.8)-.3),0.0,1.0), "special": note.has("ssrg_special")}
	var gem_guides=game.ssrg_imported_run() and guide_art==preload("res://assets/ssrg/imported/guide_original.png")
	for slot in targets:
		var target: Dictionary = targets[slot]
		var receptor: MeshInstance3D = receptors[slot]
		receptor.position.x = world.note_x(target.lane)*world.width_at(1.0)
		receptor.rotation = world.camera.rotation
		# The lane markers grow and shrink with the notes (Note size), so notes still land in them.
		receptor.scale = Vector3.ONE*world.ssrg_art_scale()
		receptor.material_override.set_shader_parameter("progress", target.progress)
		var art:Texture2D=GEM_GUIDE if gem_guides and target.special else guide_art
		if receptor.get_meta("guide_art",null)!=art:
			receptor.material_override.set_shader_parameter("artwork",art);receptor.set_meta("guide_art",art)
		receptor.show()

func clear_touch_feedback() -> void:
	feedback_states.clear()
	for mark in feedback_marks:mark.hide()

func update_touch_feedback(world:Node3D) -> void:
	var game=world.game
	if not game.ssrg_playable_run:return
	var retained:Dictionary={};var index=0
	var intensity=clampf(game.features.effect("Hit flashes"),0.0,1.0)
	for i in range(game.first_live_index(),game.live.size()):
		var entry:Dictionary=game.live[i]
		if float(entry.note.time)>game.song_time+.3:break
		if entry.done or not entry.started or entry.note.kind not in ["hold","slide"]:continue
		var contact=bool(entry.get("ssrg_contact",true))
		var state:Dictionary=feedback_states.get(entry.key,{"contact":true,"regrab_at":-INF})
		if contact and not state.contact:state.regrab_at=game.hud_motion_time
		state.contact=contact;retained[entry.key]=state
		var age=game.hud_motion_time-float(state.regrab_at)
		if contact and age>=.22:continue
		if index>=feedback_marks.size():break
		var mark:MeshInstance3D=feedback_marks[index];index+=1
		mark.position=Vector3(world.note_x(SynkChart.lane_at(entry.note,game.song_time))*world.width_at(1.0),.25,0)
		mark.rotation=world.camera.rotation
		var pop=clampf(age/.22,0.0,1.0) if contact else 0.0
		mark.scale=Vector3.ONE*(1.0+pop*.18)*world.ssrg_art_scale()
		mark.material_override.set_shader_parameter("tint",Color("70edff") if contact else Color("ffc76b"))
		mark.material_override.set_shader_parameter("progress",intensity*((1.0-pop) if contact else .45))
		mark.visible=intensity>0
	feedback_states=retained

# Assemble the stage in four readable passes after the blurred background lands:
# left rail, right rail, a center-out judgment burst, then the dark road between them.
func update_entrance(world: Node3D) -> void:
	var intro=world.game.stage_intro
	var left_rail_in=1.0
	var right_rail_in=1.0
	var judgment_in=1.0
	var floor_in=1.0
	var scan_progress=1.0
	var scan_strength=0.0
	# hud-13: SKD's stage is simply there when the scene loads, so imported songs skip the four-pass
	# assembly (the loading/intro flow itself still runs) and the post-countdown scan.
	var skd=skd_tier_stage(world)
	if intro != null and intro.running() and not skd:
		left_rail_in=float(intro.reveal_part(0.0,.28))
		right_rail_in=float(intro.reveal_part(.28,.56))
		judgment_in=float(intro.reveal_part(.56,.79))
		floor_in=float(intro.reveal_part(.79,1.0))
	# The full-width beam is the final handoff after 3-2-1, not part of loading.
	# Normal note motion remains frozen until this pass reaches the entrance.
	if world.game.post_countdown_flash>0.0:
		scan_progress=world.game.post_countdown_flash_progress()
		scan_strength=sin(scan_progress*PI)*1.35
	for index in rails.size():
		var rail_in=left_rail_in if index==0 else right_rail_in
		rails[index].material_override.set_shader_parameter("rail_entrance",rail_in)
		rails[index].material_override.set_shader_parameter("floor_entrance",floor_in)
		rail_overlays[index].material_override.set_shader_parameter("rail_entrance",rail_in)
	for index in old_rails.size():
		var rail_in=left_rail_in if index==0 else right_rail_in
		old_rails[index].material_override.set_shader_parameter("entrance",rail_in)
		old_rail_glows[index].material_override.set_shader_parameter("entrance",rail_in)
		old_rail_dots[index].material_override.set_shader_parameter("entrance",rail_in)
	press.material_override.set_shader_parameter("entrance",judgment_in)
	if horizon_floor.visible:
		var game=world.game
		var floor_mat: ShaderMaterial=horizon_floor.material_override
		var beats=(world.render_time()-game.chart_offset())*game.chart_bpm()/60.0
		floor_mat.set_shader_parameter("travel_seconds",game.note_travel_seconds())
		floor_mat.set_shader_parameter("beat_now",beats)
		floor_mat.set_shader_parameter("beats_per_second",game.chart_bpm()/60.0)
		# The judgment bar's beat sweep runs only while a song is played (not paused or counting in).
		floor_mat.set_shader_parameter("sweep",1.0 if game.mode=="play" and game.countdown<=0 and game.audio.playing else 0.0)
		floor_mat.set_shader_parameter("pulse",exp(-fposmod(beats,1.0)*5.0) if game.mode=="play" else 0.0)
		# The judgment bar covers the notes: as tall as the chosen design, at the chosen Note size.
		floor_mat.set_shader_parameter("bar_half",judgment_bar_half(world))
		floor_mat.set_shader_parameter("edge",horizon_edge(world))
		# The Horizon road builds itself through the entrance (synk_horizon_floor.gdshader build).
		floor_mat.set_shader_parameter("reveal",1.0)
		floor_mat.set_shader_parameter("build",intro.entrance_raw() if intro != null and intro.running() else 1.0)
		# A "go wild" note just hit (highway_3d.gd go_wild).
		floor_mat.set_shader_parameter("wild",world.wild_level())
		floor_mat.set_shader_parameter("wild_t",maxf(world.wild_age,0.0))
		floor_mat.set_shader_parameter("wild_scene",SynkWildScenes.index(world.wild_scene))
		# In play, the road's shader with just the scene playing built in (highway_3d.gd stage_fx_shader).
		var floor_shader: Shader=world.stage_fx_shader(HORIZON_FLOOR_SHADER)
		if floor_mat.shader!=floor_shader: floor_mat.shader=floor_shader
		floor_mat.set_shader_parameter("wild_origin",world.wild_origin())
		floor_mat.set_shader_parameter("bar_screen",world.wild_bar_screen())
		floor_mat.set_shader_parameter("vanish_screen",world.wild_vanish_screen())
		floor_mat.set_shader_parameter("note_screen",world.wild_note_screen())
	press_glow.material_override.set_shader_parameter("entrance",judgment_in)
	judgment_scan.material_override.set_shader_parameter("progress",scan_progress)
	# SYNK mode has no post-countdown scan beam.
	var scan_shown=0.0 if world.game.synk_stage() or skd else scan_strength
	judgment_scan.material_override.set_shader_parameter("strength",scan_shown)
	# Not drawn at all while it adds nothing (it covers most of the road).
	judgment_scan.visible=scan_shown>0.0

# effects-4 / hud-4 (imported SSRG songs only). SKD UpdateViewNotes calls RenderLongCoolbomb(on, l, r)
# (f56d38) with on = a long note whose UpdateLongTouch found a touch on an active track this frame
# (LongL/LongR, SYNK's game.ssrg_long_chains). When on differs from TargetBarAnimObj.animation.isPlaying
# it calls AnimationPlayAndShow(on, rewind): show and replay TargetBarAlpha from 0, or hide. Clear()
# (f55258) hides it before play, so nothing shows until the first hold.
# SYNK's Horizon bar pulses while a hold or slide is held: 0..1, quick to come up, slower to settle.
var bar_hold := 0.0
func update_bar_hold(world: Node3D, delta: float, playing: bool) -> void:
	if not horizon_floor.visible: bar_hold=0.0; return
	var game=world.game
	var held:=false
	if game.mode=="play":
		var now:float=game.song_time
		for i in range(game.first_live_index(),game.live.size()):
			var entry:Dictionary=game.live[i]
			if float(entry.note.time)>now: break
			if entry.done or not entry.get("started",false): continue
			if str(entry.note.kind) in ["hold","slide"]: held=true; break
	if playing: bar_hold=move_toward(bar_hold,1.0 if held else 0.0,delta*(10.0 if held else 3.0))
	horizon_floor.material_override.set_shader_parameter("bar_hold",bar_hold)

func update_hold_blink(world: Node3D, delta: float, playing: bool) -> void:
	update_bar_hold(world,delta,playing)
	var game=world.game
	var on=game.ssrg_imported_run() and game.mode in ["play","paused"] and not game.finishing and press.visible and not game.synk_art() and not game.old_ssrg_ui() and not game.ssrg_long_chains.is_empty()
	if not on: hold_blink_age=-1.0
	elif hold_blink_age<0.0: hold_blink_age=0.0
	elif playing: hold_blink_age+=delta
	hold_blink.visible=hold_blink_age>=0.0
	if not hold_blink.visible: return
	hold_blink.position=press.position+Vector3(0,.001,0)
	hold_blink.material_override.set_shader_parameter("tint",Color(HOLD_BLINK_TINT,SOURCE_CURVES.target_bar_alpha(hold_blink_age)))

# SKD's tier-coloured stage applies to imported SSRG songs on the SKD stage only (not SYNK mode, the old
# 2014 UI or the recorder's calm surface); SYNK's own charts keep their gold bar, halo, veil and entrance.
func skd_tier_stage(world: Node3D) -> bool:
	var game=world.game
	return game.ssrg_imported_run() and not game.synk_art() and not game.old_ssrg_ui() and not game.synk_stage() and not game.uses_skd_recorder_surface()

# A flat sprite on the original UI canvas (world X = x*UNIT, world Z = -(y+234)*UNIT), placed like an NGUI
# widget: centre, the Unity transform's x/y axes and its size (legacy NGUI keeps the size in localScale).
func canvas_sprite(sprite_name:String,center:Vector2,axis_x:Vector2,axis_y:Vector2,dimensions:Vector2,height:float,unit:float,shader:Shader,art:Texture2D,priority:int) -> MeshInstance3D:
	var corners=[center-axis_x*dimensions.x*.5+axis_y*dimensions.y*.5,center+axis_x*dimensions.x*.5+axis_y*dimensions.y*.5,
		center-axis_x*dimensions.x*.5-axis_y*dimensions.y*.5,center+axis_x*dimensions.x*.5-axis_y*dimensions.y*.5]
	var uvs=[Vector2(0,0),Vector2(1,0),Vector2(0,1),Vector2(1,1)]
	var surface=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in [0,1,2,2,1,3]:
		var point:Vector2=corners[index]
		surface.set_uv(uvs[index]);surface.add_vertex(Vector3(point.x*unit,height,-(point.y+234.0)*unit))
	var node=MeshInstance3D.new();node.name=sprite_name;node.mesh=surface.commit()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material=ShaderMaterial.new();material.shader=shader;material.render_priority=priority
	material.set_shader_parameter("artwork",art);node.material_override=material
	node.visible=false;add_child(node)
	return node

# UIPolySprite corners for side_l_eff / side_r_eff, in LT, LB, RT, RB order (local pixels).
const SIDE_LINE_CORNERS=[Vector2(1136,76),Vector2(1136,-86),Vector2(37,500),Vector2(30,490)]
# Their LTUV (0,78), LBUV (0,139), RTUV (1136,119), RBUV (1136,139) are atlas pixels; the sprite is the atlas rect
# (0,119 1136x20), so in the 1136x20 PNG: u = x/1136, v = (y-119)/20. LT's v (-2.05) lies above the sprite in an
# empty atlas strip; the clamped PNG's top rows are transparent, so only the 20-px band on the LB-RB edge shows.
const SIDE_LINE_UVS=[Vector2(0,-2.05),Vector2(0,1),Vector2(1,0),Vector2(1,1)]

# An NGUI UIPolySprite on the original UI canvas: four arbitrary canvas corners (LT, LB, RT, RB) with their own
# UVs, drawn as NGUI fills it (triangles RT-RB-LB and LB-LT-RT; affine per triangle, as on SKD's flat canvas).
func poly_sprite(sprite_name:String,corners:Array,uvs:Array,height:float,unit:float,shader:Shader,art:Texture2D,priority:int) -> MeshInstance3D:
	var surface=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in [2,3,1,1,0,2]:
		var point:Vector2=corners[index]
		surface.set_uv(uvs[index]);surface.add_vertex(Vector3(point.x*unit,height,-(point.y+234.0)*unit))
	var node=MeshInstance3D.new();node.name=sprite_name;node.mesh=surface.commit()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material=ShaderMaterial.new();material.shader=shader;material.render_priority=priority
	material.set_shader_parameter("artwork",art);node.material_override=material
	node.visible=false;add_child(node)
	return node

static func unity_axes(rotation:Quaternion) -> Array:
	var q:=rotation.normalized()
	var x:=q*Vector3.RIGHT;var y:=q*Vector3.UP
	return [Vector2(x.x,x.y),Vector2(y.x,y.y)]

func build_tier_pieces(unit:float) -> void:
	var beam:Texture2D=preload("res://assets/ssrg/imported/presentation/card_beam.png")
	var mix_shader:Shader=preload("res://scripts/ssrg_tier_sprite.gdshader")
	var add_shader:Shader=preload("res://scripts/ssrg_bar_hold_blink.gdshader")
	# objects/track/track_l_glow, track_r_glow: 'card beam' BottomLeft pivot at (0,-320), scale (-570|570, 346).
	# They sit over the rails (z 0 vs 10) and under the bottom bar (z -1).
	for side in [-1,1]:
		var glow=canvas_sprite("TrackGlowLeft" if side<0 else "TrackGlowRight",Vector2(side*285.0,-147.0),Vector2(side,0),Vector2(0,1),Vector2(570,346),.095,unit,mix_shader,beam,-8)
		track_glows.append(glow)
	# objects/track/side/side_l, side_r (IngameScene &3159/&3161) are UIPolySprites whose LTUV..RBUV
	# ((721,750)-(1857,770)) and cached uvs[] point at an empty, fully transparent area of ingame_1_object.png,
	# not at the 'card beam' sprite (9,1875 284x173), so SKD draws nothing there (no wedge in p16-p18). Not built.
	# objects/track/side/side_l_eff, side_r_eff (&3163/&3162): UIPolySprites on 'Main_side line_01' (additive
	# ingame_3_eff_one). NGUI's localScale (1136,20) is only the nominal size: the geometry is the four
	# serialized corners LT(1136,76) LB(1136,-86) RT(37,500) RB(30,490), placed by the node transform (side_l_eff
	# at (182,-176), a mirror plus an 18 degree tilt; side_r_eff its mirror). Each becomes a wedge from the
	# off-screen lower corner up to a thin tip under the card, its LB-RB edge along the rail.
	var line:Texture2D=preload("res://assets/ssrg/imported/Main_side line_01.png")
	for spec in [["SideLineLeft",Vector2(182,-176),Quaternion(.15643445,-.98768836,-6.8379666e-09,4.317323e-08)],["SideLineRight",Vector2(-182,-176),Quaternion(0,0,.15643445,-.98768836)]]:
		var axes=unity_axes(spec[2])
		var corners:Array=[]
		for local in SIDE_LINE_CORNERS:corners.append(spec[1]+axes[0]*local.x+axes[1]*local.y)
		side_effs.append(poly_sprite(spec[0],corners,SIDE_LINE_UVS,.15,unit,add_shader,line,-5))
	# objects/track/side/side_ball_eff/side_ball_l(_r): 255x255, moved and scaled by RenderSide.
	for side in [-1,1]:
		# Built around the node origin (canvas y -234 is world z 0) so update_side can move and scale it.
		var ball=canvas_sprite("SideBallLeft" if side<0 else "SideBallRight",Vector2(0,-234),Vector2.RIGHT,Vector2.UP,Vector2(255,255),0.0,unit,add_shader,SIDE_BALL_ART,-5)
		side_balls.append(ball)

# hud-2: RenderSide (0xF574A0), from UpdateGame's beat01. SideEffs and both balls play
# alpha_beat_pingpong_smooth at normalizedTime beat01; each ball rides a triangle wave
# (phase = fmod((t-start)/T, 1), T 10 s left / 15 s right) at y01 = tri*.55+.45, accel = y01^2, position
# SampleTopToBottom(side, accel) and scale .5+.5*accel.
func side_ball_pose(index:int,elapsed:float) -> Array:
	var phase=fposmod(elapsed/float(SIDE_BALL_SECONDS[index]),1.0)
	var tri=phase*2.0 if phase<.5 else 1.0-(phase-.5)*2.0
	var accel=pow(tri*.55+.45,SIDE_ACCELERATION)
	var scale_now=.5+.5*accel
	var trans:Vector2=SIDE_TOP+SIDE_TO_BOTTOM[index]*accel
	return [trans+SIDE_BALL_OFFSET[index]*scale_now,scale_now]
func update_side(world: Node3D) -> void:
	if not tier_stage_applied or side_balls.is_empty() or not side_balls[0].visible: return
	var game=world.game
	var beats=(world.render_time()-game.chart_offset())*game.chart_bpm()/60.0
	var flash=SOURCE_CURVES.side_beat_alpha(fposmod(beats,1.0)) if game.mode in ["play","paused"] else 0.0
	var eff:Color=PLEDIS_TIER_EFF if game.pledis_ssrg_ui() else TIER_EFF_COLOR
	for line in side_effs:line.material_override.set_shader_parameter("tint",Color(eff,flash))
	const UNIT = 9.75/512.0
	for index in side_balls.size():
		var pose=side_ball_pose(index,game.hud_motion_time-side_ball_start)
		var ball:MeshInstance3D=side_balls[index]
		ball.position=Vector3(pose[0].x*UNIT,.16,-(pose[0].y+234.0)*UNIT)
		ball.scale=Vector3(pose[1],1,pose[1])
		ball.material_override.set_shader_parameter("tint",Color(1,1,1,flash))

func warmup(world: Node3D) -> void :
	if not visible: return
	var receptor: MeshInstance3D = receptors[0]
	receptor.position.x = 0;receptor.rotation = world.camera.rotation
	receptor.material_override.set_shader_parameter("progress", 1.0);receptor.show()

# SYNK mode's palette (the SYNK logo's coral and amber on near-black, cream highlights).
const SYNK_FLOOR = Color("000000")   # the guide's road is pure black
# SYNK mode's road is see-through: 85% of its colour, at the player's Highway opacity, so the
# stage and the song's background show through it faintly.
const SYNK_ROAD_OPACITY = .85
const SYNK_GLOW = Color("3a3a44")   # a dim cool grey under the dark base bar
const SYNK_SCAN = Color("ffd9a8")
# SYNK mode's rail designs (tools/make_synk_mode_art.py), by the game's synk_rail_design.
const SYNK_RAILS={"beam":preload("res://assets/synk_mode/rail.png"),"kerb":preload("res://assets/synk_mode/rail_kerb.png"),
	"hairline":preload("res://assets/synk_mode/rail_hairline.png"),"dashes":preload("res://assets/synk_mode/rail_dashes.png"),
	"beads":preload("res://assets/synk_mode/rail_beads.png"),"chevrons":preload("res://assets/synk_mode/rail_chevrons.png"),
	"glass":preload("res://assets/synk_mode/rail_glass.png")}
func configure(world: Node3D) -> void :
	var stock_road = true
	var old_ui=world.game.old_ssrg_ui()
	var sbts=world.game.sbts_ssrg_ui() and not world.game.synk_stage()
	var synk=world.game.synk_stage()
	# SYNK mode's Horizon floor has no rails and no judgment bar: its floor draws the lanes and
	# a straight line of light for the judgment line.
	var horizon=synk and world.game.synk_highway_design=="horizon"
	horizon_floor.visible=horizon
	stock_road=stock_road and not horizon
	press.visible = stock_road
	press_glow.visible = stock_road
	var judgment_art:Texture2D=preload("res://assets/ssrg/imported/judgment_Main_black_BG3.png")
	if old_ui: judgment_art=preload("res://assets/ssrg/old_ui/track/Main_black BG3.png")
	elif sbts: judgment_art=sbts_board(world.game.sbts_rave_index())
	elif synk: judgment_art=preload("res://assets/synk_mode/judgment.png")
	press.material_override.set_shader_parameter("artwork",judgment_art)
	# The hold blink over the bar uses the bar's own shape: SBTS's board in the SBTS skin, SKD's otherwise.
	hold_blink.material_override.set_shader_parameter("artwork",judgment_art if sbts else preload("res://assets/ssrg/imported/judgment_Main_black_BG3.png"))
	sbts_board_shown=world.game.sbts_rave_index() if sbts else 0
	# SYNK mode's bar keeps the same top edge but runs on below the screen, so its gradient
	# never ends in view.
	var bar_depth=SYNK_BAR_DEPTH if synk else 130.0
	# SBTS's bar (bottom0-5): 1136x136 centred at (0,-255), so its top edge is at y -187, 2 below SKD's,
	# where the SBTS rails' inner line comes out of it.
	if sbts: bar_depth=136.0
	(press.mesh as PlaneMesh).size=Vector2(1136.0 if sbts else 1156.0,bar_depth)*BAR_UNIT
	press.position.x=0.0 if sbts else -5*BAR_UNIT
	press.position.z=((-47.0 if sbts else -49.0)+bar_depth*.5)*BAR_UNIT
	hold_blink.position=press.position+Vector3(0,.001,0)
	var rail_art:Texture2D=SYNK_RAILS.get(world.game.synk_rail_design,SYNK_RAILS.kerb) if synk else preload("res://assets/ssrg/imported/rail_original.png")
	# SBTS's rails, built from its own line sprites (tools/make_sbts_art.py): two thin white lines with a
	# glow between them, blue on the left rail and pink on the right.
	if sbts: rail_art=SBTS_RAILS[0]
	entrance_shadow.material_override.set_shader_parameter("rail_art",rail_art)
	# Horizon floor: no shade where the road comes out of the distance; the glass stays clear.
	entrance_shadow.material_override.set_shader_parameter("strength",1.0)
	entrance_shadow.visible=not old_ui and not horizon
	var guide:Texture2D=preload("res://assets/ssrg/imported/guide_original.png")
	if old_ui: guide=preload("res://assets/ssrg/old_ui/track/note_guide 01.png")
	elif sbts: guide=preload("res://assets/ssrg/sbts/guide.png")
	elif synk and world.game.synk_note_design in ["pill","ceramic","prism","prism_circle"]: guide=load("res://assets/synk_mode/%s/guide.png" % world.game.synk_note_design)
	elif synk: guide=preload("res://assets/synk_mode/guide.png")
	guide_art=guide
	for ring in receptors:ring.material_override.set_shader_parameter("artwork",guide);ring.set_meta("guide_art",guide)
	for mark in feedback_marks:mark.material_override.set_shader_parameter("artwork",guide)
	# SYNK mode note shape: the lane markers take the same outline as the notes.
	var shape:int=world.game.synk_note_shape_index() if synk else 0
	for piece in receptors+feedback_marks:
		piece.material_override.set_shader_parameter("note_shape",shape); piece.material_override.set_shader_parameter("shape_box",world.SYNK_GUIDE_BOX)
		# The Glow bar note design draws the markers as bar outlines.
		piece.material_override.set_shader_parameter("note_design",world.game.synk_note_design_index() if synk else 0)
		# SYNK mode's markers lie flat on the road (the judgment bar) in its perspective. The gem
		# designs' marks are also squashed low (ssrg_receptor.gdshader mark_flat), so the standing gem
		# still covers its mark completely when it lands.
		piece.material_override.set_shader_parameter("on_road",synk)
		piece.material_override.set_shader_parameter("road_lean",world.game.synk_note_lean() if synk and world.game.synk_flat_notes() else 1.0)
		# Pill marks are drawn by the shader, so their ends stay round on the road.
		# (Ceramic and Prism are stadiums too, on the same anchor, so they share Pill's drawn mark.)
		piece.material_override.set_shader_parameter("pill_mark",synk and world.game.synk_note_design in ["pill","ceramic","prism"])
		piece.material_override.set_shader_parameter("oval_mark",synk and world.game.synk_note_design=="circle")
	# SYNK mode adaptive colours: the stage's gold art turned to the cover's main colour.
	var tone:Vector3=world.synk_tone("road") if synk else world.SYNK_PLAIN_TONE
	for piece in receptors+feedback_marks+rails+rail_overlays+[press]:piece.material_override.set_shader_parameter("tone",tone)
	# Source gold tier, unless the player picked a judgment band color. SYNK mode's bar
	# carries its own colours, so it is drawn untinted.
	var band = world.custom_color("band_color")
	# The SSRG bar stays gold under a colour theme; only a bar colour picked by hand replaces it.
	var picked_text = str(world.game.get("band_color")) if world.game.get("band_color") != null else ""
	var picked_band = Color.from_string(picked_text,Color.BLACK) if picked_text != "" and not world.game.own_art_skin() else null
	var band_color:Color=Color(picked_band,.82) if picked_band != null else GOLD_BAR_COLOR
	if synk: band_color=Color(band,.95) if band != null else Color(1,1,1,.95)
	# The SBTS bar is gold art of its own, drawn untinted (a bar colour picked by hand still wins).
	if sbts and picked_band == null: band_color=SBTS_BAR_COLOR
	if world.game.pledis_ssrg_ui() and picked_band == null: band_color=PLEDIS_BAR_COLOR
	press.material_override.set_shader_parameter("base_color",band_color)
	press_glow.material_override.set_shader_parameter("glow_color",Color(SYNK_GLOW,150.0/255.0) if synk and band == null else Color(band_color,150.0/255.0))
	judgment_scan.material_override.set_shader_parameter("color",world.synk_toned("road",SYNK_SCAN) if synk else Color8(255,220,65))
	# The recorder keeps the line readable without the loud gold: a faint cream strip.
	if world.game.uses_skd_recorder_surface() and not synk:
		press.material_override.set_shader_parameter("base_color",RECORDER_BAND)
		press_glow.visible=false
	var rail_tint = world.custom_color("rail_color")
	if rail_tint == null: rail_tint = Color.WHITE
	for rail in rails:
		# The old UI keeps the new rails' black road (only that) so every rave's background stays behind it.
		rail.visible = stock_road
		rail.material_override.set_shader_parameter("floor_only", old_ui)
		rail.material_override.set_shader_parameter("artwork", SBTS_RAILS[rails.find(rail)] if sbts else rail_art)
		rail.material_override.set_shader_parameter("tint", rail_tint)
		# SBTS's road is see-through: the song's photo shows through it (its gameplay screenshot).
		var opacity:float=clampf(float(world.game.highway_opacity),.3,1.6)
		rail.material_override.set_shader_parameter("floor_opacity",SBTS_FLOOR_OPACITY if sbts else opacity*(SYNK_ROAD_OPACITY if synk else 1.0))
		rail.material_override.set_shader_parameter("floor_tint",world.element_color("track",SYNK_FLOOR if synk else Color.BLACK))
	# The recorder shows SYNK mode's stage just as play does: its colours, rails and glow.
	for piece in rails+rail_overlays: piece.material_override.set_shader_parameter("calm",0.0)
	for overlay in rail_overlays:
		overlay.visible = stock_road and synk
		rails[rail_overlays.find(overlay)].material_override.set_shader_parameter("merge_light_above",LIGHT_COPY_ROW if overlay.visible else -1.0)
		overlay.material_override.set_shader_parameter("artwork", rail_art)
		overlay.material_override.set_shader_parameter("tint", rail_tint)
	if horizon:
		var floor_mat: ShaderMaterial=horizon_floor.material_override
		floor_mat.set_shader_parameter("road_opacity",clampf(float(world.game.highway_opacity),.3,1.6)*SYNK_ROAD_OPACITY)
		floor_mat.set_shader_parameter("lane_step",world.SSRG_STEP)
		floor_mat.set_shader_parameter("tone",world.synk_tone("road"))
		# The Horizon road's judgment bar is the painted gold-framed panel, not the plain band.
		var bar_art:Dictionary=HORIZON_BAR_ARTS[HORIZON_BAR]
		floor_mat.set_shader_parameter("bar_art",bar_art.art)
		floor_mat.set_shader_parameter("bar_art_frame",bar_art.frame)
		floor_mat.set_shader_parameter("bar_art_hangs",bar_art.hangs)
		floor_mat.set_shader_parameter("bar_art_sunk",bar_art.sunk)
		floor_mat.set_shader_parameter("use_bar_maps",bar_art.has("maps"))
		if bar_art.has("maps"): floor_mat.set_shader_parameter("bar_maps",bar_art.maps)
		floor_mat.set_shader_parameter("use_bar_art",true)
	for rail in old_rails:
		rail.visible=stock_road and old_ui
	for rail in old_rail_glows:
		rail.visible=stock_road and old_ui
	for dot in old_rail_dots:
		dot.visible=stock_road and old_ui
	# hud-3 / hud-2 / hud-13 (imported SSRG songs only): SKD's no-card tier colouring, its track glows,
	# sides, beat-flashing side lines and side balls; no entrance veil and no below-bar halo.
	var skd=skd_tier_stage(world)
	tier_stage_applied=skd
	for piece in track_glows+side_effs+side_balls:piece.visible=skd and stock_road
	# The SBTS skin draws its own side light (Main_side_light, the sbts_glows over its rails), so SKD's side
	# lines stay off.
	if world.game.sbts_ssrg_ui():
		for line in side_effs:line.visible=false
	for glow in sbts_glows:glow.visible=sbts and stock_road
	if skd:
		press.material_override.set_shader_parameter("base_color",Color(picked_band,.82) if picked_band != null else (SBTS_BAR_COLOR if sbts else (PLEDIS_BAR_COLOR if world.game.pledis_ssrg_ui() else GOLD_BAR_COLOR)))
		press_glow.visible=false
		entrance_shadow.visible=false
		for glow in track_glows:glow.material_override.set_shader_parameter("tint",PLEDIS_TIER_GLOW if world.game.pledis_ssrg_ui() else TIER_GLOW_COLOR)
		side_ball_start=world.game.hud_motion_time
