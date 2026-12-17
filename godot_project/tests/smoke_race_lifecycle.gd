extends SceneTree

# Verificación temporal del ciclo de carrera: resultados, siguiente ronda,
# reintentar, guardado de generación y botón "Menú Principal".

var t := 0.0
var stage := 0
var app: Node = null
var router = null
var all_ok := true

func _initialize() -> void:
	app = load("res://scenes/AppRoot.tscn").instantiate()
	root.add_child(app)
	router = root.get_node("SceneRouter")

func _process(delta: float) -> bool:
	t += delta

	if stage == 0 and t > 0.3:
		stage = 1
		var config := RaceConfig.default_config()
		config.mode_id = "cup"
		_check(router.start_race(config), "Copa iniciada")

	elif stage == 1 and t > 5.0:
		stage = 2
		var race: Node = app.get_node("RaceLayer").get_child(0)
		Engine.time_scale = 4.0

		race.show_race_results()
		_check(race.match_state == race.MatchState.RESULTS, "Resultados mostrados")
		_check(race.hud_results_panel.visible, "Panel de resultados visible")
		_check(not race.results_title.visible, "El título de resultado usa el aviso inferior compartido")
		_check(race.hud_toast_banner.visible, "El aviso del resultado permanece visible")
		_check(
			race.hud_toast_label.text == race.results_title.text,
			"El título de resultado aparece en el banner unificado"
		)
		_check(race.results_table.text.length() > 50, "Tabla de resultados generada")
		_check(race.results_title.text.length() > 0, "Título de resultados generado")

		var jugador: RaceVehicle3D = race.get_player_car() as RaceVehicle3D
		if is_instance_valid(jugador):
			var estaba_vivo: bool = jugador.is_alive
			jugador.is_alive = false
			race.show_race_results()
			_check(
				race.hud_toast_label.text.contains("VEHÍCULO DESTRUIDO")
					and race.hud_toast_label.text.contains("Todos los vehículos humanos"),
				"El mensaje de vehículo destruido también usa el banner unificado"
			)
			jugador.is_alive = estaba_vivo

		race.advance_to_next_cup_round()
		_check(race.cup_round == 2, "Siguiente ronda: copa = 2")
		_check(race.generation == 2, "Siguiente ronda: generación = 2")
		_check(race.match_state == race.MatchState.COUNTDOWN, "Siguiente ronda reinicia cuenta")
		_check(race.cars.size() == 10, "Siguiente ronda conserva 10 coches")
		var all_74 := true
		for car in race.cars:
			if car.brain.get_weights().size() != 74:
				all_74 = false
		_check(all_74, "Evolución conserva genomas de 74 pesos")

		race.retry_current_race()
		_check(race.match_state == race.MatchState.COUNTDOWN, "Reintentar reinicia la carrera")
		var reset_ok := true
		for car in race.cars:
			if car.current_lap != 0 or car.health != car.max_health:
				reset_ok = false
		_check(reset_ok, "Reintentar restablece vueltas y salud")

		# Guardado: usar una generación alta para no pisar archivos reales.
		race.generation = 991
		race.save_current_generation()
		var saved_files := DirAccess.get_files_at("user://saved_teams")
		var saved_name := ""
		for file_name in saved_files:
			if file_name.begins_with("Equipo_Gen991_"):
				saved_name = file_name
		_check(saved_name != "", "Guardado de generación crea el JSON")
		if saved_name != "":
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saved_teams/" + saved_name))
		race.generation = 2

		race.show_race_results()
		race.btn_menu_return.emit_signal("pressed")

	elif stage == 2 and t > 5.4:
		stage = 3
		_check(not router.is_race_active(), "Botón Menú Principal libera la carrera")
		_check(app.get_node("RaceLayer").get_child_count() == 0, "RaceLayer vacío tras resultados")
		_check(app.get_node("MenuLayer").get_child_count() == 1, "Menú reconstruido desde resultados")
		_check(Engine.time_scale == 1.0, "time_scale restaurado desde resultados")
		_check(_count_cars(root) == 0, "Sin coches huérfanos")

	elif stage == 3 and t > 5.8:
		stage = 4
		print("LIFECYCLE_ORPHANS=", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		print("LIFECYCLE_RESULT=", all_ok)
		print("LIFECYCLE_END")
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
