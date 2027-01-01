extends Node3D

# Paykan City — playable single-player build
const SAVE_PATH := "user://paykan_city.cfg"
const MAX_SPEED := 42.0
const REVERSE_SPEED := 13.0
const ACCEL := 17.0
const BRAKE := 28.0

var car: CharacterBody3D
var camera: Camera3D
var speed := 0.0
var steering := 0.0
var throttle := false
var braking := false
var reverse := false
var touch_left := false
var touch_right := false
var camera_mode := 0
var money := 0
var distance := 0.0
var collected := 0
var engine_level := 0
var paint_level := 0
var handling_level := 0
var game_started := false
var paused := false
var ui: CanvasLayer
var menu_panel: PanelContainer
var hud_panel: PanelContainer
var speed_label: Label
var money_label: Label
var status_label: Label
var garage_panel: PanelContainer
var coin_nodes: Array[Area3D] = []
var traffic: Array[Node3D] = []
var rng := RandomNumberGenerator.new()
var coin_respawn_timer := 0.0
var driving_controls: Array[Control] = []
var rain_emitter: GPUParticles3D
var nitro_active := false
var nitro_charge := 100.0
var nitro_time := 0.0
var traffic_spawn_timer := 0.0
var weather_enabled := true
var engine_audio: AudioStreamPlayer
var engine_playback: AudioStreamGeneratorPlayback
var audio_phase := 0.0

func _ready() -> void:
	rng.randomize()
	_load_game()
	_build_world()
	_build_car()
	_build_ui()
	_build_audio()
	_show_menu()

func _build_audio() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = 22050.0
	generator.buffer_length = 0.18
	engine_audio = AudioStreamPlayer.new()
	engine_audio.stream = generator
	engine_audio.volume_db = -24.0
	add_child(engine_audio)
	engine_audio.play()
	engine_playback = engine_audio.get_stream_playback() as AudioStreamGeneratorPlayback

func _process(_delta: float) -> void:
	if engine_playback == null or not is_instance_valid(engine_audio):
		return
	var frames := engine_playback.get_frames_available()
	for i in range(frames):
		var frequency := 58.0 + absf(speed) * 2.4 + (24.0 if nitro_active else 0.0)
		audio_phase = fmod(audio_phase + TAU * frequency / 22050.0, TAU)
		var amplitude := 0.018 + minf(absf(speed) / 55.0, 1.0) * 0.045
		if not game_started:
			amplitude *= 0.28
		var sample := sin(audio_phase) * amplitude
		engine_playback.push_frame(Vector2(sample, sample))

