extends SceneTree

# Verificación headless del audio de los vehículos:
# - El motor (AudioStreamPlayer) sólo suena para el jugador, en bucle y con
#   pitch/volumen que suben con aceleración, velocidad y turbo.
# - El impacto (AudioStreamPlayer3D) se dispara en colisiones físicas reales
#   tanto en RaceVehicle3D (VehicleBody3D) como en Car3D.
# - Ambos vehículos conservan el nodo AudioVehiculo3D en su escena.

var all_ok := true


func _initialize() -> void:
	print("VEHICLE_AUDIO_BEGIN")
	call_deferred("_run_tests")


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


func _run_tests() -> void:
	await _test_audio_unitario()
	await _test_vehicle_body_audio()
	await _test_car3d_audio()
	print("VEHICLE_AUDIO_RESULT=", all_ok)
	print("VEHICLE_AUDIO_END")
	quit(0 if all_ok else 1)


func _test_audio_unitario() -> void:
	var script_audio := load("res://scripts/audio/AudioVehiculo3D.gd")
	_check(script_audio != null, "Carga el script AudioVehiculo3D.gd")
	var audio = script_audio.new()
	root.add_child(audio)
	await process_frame

	_check(audio.reproductor_motor is AudioStreamPlayer, "El motor usa AudioStreamPlayer")
	_check(audio.reproductor_impacto is AudioStreamPlayer3D, "El impacto usa AudioStreamPlayer3D posicional")
	_check(audio.reproductor_impacto.max_distance > 0.0 and audio.reproductor_impacto.unit_size > 0.0, "El impacto 3D tiene atenuación por distancia configurada")
	var stream_motor: AudioStreamWAV = audio.reproductor_motor.stream as AudioStreamWAV
	_check(stream_motor != null and stream_motor.loop_mode == AudioStreamWAV.LOOP_FORWARD, "El bucle de motor está en modo LOOP_FORWARD")
	_check(stream_motor != null and stream_motor.loop_end > 0 and stream_motor.loop_begin == 0, "El bucle de motor abarca todo el WAV")
	_check(audio.reproductor_impacto.stream is AudioStream, "El impacto tiene un AudioStream cargado")

	# Aceleración + velocidad (sin turbo) frente a ralentí
	for i in 120:
		audio.actualizar_motor(1.0 / 60.0, true, true, false, 0.5, 0.5, false)
	_check(audio.motor_sonando(), "El motor del jugador arranca y sigue sonando")
	var pitch_base: float = audio.reproductor_motor.pitch_scale
	var volumen_base: float = audio.reproductor_motor.volume_db
	for i in 120:
		audio.actualizar_motor(1.0 / 60.0, true, true, false, 1.0, 1.0, false)
	_check(audio.reproductor_motor.pitch_scale > pitch_base + 0.15, "Pitch sube con aceleración y velocidad (%.2f -> %.2f)" % [pitch_base, audio.reproductor_motor.pitch_scale])
	_check(audio.reproductor_motor.volume_db > volumen_base + 2.0, "Volumen sube con aceleración y velocidad (%.1f dB -> %.1f dB)" % [volumen_base, audio.reproductor_motor.volume_db])
	var pitch_sin_turbo: float = audio.reproductor_motor.pitch_scale
	var volumen_sin_turbo: float = audio.reproductor_motor.volume_db

	# Turbo sobre las mismas condiciones de velocidad/aceleración
	for i in 120:
		audio.actualizar_motor(1.0 / 60.0, true, true, false, 1.0, 1.0, true)
	_check(audio.reproductor_motor.pitch_scale > pitch_sin_turbo + 0.15, "El turbo sube el pitch del motor (%.2f -> %.2f)" % [pitch_sin_turbo, audio.reproductor_motor.pitch_scale])
	_check(audio.reproductor_motor.volume_db > volumen_sin_turbo + 1.5, "El turbo sube el volumen del motor (%.1f dB -> %.1f dB)" % [volumen_sin_turbo, audio.reproductor_motor.volume_db])

	# Congelado (cuenta regresiva): ralentí bajo
	audio.actualizar_motor(1.0, true, true, true, 1.0, 1.0, true)
	_check(audio.reproductor_motor.pitch_scale < pitch_sin_turbo and audio.reproductor_motor.volume_db < volumen_sin_turbo, "Congelado deja el motor en ralentí suave")

	# No jugador y destruido no reproducen motor
	audio.actualizar_motor(1.0 / 60.0, false, true, false, 0.5, 0.5, false)
	_check(not audio.motor_sonando(), "Un vehículo IA no reproduce el bucle de motor")
	for i in 60:
		audio.actualizar_motor(1.0 / 60.0, true, true, false, 0.5, 0.5, false)
	_check(audio.motor_sonando(), "El motor vuelve a sonar al reactivarse el jugador")
	audio.actualizar_motor(1.0 / 60.0, true, false, false, 0.5, 0.5, false)
	_check(not audio.motor_sonando(), "Un vehículo destruido detiene el motor")

	# Impacto: se reproduce y modula volumen con la intensidad
	audio.reproducir_impacto(1.0)
	_check(audio.reproductor_impacto.playing, "El impacto 3D se reproduce")
	var volumen_fuerte: float = audio.reproductor_impacto.volume_db
	audio.reproductor_impacto.stop()
	audio.reproducir_impacto(0.0)
	_check(audio.reproductor_impacto.playing, "El impacto 3D se reproduce con intensidad mínima")
	_check(audio.reproductor_impacto.volume_db < volumen_fuerte, "La intensidad del impacto reduce su volumen")
	audio.queue_free()
	await process_frame


