extends SceneTree

# Verificación funcional temporal de las etapas 3-9.

var t := 0.0
var stage := 0
var app: Node = null
var router = null
var all_ok := true

func _initialize() -> void:
	print("FLOW_BEGIN")
	var packed: PackedScene = load("res://scenes/AppRoot.tscn")
	if packed == null:
		print("FLOW_FAIL no carga AppRoot.tscn")
		quit(1)
		return
	app = packed.instantiate()
	root.add_child(app)
	router = root.get_node("SceneRouter")

func _process(delta: float) -> bool:
	t += delta

	if stage == 0 and t > 0.3:
		stage = 1
		var menu_layer: Node = app.get_node("MenuLayer")
		var race_layer: Node = app.get_node("RaceLayer")
		_check(menu_layer.get_child_count() == 1, "MenuLayer contiene el menú")
		_check(race_layer.get_child_count() == 0, "RaceLayer vacío al arrancar")
		_check(router.has_menu(), "SceneRouter registra el menú")
		_check(not router.is_race_active(), "No hay carrera activa al arrancar")
		_check(_count_cars(root) == 0, "Ningún vehículo instanciado al arrancar")
		_check(_count_tracks(root) == 0, "Ningún Track3D instanciado al arrancar")

	elif stage == 1 and t > 0.6:
		stage = 2
		var config := RaceConfig.default_config()
		config.mode_id = "cup"
		_check(config.validate().is_empty(), "Config Copa válida")
		_check(router.start_race(config), "start_race(Copa) devuelve true")
		var menu_layer: Node = app.get_node("MenuLayer")
		var race_layer: Node = app.get_node("RaceLayer")
		_check(race_layer.get_child_count() == 1, "RaceLayer contiene una carrera")
		_check(menu_layer.get_child_count() == 0, "Menú liberado durante la carrera")
		var race: Node = race_layer.get_child(0)
		_check(race.get_node_or_null("CanvasLayer/HUD/MainMenuPanel") == null, "Race3D ya no contiene menú")
		_check(race.cars.size() == 10, "10 coches en pista (real=%d)" % race.cars.size())
		_check(_count_cars(root) == 10, "Exactamente 10 VehicleBody3D en el árbol")
		_check(_count_tracks(root) == 1, "Exactamente 1 Track3D en el árbol")
		_check(race.cars[0] is RaceVehicle3D, "La carrera usa VehicleBody3D")
		_check(race.cars[0].track_ref == race.track, "El vehículo recibe la referencia del circuito")
		_check(race.cars[0].get_node_or_null("CameraRig3D") == null, "El vehículo no duplica la cámara de carrera")
		var expected_forward: Vector3 = race.track.to_global(race.track.centerline_points[1]) \
			- race.track.to_global(race.track.centerline_points[0])
		var vehicle_forward: Vector3 = race.cars[0].global_transform.basis.z
		expected_forward.y = 0.0
		vehicle_forward.y = 0.0
		_check(vehicle_forward.normalized().dot(expected_forward.normalized()) > 0.99, "VehicleBody3D apunta hacia el sentido de la pista")
		_check(race.track != null and race.track.checkpoints.size() > 10, "Circuito cargado desde catálogo")
		_check(race.match_state == race.MatchState.COUNTDOWN, "Carrera arranca en COUNTDOWN")
		_check(race.cars[0].is_player, "Copa: coche 0 es jugador")
		_check(race.cars[0].brain.get_weights().size() == 74, "Genoma de 74 pesos intacto")

	elif stage == 2 and t > 6.8:
		stage = 3
		var race: Node = app.get_node("RaceLayer").get_child(0)
		_check(race.match_state == race.MatchState.RACING, "Estado RACING tras semáforo")
		var moved := 0
		var updated_race_metrics := false
		for c in race.cars:
			if abs(c.speed) > 0.5:
				moved += 1
			if c.race_time > 0.0 and c.top_speed_kmh > 0.0 and c.fitness > 150.0:
				updated_race_metrics = true
		_check(moved > 0, "Coches en movimiento (real=%d)" % moved)
		_check(updated_race_metrics, "VehicleBody3D actualiza telemetría y fitness de carrera")
		Engine.time_scale = 4.0
		race.request_exit_to_menu()
		_check(not router.is_race_active(), "Carrera liberada al salir")
		_check(app.get_node("RaceLayer").get_child_count() == 0, "RaceLayer vacío tras abandonar")
		_check(router.has_menu(), "Menú recreado al salir")
		_check(app.get_node("MenuLayer").get_child_count() == 1, "MenuLayer contiene el menú de nuevo")
		_check(Engine.time_scale == 1.0, "time_scale restaurado a 1.0")
		_check(_count_cars(root) == 0, "Sin vehículos tras liberar la carrera")
		_check(_count_tracks(root) == 0, "Sin Track3D tras liberar la carrera")

	elif stage == 3 and t > 7.4:
		stage = 4
		var config := RaceConfig.default_config()
		config.mode_id = "spectator"
		_check(config.validate().is_empty(), "Config Espectador válida")
		_check(router.start_race(config), "Segunda partida (Espectador) inicia")
		var race_layer: Node = app.get_node("RaceLayer")
		_check(race_layer.get_child_count() == 1, "Una sola carrera instanciada")
		var race: Node = race_layer.get_child(0)
		_check(race.cars.size() == 10, "Espectador: 10 coches")
		_check(not race.cars[0].is_player, "Espectador: sin coche de jugador")
		_check(_count_cars(root) == 10, "Sin duplicar coches entre partidas (real=%d)" % _count_cars(root))

		# Config inválida: no debe destruir la carrera en curso.
		var invalid := RaceConfig.default_config()
		invalid.circuit_id = "no_existe"
		_check(not invalid.validate().is_empty(), "Config inválida detectada")
		_check(not router.start_race(invalid), "start_race rechaza configuración inválida")
		_check(router.is_race_active(), "La carrera en curso sigue activa")
		_check(race_layer.get_child_count() == 1, "No se creó una carrera inválida")

	elif stage == 4 and t > 7.8:
		stage = 5
		var race: Node = app.get_node("RaceLayer").get_child(0)
		race.request_exit_to_menu()
		_check(app.get_node("RaceLayer").get_child_count() == 0, "Segunda carrera liberada")
		_check(router.has_menu(), "Menú disponible tras la segunda partida")
		_check(Engine.time_scale == 1.0, "time_scale en 1.0 al final")

	elif stage == 5 and t > 8.2:
		stage = 6
		print("FLOW_ORPHANS=", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		print("FLOW_RESULT=", all_ok)
		print("FLOW_END")
		quit(0 if all_ok else 1)
		return true

	return false

func _check(cond: bool, label: String) -> void:
	if cond:
		print("  [OK] ", label)
	else:
		print("  [FAIL] ", label)
		all_ok = false

func _count_cars(node: Node) -> int:
	var count := 1 if node is RaceVehicle3D else 0
	for child in node.get_children():
		count += _count_cars(child)
	return count

func _count_tracks(node: Node) -> int:
	var count := 1 if node is Track3D else 0
	for child in node.get_children():
		count += _count_tracks(child)
	return count