func _build_world() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.82)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -30, 0)
	sun.light_energy = 1.25
	add_child(sun)

	# Collision-enabled ground and long city avenue.
	_box(Vector3(0, -0.5, 0), Vector3(240, 1, 20000), Color(0.25, 0.39, 0.23), true)
	_box(Vector3(0, 0.02, 0), Vector3(18, 0.12, 20000), Color(0.14, 0.15, 0.16), true)
	for z in range(-120, 126, 10):
		_box(Vector3(0, 0.095, z), Vector3(0.16, 0.025, 4.2), Color(0.9, 0.83, 0.63), false)
	for side in [-1, 1]:
		_box(Vector3(side * 10, 0.04, 0), Vector3(2, 0.18, 20000), Color(0.48, 0.46, 0.4), true)
		for i in range(22):
			var z := -112.0 + float(i) * 10.5
			var h := 5.5 + float((i * 7 + int(side * 13)) % 8)
			var w := 5.0 + float(i % 3) * 1.4
			var col: Color = [Color(0.69, 0.62, 0.51), Color(0.58, 0.62, 0.62), Color(0.75, 0.7, 0.59)][i % 3]
			_box(Vector3(side * (19.0 + w * 0.5), h * 0.5, z), Vector3(w, h, 7.0), col, true)
			# Ground-floor shopfronts, awnings and signboards give each block a lived-in street face.
			var shop_x := side * (19.0 + w * 0.5)
			_box(Vector3(shop_x, 1.05, z - 3.57), Vector3(w * 0.82, 1.85, 0.12), Color(0.27, 0.24, 0.2), false)
			_box(Vector3(shop_x, 2.08, z - 3.66), Vector3(w * 0.94, 0.22, 0.35), [Color(0.63, 0.16, 0.08), Color(0.12, 0.28, 0.4), Color(0.35, 0.32, 0.18)][i % 3], false)
			_box(Vector3(shop_x, 1.15, z - 3.75), Vector3(w * 0.48, 1.1, 0.06), Color(0.12, 0.23, 0.27), false)
			for row in range(1, int(h / 2.2)):
				for x in range(2):
					var wx: float = side * (19.0 + (float(x) + 0.7) * w / 2.4)
					_box(Vector3(wx, float(row) * 2.2, z + 3.56), Vector3(0.65, 0.9, 0.05), Color(0.24, 0.43, 0.53), false)
	# Sidewalk lamps and trees.
	for i in range(30):
		var z := -118.0 + float(i) * 8.0
		_box(Vector3(-13, 1.2, z), Vector3(0.22, 2.4, 0.22), Color(0.25, 0.2, 0.15), false)
		var crown := _make_mesh_box(Vector3(2.1, 2.3, 2.1), Color(0.12, 0.34, 0.17))
		crown.position = Vector3(-13, 3.0, z)
		add_child(crown)
	# Collectible coins on both lanes.
	for i in range(24):
		var coin := Area3D.new()
		coin.position = Vector3(-4.5 if i % 2 == 0 else 4.5, 1.0, -105.0 + float(i) * 9.0)
		var mesh := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.48
		cylinder.bottom_radius = 0.48
		cylinder.height = 0.12
		mesh.mesh = cylinder
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.72, 0.08)
		mat.metallic = 0.75
		mat.roughness = 0.22
		mesh.material_override = mat
		coin.add_child(mesh)
		var cs := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 1.0
		cs.shape = sphere
		coin.add_child(cs)
		coin.body_entered.connect(_on_coin_body.bind(coin))
		add_child(coin)
		coin_nodes.append(coin)