func _test_vehicle_body_audio() -> void:
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	ground_shape.shape = box
	ground_shape.position.y = -0.5
	ground.add_child(ground_shape)
	root.add_child(ground)

	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	_check(vehicle_scene != null, "Carga vehicle_body_3d.tscn")
	var vehicle := vehicle_scene.instantiate() as RaceVehicle3D
	vehicle.is_player = true
	root.add_child(vehicle)
	await _settle_vehicle(vehicle)

	var audio: Node = vehicle.get_node_or_null("AudioVehiculo3D")
	_check(audio != null, "vehicle_body_3d.tscn incluye AudioVehiculo3D")
	if audio == null:
		vehicle.queue_free()
		ground.queue_free()
		return
	var motor: AudioStreamPlayer = audio.reproductor_motor
	var impacto: AudioStreamPlayer3D = audio.reproductor_impacto
	_check(motor.playing, "El motor del RaceVehicle3D jugador suena en cuanto arranca la física")
	var pitch_ralenti: float = motor.pitch_scale
	var volumen_ralenti: float = motor.volume_db

	_set_physical_key(KEY_W, true)
	for i in 45:
		await physics_frame
	var pitch_marcha: float = motor.pitch_scale
	var volumen_marcha: float = motor.volume_db
	_check(motor.playing, "El motor sigue sonando mientras se acelera")
	_check(pitch_marcha > pitch_ralenti, "Acelerar en pista sube el pitch del motor (%.2f -> %.2f)" % [pitch_ralenti, pitch_marcha])
	_check(volumen_marcha > volumen_ralenti, "Acelerar en pista sube el volumen del motor (%.1f -> %.1f dB)" % [volumen_ralenti, volumen_marcha])

	_set_physical_key(KEY_SHIFT, true)
	for i in 20:
		await physics_frame
	_check(vehicle.turbo_active, "El turbo se activa con Shift")
	_check(motor.pitch_scale > pitch_marcha and motor.volume_db > volumen_marcha, "El turbo sube pitch y volumen del motor en pista")
	_set_physical_key(KEY_SHIFT, false)
	_set_physical_key(KEY_W, false)

	# Impacto físico real contra una barrera con perfil de interacción
	var barrier_scene := load("res://scenes/obstacles/barrera_concreto.tscn") as PackedScene
	var barrier := barrier_scene.instantiate()
	barrier.position = Vector3(100.0, 0.0, 100.0)
	root.add_child(barrier)
	var health_before: float = vehicle.health
	vehicle._previous_linear_velocity = Vector3(20.0, 0.0, 0.0)
	vehicle._on_body_entered(barrier)
	_check(vehicle.health < health_before, "El impacto contra la barrera sigue causando daño")
	_check(impacto.playing, "El impacto del RaceVehicle3D reproduce el AudioStreamPlayer3D")
	_check(vehicle.is_ancestor_of(impacto), "El reproductor de impacto pertenece al árbol del vehículo")
	_check(impacto.global_position.distance_to(vehicle.global_position) < 2.0, "El reproductor de impacto está posicionado en el vehículo (vehículo=%s impacto=%s)" % [str(vehicle.global_position), str(impacto.global_position)])

	# Vehículo IA: sin motor, pero con impacto posicional
	var ai := vehicle_scene.instantiate() as RaceVehicle3D
	ai.is_player = false
	root.add_child(ai)
	await _settle_vehicle(ai)
	var audio_ai: Node = ai.get_node_or_null("AudioVehiculo3D")
	_check(audio_ai != null, "El RaceVehicle3D IA también incluye AudioVehiculo3D")
	if audio_ai != null:
		_check(not audio_ai.reproductor_motor.playing, "La IA no reproduce el bucle de motor")
		ai._previous_linear_velocity = Vector3(20.0, 0.0, 0.0)
		ai._on_body_entered(barrier)
		_check(audio_ai.reproductor_impacto.playing, "La IA reproduce el impacto 3D en sus colisiones")
		_check(audio_ai.reproductor_impacto is AudioStreamPlayer3D, "El impacto de la IA es posicional 3D")

	# Muerte y reinicio del jugador
	vehicle.die()
	_check(not motor.playing, "Al destruir el vehículo se detiene el motor")
	vehicle.reset_car(Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
	_check(not motor.playing, "Reiniciar deja el motor detenido hasta el siguiente tick")
	await physics_frame
	await physics_frame
	_check(motor.playing, "Tras reiniciar el motor vuelve a sonar")

	vehicle.queue_free()
	ai.queue_free()
	barrier.queue_free()
	ground.queue_free()
	await process_frame


func _test_car3d_audio() -> void:
	var car_scene := load("res://scenes/Car3D.tscn") as PackedScene
	_check(car_scene != null, "Carga Car3D.tscn")
	var car := car_scene.instantiate() as Car3D
	car.is_player = true
	root.add_child(car)
	await physics_frame
	await physics_frame

	var audio: Node = car.get_node_or_null("AudioVehiculo3D")
	_check(audio != null, "Car3D.tscn incluye AudioVehiculo3D")
	if audio == null:
		car.queue_free()
		return
	_check(audio.reproductor_motor is AudioStreamPlayer, "Car3D usa AudioStreamPlayer para el motor")
	_check(audio.reproductor_impacto is AudioStreamPlayer3D, "Car3D usa AudioStreamPlayer3D para el impacto")
	_check(audio.reproductor_motor.playing, "El motor del Car3D jugador arranca con la física")

	# Impacto genérico contra muro/obstáculo con daño
	var obstacle := StaticBody3D.new()
	obstacle.add_to_group("damage_obstacle")
	root.add_child(obstacle)
	await process_frame
	car.ball.linear_velocity = Vector3(20.0, 0.0, 0.0)
	car.register_body_impact(obstacle)
	_check(audio.reproductor_impacto.playing, "Car3D reproduce el impacto 3D al chocar con un obstáculo")

	# Impacto resuelto por VehicleImpactController (perfil de interacción)
	audio.reproductor_impacto.stop()
	var profile_vehicle := car_scene.instantiate() as Car3D
	profile_vehicle.position = Vector3(50.0, 0.0, 50.0)
	root.add_child(profile_vehicle)
	await physics_frame
	car.impact_controller.damage_cooldowns.clear()
	car.impact_controller.previous_ball_velocity = Vector3(20.0, 0.0, 0.0)
	car.impact_controller._on_ball_body_entered(profile_vehicle.ball)
	_check(audio.reproductor_impacto.playing, "VehicleImpactController dispara el impacto 3D del Car3D")

	car.die()
	_check(not audio.reproductor_motor.playing, "Car3D destruido detiene el motor")
	car.queue_free()
	profile_vehicle.queue_free()
	obstacle.queue_free()
	await process_frame


func _settle_vehicle(vehicle: RaceVehicle3D) -> void:
	for i in 8:
		await physics_frame
