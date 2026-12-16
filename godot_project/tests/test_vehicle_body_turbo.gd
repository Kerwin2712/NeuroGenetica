extends SceneTree

# Comprueba que el turbo acelera de verdad el VehicleBody3D (no sólo que
# cambie una variable interna): mide el tiempo real 0-50 km/h con física y
# teclas físicas, sin turbo y con turbo.

const VELOCIDAD_OBJETIVO_KMH := 50.0
const TIEMPO_MAXIMO_SEGUNDOS := 5.0
const MEJORA_MINIMA := 0.8  # el turbo debe reducir el tiempo al menos un 20 %

var all_ok := true


func _initialize() -> void:
	print("VEHICLE_BODY_TURBO_BEGIN")
	call_deferred("_test_turbo_acceleration")


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _set_physical_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _test_turbo_acceleration() -> void:
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	ground_shape.shape = box
	ground_shape.position.y = -0.5
	ground.add_child(ground_shape)
	root.add_child(ground)

	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	var vehicle := vehicle_scene.instantiate() as VehicleBody3D
	vehicle.is_player = true
	root.add_child(vehicle)
	await _settle(vehicle)

	var time_without_turbo := await _measure_time_to_target(vehicle, false)
	await _settle(vehicle)
	_check(is_equal_approx(vehicle.turbo, vehicle.turbo_max), "El turbo vuelve al máximo tras reiniciar")
	var time_with_turbo := await _measure_time_to_target(vehicle, true)

	print("VEHICLE_BODY_TURBO_T50_SIN=%.2f" % time_without_turbo)
	print("VEHICLE_BODY_TURBO_T50_CON=%.2f" % time_with_turbo)
	_check(time_without_turbo > 0.0 and time_without_turbo < TIEMPO_MAXIMO_SEGUNDOS, "Referencia sin turbo alcanza 50 km/h")
	_check(time_with_turbo > 0.0 and time_with_turbo < TIEMPO_MAXIMO_SEGUNDOS, "Con turbo alcanza 50 km/h")
	_check(time_with_turbo < time_without_turbo * MEJORA_MINIMA, "El turbo reduce el tiempo 0-50 km/h al menos un 20 %% (%.2f s -> %.2f s)" % [time_without_turbo, time_with_turbo])

	print("VEHICLE_BODY_TURBO_RESULT=", all_ok)
	print("VEHICLE_BODY_TURBO_END")
	quit(0 if all_ok else 1)


func _settle(vehicle: VehicleBody3D) -> void:
	_set_physical_key(KEY_W, false)
	_set_physical_key(KEY_SHIFT, false)
	vehicle.reset_car(Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
	for i in 30:
		await physics_frame


func _measure_time_to_target(vehicle: VehicleBody3D, use_turbo: bool) -> float:
	_set_physical_key(KEY_W, true)
	if use_turbo:
		_set_physical_key(KEY_SHIFT, true)
	var elapsed := 0.0
	var max_engine_force := 0.0
	var turbo_was_active := false
	while elapsed < TIEMPO_MAXIMO_SEGUNDOS:
		await physics_frame
		elapsed += 1.0 / float(Engine.physics_ticks_per_second)
		max_engine_force = maxf(max_engine_force, vehicle.engine_force)
		if vehicle.turbo_active:
			turbo_was_active = true
		if vehicle.linear_velocity.length() * 3.6 >= VELOCIDAD_OBJETIVO_KMH:
			break
	_set_physical_key(KEY_W, false)
	_set_physical_key(KEY_SHIFT, false)
	if use_turbo:
		_check(turbo_was_active, "La tecla física Shift activa el turbo")
		_check(max_engine_force > vehicle.potencia, "El turbo eleva el engine_force por encima de la potencia base (%.0f > %.0f)" % [max_engine_force, vehicle.potencia])
	return elapsed if vehicle.linear_velocity.length() * 3.6 >= VELOCIDAD_OBJETIVO_KMH else -1.0
