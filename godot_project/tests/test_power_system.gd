extends SceneTree

var all_ok := true


func _initialize() -> void:
	call_deferred("_ejecutar")


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _ejecutar() -> void:
	var definition = load("res://resources/powers/oil_trap_power.tres")
	_check(definition != null, "El recurso de poder del aceite carga.")

	var track_scene := load(RaceConfig.default_config().get_track_scene()) as PackedScene
	_check(track_scene != null, "El circuito predeterminado carga.")
	if track_scene != null:
		var track := track_scene.instantiate() as Track3D
		root.add_child(track)
		await process_frame
		var track_pickups := track.find_children("OilPowerPickup_*", "PowerPickupBase", true, false)
		_check(track_pickups.size() == 2, "El circuito de carrera genera dos bidones sobre la pista.")
		for pickup in track_pickups:
			_check(pickup.get("pickup_logic_enabled") == true, "Cada generador del circuito permite recoger poderes.")
			_check(pickup.get_node("BaseVisualContainer").visible, "La base del generador queda visible en carrera.")
			_check(pickup.get_node("PickupAnchor").visible, "El bidón del generador queda visible en carrera.")
		track.queue_free()
		await process_frame

	var carrier_world := Node3D.new()
	carrier_world.name = "MundoPruebaPoderes"
	root.add_child(carrier_world)
	var carrier := Node3D.new()
	carrier.name = "VehiculoPrueba"
	carrier_world.add_child(carrier)
	await process_frame
	var power_system := VehiclePowerSystem.new()
	carrier.add_child(power_system)
	await process_frame

	_check(power_system.try_add_power("oil_trap"), "Se añade un poder identificado por ID.")
	_check(power_system.try_add_power(definition), "Se añade un segundo poder.")
	_check(not power_system.try_add_power("oil_trap"), "El inventario lleno rechaza poderes sin sobrescribir.")
	_check(power_system.get_power_count() == 2, "La capacidad máxima es de dos poderes.")
	_check(not power_system.has_free_slot(), "El inventario lleno no informa espacio libre.")
	_check(power_system.try_use_power(), "El primer poder se ejecuta.")
	_check(power_system.get_power_count() == 1, "El segundo poder permanece en la cola.")
	_check(power_system.try_use_power(), "El segundo poder se ejecuta desde el primer espacio.")
	_check(power_system.get_power_count() == 0, "La cola queda vacía después de usar ambos poderes.")
	var unsupported_definition := PowerDefinition.new()
	unsupported_definition.set_power_id("poder_no_registrado")
	_check(power_system.try_add_power(unsupported_definition), "Se guarda un poder para probar un fallo de ejecución.")
	_check(not power_system.try_use_power(), "El registro rechaza un poder sin comportamiento.")
	_check(
		power_system.get_power_count() == 1,
		"Un lanzamiento fallido conserva el poder en el Slot 1."
	)
	power_system.clear_powers()

	var pickup_scene := load(
		"res://scenes/Poderes/Base para poderes/power_pickup_base.tscn"
	) as PackedScene
	_check(pickup_scene != null, "La escena manual de la base universal carga.")
	if pickup_scene != null:
		var pickup = pickup_scene.instantiate()
		root.add_child(pickup)
		await process_frame
		_check(not pickup.get_pickup_logic_enabled(), "La lógica de recogida sigue inactiva.")
		_check(
			pickup.get_node("BaseVisualContainer").get_child_count() == 1,
			"Se conserva el modelo real de la base y no se añade un cilindro."
		)
		_check(
			pickup.get_node("PickupAnchor").get_child_count() == 0,
			"No se genera una esfera temporal sin modelo asignado."
		)

		var pickup_with_model = pickup_scene.instantiate()
		pickup_with_model.set_power_definition(definition)
		root.add_child(pickup_with_model)
		await process_frame
		var anchor := pickup_with_model.get_node("PickupAnchor")
		_check(anchor.get_child_count() == 1, "La escena de bidón se instancia desde PowerDefinition.")
		if anchor.get_child_count() == 1:
			var visual := anchor.get_child(0) as Node3D
			_check(visual != null, "El envoltorio visual es un Node3D.")
			if visual != null:
				_check(visual.scale.is_equal_approx(Vector3.ONE), "La raíz visual conserva escala unitaria.")
				var bidon := visual.get_node_or_null("Bidon") as Node3D
				_check(bidon != null, "La escena visual contiene el GLB del bidón.")
				if bidon != null:
					_check(
						bidon.scale.is_equal_approx(Vector3(0.2, 0.2, 0.2)),
						"El bidón usa escala uniforme 0.2."
					)

	var generator_scene := load(
		"res://scenes/Poderes/Generadores/oil_power_pickup.tscn"
	) as PackedScene
	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	_check(generator_scene != null, "La escena reutilizable del generador de aceite carga.")
	_check(vehicle_scene != null, "La escena del vehículo de prueba carga.")

	if generator_scene != null and vehicle_scene != null and definition != null:
		var world := Node3D.new()
		root.add_child(world)

		var ground := StaticBody3D.new()
		ground.collision_layer = 2
		ground.collision_mask = 1
		var ground_shape := CollisionShape3D.new()
		var ground_box := BoxShape3D.new()
		ground_box.size = Vector3(40.0, 1.0, 40.0)
		ground_shape.shape = ground_box
		ground_shape.position = Vector3(0.0, -0.5, 0.0)
		ground.add_child(ground_shape)
		world.add_child(ground)

		var vehicle := vehicle_scene.instantiate() as VehicleBody3D
		vehicle.is_player = false
		vehicle.is_frozen = true
		world.add_child(vehicle)
		vehicle.global_position = Vector3(0.0, 0.4, 0.0)
		await process_frame

		var generator_default := generator_scene.instantiate()
		_check(
			bool(generator_default.get("allow_ai_pickup")),
			"La base de aceite permite recoger a la IA por defecto."
		)
		generator_default.free()

		var generator := generator_scene.instantiate()
		generator.set("respawn_time", 0.15)
		generator.set("allow_ai_pickup", false)
		world.add_child(generator)
		generator.global_position = Vector3.ZERO
		await process_frame

		var pickup_area := generator.get_node("Area3D") as Area3D
		var pickup_anchor := generator.get_node("PickupAnchor") as Node3D
		var base_visual := generator.get_node("BaseVisualContainer") as Node3D
		var vehicle_power_system := vehicle.get_node("VehiclePowerSystem")
		var entered_bodies: Array[Node3D] = []
		pickup_area.body_entered.connect(
			func(body: Node3D) -> void:
				entered_bodies.append(body)
		)
		_check(pickup_area.collision_layer == 0, "El generador no crea colisión física sólida.")
		_check((vehicle.collision_layer & 1) != 0, "El vehículo está en la capa física 1.")
		_check(
			(pickup_area.collision_mask & 1) != 0,
			"El área detecta vehículos de la capa física 1."
		)
		_check(pickup_area.monitoring, "El generador preconfigurado activa la detección.")

		for _frame in range(5):
			await physics_frame
		_check(
			vehicle_power_system.get_power_count() == 0 and pickup_anchor.visible,
			"Una IA no recoge el poder mientras allow_ai_pickup está desactivado."
		)

		vehicle.is_player = true
		_check(vehicle.try_add_power(definition), "Se llena el primer espacio del vehículo.")
		_check(vehicle.try_add_power(definition), "Se llena el segundo espacio del vehículo.")
		vehicle.global_position = Vector3(10.0, 0.4, 0.0)
		for _frame in range(5):
			await physics_frame
		vehicle.global_position = Vector3(0.0, 0.4, 0.0)
		for _frame in range(5):
			await physics_frame
		_check(
			vehicle_power_system.get_power_count() == 2 and pickup_anchor.visible and pickup_area.monitoring,
			"El inventario lleno no consume ni desactiva el generador."
		)
		_check(entered_bodies.size() >= 2, "El área emite body_entered al entrar y volver a entrar.")

		vehicle_power_system.clear_powers()
		vehicle.global_position = Vector3(10.0, 0.4, 0.0)
		for _frame in range(5):
			await physics_frame
		vehicle.global_position = Vector3(0.0, 0.4, 0.0)

		var picked_up := false
		for _frame in range(60):
			await physics_frame
			if vehicle_power_system.get_power_count() == 1 and not pickup_anchor.visible:
				picked_up = true
				break
		_check(picked_up, "El contacto de física añade el poder y oculta solo PickupAnchor.")
		_check(base_visual.visible, "BaseVisualContainer permanece visible al recoger el poder.")
		# `monitoring` se desactiva de forma diferida tras el contacto físico.
		await process_frame
		_check(not pickup_area.monitoring, "El área se desactiva durante el respawn.")

		var respawned := false
		for _frame in range(60):
			await physics_frame
			if pickup_anchor.visible and pickup_area.monitoring:
				respawned = true
				break
		_check(respawned, "El generador reaparece y reactiva la detección tras el temporizador.")
		for _frame in range(5):
			await physics_frame
		_check(
			vehicle_power_system.get_power_count() == 1 and pickup_anchor.visible,
			"El vehículo detenido sobre la base no vuelve a recoger en bucle."
		)

		vehicle.global_position = Vector3(10.0, 0.4, 0.0)
		for _frame in range(5):
			await physics_frame
		vehicle.global_position = Vector3(0.0, 0.4, 0.0)
		var picked_up_again := false
		for _frame in range(60):
			await physics_frame
			if vehicle_power_system.get_power_count() == 2 and not pickup_anchor.visible:
				picked_up_again = true
				break
		_check(picked_up_again, "El generador permite recoger de nuevo tras salir y volver a entrar.")

	await _probar_entrada_real_de_poderes()

	print("POWER_SYSTEM_TEST_RESULT=%s" % ("PASS" if all_ok else "FAIL"))
	quit(0 if all_ok else 1)


