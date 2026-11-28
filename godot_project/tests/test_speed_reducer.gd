extends SceneTree

var all_ok := true

func _initialize() -> void:
	print("SPEED_REDUCER_TEST_BEGIN")
	_test_modifiers()
	_test_obstacle_detection()
	_test_vehicle_impacts()
	print("SPEED_REDUCER_TEST_RESULT=", all_ok)
	print("SPEED_REDUCER_TEST_END")
	quit(0 if all_ok else 1)

func _test_modifiers() -> void:
	var car_scene: PackedScene = load("res://scenes/Car3D.tscn")
	var car: Car3D = car_scene.instantiate() as Car3D
	root.add_child(car)
	car.ball = car.get_node("Ball") as RigidBody3D
	car.ball_collision = car.get_node("Ball/CollisionShape3D") as CollisionShape3D
	car.sports_car = car.get_node("1980s Sports Car") as Node3D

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
	var initial_collisions := car.total_collisions
	var ground := StaticBody3D.new()
	root.add_child(ground)
	var controller: Node = car.get_node_or_null("ImpactController")
	if controller:
		controller.previous_ball_velocity = Vector3(12.0, 0.0, 0.0)
		controller._on_ball_body_entered(ground)
	_check(car.health == initial_health, "El suelo no destruye ni dana al vehiculo")
	_check(car.total_collisions == initial_collisions, "El suelo no genera colisiones falsas")

	var barrier_scene: PackedScene = load("res://scenes/obstacles/barrera_concreto.tscn")
	var barrier: Node = barrier_scene.instantiate()
	root.add_child(barrier)
	var barrier_profile = barrier.get_vehicle_interaction_profile()
	_check(barrier_profile != null, "La barrera expone su perfil de interaccion")

	var barrier_controller: Node = car.get_node_or_null("ImpactController")
	if barrier_controller:
		if barrier_controller.has_method("initialize_controller"):
			barrier_controller.initialize_controller()
		barrier_controller.previous_ball_velocity = Vector3(12.0, 0.0, 0.0)
		var health_before_barrier := car.health
		barrier_controller._on_ball_body_entered(barrier)
		_check(car.health < health_before_barrier, "Un impacto a velocidad alta dana a la barrera")
		var health_after_first_impact := car.health
		barrier_controller._on_ball_body_entered(barrier)
		_check(car.health == health_after_first_impact, "El contacto prolongado no dana repetidamente")

		barrier_controller.reset_controller()
		barrier_controller.previous_ball_velocity = Vector3(3.0, 0.0, 0.0)
		barrier_controller._on_ball_body_exited(barrier)
		barrier_controller._on_ball_body_entered(barrier)
		_check(car.health == health_after_first_impact, "Un contacto lento queda por debajo del umbral")

	car.speed = -12.0
	car.update_distance_traveled(1.0)
	_check(car.distance_traveled >= 12.0, "Marcha atras cuenta recorrido positivo")
	car.race_time = 10.0
	car.take_damage(0.0)
	_check(car.is_alive, "Marcha atras prolongada no destruye el vehiculo")

	source_a.queue_free()
	source_b.queue_free()
	car.queue_free()

func _test_obstacle_detection() -> void:
	var car_scene: PackedScene = load("res://scenes/Car3D.tscn")
	var reducer_scene: PackedScene = load("res://scenes/obstacles/SpeedReducer.tscn")
	var car: Car3D = car_scene.instantiate() as Car3D
	var reducer: Node = reducer_scene.instantiate()
	root.add_child(car)
	root.add_child(reducer)
	car.ball = car.get_node("Ball") as RigidBody3D

	var detector: SpeedReducer = reducer.get_node("Detector") as SpeedReducer
	_check(detector != null, "El script del reductor está asociado al Area3D")

	var ball: RigidBody3D = car.ball
	detector._on_body_entered(ball)
	var car_id := car.get_instance_id()
	_check(detector.active_cars.has(car_id), "El Ball hijo de Car3D se identifica correctamente")
	_check(car.speed_modifiers.has(detector.get_instance_id()), "El reductor registra el modificador en el vehículo")

	detector._on_body_entered(ball)
	_check(detector.active_cars.size() == 1, "La entrada repetida no crea registros duplicados")

	detector._on_body_exited(ball)
	_check(not detector.active_cars.has(car_id), "La salida elimina el registro activo")
	_check(car.speed_modifiers[detector.get_instance_id()].recovery_timer == detector.recovery_time, "La salida transmite el tiempo de recuperación")

	detector._exit_tree()
	reducer.queue_free()
	car.queue_free()

func _test_vehicle_impacts() -> void:
	var car_scene: PackedScene = load("res://scenes/Car3D.tscn")
	var car_a: Car3D = car_scene.instantiate() as Car3D
	var car_b: Car3D = car_scene.instantiate() as Car3D
	root.add_child(car_a)
	root.add_child(car_b)
	car_a.ball = car_a.get_node("Ball") as RigidBody3D
	car_b.ball = car_b.get_node("Ball") as RigidBody3D

	var controller_a: Node = car_a.get_node("ImpactController")
	var controller_b: Node = car_b.get_node("ImpactController")
	controller_a.initialize_controller()
	controller_b.initialize_controller()

	controller_a.previous_ball_velocity = Vector3(20.0, 0.0, 0.0)
	controller_b.previous_ball_velocity = Vector3(18.0, 0.0, 0.0)
	var health_a := car_a.health
	controller_a._on_ball_body_entered(car_b.ball)
	_check(car_a.health == health_a, "Vehiculos en el mismo sentido reciben poco o ningun dano")

	controller_a.reset_controller()
	controller_a.previous_ball_velocity = Vector3(20.0, 0.0, 0.0)
	controller_b.previous_ball_velocity = Vector3(-20.0, 0.0, 0.0)
	health_a = car_a.health
	controller_a._on_ball_body_entered(car_b.ball)
	_check(car_a.health < health_a, "Vehiculos opuestos producen dano por velocidad relativa")

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  [OK] ", label)
	else:
		print("  [FAIL] ", label)
		all_ok = false