func _build_car() -> void:
	car = CharacterBody3D.new()
	car.position = Vector3(0, 1.0, 12)
	car.floor_snap_length = 0.35
	car.floor_max_angle = deg_to_rad(50.0)
	add_child(car)

	# Rounded, layered Peykan-style bodywork.
	var body_mat := _paint_material(Color(0.035, 0.19, 0.55))
	var trim_mat := _paint_material(Color(0.72, 0.75, 0.77), 0.72, 0.24)
	var glass_mat := _paint_material(Color(0.055, 0.14, 0.19), 0.18, 0.12)
	var rubber_mat := _paint_material(Color(0.018, 0.02, 0.023))
	var chrome_mat := _paint_material(Color(0.62, 0.66, 0.68), 0.82, 0.2)
	var lamp_mat := _paint_material(Color(1.0, 0.82, 0.48), 0.12, 0.18)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.68, 0.28) * 0.65

	_add_car_box(Vector3(2.0, 0.48, 4.25), Vector3(0, 0.48, 0.0), body_mat)
	_add_car_box(Vector3(1.92, 0.16, 1.18), Vector3(0, 0.76, -1.45), body_mat)
	_add_car_box(Vector3(1.9, 0.12, 0.92), Vector3(0, 0.73, 1.57), body_mat)
	_add_car_box(Vector3(1.78, 0.12, 2.0), Vector3(0, 0.88, 0.05), body_mat)
	# Cabin roof, pillars, and glass panels.
	_add_car_box(Vector3(1.62, 0.12, 1.88), Vector3(0, 1.72, 0.05), body_mat)
	for x in [-0.78, 0.78]:
		for z in [-0.78, 0.83]:
			_add_car_box(Vector3(0.10, 0.82, 0.12), Vector3(x, 1.31, z), body_mat)
	_add_car_box(Vector3(1.48, 0.62, 0.045), Vector3(0, 1.34, -0.91), glass_mat)
	_add_car_box(Vector3(1.46, 0.58, 0.045), Vector3(0, 1.32, 1.02), glass_mat)
	for side in [-1.0, 1.0]:
		_add_car_box(Vector3(0.04, 0.52, 0.68), Vector3(side * 0.82, 1.35, -0.38), glass_mat)
		_add_car_box(Vector3(0.04, 0.52, 0.68), Vector3(side * 0.82, 1.35, 0.43), glass_mat)
		_add_car_box(Vector3(0.055, 0.82, 0.055), Vector3(side * 0.91, 1.25, 0.03), trim_mat)
		# Door handles and mirrors.
		_add_car_box(Vector3(0.045, 0.07, 0.18), Vector3(side * 1.01, 0.88, 0.18), chrome_mat)
		_add_car_box(Vector3(0.18, 0.12, 0.16), Vector3(side * 0.98, 1.55, -0.72), trim_mat)
	# Four rubber tyres with visible hubs.
	for x in [-0.99, 0.99]:
		for z in [-1.38, 1.38]:
			var wheel := MeshInstance3D.new()
			var tire := CylinderMesh.new()
			tire.top_radius = 0.39
			tire.bottom_radius = 0.39
			tire.height = 0.24
			tire.radial_segments = 24
			wheel.mesh = tire
			wheel.material_override = rubber_mat
			wheel.rotation_degrees.z = 90
			wheel.position = Vector3(x, 0.30, z)
			car.add_child(wheel)
			var hub := MeshInstance3D.new()
			var hub_mesh := CylinderMesh.new()
			hub_mesh.top_radius = 0.19
			hub_mesh.bottom_radius = 0.19
			hub_mesh.height = 0.255
			hub.mesh = hub_mesh
			hub.material_override = chrome_mat
			hub.rotation_degrees.z = 90
			hub.position = Vector3(x * 1.01, 0.30, z)
			car.add_child(hub)
	# Chrome bumpers, grille, lights, tail lamps.
	_add_car_box(Vector3(2.12, 0.16, 0.13), Vector3(0, 0.28, -2.17), chrome_mat)
	_add_car_box(Vector3(2.12, 0.16, 0.13), Vector3(0, 0.28, 2.17), chrome_mat)
	_add_car_box(Vector3(0.82, 0.30, 0.055), Vector3(0, 0.52, -2.16), trim_mat)
	for i in range(5):
		_add_car_box(Vector3(0.035, 0.24, 0.025), Vector3(-0.32 + float(i) * 0.16, 0.52, -2.195), rubber_mat)
	for x in [-0.72, 0.72]:
		_add_car_box(Vector3(0.40, 0.25, 0.09), Vector3(x, 0.62, -2.17), lamp_mat)
		_add_car_box(Vector3(0.34, 0.25, 0.08), Vector3(x, 0.62, 2.17), _paint_material(Color(0.72, 0.06, 0.035), 0.0, 0.2))
	# Simple but visible dashboard and steering wheel in the cabin.
	_add_car_box(Vector3(1.48, 0.12, 0.28), Vector3(0, 1.04, -0.58), rubber_mat)
	var steering_wheel := MeshInstance3D.new()
	var steering_mesh := TorusMesh.new()
	steering_mesh.inner_radius = 0.22
	steering_mesh.outer_radius = 0.255
	steering_wheel.mesh = steering_mesh
	steering_wheel.material_override = rubber_mat
	steering_wheel.position = Vector3(-0.42, 1.28, -0.42)
	steering_wheel.rotation_degrees.x = 65
	car.add_child(steering_wheel)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.05, 1.35, 4.35)
	collision.shape = shape
	collision.position.y = 0.48
	car.add_child(collision)
	camera = Camera3D.new()
	camera.position = Vector3(0, 5.1, 9.5)
	camera.rotation_degrees = Vector3(-17, 180, 0)
	camera.current = true
	car.add_child(camera)
	_apply_upgrades()
	_build_weather()

func _paint_material(color: Color, metal: float = 0.28, rough: float = 0.34) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = rough
	return mat

