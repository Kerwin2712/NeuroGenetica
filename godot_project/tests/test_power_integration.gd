extends SceneTree

# Integración del sistema de poderes:
# - Bases de aceite y congelación en Copa (Race3D) y Autopista (Highway3D).
# - La Autopista ya no genera charcos de aceite automáticos en sus oleadas.
# - Recogida física por jugador y por IA, inventario y HUD 1P.
# - El input nativo queda desactivado; cada vehículo atiende sus teclas por ranura.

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
	await process_frame
	await _probar_copa()
	await _probar_autopista()
	await _probar_vehiculos()
	print("POWER_INTEGRATION_RESULT=%s" % ("PASS" if all_ok else "FAIL"))
	quit(0 if all_ok else 1)


func _probar_copa() -> void:
	print("-- Copa: bases de poderes en el circuito --")
	var config := RaceConfig.default_config()
	config.mode_id = "cup"
	config.local_player_count = 1
	var carrera := load("res://scenes/Race3D.tscn").instantiate() as SimulationManager3D
	carrera.race_config = config
	root.add_child(carrera)
	await process_frame
	await process_frame

	_check(carrera.power_bases_root != null, "La Copa crea el contenedor de bases de poderes")
	if carrera.power_bases_root == null:
		carrera.queue_free()
		await process_frame
		return

	var bases := carrera.power_bases_root.get_children()
	_check(bases.size() == SimulationManager3D.POWER_BASE_PLACEMENTS.size(), "La Copa coloca todas las bases previstas (real=%d)" % bases.size())
	var todas_validas := true
	var todas_en_pista := true
	var hay_aceite := false
	var hay_congelacion := false
	for base_variant in bases:
		var base := base_variant as Node3D
		if base == null or not base.is_in_group("power_pickups"):
			todas_validas = false
			continue
		if not bool(base.get("pickup_logic_enabled")):
			todas_validas = false
		var definition: PowerDefinition = base.get_power_definition()
		if definition == null:
			todas_validas = false
		elif definition.get_power_id() == &"oil_trap":
			hay_aceite = true
			if not bool(base.get("allow_ai_pickup")):
				todas_validas = false
		elif definition.get_power_id() == &"freeze_effect":
			hay_congelacion = true
			if bool(base.get("allow_ai_pickup")):
				todas_validas = false
		else:
			todas_validas = false
		var punto: Vector3 = base.global_position
		var min_dist := INF
		if carrera.track != null:
			for cp in carrera.track.centerline_points:
				var d := Vector2(cp.x - punto.x, cp.z - punto.z).length()
				min_dist = minf(min_dist, d)
			if min_dist > carrera.track.track_width * 0.5 + 0.5:
				todas_en_pista = false
	_check(
		todas_validas and hay_aceite and hay_congelacion,
		"La Copa mezcla bases de aceite (recogibles por IA) y congelación (solo jugadores)"
	)
	_check(todas_en_pista, "Todas las bases de Copa quedan dentro del ancho de pista")

	# Reintentar una ronda debe reconstruir las bases desde cero.
	carrera._rebuild_power_bases()
	await process_frame
	_check(
		carrera.power_bases_root.get_child_count() == SimulationManager3D.POWER_BASE_PLACEMENTS.size(),
		"Reconstruir las bases de Copa mantiene la cantidad configurada"
	)
	carrera.queue_free()
	await process_frame
	await process_frame


