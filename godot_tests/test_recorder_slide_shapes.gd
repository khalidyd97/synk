extends SceneTree
var failures=0
func check(ok:bool,message:String):
 if not ok:failures+=1;push_error(message)
func position(lane:float)->Vector2:return Vector2(.07+.86*(lane+.5)/13,.8)
func _initialize():
 # The fitted shape itself (Recording setup, Slide connectors: Turns and rests only).
 SynkCapture.lane_connectors=false
 for hz in [30,60,120]:
  var capture=SynkCapture.new();capture.begin(1,1,position(2.3))
  for i in hz*2:
   var t=float(i+1)/(hz*2)
   capture.move(1,1+t*2,position(2.3+t*6+sin(i*1.7)*.04))
  var slide=capture.end(1,3,position(8.3))
  check(slide.kind=="slide" and slide.get("ssrg_path",false),"Recorded slides use straight SSRG-style segments")
  check(slide.path.size()==2,"Slow diagonal has two clean anchors at %d Hz, got %d" % [hz,slide.path.size()])
  check(not slide.has("checkpoints"),"Recording a slide leaves connector placement to the user")
  check(slide.lane==2 and slide.end_lane==8 and is_equal_approx(slide.duration,2),"Endpoints and timing stay accurate")
  check(absf(SynkChart.lane_at(slide,2)-5)<.01,"Diagonal is straight, without lane steps")
  var loaded=SynkChart.notes_from_file({"version":3,"notes":[slide]})
  check(loaded is Array and loaded[0].get("ssrg_path",false),"Clean geometry survives save/load")
 var eased=SynkCapture.new();eased.begin(8,0,position(2),"slide")
 for i in 120:
  var t=float(i+1)/120.0
  eased.move(8,t,position(2.0+6.0*(.5-.5*cos(PI*t))+sin(i*2.1)*.08))
 var straight=eased.end(8,1,position(8))
 check(straight.path.size()==2,"A smooth finger sweep records one straight segment")
 var capture=SynkCapture.new();capture.begin(1,0,position(4.35))
 for i in 120:capture.move(1,float(i+1)/60,position(4.35+sin(i)*.08))
 var hold=capture.end(1,2,position(4.4))
 check(hold.kind=="hold" and hold.path.is_empty() and hold.end_lane==4,"Finger jitter stays a straight hold")
 capture.begin(2,3,position(2),"hold");capture.move(2,4,position(9))
 check(capture.gestures[2].note.kind=="hold","Forced hold preview remains a hold")
 hold=capture.end(2,5,position(9));check(hold.kind=="hold" and hold.end_lane==2,"Forced hold stays on its starting lane")
 capture.begin(3,6,position(2),"slide")
 for i in 120:
  var t=float(i+1)/60
  var lane=2.0 if t<.5 else (2+(t-.5)*8 if t<1.125 else 7-(t-1.125)*4)
  capture.move(3,6+t,position(lane))
 var turn=capture.end(3,8,position(3.5))
 check(turn.path.size()<10,"Complex slide uses a few meaningful anchors")
 check(absf(SynkChart.lane_at(turn,6.25)-2)<.1,"Flat hold section remains flat")
 check(SynkChart.lane_at(turn,7.125)>6.7,"Deliberate direction change is preserved")
 check(turn.get("checkpoints",[]).size()==turn.path.size()-2,"Every recorded turn becomes a connector")
 var sharp=SynkCapture.new();sharp.begin(1,0,position(3),"slide")
 for i in 120:
  var t=float(i+1)/120.0
  var base=3.0+4.0*minf(t/.5,1.0) if t<=.5 else 7.0-4.0*minf((t-.5)/.5,1.0)
  sharp.move(1,t,position(base+sin(i*1.9)*.10))
 var zigzag=sharp.end(1,1,position(3))
 check(zigzag.path.size()<=4,"Fast sharp turn uses a few clean SSRG anchors")
 check(zigzag.get("checkpoints",[]).size()==zigzag.path.size()-2,"A sharp reversal's apex becomes a connector")
 check(SynkChart.lane_at(zigzag,.5)>6.6,"Fast reversal keeps its sharp apex")
 var sudden=SynkCapture.snap_path([{"offset":0.0,"lane":3.0},{"offset":.03,"lane":3.0},{"offset":.06,"lane":6.0},{"offset":.09,"lane":3.0},{"offset":.12,"lane":3.0}],.12)
 check(sudden.any(func(point):return absf(float(point.offset)-.06)<.001 and float(point.lane)>5.9),"A quick intentional turn remains pointed")
 var restored=SynkChart.notes_from_file({"version":3,"notes":[zigzag]})
 check(restored is Array and restored.size()==1 and restored[0].get("checkpoints",[])==zigzag.get("checkpoints",[]),"Bend connectors survive chart save/load")
 var shaped=preload("res://scripts/recorder_note_arranger.gd").edit(zigzag,"point",.08,-.5,1,2.0)
 check(absf(float(shaped.checkpoints[0])-float(shaped.path[1].offset))<.002 and float(shaped.path[1].offset)>float(zigzag.path[1].offset),"Stretching a bend moves its connector with it")
 check(float(shaped.path[1].lane)<float(zigzag.path[1].lane),"Dragging a connector bends the trail sideways")
 var arranger=preload("res://scripts/recorder_note_arranger.gd")
 var managed=SynkChart.note(12,2,"slide")
 managed.duration=1.0;managed.end_lane=8
 managed.path=[{"offset":0.0,"lane":2.0},{"offset":.25,"lane":3.5},{"offset":.5,"lane":5.0},{"offset":.75,"lane":7.0},{"offset":1.0,"lane":8.0}]
 managed.checkpoints=[.5,.75]
 var simplified=arranger.smooth_path(managed)
 check(simplified.any(func(point):return is_equal_approx(float(point.offset),.5)) and simplified.any(func(point):return is_equal_approx(float(point.offset),.75)),"Simplifying a slide preserves playable connector anchors")
 arranger.remove_point(managed,2)
 check(managed.path.size()==4 and managed.checkpoints==[.75],"Deleting a selected anchor also removes its matching connector")
 arranger.remove_point(managed,1)
 check(managed.path.size()==3 and managed.checkpoints==[.75],"Deleting a shape anchor keeps other connectors")
 capture.begin(4,10,position(2),"slide");capture.move(4,10.5,position(7));var canceled=capture.end(4,10.6,position(8),true)
 check(canceled.is_empty(),"Cancellation never saves a partial slide")
 # Sliding quickly to a new position and resting there leaves a flat run at that position,
 # with a connector where the finger arrived and where it left, for every step.
 for dense in [false,true]:
  var steps=SynkCapture.new();steps.begin(5,0,position(2),"slide")
  var at=0.0;var from=2.0
  for target in [5.0,8.0,11.0]:
   # A resting finger may send nothing at all (dense=false) or keep reporting small jitter.
   if dense:
    for i in 24:steps.move(5,at+float(i+1)/60,position(from+sin(i*1.7)*.05))
   at+=.4
   for i in 5:steps.move(5,at+.08*float(i+1)/5,position(lerpf(from,target,float(i+1)/5)))
   at+=.08;from=target
  var stairs=steps.end(5,at+.4,position(11))
  check(stairs.path.size()==8 and stairs.get("checkpoints",[]).size()==6,"Each quick step of a slide keeps its rest and connectors (dense=%s, got %d points)" % [dense,stairs.path.size()])
  for step in 4:
   check(absf(SynkChart.lane_at(stairs,step*.48+.2)-(2+step*3))<.01,"The slide lies flat on lane %d while the finger rests there" % (2+step*3))
 # The same gesture gives the same shape, however the finger eases into it, wherever it lands
 # in the lane and however often the screen reports it.
 var ease=func(t:float)->float:return t*t*t*(10.0+t*(6.0*t-15.0))
 for hz in [60,120]:
  for landing in [-.35,0.0,.35]:
   for seconds in [.2,.5,1.2]:
    var sweep=SynkCapture.new();sweep.begin(6,0,position(3+landing),"slide")
    var frames=int((seconds+.06)*hz)
    for i in frames:
     var t=float(i+1)/hz
     sweep.move(6,t,position(3+landing+4.0*ease.call(clampf((t-.03)/seconds,0,1))+sin(i*1.3+hz)*.04))
    var swept=sweep.end(6,seconds+.06,position(7+landing))
    check(swept.path.size()==2 and not swept.has("checkpoints"),"One sweep of %.1f s is one straight span (%d Hz, landing %.2f, got %d points)" % [seconds,hz,landing,swept.path.size()])
   var waited=SynkCapture.new();waited.begin(7,0,position(3+landing),"slide")
   for i in int(.8*hz):
    var t=float(i+1)/hz
    waited.move(7,t,position(3+landing+3.0*ease.call(clampf((t-.4)/.15,0,1))+sin(i*1.3+hz)*.04))
   var stepped=waited.end(7,.8,position(6+landing))
   check(stepped.path.size()==4 and absf(SynkChart.lane_at(stepped,.3)-3)<.01 and absf(SynkChart.lane_at(stepped,.65)-6)<.01,"Wait, step across, wait keeps both rests (%d Hz, landing %.2f, got %d points)" % [hz,landing,stepped.path.size()])
   var back=SynkCapture.new();back.begin(8,0,position(3+landing),"slide")
   for i in int(.6*hz):
    var t=float(i+1)/hz
    var there=3.0*ease.call(clampf(t/.3,0,1)) if t<=.3 else 3.0-3.0*ease.call(clampf((t-.3)/.3,0,1))
    back.move(8,t,position(3+landing+there+sin(i*1.3+hz)*.04))
   var turned=back.end(8,.6,position(3+landing))
   check(turned.path.size()==3 and float(turned.path[1].lane)==6.0,"There and back is one pointed turn, not a flat top (%d Hz, landing %.2f, got %d points)" % [hz,landing,turned.path.size()])
 # Slide connectors: Every lane (the default). A slide follows the lanes: a connector on each
 # whole lane it crosses, evenly along the span, and every corner on a whole lane.
 SynkCapture.lane_connectors=true
 for hz in [30,60,120]:
  var laned=SynkCapture.new();laned.begin(1,1,position(2.3))
  for i in hz*2:
   var t=float(i+1)/(hz*2)
   laned.move(1,1+t*2,position(2.3+t*6+sin(i*1.7)*.04))
  var chain=laned.end(1,3,position(8.3))
  var chain_lanes=[]
  for point in chain.path:chain_lanes.append(float(point.lane))
  check(chain_lanes==[2.0,3.0,4.0,5.0,6.0,7.0,8.0],"A slow diagonal has a point on every lane it crosses at %d Hz, got %s" % [hz,chain_lanes])
  check(chain.get("checkpoints",[]).size()==5,"... and a connector on each of the five lanes between its ends")
  check(absf(float(chain.path[1].offset)-2.0/6.0)<.001 and absf(SynkChart.lane_at(chain,2)-5)<.01,"The connectors are evenly spaced along the straight span")
  check(SynkChart.valid([chain]),"The laned slide is a valid chart note")
 for step_time in [.08,.45]:
  var hop=SynkCapture.new();hop.begin(7,0,position(3),"slide")
  for i in int((.8+step_time)*120):
   var t=float(i+1)/120
   hop.move(7,t,position(3+3.0*ease.call(clampf((t-.4)/step_time,0,1))+sin(i*1.3)*.04))
  var hopped=hop.end(7,.8+step_time,position(6))
  var hop_lanes=[]
  for point in hopped.path:hop_lanes.append(float(point.lane))
  var wanted=[3.0,3.0,6.0,6.0] if step_time<.2 else [3.0,3.0,4.0,5.0,6.0,6.0]
  check(hop_lanes==wanted and absf(SynkChart.lane_at(hopped,.3)-3)<.01 and absf(SynkChart.lane_at(hopped,.6+step_time)-6)<.01,"Wait, step across in %.2f s, wait: both rests stay flat; a slow step passes a connector on each lane, a quick hop jumps (got %s)" % [step_time,hop_lanes])
 var fast=SynkCapture.new();fast.begin(9,0,position(2),"slide")
 for i in 12:fast.move(9,float(i+1)/120,position(2+8.0*float(i+1)/12))
 var swiped=fast.end(9,.1,position(10))
 var closest=INF
 for i in range(1,swiped.path.size()):closest=minf(closest,float(swiped.path[i].offset)-float(swiped.path[i-1].offset))
 check(swiped.path.size()>2 and swiped.path.size()<9 and closest>=SynkCapture.LANE_STEP_TIME-.001,"A very fast swipe gets fewer connectors, never closer than %.2f s (got %d points, closest %.3f s)" % [SynkCapture.LANE_STEP_TIME,swiped.path.size(),closest])
 check(swiped.path.all(func(point):return is_equal_approx(float(point.lane),roundf(float(point.lane)))),"Every point of a laned slide sits on a whole lane")
 var there=SynkCapture.new();there.begin(8,0,position(3),"slide")
 for i in int(.6*120):
  var t=float(i+1)/120
  var out=3.0*ease.call(clampf(t/.3,0,1)) if t<=.3 else 3.0-3.0*ease.call(clampf((t-.3)/.3,0,1))
  there.move(8,t,position(3+out+sin(i*1.3)*.04))
 var returned=there.end(8,.6,position(3))
 var back_lanes=[]
 for point in returned.path:back_lanes.append(float(point.lane))
 check(back_lanes==[3.0,4.0,5.0,6.0,5.0,4.0,3.0],"There and back passes each lane on the way out and on the way back, got %s" % [back_lanes])
 print("Recorder clean hold/slide shapes failures: ",failures);quit(failures)
