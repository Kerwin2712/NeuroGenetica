extends SceneTree

# Verificación headless del sistema de reaparición, antivuelco y modo fantasma:
# - Respawn automático al agotar la salud (RaceVehicle3D y Car3D).
# - Respawn manual: R para Jugador 1 y P para Jugador 2.
# - Respawn automático tras permanecer volcado más de 1.5 s.
# - Posición segura entregada por el gestor (SimulationManager3D / HighwayManager3D).
# - Modo fantasma de 1 s con capas de colisión desactivadas y efecto visual.
# - Invulnerabilidad durante el modo fantasma y restauración al finalizar.

var all_ok := true


class FakeRespawnManager:
	extends Node
	var safe_transform: Transform3D = Transform3D(Basis.IDENTITY, Vector3.ZERO)

	func get_respawn_transform(_car: Node3D) -> Transform3D:
		return safe_transform


func _initialize() -> void:
	print("RESPAWN_SYSTEM_BEGIN")
	call_deferred("_run")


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


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _add_ground() -> StaticBody3D:
	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	ground.collision_mask = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(shape)
	root.add_child(ground)
	return ground


func _max_transparency(node: Node) -> float:
	var result := 0.0
	if node is GeometryInstance3D:
		result = maxf(result, (node as GeometryInstance3D).transparency)
	for child in node.get_children():
		result = maxf(result, _max_transparency(child))
	return result


func _run() -> void:
	_add_ground()
	await _test_race_vehicle_respawn()
	await _test_car3d_respawn()
	await _test_manager_safe_transforms()
	await _test_cup_no_premature_finish()
	print("RESPAWN_SYSTEM_RESULT=", all_ok)
	print("RESPAWN_SYSTEM_END")
	quit(0 if all_ok else 1)


