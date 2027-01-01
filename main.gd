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

func _ready() -> void:
	rng.randomize()
	_load_game()
	_build_world()
	_build_car()
	_build_ui()
	_show_menu()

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
	add_child(car)
	var body := _make_mesh_box(Vector3(2.05, 0.65, 4.25), Color(0.06, 0.22, 0.62))
	body.position = Vector3(0, 0.35, 0)
	car.add_child(body)
	var hood := _make_mesh_box(Vector3(1.96, 0.12, 1.0), Color(0.08, 0.29, 0.72))
	hood.position = Vector3(0, 0.72, -1.45)
	car.add_child(hood)
	var cabin := _make_mesh_box(Vector3(1.72, 0.75, 2.05), Color(0.1, 0.31, 0.54))
	cabin.position = Vector3(0, 1.02, 0.12)
	car.add_child(cabin)
	var windshield := _make_mesh_box(Vector3(1.5, 0.48, 0.035), Color(0.12, 0.22, 0.28))
	windshield.position = Vector3(0, 1.08, -0.91)
	car.add_child(windshield)
	var rear_window := _make_mesh_box(Vector3(1.5, 0.45, 0.035), Color(0.12, 0.22, 0.28))
	rear_window.position = Vector3(0, 1.08, 1.14)
	car.add_child(rear_window)
	for x in [-0.95, 0.95]:
		for z in [-1.35, 1.35]:
			var wheel := _make_mesh_box(Vector3(0.28, 0.72, 0.72), Color(0.025, 0.025, 0.03))
			wheel.position = Vector3(x, 0.0, z)
			car.add_child(wheel)
	var bumper := _make_mesh_box(Vector3(2.1, 0.16, 0.18), Color(0.7, 0.72, 0.73))
	bumper.position = Vector3(0, 0.1, -2.15)
	car.add_child(bumper)
	for x in [-0.72, 0.72]:
		var lamp := _make_mesh_box(Vector3(0.42, 0.22, 0.08), Color(1.0, 0.88, 0.58))
		lamp.position = Vector3(x, 0.45, -2.16)
		car.add_child(lamp)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.1, 1.5, 4.3)
	collision.shape = shape
	collision.position.y = 0.35
	car.add_child(collision)
	camera = Camera3D.new()
	camera.position = Vector3(0, 5.1, 9.5)
	camera.rotation_degrees = Vector3(-17, 180, 0)
	camera.current = true
	car.add_child(camera)
	_apply_upgrades()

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
	steering = move_toward(steering, steer_input, delta * 3.0)
	if braking:
		speed = move_toward(speed, 0.0, BRAKE * delta)
	elif throttle:
		var limit := REVERSE_SPEED if reverse else MAX_SPEED + float(engine_level) * 4.0
		speed = move_toward(speed, -limit if reverse else limit, (ACCEL + float(engine_level) * 1.5) * delta)
	else:
		speed = move_toward(speed, 0.0, 3.2 * delta)
	car.rotate_y(-steering * delta * clampf(abs(speed) / 12.0, 0.0, 1.0))
	var forward := -car.global_transform.basis.z
	car.velocity = forward * speed
	car.velocity.y = -1.0
	car.move_and_slide()
	distance += abs(speed) * delta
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
	cfg.set_value("player", "collected", collected)
	cfg.save(SAVE_PATH)

func _load_game() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		money = int(cfg.get_value("player", "money", 0))
		engine_level = int(cfg.get_value("player", "engine_level", 0))
		paint_level = int(cfg.get_value("player", "paint_level", 0))
		collected = int(cfg.get_value("player", "collected", 0))
