extends SceneTree

var all_ok := true


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _run() -> void:
	await process_frame
	_test_resources()
	await _test_cup()
	await _test_highway()
	await _test_test_world_vehicles()
	print("FREEZE_POWER_RESULT=%s" % ("PASS" if all_ok else "FAIL"))
	quit(0 if all_ok else 1)


func _test_resources() -> void:
	print("-- Recurso y escena de recogida --")
	var definition := load("res://resources/powers/freeze_power.tres") as PowerDefinition
	_check(definition != null, "El recurso de congelación carga como PowerDefinition")
	if definition == null:
		return
	_check(definition.get_power_id() == &"freeze_effect", "El poder usa el identificador freeze_effect")
	_check(is_equal_approx(float(definition.get("effect_duration")), 2.0), "El recurso configura 2 segundos de congelación")
	_check(definition.get_hud_icon() != null, "El recurso incluye un icono temporal")
	_check(definition.get_pickup_model_scene() != null, "El recurso incluye un cubo visual")
	var pickup_scene := load("res://scenes/Poderes/Generadores/freeze_power_pickup.tscn") as PackedScene
	_check(pickup_scene != null, "La escena generadora de congelación carga")
	if pickup_scene == null:
		return
	var pickup := pickup_scene.instantiate() as PowerPickupBase
	_check(pickup != null, "La escena genera una base de poder")
	if pickup == null:
		return
	var pickup_definition := pickup.get_power_definition()
	_check(
		pickup_definition != null and pickup_definition.get_power_id() == &"freeze_effect",
		"La base entrega el poder de congelación"
	)
	_check(not bool(pickup.get("allow_ai_pickup")), "La base de congelación no puede ser recogida por IA")
	pickup.free()


func _test_cup() -> void:
	print("-- Copa: congelar al rival inmediatamente anterior --")
	var config := RaceConfig.default_config()
	config.mode_id = "cup"
	config.local_player_count = 1
	var manager := load("res://scenes/Race3D.tscn").instantiate() as SimulationManager3D
	manager.race_config = config
	root.add_child(manager)
	await process_frame
	await process_frame

	manager.match_state = SimulationManager3D.MatchState.RACING
	var source: RaceVehicle3D = null
	for car in manager.cars:
		car.is_frozen = false
		car.is_alive = true
		car.is_respawning = false
		car.is_ghost = false
		car.race_finished = false
		car.race_progress = 0.1
		if car.is_player:
			source = car
	if source == null or manager.cars.size() < 2:
		_check(false, "La Copa crea jugador y rivales para probar el poder")
		manager.queue_free()
		await process_frame
		return

	var target := manager.cars[1]
	target.race_progress = 0.3
	source.race_progress = 0.2
	var definition := load("res://resources/powers/freeze_power.tres") as PowerDefinition
	if definition == null:
		_check(false, "El recurso de congelación se carga en la Copa")
		manager.queue_free()
		await process_frame
		return
	var duration := float(definition.get("effect_duration"))
	_check(source.try_add_power(definition), "El jugador añade el recurso de congelación al inventario")
	var press := InputEventKey.new()
	press.keycode = KEY_E
	press.physical_keycode = KEY_E
	press.pressed = true
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	_check(
		source.is_player
		and source.manual_control_slot == LocalPlayerControls3D.PlayerSlot.JUGADOR_1,
		"El auto de Copa conserva el perfil de control del Jugador 1"
	)
	_check(Input.is_physical_key_pressed(KEY_E), "La prueba registra la tecla física E")
	source._update_power_input(true)
	await physics_frame
	var release := InputEventKey.new()
	release.keycode = KEY_E
	release.physical_keycode = KEY_E
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	_check(source.get_power_count() == 0, "La tecla física E activa y consume el poder")
	_check(target.is_frozen, "La Copa congela al rival inmediatamente delante en clasificación")
	target._update_temporary_freeze(duration)
	_check(not target.is_frozen, "El vehículo se descongela al agotarse la duración")

	source.race_progress = 1.0
	for car in manager.cars:
		if car != source:
			car.race_progress = 0.1
	_check(source.try_add_power(definition), "El jugador conserva otro poder para probar la falta de objetivo")
	_check(not source.try_use_power(), "La Copa no consume el poder si el jugador va en cabeza")
	_check(source.get_power_count() == 1, "El poder permanece en el inventario si no hay rival delante")
	source.clear_powers()
	manager.queue_free()
	await process_frame
	await process_frame


