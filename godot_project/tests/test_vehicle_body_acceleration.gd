extends SceneTree

const VELOCIDAD_OBJETIVO_KMH := 50.0
const TIEMPO_MAXIMO_SEGUNDOS := 3.2

var all_ok := true


func _initialize() -> void:
	call_deferred("_test_acceleration")


func _test_acceleration() -> void:
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	ground_shape.shape = box
	ground_shape.position.y = -0.5
	ground.add_child(ground_shape)
	root.add_child(ground)

	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	var vehicle := vehicle_scene.instantiate() as VehicleBody3D
	vehicle.is_player = true
	vehicle.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	root.add_child(vehicle)

	_set_physical_key(KEY_W, true)
	var elapsed := 0.0
	while vehicle.linear_velocity.length() * 3.6 < VELOCIDAD_OBJETIVO_KMH and elapsed < TIEMPO_MAXIMO_SEGUNDOS:
		await physics_frame
		elapsed += 1.0 / float(Engine.physics_ticks_per_second)
	_set_physical_key(KEY_W, false)

	var reached_target := vehicle.linear_velocity.length() * 3.6 >= VELOCIDAD_OBJETIVO_KMH
	all_ok = reached_target and elapsed < TIEMPO_MAXIMO_SEGUNDOS
	all_ok = all_ok and _test_remaining_wasd_controls(vehicle)
	print("VEHICLE_BODY_0_50_SECONDS=%.2f" % elapsed)
	print("VEHICLE_BODY_ACCELERATION_RESULT=", all_ok)
	quit(0 if all_ok else 1)


func _test_remaining_wasd_controls(vehicle: VehicleBody3D) -> bool:
	var passed := true
	vehicle.linear_velocity = Vector3.ZERO
	_set_physical_key(KEY_S, true)
	vehicle._physics_process(1.0 / 60.0)
	passed = passed and vehicle.engine_force < 0.0
	_set_physical_key(KEY_S, false)

	vehicle.steering = 0.0
	_set_physical_key(KEY_A, true)
	vehicle._physics_process(1.0 / 60.0)
	passed = passed and vehicle.steering > 0.0
	_set_physical_key(KEY_A, false)

	vehicle.steering = 0.0
	_set_physical_key(KEY_D, true)
	vehicle._physics_process(1.0 / 60.0)
	passed = passed and vehicle.steering < 0.0
	_set_physical_key(KEY_D, false)
	return passed


func _set_physical_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