func _probar_entrada_real_de_poderes() -> void:
	_check(InputMap.has_action("usar_poder_j1"), "InputMap define la acción usar_poder_j1.")
	_check(InputMap.has_action("usar_poder_j2"), "InputMap define la acción usar_poder_j2.")

	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	var definition = load("res://resources/powers/oil_trap_power.tres")
	if vehicle_scene == null or definition == null:
		_check(false, "La prueba de teclado carga el vehículo y la definición de poder.")
		return

	var world := Node3D.new()
	world.name = "MundoPruebaTeclasPoderes"
	root.add_child(world)

	var ground := StaticBody3D.new()
	ground.collision_layer = 2
	ground.collision_mask = 1
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(80.0, 1.0, 80.0)
	ground_shape.shape = ground_box
	ground_shape.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(ground_shape)
	world.add_child(ground)

	var player_1 := vehicle_scene.instantiate() as VehicleBody3D
	player_1.is_player = true
	player_1.manual_control_slot = 0
	player_1.is_frozen = true
	player_1.position = Vector3(0.0, 1.0, 0.0)
	world.add_child(player_1)

	var player_2 := vehicle_scene.instantiate() as VehicleBody3D
	player_2.is_player = true
	player_2.manual_control_slot = 1
	player_2.is_frozen = true
	player_2.position = Vector3(15.0, 1.0, 0.0)
	world.add_child(player_2)
	await process_frame
	await physics_frame

	var system_1 := player_1.get_node("VehiclePowerSystem")
	var system_2 := player_2.get_node("VehiclePowerSystem")
	_check(system_1.try_add_power(definition), "J1 comienza con un poder en Slot 1.")
	_check(system_1.try_add_power(definition), "J1 comienza con otro poder en Slot 2.")
	_check(system_2.try_add_power(definition), "J2 comienza con un poder en Slot 1.")

	var press_e := InputEventKey.new()
	press_e.keycode = KEY_E
	press_e.physical_keycode = KEY_E
	press_e.pressed = true
	Input.parse_input_event(press_e)
	Input.flush_buffered_events()
	await process_frame
	await physics_frame
	var remaining_j1_power = system_1.get_power_in_slot(0)
	_check(
		system_1.get_power_count() == 1
		and remaining_j1_power != null
		and remaining_j1_power.get_power_id() == &"oil_trap"
		and system_2.get_power_count() == 1,
		"E lanza Slot 1 de J1, pasa Slot 2 a Slot 1 y no consume el inventario de J2."
	)
	_check(
		_count_oil_traps(world) == 1,
		"E añade oil_trap.tscn al mundo 3D compartido."
	)
	if _count_oil_traps(world) == 1:
		var trap := _get_oil_trap(world)
		_check(trap.visible, "La trampa lanzada por J1 queda visible.")
		_check(
			trap.global_position.z < player_1.global_position.z,
			"La trampa de J1 aparece detrás del vehículo."
		)
		_check(
			is_equal_approx(trap.global_position.y, 0.005),
			"La trampa de J1 queda alineada con el asfalto."
		)
	_check(not player_1.is_under_oil_effect(), "El emisor conserva inmunidad a su propia trampa.")
	var trap_from_j1 := _get_oil_trap(world)
	if trap_from_j1 != null:
		player_2.global_position = Vector3(
			trap_from_j1.global_position.x,
			0.4,
			trap_from_j1.global_position.z
		)
		var second_player_hit := false
		for _frame in range(30):
			await physics_frame
			if player_2.is_under_oil_effect():
				second_player_hit = true
				break
		_check(second_player_hit, "El charco lanzado por J1 afecta al otro vehículo al pisarlo.")
	player_2.clear_oil_effect()
	player_2.global_position = Vector3(15.0, 1.0, 0.0)
	var release_e := InputEventKey.new()
	release_e.keycode = KEY_E
	release_e.physical_keycode = KEY_E
	Input.parse_input_event(release_e)
	Input.flush_buffered_events()
	await process_frame

	var press_k := InputEventKey.new()
	press_k.keycode = KEY_K
	press_k.physical_keycode = KEY_K
	press_k.pressed = true
	Input.parse_input_event(press_k)
	Input.flush_buffered_events()
	await process_frame
	await physics_frame
	_check(
		system_1.get_power_count() == 1 and system_2.get_power_count() == 0,
		"K lanza el poder de J2 sin consumir el poder restante de J1."
	)
	_check(
		_count_oil_traps(world) == 2,
		"K añade la segunda oil_trap.tscn al mundo 3D compartido."
	)
	if _count_oil_traps(world) == 2:
		var trap := _get_oil_trap(world, 1)
		_check(trap.visible, "La trampa lanzada por J2 queda visible.")
		_check(
			trap.global_position.z < player_2.global_position.z,
			"La trampa de J2 aparece detrás del vehículo."
		)
		_check(
			is_equal_approx(trap.global_position.y, 0.005),
			"La trampa de J2 queda alineada con el asfalto."
		)
	_check(not player_2.is_under_oil_effect(), "J2 conserva inmunidad a su propia trampa.")

	var release_k := InputEventKey.new()
	release_k.keycode = KEY_K
	release_k.physical_keycode = KEY_K
	Input.parse_input_event(release_k)
	Input.flush_buffered_events()
	world.queue_free()
	await process_frame


func _count_oil_traps(world: Node3D) -> int:
	var count := 0
	for child in world.get_children():
		if child.get_class() == "OilTrap":
			count += 1
	return count


func _get_oil_trap(world: Node3D, trap_index: int = 0) -> Node3D:
	var current_index := 0
	for child in world.get_children():
		if child.get_class() == "OilTrap":
			if current_index == trap_index:
				return child as Node3D
			current_index += 1
	return null
