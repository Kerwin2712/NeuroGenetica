extends SceneTree

var all_ok := true


func _initialize() -> void:
	call_deferred("_test_vehicle_body_ai")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  [OK] ", message)
	else:
		all_ok = false
		push_error("  [FAIL] " + message)


func _test_vehicle_body_ai() -> void:
	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	var vehicle := vehicle_scene.instantiate() as VehicleBody3D
	vehicle.set("is_player", false)
	vehicle.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	root.add_child(vehicle)
	await process_frame

	var brain := vehicle.get("brain") as GodotBrain
	var sensors: Array = vehicle.get("sensor_rays")
	_check(brain != null, "VehicleBody3D crea su cerebro neuronal")
	_check(sensors.size() == 5, "VehicleBody3D inicializa cinco sensores")
	_check(brain.get_input_count() == 6, "El cerebro conserva seis entradas")
	_check(brain.get_total_weights_count() == 74, "El genoma conserva sus 74 pesos")
	var sensors_point_forward := true
	for ray in sensors:
		var ray_direction: Vector3 = ray.to_global(ray.target_position) - ray.global_position
		var ray_offset: Vector3 = ray.global_position - vehicle.global_position
		sensors_point_forward = sensors_point_forward and absf(ray_offset.dot(vehicle.global_transform.basis.z)) <= 0.5
		sensors_point_forward = sensors_point_forward and ray_direction.dot(vehicle.global_transform.basis.z) > 0.0
	_check(sensors_point_forward, "Los sensores parten del centro y apuntan hacia delante")

	var obstacle := StaticBody3D.new()
	obstacle.collision_layer = 2
	obstacle.position = Vector3(0.0, 0.5, -10.0)
	var obstacle_shape := CollisionShape3D.new()
	var obstacle_box := BoxShape3D.new()
	obstacle_box.size = Vector3(3.0, 1.0, 1.0)
	obstacle_shape.shape = obstacle_box
	obstacle.add_child(obstacle_shape)
	root.add_child(obstacle)
	await physics_frame

	var sensor_inputs: PackedFloat32Array = vehicle.call("read_sensors")
	_check(sensor_inputs.size() == 6, "Los sensores entregan las 6 entradas de la red neuronal")
	_check(sensor_inputs[2] < 1.0, "El sensor frontal detecta un obstáculo")
	vehicle.linear_velocity = Vector3(0.0, 0.0, -21.0)
	sensor_inputs = vehicle.call("read_sensors")
	_check(is_equal_approx(sensor_inputs[5], 0.5), "La entrada de velocidad usa el eje delantero correcto")
	vehicle.linear_velocity = Vector3.ZERO

	brain.randomize(0.4, 0.5)
	sensor_inputs = vehicle.call("read_sensors")
	var outputs: PackedFloat32Array = brain.predict(sensor_inputs)
	var delta := 1.0 / 60.0
	var speed_factor := clampf(vehicle.linear_velocity.length() / 30.0, 0.0, 1.0)
	var giro_maximo: float = vehicle.get("giro_maximo")
	var velocidad_giro: float = vehicle.get("velocidad_giro")
	var potencia: float = vehicle.get("potencia")
	var max_steering := lerpf(giro_maximo, giro_maximo * 0.3, speed_factor)
	var expected_steering := lerpf(0.0, outputs[0] * max_steering, velocidad_giro * delta)
	vehicle.call("_physics_process", delta)
	_check(
		is_equal_approx(vehicle.engine_force, outputs[1] * potencia),
		"La salida neuronal controla la aceleración"
	)
	_check(is_equal_approx(vehicle.steering, expected_steering), "La salida neuronal controla el giro")

	print("VEHICLE_BODY_AI_RESULT=", all_ok)
	quit(0 if all_ok else 1)
