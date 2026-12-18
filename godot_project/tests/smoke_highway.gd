extends SceneTree

# Verificación funcional del Modo Supervivencia Autopista (endless):
# arranque desde SceneRouter, generación de segmentos/obstáculos/autos IA,
# progresión de velocidad, reaparición automática con modo fantasma,
# fin de partida cuando no hay reaparición y limpieza.

var t := 0.0
var stage := 0
var app: Node = null
var router = null
var all_ok := true
var initial_max_speed := 0.0

func _initialize() -> void:
	app = load("res://scenes/AppRoot.tscn").instantiate()
	root.add_child(app)
	router = root.get_node("SceneRouter")

func _process(delta: float) -> bool:
	t += delta

	if stage == 0 and t > 0.3:
		stage = 1
		var config := RaceConfig.default_config()
		config.mode_id = "endless"
		_check(config.validate().is_empty(), "Config Autopista válida")
		_check(router.start_race(config), "start_race(endless) devuelve true")
		var hw: Node = app.get_node("RaceLayer").get_child(0)
		_check(hw != null, "Escena Highway3D cargada")
		_check(hw.player_car is RaceVehicle3D, "Autopista usa VehicleBody3D")
		_check(hw.player_car != null and hw.player_car.get_node_or_null("CameraRig3D") == null, "El vehículo no duplica la cámara de autopista")
		_check(hw.player_car != null and hw.player_car.is_player, "Jugador presente en Autopista")
		_check(hw.player_car != null and hw.player_car.global_transform.basis.z.normalized().dot(Vector3.FORWARD) > 0.99, "VehicleBody3D apunta hacia el tráfico")
		_check(hw.ai_cars.size() == 6, "6 autos IA en Autopista (real=%d)" % hw.ai_cars.size())
		_check(hw.road_segments.size() == 6, "6 segmentos reciclables creados")
		_check(hw.active_obstacles.size() > 0, "Obstáculos iniciales generados (real=%d)" % hw.active_obstacles.size())
		initial_max_speed = hw.player_car.max_speed

	elif stage == 1 and t > 5.0:
		stage = 2
		var hw: Node = app.get_node("RaceLayer").get_child(0)
		_check(hw.state == hw.State.RUNNING, "Autopista en estado RUNNING tras semáforo")
		hw.mostrar_banner_inferior("Aviso de prueba suficientemente largo para ajustar el ancho del recuadro")
		_check(hw.hud_toast_banner.visible, "Autopista reutiliza el banner inferior compartido")
		_check(
			hw.hud_toast_banner.size.x <= hw.get_viewport().get_visible_rect().size.x - 32.0,
			"El banner de Autopista respeta los márgenes de pantalla"
		)
		_check(hw.player_car.max_speed > initial_max_speed, "Velocidad máxima aumenta progresivamente (%.2f -> %.2f)" % [initial_max_speed, hw.player_car.max_speed])
		var moving_ai := 0
		for ai in hw.ai_cars:
			if absf(ai.speed) > 1.0:
				moving_ai += 1
		_check(moving_ai > 0, "Autos IA circulando con GodotBrain (real=%d)" % moving_ai)
		var invalid_before_death := _find_invalid_transforms(hw)
		_check(invalid_before_death.is_empty(), "Transformaciones finitas antes de morir (inválidas=%s)" % [str(invalid_before_death)])
		# La muerte agota salud pero programa reaparición; no debe terminar la partida.
		hw.player_car.die()

	elif stage == 2 and t > 6.4:
		stage = 3
		var hw: Node = app.get_node("RaceLayer").get_child(0)
		_check(hw.state == hw.State.RUNNING, "La muerte temporal no termina la Autopista")
		_check(hw.player_car.is_alive, "El jugador reaparece automáticamente al agotar salud")
		_check(is_equal_approx(hw.player_car.health, hw.player_car.max_health), "La reaparición restaura la salud al 100%")
		_check(hw.player_car.is_ghost, "Tras reaparecer el jugador está en modo fantasma")
		var invalid_transforms := _find_invalid_transforms(hw)
		_check(invalid_transforms.is_empty(), "Transformaciones finitas tras reaparecer (inválidas=%s)" % [str(invalid_transforms)])

	elif stage == 3 and t > 7.0:
		stage = 4
		var hw: Node = app.get_node("RaceLayer").get_child(0)
		_check(not hw.player_car.is_ghost, "El modo fantasma termina tras 1 segundo")
		_check(hw.player_car.collision_layer == 1 and hw.player_car.collision_mask == 3, "Las capas de colisión se restauran al terminar el modo fantasma")
		# Sin reaparición disponible, la muerte sí termina la partida.
		hw.player_car.respawn_enabled = false
		hw.player_car.die()

	elif stage == 4 and t > 7.4:
		stage = 5
		var hw: Node = app.get_node("RaceLayer").get_child(0)
		_check(hw.state == hw.State.GAME_OVER, "Sin reaparición, al morir el jugador termina la partida (GAME_OVER)")
		var invalid_transforms := _find_invalid_transforms(hw)
		_check(invalid_transforms.is_empty(), "Transformaciones finitas tras la muerte (inválidas=%s)" % [str(invalid_transforms)])
		_check(hw.hud_results_panel.visible, "Panel de resultados visible tras morir")
		_check(not hw.results_title.visible, "El título final usa el aviso inferior compartido")
		_check(hw.hud_toast_banner.visible, "El aviso final permanece visible")
		_check(
			hw.hud_toast_label.text == hw.results_title.text,
			"El título final aparece en el banner unificado"
		)
		hw.request_exit_to_menu()

	elif stage == 5 and t > 7.9:
		stage = 6
		_check(app.get_node("RaceLayer").get_child_count() == 0, "Highway3D liberada al volver al menú")
		_check(app.get_node("MenuLayer").get_child_count() == 1, "Menú restaurado tras Autopista")
		print("HIGHWAY_ORPHANS=", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		print("HIGHWAY_RESULT=", all_ok)
		print("HIGHWAY_END")
		quit(0 if all_ok else 1)
		return true

	return false

func _check(cond: bool, label: String) -> void:
	if cond:
		print("  [OK] ", label)
	else:
		print("  [FAIL] ", label)
		all_ok = false

func _find_invalid_transforms(node: Node) -> Array[String]:
	var invalid: Array[String] = []
	if node is Node3D:
		var transform := (node as Node3D).global_transform
		if not transform.origin.is_finite() \
		or not transform.basis.x.is_finite() \
		or not transform.basis.y.is_finite() \
		or not transform.basis.z.is_finite():
			invalid.append(str(node.get_path()))
	for child in node.get_children():
		invalid.append_array(_find_invalid_transforms(child))
	return invalid
