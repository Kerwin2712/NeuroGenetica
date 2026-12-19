extends SceneTree

var all_ok := true

func _initialize() -> void:
	print("SPEED_REDUCER_TEST_BEGIN")
	call_deferred("_run")


func _run() -> void:
	await process_frame
	_test_modifiers()
	_test_obstacle_detection()
	_test_vehicle_impacts()
	print("SPEED_REDUCER_TEST_RESULT=", all_ok)
	print("SPEED_REDUCER_TEST_END")
	quit(0 if all_ok else 1)

func _test_modifiers() -> void:
	var car_scene: PackedScene = load("res://scenes/vehicle_body_3d.tscn")
	var car: RaceVehicle3D = car_scene.instantiate() as RaceVehicle3D
	root.add_child(car)

	_check(abs(car._get_effective_max_speed() - car.max_speed) < 0.001, "Velocidad normal sin modificadores")

	var source_a := Node3D.new()
	var source_b := Node3D.new()
	root.add_child(source_a)
	root.add_child(source_b)

	car.add_speed_modifier(source_a, {
		"max_speed_factor": 0.4,
		"drag_multiplier": 3.0,
		"recovery_time": 0.5
	})
	_check(abs(car._get_effective_max_speed() - car.max_speed * 0.4) < 0.001, "Modificador único limita la velocidad efectiva")
	_check(abs(car._get_effective_drag_multiplier() - 3.0) < 0.001, "Modificador único aumenta el arrastre")

	car.add_speed_modifier(source_b, {
		"max_speed_factor": 0.7,
		"drag_multiplier": 2.0,
		"recovery_time": 1.0
	})
	_check(abs(car._get_effective_max_speed() - car.max_speed * 0.4) < 0.001, "Dos modificadores usan el factor mínimo")
	_check(abs(car._get_effective_drag_multiplier() - 3.0) < 0.001, "Dos modificadores usan el arrastre máximo")

	car.remove_speed_modifier(source_a)
	_check(car.speed_modifiers[source_a.get_instance_id()].recovery_timer == 0.5, "Salida configura la recuperación propia del obstáculo")
	_check(abs(car._get_effective_max_speed() - car.max_speed * 0.4) < 0.001, "La recuperación no cambia el factor de inmediato")

	car.speed_modifiers.clear()
	car.add_speed_modifier(source_a, {
		"max_speed_factor": 0.4,
		"drag_multiplier": 3.0,
		"recovery_time": 0.5
	})
	car.remove_speed_modifier(source_a)
	car._update_speed_modifiers(0.25)
	var factor_after_half := car._get_effective_max_speed()
	_check(factor_after_half > car.max_speed * 0.4 and factor_after_half <= car.max_speed * 0.7, "La recuperación progresa")

	car.add_speed_modifier(source_a, {
		"max_speed_factor": 0.4,
		"drag_multiplier": 3.0,
		"recovery_time": 0.5
	})
	_check(car.speed_modifiers[source_a.get_instance_id()].recovery_timer == 0.0, "Reentrada cancela correctamente el estado de recuperación")

	car.reset_car(car.global_transform)
	_check(car.speed_modifiers.is_empty(), "Reset limpia todos los modificadores")
	_check(abs(car._get_effective_max_speed() - car.max_speed) < 0.001, "Reset restaura la velocidad efectiva normal")

	var initial_health := car.health
	var ground := StaticBody3D.new()
	root.add_child(ground)
	car._previous_linear_velocity = Vector3(12.0, 0.0, 0.0)
	car._on_body_entered(ground)
	_check(car.health == initial_health, "El suelo no destruye ni dana al vehiculo")
	_check(car.total_collisions == 0, "El suelo no genera colisiones falsas")

	var barrier_scene: PackedScene = load("res://scenes/obstacles/barrera_concreto.tscn")
	var barrier: Node = barrier_scene.instantiate()
	root.add_child(barrier)
	var barrier_profile = barrier.get_vehicle_interaction_profile()
	_check(barrier_profile != null, "La barrera expone su perfil de interaccion")

	var health_before_barrier := car.health
	car._previous_linear_velocity = Vector3(20.0, 0.0, 0.0)
	car._on_body_entered(barrier)
	_check(car.health < health_before_barrier, "Un impacto a velocidad alta dana contra la barrera")
	var health_after_first_impact := car.health
	car._on_body_entered(barrier)
	_check(car.health == health_after_first_impact, "El contacto prolongado no dana repetidamente")

	var slow_car: RaceVehicle3D = car_scene.instantiate() as RaceVehicle3D
	root.add_child(slow_car)
	slow_car._previous_linear_velocity = Vector3(2.0, 0.0, 0.0)
	slow_car._on_body_entered(barrier)
	_check(slow_car.health == slow_car.max_health, "Un contacto lento queda por debajo del umbral")

	source_a.queue_free()
	source_b.queue_free()
	slow_car.queue_free()
	car.queue_free()

func _test_obstacle_detection() -> void:
	var car_scene: PackedScene = load("res://scenes/vehicle_body_3d.tscn")
	var reducer_scene: PackedScene = load("res://scenes/obstacles/reductor_velocidad.tscn")
	var car: RaceVehicle3D = car_scene.instantiate() as RaceVehicle3D
	var reducer: Node = reducer_scene.instantiate()
	root.add_child(car)
	root.add_child(reducer)

	var detector: Node = reducer.get_node("Detector")
	_check(detector != null, "El script del reductor está asociado al Area3D")

	detector._on_body_entered(car)
	var car_id := car.get_instance_id()
	_check(detector.active_cars.has(car_id), "El vehículo se identifica correctamente")
	_check(car.speed_modifiers.has(detector.get_instance_id()), "El reductor registra el modificador en el vehículo")

	detector._on_body_entered(car)
	_check(detector.active_cars.size() == 1, "La entrada repetida no crea registros duplicados")

	detector._on_body_exited(car)
	_check(not detector.active_cars.has(car_id), "La salida elimina el registro activo")
	_check(car.speed_modifiers[detector.get_instance_id()].recovery_timer == detector.recovery_time, "La salida transmite el tiempo de recuperación")

	detector._exit_tree()
	reducer.queue_free()
	car.queue_free()

func _test_vehicle_impacts() -> void:
	var car_scene: PackedScene = load("res://scenes/vehicle_body_3d.tscn")
	var car_a: RaceVehicle3D = car_scene.instantiate() as RaceVehicle3D
	var car_b: RaceVehicle3D = car_scene.instantiate() as RaceVehicle3D
	root.add_child(car_a)
	root.add_child(car_b)

	car_a._previous_linear_velocity = Vector3(20.0, 0.0, 0.0)
	car_b.linear_velocity = Vector3(20.0, 0.0, 0.0)
	var health_a := car_a.health
	car_a._on_body_entered(car_b)
	_check(car_a.health == health_a, "Vehiculos en el mismo sentido reciben poco o ningun dano")

	car_a._previous_linear_velocity = Vector3(20.0, 0.0, 0.0)
	car_b.linear_velocity = Vector3(-20.0, 0.0, 0.0)
	health_a = car_a.health
	car_a._on_body_entered(car_b)
	_check(car_a.health < health_a, "Vehiculos opuestos producen dano por velocidad relativa")

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  [OK] ", label)
	else:
		print("  [FAIL] ", label)
		all_ok = false