func _add_car_box(size: Vector3, local_pos: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = material
	part.position = local_pos
	car.add_child(part)

func _build_weather() -> void:
	rain_emitter = GPUParticles3D.new()
	rain_emitter.name = "EnvironmentRain"
	rain_emitter.amount = 1100
	rain_emitter.lifetime = 1.4
	rain_emitter.explosiveness = 0.0
	rain_emitter.position = Vector3(0, 8, 0)
	rain_emitter.emitting = weather_enabled
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.12, -1.0, 0.0)
	process.initial_velocity_min = 17.0
	process.initial_velocity_max = 23.0
	process.gravity = Vector3(0, -3.0, 0)
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(17, 7, 24)
	rain_emitter.process_material = process
	var drop := QuadMesh.new()
	drop.size = Vector2(0.018, 0.42)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.62, 0.76, 0.9, 0.62)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = drop_mat
	rain_emitter.draw_pass_1 = drop
	car.add_child(rain_emitter)

func _spawn_traffic(z_position: float) -> void:
	var vehicle := Node3D.new()
	vehicle.name = "TrafficVehicle"
	vehicle.position = Vector3(float([-1, 1][rng.randi_range(0, 1)]) * 4.5, 0.0, z_position)
	var paint := _paint_material([Color(0.68, 0.12, 0.07), Color(0.82, 0.78, 0.62), Color(0.16, 0.18, 0.2), Color(0.12, 0.34, 0.22)][rng.randi_range(0, 3)])
	var glass := _paint_material(Color(0.055, 0.12, 0.16), 0.1, 0.15)
	var tire := _paint_material(Color(0.02, 0.02, 0.02))
	var base := MeshInstance3D.new()
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(1.8, 0.58, 3.8)
	base.mesh = base_mesh
	base.material_override = paint
	base.position.y = 0.62
	vehicle.add_child(base)
	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.55, 0.58, 1.85)
	cabin.mesh = cabin_mesh
	cabin.material_override = glass
	cabin.position = Vector3(0, 1.15, 0.1)
	vehicle.add_child(cabin)
	for x in [-0.88, 0.88]:
		for z in [-1.15, 1.15]:
			var wheel := MeshInstance3D.new()
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.31
			wheel_mesh.bottom_radius = 0.31
			wheel_mesh.height = 0.18
			wheel.mesh = wheel_mesh
			wheel.material_override = tire
			wheel.rotation_degrees.z = 90
			wheel.position = Vector3(x, 0.32, z)
			vehicle.add_child(wheel)
	add_child(vehicle)
	traffic.append(vehicle)

func _update_traffic(delta: float) -> void:
	traffic_spawn_timer -= delta
	if traffic_spawn_timer <= 0.0 and traffic.size() < 9:
		_spawn_traffic(car.position.z - rng.randf_range(95.0, 155.0))
		traffic_spawn_timer = rng.randf_range(2.2, 4.0)
	for vehicle in traffic.duplicate():
		if not is_instance_valid(vehicle):
			traffic.erase(vehicle)
			continue
		vehicle.position.z += delta * (9.0 + abs(speed) * 0.12)
		var separation := vehicle.global_position.distance_to(car.global_position)
		if separation < 3.0:
			speed = move_toward(speed, 0.0, 36.0 * delta)
			status_label.text = "مراقب ترافیک باش!"
		if vehicle.position.z > car.position.z + 28.0:
			traffic.erase(vehicle)
			vehicle.queue_free()

func _spawn_coin(z_position: float) -> void:
	var coin := Area3D.new()
	coin.position = Vector3(-4.5 if rng.randi_range(0, 1) == 0 else 4.5, 1.0, z_position)
	var mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.48
	cylinder.bottom_radius = 0.48
	cylinder.height = 0.12
	mesh.mesh = cylinder
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.72, 0.08)
	mat.metallic = 0.75
	mat.roughness = 0.22
	mesh.material_override = mat
	coin.add_child(mesh)
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.0
	collision.shape = sphere
	coin.add_child(collision)
	coin.body_entered.connect(_on_coin_body.bind(coin))
	add_child(coin)
	coin_nodes.append(coin)

