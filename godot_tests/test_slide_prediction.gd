extends SceneTree
# Recorded slides get a connector where the swipe calls for one, not on every lane it crosses.
const Bench=preload("res://godot_tests/bench_slide_prediction.gd")
var failures=0
func check(ok:bool,message:String):
 if not ok:failures+=1;push_error(message)
func position(lane:float)->Vector2:return Vector2(.07+.86*(lane+.5)/13,.8)
# Plays the nodes [time, lane] with steady or eased moves and returns the recorded slide.
func swipe(nodes:Array,ease_in:bool,jitter:float)->Dictionary:
 var capture=SynkCapture.new();var total=float(nodes[-1][0])
 capture.begin(1,0,position(nodes[0][1]),"slide")
 for f in range(1,int(total*60)+1):
  var t=f/60.0;var k=1
  while k<nodes.size()-1 and t>float(nodes[k][0]):k+=1
  var u=clampf((t-float(nodes[k-1][0]))/(float(nodes[k][0])-float(nodes[k-1][0])),0,1)
  if ease_in:u=u*u*(3-2*u)
  capture.move(1,t,position(lerpf(nodes[k-1][1],nodes[k][1],u)+sin(f*1.7)*jitter))
 return capture.end(1,total,position(nodes[-1][1]))
func _initialize():
 check(not SynkCapture.lane_connectors,"Smart connectors are the default")
 var gestures={
  "a sweep over ten lanes":[[0,1],[1.0,11]],
  "a slow sweep":[[0,1],[3.0,7]],
  "a turn":[[0,2],[.5,8],[1.0,3]],
  "a one-lane turn":[[0,5],[.4,6],[.8,5]],
  "a zig-zag":[[0,3],[.3,8],[.6,2],[.9,9],[1.2,4]],
  "wait, cross, wait":[[0,2],[.4,2],[.55,8],[1.0,8]],
  "slow, then fast":[[0,2],[1.0,4],[1.25,10]],
  "fast, then slow":[[0,2],[.25,8],[1.25,10]]}
 for name in gestures:
  for eased in [false,true]:
   for jitter in [0.0,.05]:
    var nodes:Array=gestures[name];var slide=swipe(nodes,eased,jitter)
    var got=slide.path.map(func(p):return [snappedf(p.offset,.01),p.lane])
    check(slide.path.size()==nodes.size() and slide.get("checkpoints",[]).size()==nodes.size()-2,"%s: %d connectors wanted, got %s"%[name,nodes.size()-2,got])
    if slide.path.size()!=nodes.size():continue
    for i in nodes.size():
     check(slide.path[i].lane==float(nodes[i][1]) and absf(slide.path[i].offset-float(nodes[i][0]))<.06,"%s: a point at %s, got %s"%[name,nodes[i],got[i]])
 # The marks a hand leaves around a corner are one corner.
 var settled=SynkCapture.predicted_points([{"offset":0.0,"lane":10.0},{"offset":.65,"lane":10.0},{"offset":.87,"lane":1.0},{"offset":.92,"lane":0.0},{"offset":1.2,"lane":0.0}])
 check(settled.size()==4 and settled[2].lane==0.0,"Settling into a lane is not a second connector, got %s"%[settled])
 var again=SynkCapture.predicted_points(settled)
 check(again==settled,"Reading a slide twice changes nothing")
 # Clumsy made-up hands (see the benchmark): nearly every connector where it was meant.
 var scores=Bench.measure(60,false,false)
 for name in scores:check(scores[name].right>=.88*scores[name].n,"%s: %d of %d slides right"%[name,scores[name].right,scores[name].n])
 check(scores.size()==8,"All eight kinds of swipe were measured")
 print("Slide prediction failures: ",failures);quit(failures)
