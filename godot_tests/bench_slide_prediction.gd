extends SceneTree
# How well recorded slides get their connectors: made-up swipes with a known intent (where the
# player turned, rested or changed pace), played with a human's faults: a landing off the lane's
# middle, eased or steady moves, uneven pace, overshoot at turns, drift while resting, jitter.
#   godot --headless --path . --script godot_tests/bench_slide_prediction.gd [-- detail] [-- lanes]
var rng=RandomNumberGenerator.new()
static func position(lane:float)->Vector2:return Vector2(.07+.86*(lane+.5)/13,.8)
func eased(t:float)->float:return t*t*t*(10.0+t*(6.0*t-15.0))

# nodes: [time, lane] in order. Returns the touch samples of a hand playing them.
func hand(nodes:Array,hz:int)->Array:
 var landing=rng.randf_range(-.35,.35);var steady=rng.randf();var wobble=rng.randf_range(0,.09)
 var phase=rng.randf()*TAU;var jitter=rng.randf_range(.01,.09);var over=rng.randf_range(0,.35)
 var played=[]
 for i in nodes.size():
  var lane=float(nodes[i][1])
  if i>0 and i<nodes.size()-1:
   var a=lane-float(nodes[i-1][1]);var b=float(nodes[i+1][1])-lane
   if a*b<0:lane+=signf(a)*over
   elif a!=0 or b!=0:lane+=rng.randf_range(-.15,.15)
  played.append([float(nodes[i][0]),lane])
 # A rest keeps to one lane.
 for i in range(1,nodes.size()):
  if nodes[i][1]==nodes[i-1][1]:played[i][1]=played[i-1][1]+rng.randf_range(-.18,.18)
 var out=[];var total=float(nodes[-1][0]);var noise=0.0
 for f in int(total*hz)+1:
  var t=minf(float(f)/hz,total);var k=1
  while k<played.size()-1 and t>float(played[k][0]):k+=1
  var span=float(played[k][0])-float(played[k-1][0])
  var u=clampf((t-float(played[k-1][0]))/span,0,1)
  u=clampf(u+wobble*sin(PI*u)*sin(u*TAU*1.3+phase),0,1)
  noise=lerpf(noise,rng.randf_range(-1,1),.5)
  out.append([t,lerpf(played[k-1][1],played[k][1],lerpf(eased(u),u,steady))+landing+noise*jitter])
 return out

# The slide the recorder makes of it when the finger lifts (as SynkCapture.end does).
func record(samples:Array)->Dictionary:
 var shift=roundf(samples[0][1])-float(samples[0][1])
 var points=samples.map(func(p):return {"offset":p[0],"lane":clampf(p[1]+shift,0,SynkChart.MAX_LANE)})
 return {"path":SynkCapture.snap_path(points,float(samples[-1][0]))}

func cases()->Dictionary:
 var r=rng;var result={}
 var far=func(from:int,least:int)->int:
  for i in 50:
   var to=r.randi_range(0,12)
   if absi(to-from)>=least:return to
  return 12 if from<6 else 0
 var a=r.randi_range(0,12);var b=far.call(a,1)
 result["short sweep"]=[[0,a],[r.randf_range(.12,.5),b]]
 a=r.randi_range(0,12);b=far.call(a,3)
 result["long sweep"]=[[0,a],[r.randf_range(.6,3.0),b]]
 a=r.randi_range(0,12);b=far.call(a,2);var t=r.randf_range(.2,.9)
 result["one turn"]=[[0,a],[t,b],[t+r.randf_range(.2,.9),far.call(b,2) if r.randf()<.3 else a]]
 a=r.randi_range(2,10);var way=1 if r.randf()<.5 else -1;t=r.randf_range(.2,.6)
 result["one-lane turn"]=[[0,a],[t,a+way],[2*t,a]]
 var zig=[[0,3]];var lane=3;var gap=r.randf_range(.2,.5)
 for i in r.randi_range(3,6):lane=r.randi_range(6,9) if i%2==0 else r.randi_range(1,4);zig.append([gap*(i+1),lane])
 result["zig-zag"]=zig
 a=r.randi_range(0,12);b=far.call(a,2);t=r.randf_range(.25,.7);var move=r.randf_range(.08,.4)
 result["wait, cross, wait"]=[[0,a],[t,a],[t+move,b],[t+move+r.randf_range(.25,.7),b]]
 var stair=[[0,1]];t=0.0;lane=1;move=r.randf_range(.08,.2);var rest=r.randf_range(.18,.4)
 for i in 3:
  t+=rest;stair.append([t,lane]);t+=move;lane+=r.randi_range(2,3);stair.append([t,lane])
 t+=rest;stair.append([t,lane]);result["staircase"]=stair
 # Slow, then fast (or the other way round) in one direction: the pace changes at a connector.
 var slow=r.randf_range(.7,1.4);var quick=r.randf_range(.15,.35);var up=r.randf()<.5
 var one=[[0,2],[slow,4],[slow+quick,9]];var two=[[0,2],[quick,7],[quick+slow,9]]
 result["pace change"]=one if up else two
 return result

# Plays every kind of swipe `rounds` times; counts the slides with just the connectors meant.
static func measure(rounds:int,mode:bool,detail:bool)->Dictionary:
 var bench=new()
 var result=bench.play(rounds,mode,detail);bench.free();return result
func play(rounds:int,mode:bool,detail:bool)->Dictionary:
 SynkCapture.lane_connectors=mode;rng.seed=7
 var scores={}
 for round in rounds:
  var set=cases()
  for name in set:
   var nodes:Array=set[name];var hz=[60,120][round%2]
   var made=record(hand(nodes,hz))
   var s=scores.get_or_add(name,{"right":0,"extra":0,"missed":0,"late":[],"off":0,"n":0});s.n+=1
   var want=nodes.slice(1,-1);var got=made.path.slice(1,-1) if not made.is_empty() else []
   if got.size()==want.size():s.right+=1
   s.extra+=maxi(0,got.size()-want.size());s.missed+=maxi(0,want.size()-got.size())
   if got.size()==want.size():
    for i in want.size():
     s.late.append(absf(float(got[i].offset)-float(want[i][0])));s.off+=1 if absf(float(got[i].lane)-float(want[i][1]))>.51 else 0
   elif detail and not mode and s.n-s.right<=4:
    print(name," want ",nodes.map(func(p):return "%.2f:%d"%p)," got ",made.path.map(func(p):return "%.2f:%.1f"%[p.offset,p.lane]))
 return scores

func _initialize():
 var mode="lanes" in OS.get_cmdline_user_args()
 print("--- ","every lane" if mode else "predicted")
 var scores=play(300,mode,"detail" in OS.get_cmdline_user_args())
 for name in scores:
   var s=scores[name];s.late.sort()
   print("%-18s right %3d%%  extra/slide %.2f  missed/slide %.2f  timing mid %.0f ms, worst tenth %.0f ms, wrong lane %d/%d"%[name,100*s.right/s.n,float(s.extra)/s.n,float(s.missed)/s.n,1000*s.late[s.late.size()/2] if s.late else 0,1000*s.late[int(s.late.size()*.9)] if s.late else 0,s.off,s.late.size()])
 quit()