func _make_mesh_box(size: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.72
	m.material_override = mat
	return m

func _box(pos: Vector3, size: Vector3, color: Color, solid: bool) -> void:
	var mesh := _make_mesh_box(size, color)
	mesh.position = pos
	if solid:
		var body := StaticBody3D.new()
		body.position = pos
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		add_child(body)
		mesh.position = Vector3.ZERO
		body.add_child(mesh)
	else:
		add_child(mesh)

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	hud_panel = PanelContainer.new()
	hud_panel.position = Vector2(18, 16)
	hud_panel.custom_minimum_size = Vector2(280, 100)
	ui.add_child(hud_panel)
	var hud := VBoxContainer.new()
	hud_panel.add_child(hud)
	speed_label = Label.new()
	speed_label.add_theme_font_size_override("font_size", 28)
	speed_label.text = "۰ km/h"
	hud.add_child(speed_label)
	money_label = Label.new()
	money_label.add_theme_font_size_override("font_size", 20)
	hud.add_child(money_label)
	status_label = Label.new()
	status_label.position = Vector2(400, 18)
	status_label.add_theme_font_size_override("font_size", 20)
	ui.add_child(status_label)
	_add_hold_button("◀", Vector2(28, 570), Vector2(94, 94), "left")
	_add_hold_button("▶", Vector2(132, 570), Vector2(94, 94), "right")
	_add_hold_button("گاز", Vector2(1070, 570), Vector2(170, 94), "gas")
	_add_hold_button("ترمز", Vector2(890, 570), Vector2(150, 94), "brake")
	var gear := _make_button("دنده: جلو", Vector2(890, 460), Vector2(150, 66))
	gear.pressed.connect(_toggle_gear)
	var cam := _make_button("تغییر دوربین", Vector2(1070, 460), Vector2(170, 66))
	cam.pressed.connect(_toggle_camera)
	var nitro_btn := _make_button("نیترو", Vector2(700, 570), Vector2(150, 94))
	nitro_btn.button_down.connect(func(): nitro_active = true)
	nitro_btn.button_up.connect(func(): nitro_active = false)
	var weather_btn := _make_button("باران روشن/خاموش", Vector2(700, 460), Vector2(170, 66))
	weather_btn.pressed.connect(_toggle_weather)
	var pause_btn := _make_button("مکث", Vector2(1080, 18), Vector2(150, 58))
	pause_btn.pressed.connect(_toggle_pause)
	menu_panel = PanelContainer.new()
	menu_panel.position = Vector2(390, 125)
	menu_panel.custom_minimum_size = Vector2(500, 470)
	ui.add_child(menu_panel)
	garage_panel = PanelContainer.new()
	garage_panel.position = Vector2(390, 125)
	garage_panel.custom_minimum_size = Vector2(500, 470)
	ui.add_child(garage_panel)
	_refresh_hud()

func _make_button(caption: String, pos: Vector2, size: Vector2) -> Button:
	var b := Button.new()
	b.text = caption
	b.position = pos
	b.size = size
	b.add_theme_font_size_override("font_size", 21)
	ui.add_child(b)
	driving_controls.append(b)
	b.hide()
	return b

func _add_hold_button(caption: String, pos: Vector2, size: Vector2, kind: String) -> void:
	var b := _make_button(caption, pos, size)
	b.add_theme_font_size_override("font_size", 26)
	b.button_down.connect(func(): _set_control(kind, true))
	b.button_up.connect(func(): _set_control(kind, false))

func _set_control(kind: String, value: bool) -> void:
	match kind:
		"left": touch_left = value
		"right": touch_right = value
		"gas": throttle = value
		"brake": braking = value

func _show_menu() -> void:
	game_started = false
	for control in driving_controls:
		control.hide()
	hud_panel.hide()
	garage_panel.hide()
	menu_panel.show()
	for child in menu_panel.get_children():
		child.queue_free()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 15)
	menu_panel.add_child(box)
	var title := Label.new()
	title.text = "PAYKAN CITY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	box.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "رانندگی آزاد با پیکان آبی"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)
	var start := Button.new()
	start.text = "شروع رانندگی"
	start.custom_minimum_size.y = 58
	start.pressed.connect(_start_game)
	box.add_child(start)
	var garage := Button.new()
	garage.text = "گاراژ و ارتقا"
	garage.custom_minimum_size.y = 58
	garage.pressed.connect(_show_garage)
	box.add_child(garage)
	var help := Label.new()
	help.text = "با سکه‌های مسیر پول جمع کن؛ موتور را ارتقا بده."
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(help)
	_refresh_hud()