func _probar_autopista() -> void:
	print("-- Autopista: bases reciclables, sin aceite automático y HUD --")
	var config := RaceConfig.default_config()
	config.mode_id = "endless"
	config.local_player_count = 1
	var autopista := load("res://scenes/Highway3D.tscn").instantiate() as HighwayManager3D
	autopista.race_config = config
	root.add_child(autopista)
	await process_frame
	await process_frame

	# Mantener el conteo inicial congelado para probar la recogida con física real
	# sin que el gestor recicle elementos por el avance del tiempo.
	autopista.countdown_time = 9999.0

	_check(autopista.active_power_pickups.size() >= 1, "La Autopista genera bases de poderes por delante")
	var base_valida := true
	var hay_aceite := false
	var hay_congelacion := false
	for pickup in autopista.active_power_pickups:
		if not is_instance_valid(pickup) or not pickup.is_in_group("power_pickups"):
			base_valida = false
		if bool(pickup.get("pickup_logic_enabled")) == false:
			base_valida = false
		var definition: PowerDefinition = pickup.get_power_definition()
		if definition == null:
			base_valida = false
		elif definition.get_power_id() == &"oil_trap":
			hay_aceite = true
			if not bool(pickup.get("allow_ai_pickup")):
				base_valida = false
		elif definition.get_power_id() == &"freeze_effect":
			hay_congelacion = true
			if bool(pickup.get("allow_ai_pickup")):
				base_valida = false
		else:
			base_valida = false
	_check(
		base_valida and hay_aceite and hay_congelacion,
		"Las bases de Autopista mezclan aceite y congelación con permisos de recogida correctos"
	)

	# 1) Ninguna oleada automática debe crear OilTrap.
	var hay_aceite_automatico := false
	for obs in autopista.active_obstacles:
		if is_instance_valid(obs) and obs.get_class() == "OilTrap":
			hay_aceite_automatico = true
	for i in range(60):
		autopista._spawn_obstacle_wave(-1200.0 - float(i) * 26.0)
	for obs in autopista.active_obstacles:
		if is_instance_valid(obs) and obs.get_class() == "OilTrap":
			hay_aceite_automatico = true
	_check(not hay_aceite_automatico, "Las oleadas de Autopista no generan trampas de aceite automáticas")

	# 2) Recogida física por parte del jugador.
	var player := autopista.player_car
	var base_jugador: Node3D = autopista.active_power_pickups[0]
	var pos_base := base_jugador.global_position
	player.is_frozen = false
	player.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(pos_base.x, 0.25, pos_base.z))
	player.linear_velocity = Vector3.ZERO
	var recogio_jugador := false
	for _i in range(45):
		await physics_frame
		if player.get_power_count() > 0:
			recogio_jugador = true
			break
	_check(recogio_jugador, "El jugador recoge el bidón al pasar sobre una base")

	# 3) Recogida física por parte de una IA (allow_ai_pickup = true).
	var recogio_ia := false
	if not autopista.ai_cars.is_empty() and autopista.active_power_pickups.size() >= 2:
		var base_ia: Node3D = null
		for pickup in autopista.active_power_pickups:
			if (
				pickup != base_jugador
				and is_instance_valid(pickup)
				and bool(pickup.get("allow_ai_pickup"))
			):
				var anchor := pickup.get_node_or_null("PickupAnchor")
				if anchor != null and anchor.visible:
					base_ia = pickup
					break
		if base_ia == null:
			autopista._spawn_power_pickup(-350.0)
			for pickup in autopista.active_power_pickups:
				if (
					pickup != base_jugador
					and is_instance_valid(pickup)
					and bool(pickup.get("allow_ai_pickup"))
				):
					base_ia = pickup
					break
		if base_ia != null:
			var ai := autopista.ai_cars[0]
			ai.is_frozen = false
			ai.is_alive = true
			var p_ia := base_ia.global_position
			ai.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(p_ia.x, 0.25, p_ia.z))
			ai.linear_velocity = Vector3.ZERO
			for _i in range(45):
				await physics_frame
				if ai.get_power_count() > 0:
					recogio_ia = true
					break
	_check(recogio_ia, "Un auto IA recoge el bidón de una base de Autopista")

	# 4) El HUD 1P informa del estado del inventario de poderes.
	player.try_add_power("oil_trap")
	autopista._update_hud()
	var etiqueta := autopista.get_node_or_null("CanvasLayer/HUD/RightPanel/VBox/PowerLabel") as Label
	_check(etiqueta != null and etiqueta.text.contains("Poder listo") and etiqueta.text.contains("Espacio / E"), "El HUD 1P indica poder listo y la tecla J1")
	player.clear_powers()
	autopista._update_hud()
	_check(etiqueta != null and etiqueta.text.contains("Sin poder"), "El HUD 1P indica cuando no hay poderes")

	autopista.queue_free()
	await process_frame
	await process_frame


func _probar_vehiculos() -> void:
	print("-- Vehículos individuales: inventario, input desactivado y reinicio --")
	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	var arena := Node3D.new()
	arena.name = "ArenaPoderes"
	root.add_child(arena)
	await process_frame

	var j1 := vehicle_scene.instantiate() as RaceVehicle3D
	j1.is_player = true
	j1.manual_control_slot = 0
	j1.is_frozen = false
	arena.add_child(j1)
	j1.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, 0.0))
	await process_frame
	var sistema_j1 := j1.get_node_or_null("VehiclePowerSystem")
	_check(sistema_j1 != null, "RaceVehicle3D integra su nodo VehiclePowerSystem")
	if sistema_j1 != null:
		_check(not sistema_j1.is_processing_unhandled_input(), "El input nativo de poderes está desactivado en RaceVehicle3D")
	_check(j1.try_add_power("oil_trap"), "RaceVehicle3D puede recoger un bidón")
	_check(j1.get_power_count() == 1 and j1.has_power(), "El inventario de RaceVehicle3D refleja el bidón")
	j1.clear_powers()
	_check(j1.get_power_count() == 0, "clear_powers vacía el inventario de RaceVehicle3D")
	j1.try_add_power("oil_trap")
	j1.reset_car(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, 0.0)))
	_check(j1.get_power_count() == 0, "reset_car vacía el inventario de RaceVehicle3D")

	var car_scene := load("res://scenes/Car3D.tscn") as PackedScene
	var car := car_scene.instantiate() as Car3D
	car.is_player = true
	car.manual_control_slot = 0
	car.is_frozen = true
	arena.add_child(car)
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(70.0, 0.0, 0.0))
	await process_frame
	var sistema_car := car.get_node_or_null("VehiclePowerSystem")
	_check(sistema_car != null, "Car3D integra su nodo VehiclePowerSystem")
	if sistema_car != null:
		_check(not sistema_car.is_processing_unhandled_input(), "El input nativo de poderes está desactivado en Car3D")
	_check(car.try_add_power("oil_trap"), "Car3D puede recoger un bidón")
	_check(car.get_power_count() == 1 and car.has_power(), "Car3D refleja el bidón en su inventario")
	car.reset_car(Transform3D(Basis.IDENTITY, Vector3(70.0, 0.0, 0.0)))
	_check(car.get_power_count() == 0, "reset_car vacía el inventario de Car3D")

	arena.queue_free()
	await process_frame
	await process_frame
