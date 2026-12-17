extends SceneTree

var all_ok := true


func _initialize() -> void:
	call_deferred("_test_vehicle_stays_on_test_ground")


func _test_vehicle_stays_on_test_ground() -> void:
	var world_scene: PackedScene = load("res://scenes/TestWorld3D.tscn")
	var world := world_scene.instantiate()
	root.add_child(world)

	var player_scene: PackedScene = load("res://scenes/vehicle_body_3d.tscn")
	var player := player_scene.instantiate() as VehicleBody3D
	player.is_player = true
	player.position = Vector3(-11.0, 1.0, -3.0)
	world.add_child(player)

	var camera := player.get_node("CameraRig3D") as CameraRig3D
	camera.make_current()
	camera.current_mode = CameraRig3D.CameraMode.CHASE_CAM
	camera.target_car = player
	camera.is_player_driving = true
	await create_timer(1.5).timeout

	_check(player.center_of_mass.y < 0.3, "El centro de masa quedó más bajo")
	_check(player.center_of_mass.y <= 0.051, "El centro de masa mantiene el chasis pegado al suelo")
	_check(player.angular_damp >= 12.0, "La amortiguación angular reduce giros bruscos")
	_check(player.anti_volcadura_activa, "La protección antivuelco está activa")
	_check(player.fuerza_antivuelco >= 1800.0, "La fuerza antivuelco resiste choques laterales")
	_check(player.global_position.y > 0.0, "El vehículo permanece sobre el suelo")
	_check(world.get_viewport().get_camera_3d() == camera, "El mundo usa la cámara integrada del coche")
	var forward := player.global_transform.basis.z.normalized()
	_check(
		(camera.global_position - player.global_position).dot(forward) < 0.0,
		"La cámara queda detrás del coche"
	)
	_check(
		(-camera.global_transform.basis.z).dot(forward) > 0.9,
		"La cámara mira hacia delante"
	)

	var grounded_wheels := 0
	var wheels_without_roll_influence := 0
	for child in player.get_children():
		if child is VehicleWheel3D:
			if child.is_in_contact():
				grounded_wheels += 1
			if child.wheel_roll_influence <= 0.01:
				wheels_without_roll_influence += 1
	_check(grounded_wheels >= 2, "Al menos dos ruedas detectan el suelo")
	_check(wheels_without_roll_influence == 4, "Las cuatro ruedas reducen la influencia de vuelco lateral")

	# El vehículo nuevo lee teclas físicas (A/D/W/S), no acciones del mapa de
	# entrada. Se simula la tecla física A para que la dirección responda.
	_set_physical_key(KEY_A, true)
	player.linear_velocity = Vector3.ZERO
	player.steering = 0.0
	player.call("_physics_process", 0.1)
	var steering_at_low_speed: float = player.steering

	player.linear_velocity = Vector3(30.0, 0.0, 0.0)
	player.steering = 0.0
	player.call("_physics_process", 0.1)
	var steering_at_high_speed: float = player.steering
	_set_physical_key(KEY_A, false)
	_check(
		absf(steering_at_high_speed) < absf(steering_at_low_speed),
		"El ángulo de giro disminuye al aumentar la velocidad"
	)

	print("VEHICLE_GROUND_TEST_RESULT=", all_ok)
	quit(0 if all_ok else 1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  [OK] ", message)
	else:
		all_ok = false
		push_error("  [FAIL] " + message)


## Simula una tecla física y fuerza su aplicación (el vehículo nuevo lee
## teclas físicas mediante `LocalPlayerControls3D`).
func _set_physical_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