func _start_game() -> void:
	game_started = true
	for control in driving_controls:
		control.show()
	paused = false
	menu_panel.hide()
	garage_panel.hide()
	hud_panel.show()
	car.position = Vector3(0, 1.0, 12)
	car.rotation = Vector3.ZERO
	speed = 0.0
	_refresh_hud()

func _show_garage() -> void:
	menu_panel.hide()
	garage_panel.show()
	for child in garage_panel.get_children():
		child.queue_free()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	garage_panel.add_child(box)
	var title := Label.new()
	title.text = "گاراژ پیکان"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	box.add_child(title)
	var cash := Label.new()
	cash.text = "موجودی: %d سکه" % money
	box.add_child(cash)
	var engine := Button.new()
	engine.text = "ارتقای موتور — سطح %d — هزینه %d" % [engine_level, 100 + engine_level * 150]
	engine.custom_minimum_size.y = 58
	engine.pressed.connect(_buy_engine)
	box.add_child(engine)
	var paint := Button.new()
	paint.text = "رنگ آبی ویژه — سطح %d — هزینه %d" % [paint_level, 80 + paint_level * 100]
	paint.custom_minimum_size.y = 58
	paint.pressed.connect(_buy_paint)
	box.add_child(paint)
	var handling := Button.new()
	handling.text = "ارتقای فرمان — سطح %d — هزینه %d" % [handling_level, 120 + handling_level * 160]
	handling.custom_minimum_size.y = 58
	handling.pressed.connect(_buy_handling)
	box.add_child(handling)
	var back := Button.new()
	back.text = "بازگشت"
	back.custom_minimum_size.y = 54
	back.pressed.connect(_show_menu)
	box.add_child(back)

func _buy_engine() -> void:
	var cost := 100 + engine_level * 150
	if money >= cost and engine_level < 5:
		money -= cost
		engine_level += 1
		_apply_upgrades()
		_save_game()
		_show_garage()
	else:
		status_label.text = "سکه کافی نیست یا موتور به حداکثر رسیده است."

func _buy_paint() -> void:
	var cost := 80 + paint_level * 100
	if money >= cost and paint_level < 3:
		money -= cost
		paint_level += 1
		_apply_upgrades()
		_save_game()
		_show_garage()
	else:
		status_label.text = "سکه کافی نیست یا رنگ کامل شده است."

func _buy_handling() -> void:
	var cost := 120 + handling_level * 160
	if money >= cost and handling_level < 4:
		money -= cost
		handling_level += 1
		_save_game()
		_show_garage()
	else:
		status_label.text = "سکه کافی نیست یا فرمان به حداکثر رسیده است."

func _apply_upgrades() -> void:
	if car == null:
		return
	# Engine levels increase top speed; paint levels alter the main body.
	for child in car.get_children():
		if child is MeshInstance3D:
			var mesh_instance := child as MeshInstance3D
			if mesh_instance.position.y > 0.2 and mesh_instance.position.z == 0.0 and mesh_instance.mesh is BoxMesh:
				var mat := StandardMaterial3D.new()
				var blues := [Color(0.06,0.22,0.62), Color(0.03,0.34,0.78), Color(0.12,0.42,0.82), Color(0.25,0.52,0.9)]
				mat.albedo_color = blues[clampi(paint_level, 0, 3)]
				mat.metallic = 0.35
				mat.roughness = 0.28
				mesh_instance.material_override = mat

