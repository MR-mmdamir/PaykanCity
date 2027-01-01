extends Node3D

var car: CharacterBody3D
var speed := 0.0
var steering := 0.0
var throttle := false
var braking := false
var reverse := false
var camera: Camera3D
var speed_label: Label
var gear_button: Button
var touch_left := false
var touch_right := false

const MAX_SPEED := 34.0
const REVERSE_SPEED := 12.0
const ACCEL := 13.0
const BRAKE := 24.0

func _ready() -> void:
	_build_world()
	_build_car()
	_build_ui()

func _build_world() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.82)
	env.ambient_light_energy = 0.8
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -30, 0)
	sun.light_energy = 1.25
	add_child(sun)
	_box(Vector3(0,-0.35,0), Vector3(220,0.5,220), Color(0.25,0.42,0.24))
	_box(Vector3(0,-0.05,0), Vector3(18,0.15,220), Color(0.16,0.17,0.18))
	for z in range(-100, 111, 10):
		_box(Vector3(0,0.04,z), Vector3(0.16,0.03,4.2), Color(0.88,0.83,0.62))
	for side in [-1,1]:
		_box(Vector3(side*10,0.02,0), Vector3(2,0.12,220), Color(0.48,0.48,0.43))
		for i in range(18):
			var z := -95.0 + i*11.0
			var h := 5.0 + float((i*7+int(side*13))%8)
			var w := 5.0 + float(i%3)*1.4
			var col: Color = [Color(0.69,0.62,0.51),Color(0.58,0.62,0.62),Color(0.75,0.7,0.59)][i%3]
			_box(Vector3(side*(19.0+w*0.5),h*0.5,z),Vector3(w,h,7.0),col)
			for row in range(1,int(h/2.2)):
				for x in range(2):
					var wx: float = side*(19.0 + (x+0.7)*w/2.4)
					_box(Vector3(wx,row*2.2,z+3.56),Vector3(0.65,0.9,0.05),Color(0.28,0.48,0.58))
	for i in range(28):
		var z := -100.0 + i*7.5
		_box(Vector3(-13,1.2,z),Vector3(0.25,2.4,0.25),Color(0.28,0.2,0.12))
		var crown := _make_mesh_box(Vector3(2.0,2.2,2.0),Color(0.12,0.34,0.17))
		crown.position=Vector3(-13,3.0,z)
		add_child(crown)

func _build_car() -> void:
	car = CharacterBody3D.new()
	car.position = Vector3(0,0.85,12)
	add_child(car)
	var body := _make_mesh_box(Vector3(2.05,0.65,4.25),Color(0.08,0.25,0.62))
	body.position=Vector3(0,0.35,0)
	car.add_child(body)
	var cabin := _make_mesh_box(Vector3(1.72,0.75,2.05),Color(0.1,0.31,0.54))
	cabin.position=Vector3(0,1.02,0.12)
	car.add_child(cabin)
	var windshield := _make_mesh_box(Vector3(1.5,0.48,0.035),Color(0.12,0.22,0.28))
	windshield.position=Vector3(0,1.08,-0.91)
	car.add_child(windshield)
	var rear_window := _make_mesh_box(Vector3(1.5,0.45,0.035),Color(0.12,0.22,0.28))
	rear_window.position=Vector3(0,1.08,1.14)
	car.add_child(rear_window)
	for x in [-0.95,0.95]:
		for z in [-1.35,1.35]:
			var wheel := _make_mesh_box(Vector3(0.28,0.72,0.72),Color(0.035,0.035,0.04))
			wheel.position=Vector3(x,0.0,z)
			car.add_child(wheel)
	var bumper := _make_mesh_box(Vector3(2.1,0.16,0.18),Color(0.7,0.72,0.73))
	bumper.position=Vector3(0,0.1,-2.15)
	car.add_child(bumper)
	var light := _make_mesh_box(Vector3(0.42,0.22,0.08),Color(1.0,0.88,0.58))
	for x in [-0.72,0.72]:
		var lamp=light.duplicate()
		lamp.position=Vector3(x,0.45,-2.16)
		car.add_child(lamp)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size=Vector3(2.1,1.5,4.3)
	collision.shape=shape
	collision.position.y=0.35
	car.add_child(collision)
	camera=Camera3D.new()
	camera.position=Vector3(0,5.1,9.5)
	camera.rotation_degrees=Vector3(-17,180,0)
	camera.current=true
	car.add_child(camera)