func _test_highway() -> void:
	print("-- Autopista: congelar al jugador local que va delante --")
	var config := RaceConfig.default_config()
	config.mode_id = "endless"
	config.local_player_count = 2
	var manager := load("res://scenes/Highway3D.tscn").instantiate() as HighwayManager3D
	manager.race_config = config
	root.add_child(manager)
	await process_frame
	await process_frame

	manager.state = HighwayManager3D.State.RUNNING
	var source := manager.player_car
	var target := manager.second_player_car
	if not is_instance_valid(source) or not is_instance_valid(target):
		_check(false, "La Autopista 2P crea ambos jugadores")
		manager.queue_free()
		await process_frame
		return
	source.is_frozen = false
	target.is_frozen = false
	source.is_alive = true
	target.is_alive = true
	source.is_respawning = false
	target.is_respawning = false
	source.is_ghost = false
	target.is_ghost = false
	source.race_finished = false
	target.race_finished = false
	source.global_position.z = 0.0
	target.global_position.z = -20.0

	var definition := load("res://resources/powers/freeze_power.tres") as PowerDefinition
	if definition == null:
		_check(false, "El recurso de congelación se carga en Autopista")
		manager.queue_free()
		await process_frame
		return
	var duration := float(definition.get("effect_duration"))
	_check(source.try_add_power(definition), "Jugador 1 añade congelación al inventario")
	_check(source.try_use_power(), "El poder se consume al encontrar otro jugador delante")
	_check(target.is_frozen, "La Autopista congela al jugador local más cercano por delante")
	var overlay := manager.get_tree().get_first_node_in_group("freeze_overlay")
	_check(
		overlay != null
		and bool(overlay.call("is_freeze_visible_for_slot", 1))
		and not bool(overlay.call("is_freeze_visible_for_slot", 0)),
		"El efecto visual sólo aparece en el viewport del Jugador 2 afectado"
	)
	if overlay != null:
		var alpha := float(overlay.call("get_freeze_alpha_for_slot", 1))
		_check(alpha > 0.0 and alpha <= 0.20, "El degradado azul mantiene una opacidad máxima tenue")
	target._update_temporary_freeze(duration)
	_check(not target.is_frozen, "La Autopista libera al jugador al terminar el efecto")
	_check(
		overlay != null and not bool(overlay.call("is_freeze_visible_for_slot", 1)),
		"El overlay se oculta al terminar el congelamiento"
	)

	source.global_position.z = -30.0
	target.global_position.z = 0.0
	var ai := manager.ai_cars[0]
	ai.is_frozen = false
	ai.is_alive = true
	ai.global_position.z = -50.0
	_check(not manager.execute_freeze_power(source, duration), "El poder no afecta a jugadores que van detrás ni a IA")
	_check(not ai.is_frozen, "La Autopista excluye el tráfico IA del objetivo")

	_check(target.try_add_power(definition), "Jugador 2 añade congelación al inventario")
	_check(manager.execute_freeze_power(target, duration), "Jugador 2 puede activar congelación contra J1")
	_check(
		overlay != null
		and bool(overlay.call("is_freeze_visible_for_slot", 0))
		and not bool(overlay.call("is_freeze_visible_for_slot", 1)),
		"El efecto visual cambia al viewport del Jugador 1 cuando él es afectado"
	)
	manager.queue_free()
	await process_frame
	await process_frame


func _test_test_world_vehicles() -> void:
	print("-- Mundo de pruebas: congelación con RaceVehicle3D --")
	var world := load("res://scenes/TestWorld3D.tscn").instantiate() as Node3D
	root.add_child(world)
	await process_frame
	await process_frame
	world.call("_on_vehicle_selected", 0)
	world.call("_set_player_count", 2)
	await process_frame
	await process_frame

	var source := world.get("car") as RaceVehicle3D
	var target := world.get("second_car") as RaceVehicle3D
	if not is_instance_valid(source) or not is_instance_valid(target):
		_check(false, "TestWorld3D crea dos instancias de RaceVehicle3D")
		world.queue_free()
		await process_frame
		return
	source.is_frozen = false
	target.is_frozen = false
	var definition := load("res://resources/powers/freeze_power.tres") as PowerDefinition
	if definition == null:
		_check(false, "El recurso de congelación se carga en TestWorld3D")
		world.queue_free()
		await process_frame
		return
	var duration := float(definition.get("effect_duration"))
	_check(source.try_add_power(definition), "RaceVehicle3D añade congelación al inventario")
	_check(source.try_use_power(), "RaceVehicle3D ejecuta el poder contra el segundo jugador")
	_check(target.is_frozen, "RaceVehicle3D aplica el efecto al vehículo rival")
	var overlay := world.get_tree().get_first_node_in_group("freeze_overlay")
	_check(
		overlay != null
		and bool(overlay.call("is_freeze_visible_for_slot", 1))
		and not bool(overlay.call("is_freeze_visible_for_slot", 0)),
		"TestWorld3D limita el degradado a la mitad del vehículo afectado"
	)
	target._update_temporary_freeze(duration)
	_check(not target.is_frozen, "RaceVehicle3D termina el efecto al vencer la duración")
	world.queue_free()
	await process_frame
	await process_frame
