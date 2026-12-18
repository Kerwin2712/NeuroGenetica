extends SceneTree

var tiempo := 0.0
var carrera: SimulationManager3D
var todo_correcto := true
var salida_solicitada := false


func _initialize() -> void:
	var configuracion := RaceConfig.default_config()
	configuracion.mode_id = "cup"
	configuracion.local_player_count = 2
	carrera = load("res://scenes/Race3D.tscn").instantiate() as SimulationManager3D
	carrera.race_config = configuracion
	root.add_child(carrera)
	carrera.exited_to_menu.connect(_registrar_salida)


func _process(delta: float) -> bool:
	tiempo += delta
	if tiempo < 0.3:
		return false

	var gestor := carrera.split_screen
	_verificar(gestor != null and gestor.enabled, "La prueba inicia en pantalla dividida")
	if gestor == null or not gestor.enabled or gestor.resultados == null:
		_finalizar()
		return true

	var resultados := gestor.resultados
	var hud_j1 := gestor._huds[0]
	var hud_j2 := gestor._huds[1]
	var ancho_vista := carrera.get_viewport().get_visible_rect().size.x
	var alto_vista := carrera.get_viewport().get_visible_rect().size.y
	var borde_superior := maxf(
		hud_j1.panel_atajos.get_global_rect().end.y,
		hud_j2.panel_clasificacion.get_global_rect().end.y
	)

	for indice in range(carrera.cars.size()):
		carrera.cars[indice].race_progress = float(carrera.cars.size() - indice)
	carrera.cars[0].race_progress = 100.0
	carrera.show_race_results()
	_verificar(
		resultados.visible and not carrera.hud_results_panel.visible,
		"Solo aparece el panel dedicado de resultados 2P"
	)
	_verificar(
		resultados.titulo.text.contains("VICTORIA")
			and resultados.subtitulo.text.contains("Ronda 1"),
		"La variante de victoria conserva título y subtítulo"
	)
	_verificar(
		resultados.tabla_izquierda.get_child_count() == 36
			and resultados.tabla_derecha.get_child_count() == 36,
		"Diez autos se reparten en dos tablas completas de cinco filas"
	)
	_verificar(
		resultados.tabla_izquierda.get_child(3).text == "Vel. Punta"
			and resultados.tabla_derecha.get_child(3).text == "Vel. Punta",
		"Vel. Punta permanece en una sola celda de cada tabla"
	)
	var primera_posicion := resultados.tabla_izquierda.get_child(6)
	var estado_muerto := resultados.tabla_izquierda.get_child(10)
	_verificar(primera_posicion.text == "1º", "La primera subtabla empieza en la posición 1º")
	_verificar(estado_muerto.text != "DEAD", "El estado de salud vivo se representa en la tabla")
	_verificar(
		resultados.panel.anchor_left == 0.5
			and resultados.panel.anchor_right == 0.5
			and is_equal_approx(resultados.panel.size.x / ancho_vista, 0.86),
		"Panel centrado con ancho del 86 %"
	)

	var rect_resultados := resultados.panel.get_global_rect()
	var rect_anuncios := gestor.avisos.panel.get_global_rect()
	print(
		"GEOMETRIA_RESULTADOS=",
		rect_resultados,
		" BANNER=",
		rect_anuncios,
		" SUPERIOR=",
		borde_superior,
		" VISTA=",
		ancho_vista,
		"x",
		alto_vista,
		" LIMITE=",
		minf(alto_vista * 0.54, rect_anuncios.position.y - 14.0)
	)
	print(
		"VENTANA=",
		DisplayServer.window_get_size(),
		" MODO=",
		DisplayServer.window_get_mode()
	)
	_verificar(
		rect_resultados.position.y
				>= maxf(borde_superior + 16.0, alto_vista * 0.23) - 0.5
			and rect_resultados.end.y
				<= minf(alto_vista * 0.54, rect_anuncios.position.y - 14.0) + 0.5
			and rect_anuncios.position.y - rect_resultados.end.y >= 14.0,
		"El panel respeta los márgenes de arriba y del banner informativo"
	)
	_verificar(
		rect_resultados.end.y < hud_j1.panel_estado.get_global_rect().position.y
			and rect_resultados.end.y < hud_j2.panel_estado.get_global_rect().position.y,
		"El panel queda por encima de las barras de ambos jugadores"
	)
	_verificar(
		gestor._capa_resultados.layer == 4
			and gestor._capa_contador.layer == 2
			and gestor._capa_avisos.layer == 3,
		"Resultados, contador y anuncios conservan capas independientes"
	)
	_verificar(
		gestor.avisos.visible
			and gestor.avisos.etiqueta.text.contains("VICTORIA")
			and not carrera.hud_toast_banner.visible,
		"El banner informativo sigue su flujo existente sin ser reemplazado"
	)
	_verificar(
		resultados.boton_siguiente_ronda.mouse_filter != Control.MOUSE_FILTER_IGNORE
			and resultados.boton_reintentar.mouse_filter != Control.MOUSE_FILTER_IGNORE
			and resultados.boton_menu.mouse_filter != Control.MOUSE_FILTER_IGNORE,
		"Los tres botones admiten interacción"
	)
	_verificar(
		resultados.boton_siguiente_ronda.pressed.is_connected(carrera.advance_to_next_cup_round)
			and resultados.boton_reintentar.pressed.is_connected(carrera.retry_current_race)
			and resultados.boton_menu.pressed.is_connected(carrera.request_exit_to_menu),
		"Los botones usan los mismos callbacks de la vista 1P"
	)

	carrera.cars[0].race_progress = -10.0
	carrera.show_race_results()
	_verificar(
		resultados.titulo.text.contains("CARRERA FINALIZADA")
			and resultados.subtitulo.text.contains("Buen esfuerzo en la Ronda 1"),
		"La variante de fin de ronda conserva el texto de clasificación"
	)

	carrera.cars[1].race_progress = 10.0
	carrera.cars[2].race_progress = 9.0
	carrera.cars[0].race_progress = 8.0
	carrera.show_race_results()
	_verificar(
		resultados.titulo.text.contains("PODIO CONSEGUIDO")
			and resultados.subtitulo.text.contains("Excelente carrera contra"),
		"La variante de podio conserva título y subtítulo"
	)

	carrera.cars[0].is_alive = false
	carrera.show_race_results()
	var hay_estado_muerto := false
	var hay_jugador_resaltado := false
	for celda in resultados.tabla_izquierda.get_children() + resultados.tabla_derecha.get_children():
		if celda is Label and celda.text == "DEAD":
			hay_estado_muerto = (
				celda.get_theme_color("font_color") == Color(1.0, 0.3, 0.3)
			)
		if celda is Label and celda.text == "TÚ (Jugador 1)":
			hay_jugador_resaltado = (
				celda.get_theme_color("font_color") == Color(1.0, 0.85, 0.2)
			)
	_verificar(
		resultados.titulo.text.contains("VEHÍCULO DESTRUIDO")
			and resultados.subtitulo.text.contains("Tu energía llegó a cero"),
		"La variante de vehículo destruido conserva título y subtítulo"
	)
	_verificar(hay_estado_muerto, "El estado DEAD se resalta en rojo")
	_verificar(hay_jugador_resaltado, "Los pilotos humanos conservan su resaltado")
	carrera.cars[0].is_alive = true

	var autos_impares: Array = carrera.cars.slice(0, 9)
	resultados.presentar_resultados(
		"Clasificación de prueba",
		"Reparto impar",
		Color.WHITE,
		autos_impares,
		carrera.laps_to_win,
		carrera.cup_points
	)
	_verificar(
		resultados.tabla_izquierda.get_child_count() == 36
			and resultados.tabla_derecha.get_child_count() == 30,
		"Nueve autos se reparten de forma balanceada en subtablas 5 y 4"
	)
	carrera.show_race_results()

	resultados.boton_siguiente_ronda.emit_signal("pressed")
	_verificar(
		carrera.cup_round == 2
			and carrera.match_state == carrera.MatchState.COUNTDOWN
			and not resultados.visible,
		"Siguiente Ronda ejecuta su callback y oculta los resultados"
	)

	carrera.show_race_results()
	resultados.boton_reintentar.emit_signal("pressed")
	_verificar(
		carrera.match_state == carrera.MatchState.COUNTDOWN
			and not resultados.visible,
		"Reintentar ejecuta su callback y oculta los resultados"
	)

	carrera.show_race_results()
	resultados.boton_menu.emit_signal("pressed")
	_verificar(salida_solicitada, "Menú Principal ejecuta el callback de salida")

	_finalizar()
	return true


func _registrar_salida() -> void:
	salida_solicitada = true


func _verificar(condicion: bool, mensaje: String) -> void:
	if condicion:
		print("[OK] ", mensaje)
	else:
		print("[ERROR] ", mensaje)
		todo_correcto = false


func _finalizar() -> void:
	print("RESULTADOS_PANTALLA_DIVIDIDA_RESULTADO=", todo_correcto)
	quit(0 if todo_correcto else 1)