func _make_mesh_box(size:Vector3,color:Color)->MeshInstance3D:
	var m=MeshInstance3D.new()
	var mesh=BoxMesh.new()
	mesh.size=size
	m.mesh=mesh
	var mat=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=0.72
	m.material_override=mat
	return m

func _box(pos:Vector3,size:Vector3,color:Color)->void:
	var m=_make_mesh_box(size,color)
	m.position=pos
	add_child(m)

func _build_ui()->void:
	var layer=CanvasLayer.new()
	add_child(layer)
	var panel=ColorRect.new()
	panel.color=Color(0.02,0.04,0.07,0.58)
	panel.position=Vector2(18,16)
	panel.size=Vector2(240,68)
	layer.add_child(panel)
	speed_label=Label.new()
	speed_label.position=Vector2(34,24)
	speed_label.add_theme_font_size_override("font_size",30)
	speed_label.text="0 km/h"
	panel.add_child(speed_label)
	var hint=Label.new()
	hint.text="PAYKAN CITY  •  رانندگی آزاد"
	hint.position=Vector2(280,24)
	hint.add_theme_font_size_override("font_size",22)
	layer.add_child(hint)
	_add_hold_button(layer,"◀",Vector2(28,570),Vector2(94,94),"left")
	_add_hold_button(layer,"▶",Vector2(132,570),Vector2(94,94),"right")
	_add_hold_button(layer,"گاز",Vector2(1070,570),Vector2(170,94),"gas")
	_add_hold_button(layer,"ترمز",Vector2(890,570),Vector2(150,94),"brake")
	gear_button=Button.new()
	gear_button.text="دنده: جلو"
	gear_button.position=Vector2(890,460)
	gear_button.size=Vector2(150,66)
	gear_button.pressed.connect(_toggle_gear)
	layer.add_child(gear_button)
	var cam_btn=Button.new()
	cam_btn.text="دوربین"
	cam_btn.position=Vector2(1070,460)
	cam_btn.size=Vector2(170,66)
	cam_btn.pressed.connect(_toggle_camera)
	layer.add_child(cam_btn)
	var stop_btn=Button.new()
	stop_btn.text="توقف"
	stop_btn.position=Vector2(1080,18)
	stop_btn.size=Vector2(150,58)
	stop_btn.pressed.connect(func(): speed=0.0)
	layer.add_child(stop_btn)

func _add_hold_button(layer:CanvasLayer,caption:String,pos:Vector2,sz:Vector2,kind:String)->void:
	var b=Button.new()
	b.text=caption
	b.position=pos
	b.size=sz
	b.add_theme_font_size_override("font_size",26)
	b.button_down.connect(func(): _set_control(kind,true))
	b.button_up.connect(func(): _set_control(kind,false))
	layer.add_child(b)

func _set_control(kind:String,value:bool)->void:
	match kind:
		"left": touch_left=value
		"right": touch_right=value
		"gas": throttle=value
		"brake": braking=value

func _toggle_gear()->void:
	reverse=not reverse
	gear_button.text="دنده: عقب" if reverse else "دنده: جلو"
	speed=0.0

func _toggle_camera()->void:
	if camera.position.y>4.0:
		camera.position=Vector3(0,2.5,5.0)
	else:
		camera.position=Vector3(0,5.1,9.5)

func _physics_process(delta:float)->void:
	var steer_input=float(touch_right)-float(touch_left)
	steering=move_toward(steering,steer_input,delta*3.0)
	if throttle:
		speed=move_toward(speed, -(REVERSE_SPEED if reverse else MAX_SPEED),ACCEL*delta)
	elif braking:
		speed=move_toward(speed,0.0,BRAKE*delta)
	else:
		speed=move_toward(speed,0.0,3.2*delta)
	if reverse and speed>0: speed=move_toward(speed,0.0,BRAKE*delta)
	if not reverse and speed<0: speed=move_toward(speed,0.0,BRAKE*delta)
	car.rotate_y(-steering*delta*clamp(abs(speed)/12.0,0.0,1.0))
	var forward=-car.global_transform.basis.z
	car.velocity=forward*speed
	car.velocity.y=-1.0
	car.move_and_slide()
	speed_label.text=str(int(abs(speed)*3.6))+" km/h"
	camera.look_at(car.global_position+Vector3(0,0.8,0),Vector3.UP)