func _toggle_weather() -> void:
	weather_enabled = not weather_enabled
	if is_instance_valid(rain_emitter):
		rain_emitter.emitting = weather_enabled
	status_label.text = "باران فعال شد" if weather_enabled else "باران خاموش شد"

func _toggle_gear() -> void:
	reverse = not reverse
	speed = 0.0
	status_label.text = "دنده عقب" if reverse else "دنده جلو"

func _toggle_camera() -> void:
	camera_mode = (camera_mode + 1) % 2
	camera.position = Vector3(0, 3.0, 5.2) if camera_mode == 1 else Vector3(0, 5.1, 9.5)

func _toggle_pause() -> void:
	if not game_started:
		return
	paused = not paused
	get_tree().paused = paused
	status_label.text = "بازی متوقف شد" if paused else ""

func _on_coin_body(body: Node3D, coin: Area3D) -> void:
	if body == car and is_instance_valid(coin):
		money += 25
		collected += 1
		status_label.text = "+۲۵ سکه"
		coin_nodes.erase(coin)
		coin.queue_free()
		_refresh_hud()
		_save_game()

func _refresh_hud() -> void:
	if money_label:
		money_label.text = "سکه: %d   |   سکه‌های گرفته‌شده: %d" % [money, collected]

func _physics_process(delta: float) -> void:
	if not game_started or paused:
		return
	var steer_input := float(touch_right) - float(touch_left)
	steering = move_toward(steering, steer_input, delta * (3.0 + float(handling_level) * 0.7))
	if braking:
		speed = move_toward(speed, 0.0, BRAKE * delta)
	elif throttle:
		var limit := REVERSE_SPEED if reverse else MAX_SPEED + float(engine_level) * 4.0
		if nitro_active and not reverse and nitro_charge > 0.0:
			limit += 22.0
			nitro_charge = maxf(0.0, nitro_charge - 34.0 * delta)
		else:
			nitro_charge = minf(100.0, nitro_charge + 8.0 * delta)
		speed = move_toward(speed, -limit if reverse else limit, (ACCEL + float(engine_level) * 1.5 + (20.0 if nitro_active and not reverse else 0.0)) * delta)
	else:
		speed = move_toward(speed, 0.0, 3.2 * delta)
		if not throttle:
			nitro_charge = minf(100.0, nitro_charge + 8.0 * delta)
	if is_instance_valid(rain_emitter):
		rain_emitter.position = Vector3(0, 8, 0)
	car.rotate_y(-steering * delta * clampf(abs(speed) / 12.0, 0.0, 1.0))
	var forward := -car.global_transform.basis.z
	car.velocity = forward * speed
	car.velocity.y = -1.0
	car.move_and_slide()
	distance += abs(speed) * delta
	_update_traffic(delta)
	# Remove missed coins after they pass behind the player, keeping the endless route populated.
	for coin in coin_nodes.duplicate():
		if not is_instance_valid(coin):
			coin_nodes.erase(coin)
		elif coin.global_position.z > car.global_position.z + 15.0:
			coin_nodes.erase(coin)
			coin.queue_free()
	coin_respawn_timer -= delta
	if coin_nodes.size() < 12 and coin_respawn_timer <= 0.0:
		_spawn_coin(car.position.z - rng.randf_range(90.0, 135.0))
		coin_respawn_timer = 2.5
	speed_label.text = "%d km/h" % int(abs(speed) * 3.6)
	if car.position.y < -5.0:
		car.position = Vector3(0, 1, 12)
		speed = 0.0

func _save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "money", money)
	cfg.set_value("player", "engine_level", engine_level)
	cfg.set_value("player", "paint_level", paint_level)
	cfg.set_value("player", "handling_level", handling_level)
	cfg.set_value("player", "collected", collected)
	cfg.save(SAVE_PATH)

func _load_game() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		money = int(cfg.get_value("player", "money", 0))
		engine_level = int(cfg.get_value("player", "engine_level", 0))
		paint_level = int(cfg.get_value("player", "paint_level", 0))
		handling_level = int(cfg.get_value("player", "handling_level", 0))
		collected = int(cfg.get_value("player", "collected", 0))