func _test_race_vehicle_respawn() -> void:
	var manager := FakeRespawnManager.new()
	root.add_child(manager)
	var vehicle := (load("res://scenes/vehicle_body_3d.tscn") as PackedScene).instantiate() as RaceVehicle3D
	manager.add_child(vehicle)
	await physics_frame

	_check(vehicle.ghost_duration == 1.0, "El modo fantasma dura 1 segundo por defecto")
	_check(vehicle.flip_respawn_delay == 1.5, "El umbral de vuelco es de 1.5 s por defecto")
	_check(is_equal_approx(vehicle.flip_check_dot, 0.2), "El umbral de vuelco usa dot < 0.2")

	# 1) Respawn automático por salud agotada
	manager.safe_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(12.0, 0.25, 4.0))
	vehicle.take_damage(vehicle.max_health)
	_check(not vehicle.is_alive and vehicle.is_respawning, "Salud a 0 programa la reaparición automática")
	await _wait(0.9)
	_check(vehicle.is_alive and is_equal_approx(vehicle.health, vehicle.max_health), "Tras la espera restaura salud al 100%")
	_check(vehicle.is_ghost, "Al reaparecer activa el modo fantasma")
	var spawn_pos: Vector3 = manager.safe_transform.origin
	_check(
		Vector2(vehicle.global_position.x - spawn_pos.x, vehicle.global_position.z - spawn_pos.z).length() < 0.6,
		"El vehículo reaparece en la posición segura entregada por el gestor"
	)
	_check(vehicle.collision_layer == 0 and (vehicle.collision_mask & 1) == 0, "El modo fantasma desactiva la capa de vehículos")
	_check(vehicle.collision_mask & 2 != 0, "El modo fantasma conserva la colisión con el suelo")
	_check(vehicle.body_visual.transparency > 0.0, "El modo fantasma aplica transparencia visual")
	var blink_sample_a: float = vehicle.body_visual.transparency
	await _wait(0.1)
	var blink_sample_b: float = vehicle.body_visual.transparency
	_check(absf(blink_sample_a - blink_sample_b) > 0.1, "El modo fantasma parpadea alternando la transparencia")
	var health_ghost: float = vehicle.health
	vehicle.take_damage(80.0)
	_check(is_equal_approx(vehicle.health, health_ghost), "El modo fantasma es invulnerable al daño")

	await _wait(1.15)
	_check(not vehicle.is_ghost, "El modo fantasma termina tras 1 segundo")
	_check(vehicle.collision_layer == 1 and vehicle.collision_mask == 3, "Las capas de colisión se restauran")
	_check(is_zero_approx(vehicle.body_visual.transparency), "La transparencia visual se restaura")

	# 2) Respawn manual: R (Jugador 1) y P (Jugador 2)
	vehicle.reset_car(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.25, 0.0)))
	vehicle.is_player = true
	vehicle.manual_control_slot = 0
	vehicle.health = 55.0
	manager.safe_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(20.0, 0.25, 6.0))
	_set_physical_key(KEY_R, true)
	await physics_frame
	await physics_frame
	_set_physical_key(KEY_R, false)
	_check(vehicle.is_ghost, "R dispara la reaparición manual del Jugador 1")
	_check(
		Vector2(vehicle.global_position.x - 20.0, vehicle.global_position.z - 6.0).length() < 0.6,
		"La reaparición manual usa la posición segura"
	)
	_check(vehicle.linear_velocity.length() < 0.5 and vehicle.angular_velocity.length() < 0.5, "La reaparición reinicia velocidades")
	_check(is_equal_approx(vehicle.health, 55.0), "La reaparición manual no regenera la salud (Jugador 1)")

	vehicle.reset_car(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.25, 0.0)))
	vehicle.manual_control_slot = 1
	vehicle.health = 42.0
	manager.safe_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-20.0, 0.25, 6.0))
	_set_physical_key(KEY_P, true)
	await physics_frame
	await physics_frame
	_set_physical_key(KEY_P, false)
	_check(vehicle.is_ghost, "P dispara la reaparición manual del Jugador 2")
	_check(
		Vector2(vehicle.global_position.x + 20.0, vehicle.global_position.z - 6.0).length() < 0.6,
		"El Jugador 2 reaparece en su posición segura"
	)
	_check(is_equal_approx(vehicle.health, 42.0), "La reaparición manual no regenera la salud (Jugador 2)")

	# 3) Respawn automático por vuelco prolongado
	vehicle.reset_car(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.25, 0.0)))
	vehicle.is_player = false
	vehicle.anti_volcadura_activa = false
	vehicle.fuerza_estabilidad_balanceo = 0.0
	vehicle.amortiguacion_balanceo = 0.0
	vehicle.freeze = true
	vehicle.health = 33.0
	manager.safe_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(30.0, 0.25, 8.0))
	vehicle.global_transform = Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, 0.25, 0.0))
	_check(vehicle.global_transform.basis.y.dot(Vector3.UP) < 0.2, "El vehículo está volcado")
	await _wait(1.0)
	_check(not vehicle.is_ghost and vehicle.is_alive, "Antes de 1.5 s volcado no reaparece")
	await _wait(0.75)
	_check(vehicle.is_alive and vehicle.is_ghost, "Permanecer volcado más de 1.5 s dispara la reaparición")
	_check(
		Vector2(vehicle.global_position.x - 30.0, vehicle.global_position.z - 8.0).length() < 0.6,
		"El respawn por vuelco usa la posición segura"
	)
	_check(vehicle.global_transform.basis.y.dot(Vector3.UP) > 0.9, "El respawn por vuelco endereza el vehículo")
	_check(is_equal_approx(vehicle.health, vehicle.max_health), "El respawn automático por vuelco restaura la salud")

	vehicle.reset_car(Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
	vehicle.queue_free()
	manager.queue_free()
	await process_frame


func _test_car3d_respawn() -> void:
	var manager := FakeRespawnManager.new()
	root.add_child(manager)
	var car := (load("res://scenes/Car3D.tscn") as PackedScene).instantiate() as Car3D
	manager.add_child(car)
	await physics_frame
	await physics_frame

	_check(car.ghost_duration == 1.0, "Car3D mantiene 1 s de modo fantasma por defecto")
	_check(car.flip_respawn_delay == 1.5, "Car3D mantiene 1.5 s de umbral de vuelco")
	manager.safe_transform = Transform3D(Basis.IDENTITY, Vector3(10.0, 0.0, 5.0))
	car.take_damage(car.max_health)
	_check(not car.is_alive and car.is_respawning, "Car3D programa reaparición al agotar salud")
	await _wait(0.9)
	_check(car.is_alive and is_equal_approx(car.health, car.max_health), "Car3D restaura salud en la reaparición")
	_check(car.is_ghost, "Car3D activa modo fantasma tras reaparecer")
	_check(
		Vector2(car.global_position.x - 10.0, car.global_position.z - 5.0).length() < 0.8,
		"Car3D reaparece en la posición segura"
	)
	_check(car.ball.collision_layer == 0 and (car.ball.collision_mask & 1) == 0, "Car3D desactiva la colisión del Ball con vehículos")
	_check(car.ball.collision_mask & 2 != 0, "Car3D conserva la colisión del Ball con el suelo")
	_check(car.collision_area.collision_mask == 0 and not car.collision_area.monitoring, "Car3D desactiva el área de impacto durante el modo fantasma")
	_check(_max_transparency(car.sports_car) > 0.0, "Car3D aplica transparencia visual durante el modo fantasma")
	var health_ghost: float = car.health
	car.take_damage(60.0)
	_check(is_equal_approx(car.health, health_ghost), "Car3D es invulnerable durante el modo fantasma")
	await _wait(1.15)
	_check(not car.is_ghost, "El modo fantasma de Car3D termina tras 1 segundo")
	_check(car.ball.collision_layer == 1 and car.ball.collision_mask == 3, "Car3D restaura capas del Ball")
	_check(car.collision_area.collision_mask == 3 and car.collision_area.monitoring, "Car3D restaura el área de impacto")
	_check(is_zero_approx(_max_transparency(car.sports_car)), "Car3D restaura la transparencia visual")

	# Reaparición manual de Car3D: conserva la salud actual.
	car.is_player = true
	car.manual_control_slot = 0
	car.health = 40.0
	manager.safe_transform = Transform3D(Basis.IDENTITY, Vector3(14.0, 0.0, 5.0))
	_set_physical_key(KEY_R, true)
	await physics_frame
	await physics_frame
	_set_physical_key(KEY_R, false)
	_check(car.is_ghost and is_equal_approx(car.health, 40.0), "La reaparición manual de Car3D no regenera la salud")
	_check(
		Vector2(car.global_position.x - 14.0, car.global_position.z - 5.0).length() < 0.8,
		"Car3D reaparece manualmente en la posición segura"
	)

	car.queue_free()
	manager.queue_free()
	await process_frame


func _test_manager_safe_transforms() -> void:
	var track := Track3D.new()
	root.add_child(track)
	await process_frame
	var sim := SimulationManager3D.new()
	sim.track = track
	var vehicle := (load("res://scenes/vehicle_body_3d.tscn") as PackedScene).instantiate() as RaceVehicle3D
	root.add_child(vehicle)
	await physics_frame
	vehicle.current_checkpoint = 2
	var safe_track := sim.get_respawn_transform(vehicle)
	var cp: Vector3 = track.checkpoints[2]
	var tangente: Vector3 = track.checkpoint_tangents[2]
	var esperado := cp - tangente * 5.0
	esperado.y = 0.25
	_check(safe_track.origin.distance_to(esperado) < 0.05, "Copa entrega posición detrás del último checkpoint seguro")
	_check(track.is_on_track(safe_track.origin), "La posición de Copa queda sobre la pista")
	_check(safe_track.basis.z.normalized().dot(tangente.normalized()) > 0.99, "La orientación de RaceVehicle3D mira hacia delante en pista")

	var car := (load("res://scenes/Car3D.tscn") as PackedScene).instantiate() as Car3D
	root.add_child(car)
	await physics_frame
	car.current_checkpoint = 2
	var safe_car := sim.get_respawn_transform(car)
	_check(safe_car.basis.z.normalized().dot(tangente.normalized()) < -0.99, "La orientación de Car3D respeta su frente en -Z")

	# La autopista entrega un punto detrás del accidente en el carril más cercano.
	vehicle.global_position = Vector3(2.0, 0.25, -50.0)
	var hw := HighwayManager3D.new()
	var safe_hw := hw.get_respawn_transform(vehicle)
	_check(safe_hw.origin.z > vehicle.global_position.z, "Autopista entrega una posición detrás del accidente")
	_check(is_equal_approx(safe_hw.origin.y, 0.25), "La posición de Autopista queda a altura de pista")
	var nearest_lane := 99.0
	for lane in HighwayManager3D.LANE_CENTERS:
		if absf(lane - 2.0) < absf(nearest_lane - 2.0):
			nearest_lane = lane
	_check(is_equal_approx(safe_hw.origin.x, nearest_lane), "Autopista elige el carril más cercano al accidente")
	_check(safe_hw.basis.z.normalized().dot(Vector3.FORWARD) > 0.99, "La orientación de Autopista mira hacia el tráfico")

	vehicle.queue_free()
	car.queue_free()
	track.queue_free()
	await process_frame


func _test_cup_no_premature_finish() -> void:
	var config := RaceConfig.default_config()
	config.mode_id = "cup"
	var race := (load("res://scenes/Race3D.tscn") as PackedScene).instantiate() as SimulationManager3D
	race.race_config = config
	root.add_child(race)
	var start_ms := Time.get_ticks_msec()
	while race.match_state != race.MatchState.RACING and Time.get_ticks_msec() - start_ms < 8000:
		await process_frame
	_check(race.match_state == race.MatchState.RACING, "La Copa arranca en estado RACING")
	var player = race.get_player_car()
	_check(player != null, "La Copa tiene jugador local")
	if player != null:
		player.take_damage(player.max_health)
		_check(player.is_respawning, "El jugador de Copa programa reaparición al morir")
		await _wait(0.15)
		_check(
			race.match_state == race.MatchState.RACING and not race.hud_results_panel.visible,
			"La muerte temporal no termina ni muestra resultados en Copa"
		)
		await _wait(0.9)
		_check(
			race.match_state == race.MatchState.RACING and player.is_alive and player.is_ghost,
			"El jugador de Copa reaparece con fantasma y la carrera continúa"
		)
		_check(
			is_equal_approx(player.health, player.max_health),
			"La reaparición en Copa restaura la salud al 100%"
		)
	race.queue_free()
	await process_frame
	await process_frame
