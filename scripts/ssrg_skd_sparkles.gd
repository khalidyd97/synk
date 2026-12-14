extends Control
# A small stand-in for SKD's UI particle systems on the result screen (UiParticles): particles are born at
# random points of a box at `rate` per second, live a random time in `life`, have a random size in `sizes`,
# drift upward under the system's negative gravity modifier and fade by the alpha-over-lifetime keys. Used for
# Music Select's two readybutton emitters (01_common_I_content_btnCircle01; 10/s, 2-5 s, 20-40 px and
# 200/s, 1-3 s, 2-6 px; gravity -0.11 and -0.2) and the all-SUPER-PERFECT +AllPerfectLight (IconEf_light,
# 7/s, 2-3 s, 24-80 px, random rotation). Additive, like the particle materials.
var texture:Texture2D
var area:=Vector2.ONE
var rate:=1.0
var life:=Vector2.ONE
var sizes:=Vector2.ONE
var lift:=0.0
var spin:=false
var alpha_keys:Array=[[0.0,1.0],[1.0,0.0]]
var particles:Array=[]
var pending:=0.0
var rng:=RandomNumberGenerator.new()

func setup(picture:Texture2D,box:Vector2,per_second:float,lifetime:Vector2,size_range:Vector2,gravity_lift:float,rotate:bool,keys:Array,seed_value:int) -> void:
	texture=picture;area=box;rate=per_second;life=lifetime;sizes=size_range;lift=gravity_lift;spin=rotate;alpha_keys=keys
	rng.seed=seed_value;mouse_filter=Control.MOUSE_FILTER_IGNORE
	var additive=CanvasItemMaterial.new();additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;material=additive
	# Start as if the system had already been running (the emitters loop from the scene's start).
	for step in 40:advance(0.1)

func advance(delta:float) -> void:
	pending+=rate*delta
	while pending>=1.0:
		pending-=1.0
		particles.append({"pos":Vector2(rng.randf()*area.x,rng.randf()*area.y),"age":0.0,"life":rng.randf_range(life.x,life.y),
			"size":rng.randf_range(sizes.x,sizes.y),"angle":rng.randf()*TAU if spin else 0.0,"vy":0.0})
	for particle in particles:
		particle.age+=delta;particle.vy-=lift*9.81*delta;particle.pos.y+=particle.vy*delta
	particles=particles.filter(func(p):return p.age<p.life)

func alpha_at(k:float) -> float:
	for index in range(1,alpha_keys.size()):
		if k<=float(alpha_keys[index][0]):
			var a=alpha_keys[index-1];var b=alpha_keys[index]
			return lerpf(float(a[1]),float(b[1]),(k-float(a[0]))/maxf(.0001,float(b[0])-float(a[0])))
	return float(alpha_keys[-1][1])

func _process(delta:float) -> void:
	if not is_visible_in_tree():return
	advance(delta);queue_redraw()

func _draw() -> void:
	if texture==null:return
	for particle in particles:
		var half=particle.size*.5
		draw_set_transform(particle.pos,particle.angle,Vector2.ONE)
		draw_texture_rect(texture,Rect2(Vector2(-half,-half),Vector2(particle.size,particle.size)),false,Color(1,1,1,alpha_at(particle.age/particle.life)))
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)
