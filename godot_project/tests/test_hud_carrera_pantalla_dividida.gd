extends SceneTree

var tiempo := 0.0
var carrera: SimulationManager3D
var todo_correcto := true


func _initialize() -> void:
	var configuracion := RaceConfig.default_config()
	configuracion.mode_id = "cup"
	configuracion.local_player_count = 2
	carrera = load("res://scenes/Race3D.tscn").instantiate() as SimulationManager3D
	carrera.race_config = configuracion
	root.add_child(carrera)


func _process(delta: float) -> bool:
	tiempo += delta
	if tiempo < 0.3:
		return false

	_verificar(carrera.split_screen != null and carrera.split_screen.enabled, "Pantalla dividida activada")
	_verificar(not carrera.hud_carrera.visible, "HUD general oculto en 2P")
	_verificar(not carrera.hud_traffic_light.visible, "El semáforo local se oculta en 2P")
	_verificar(not carrera.hud_toast_banner.visible, "El banner local se oculta en 2P")

	var capa_hud := carrera.get_node_or_null("HUDJugadores") as CanvasLayer
	_verificar(capa_hud != null and capa_hud.layer == 1, "HUD de jugadores sobre el overlay de aceite")
	if capa_hud == null:
		_finalizar()
		return true

	var hud_jugador_1 := capa_hud.get_node_or_null("HudJugador1") as HudCarrera3D
	var hud_jugador_2 := capa_hud.get_node_or_null("HudJugador2") as HudCarrera3D
	_verificar(hud_jugador_1 != null and hud_jugador_2 != null, "Cada SubViewport tiene un HUD")
	if hud_jugador_1 == null or hud_jugador_2 == null:
		_finalizar()
		return true

	var contador := carrera.split_screen.contador_salida
	var avisos := carrera.split_screen.avisos
	_verificar(contador != null and avisos != null, "Contador y avisos globales instanciados")
	if contador == null or avisos == null:
		_finalizar()
		return true
	_verificar(
		carrera.split_screen._capa_contador.layer == 2
			and carrera.split_screen._capa_avisos.layer == 3,
		"Contador y avisos usan capas globales independientes"
	)

	var tamano_vista := carrera.get_viewport().get_visible_rect().size
	var borde_superior := maxf(
		hud_jugador_1.panel_atajos.get_global_rect().end.y,
		hud_jugador_2.panel_clasificacion.get_global_rect().end.y
	)
	var rect_contador := contador.panel.get_global_rect()
	_verificar(
		rect_contador.position.y >= borde_superior + 14.0
			and 			rect_contador.position.y >= tamano_vista.y * 0.23
				and rect_contador.end.y <= tamano_vista.y * 0.46,
		"El contador queda bajo los paneles superiores en la franja 23–46 %"
	)

	_verificar(
		hud_jugador_1.panel_clasificacion.custom_minimum_size == Vector2.ZERO,
		"El panel de posiciones no fuerza un tamaño mínimo"
	)
	_verificar(
		hud_jugador_1.get_node("PanelClasificacion/Contenido/Columnas/DivisorClasificacion") is VSeparator,
		"Las columnas tienen un divisor vertical continuo"
	)

	var titulo_leyenda: Label = hud_jugador_1.get_node(
		"PanelAtajos/ContenidoAtajos/PanelExpandido/TituloLeyenda"
	)
	_verificar(titulo_leyenda.text == "Leyenda de los controles:", "Título de leyenda presente")

	var atajos := [
		"[WASD]: Conducir",
		"[Shift]: Turbo",
		"[R / P]: Reaparecer (J1/J2)",
		"[TAB]: Modo Espectador",
		"[ESC]: Menú",
		"[G]: Guardar",
		"[I]: Telemetría",
		"[Espacio / E]: Bidón de aceite (J1)",
		"[Ctrl / Q]: Bidón de aceite (J2)",
		"[F3]: Árbol 3D / Sensores",
		"[F11]: Pantalla",
		"[H]: Ocultar leyenda",
	]
	var atajos_visibles: Array[String] = []
	for etiqueta in hud_jugador_1.get_node(
		"PanelAtajos/ContenidoAtajos/PanelExpandido/Atajos"
	).get_children():
		atajos_visibles.append(etiqueta.text)
	_verificar(atajos_visibles == atajos, "Se conservan los atajos actualizados, incluidos los poderes y el control H")

	var evento_h := InputEventKey.new()
	evento_h.keycode = KEY_H
	evento_h.pressed = true
	carrera._unhandled_input(evento_h)
	var indicador_contraido: Label = hud_jugador_1.get_node(
		"PanelAtajos/ContenidoAtajos/IndicadorContraido"
	)
	_verificar(
		not hud_jugador_1.panel_leyenda_expandido.visible
			and not hud_jugador_2.panel_leyenda_expandido.visible
			and indicador_contraido.text == "[H]: Controles",
		"H contrae la leyenda en ambos jugadores"
	)
	carrera._unhandled_input(evento_h)
	_verificar(
		hud_jugador_1.panel_leyenda_expandido.visible
			and hud_jugador_2.panel_leyenda_expandido.visible,
		"H vuelve a mostrar ambas leyendas"
	)

	carrera.update_traffic_light_visuals(4)
	_verificar(
		contador.paso_actual == 4 and contador.etiqueta.text == "¡¡GO!!",
		"El contador global muestra GO en verde"
	)
	carrera.cars[0].speed = 0.0
	carrera.cars[1].speed = 0.0
	carrera.cars[2].speed = 40.0
	_verificar(
		not carrera._algun_jugador_humano_arranco(),
		"El movimiento de una IA no inicia el contador global"
	)
	carrera.split_screen.observar_arranque_contador(carrera._algun_jugador_humano_arranco())
	contador._process(3.1)
	_verificar(
		not contador.temporizador_iniciado and contador.panel.visible,
		"Sin arranque humano, GO permanece visible indefinidamente"
	)
	carrera.cars[1].speed = 1.1
	carrera.split_screen.observar_arranque_contador(carrera._algun_jugador_humano_arranco())
	_verificar(
		contador.temporizador_iniciado,
		"El arranque de cualquiera de los jugadores inicia el temporizador"
	)
	contador._process(2.9)
	_verificar(contador.panel.visible, "El contador permanece visible durante los tres segundos")
	contador._process(0.11)
	_verificar(not contador.panel.visible, "El contador se oculta al completar los tres segundos")
	carrera.update_traffic_light_visuals(0)
	_verificar(
		contador.panel.visible
			and not contador.temporizador_iniciado
			and contador.tiempo_transcurrido == 0.0,
		"Un nuevo conteo reinicia visibilidad y temporizador"
	)

	carrera.match_state = carrera.MatchState.RACING
	carrera.traffic_light_step = 4
	carrera.hud_traffic_light.visible = true
	carrera.go_hide_timer_started = false
	carrera.go_hide_timer = 0.0
	carrera.cars[1].speed = 0.0
	carrera.cars[2].speed = 40.0
	carrera._update_go_panel_auto_hide(3.1)
	_verificar(
		not carrera.go_hide_timer_started and carrera.hud_traffic_light.visible,
		"El movimiento de una IA no inicia el temporizador GO"
	)
	carrera.cars[1].speed = 1.1
	carrera._update_go_panel_auto_hide(0.0)
	_verificar(carrera.go_hide_timer_started, "El primer jugador en moverse inicia el temporizador GO")
	carrera.cars[1].speed = 0.0
	carrera._update_go_panel_auto_hide(2.9)
	_verificar(carrera.hud_traffic_light.visible, "El GO espera los tres segundos completos")
	carrera._update_go_panel_auto_hide(0.11)
	_verificar(not carrera.hud_traffic_light.visible, "El GO se oculta tras iniciar y completar el plazo")

	carrera.cars[0].speed = 10.0
	carrera.cars[0].current_lap = 1
	carrera.cars[0].health = 37.0
	carrera.cars[0].turbo = 51.0
	carrera.cars[0].turbo_active = true
	carrera.cars[1].speed = 20.0
	carrera.cars[1].current_lap = 0
	carrera.cars[1].health = 82.0
	carrera.cars[1].turbo = 23.0
	carrera.cars[1].turbo_active = false
	carrera.update_hud()

	_verificar(hud_jugador_1.etiqueta_vueltas.text == "Vuelta: 1/2", "Vuelta del Jugador 1 conserva X/Y")
	_verificar(hud_jugador_2.etiqueta_vueltas.text == "Vuelta: 0/2", "Vuelta del Jugador 2 es independiente")
	_verificar(hud_jugador_1.etiqueta_velocidad.text == "Velocidad: 36 km/h", "Velocidad del Jugador 1")
	_verificar(hud_jugador_2.etiqueta_velocidad.text == "Velocidad: 72 km/h", "Velocidad del Jugador 2")
	_verificar(hud_jugador_1.barra_energia.value == 37.0, "Vida del Jugador 1")
	_verificar(hud_jugador_2.barra_energia.value == 82.0, "Vida del Jugador 2")
	_verificar(hud_jugador_1.barra_turbo.value == 51.0, "Turbo del Jugador 1")
	_verificar(hud_jugador_2.barra_turbo.value == 23.0, "Turbo del Jugador 2")
	_verificar(hud_jugador_1.etiqueta_energia.text == "Vida/Resistencia:", "Título de vida sin porcentaje")
	_verificar(hud_jugador_2.etiqueta_energia.text == "Vida/Resistencia:", "Título de vida del segundo jugador")
	_verificar(hud_jugador_1.etiqueta_turbo.text == "Turbo:", "Título de turbo sin porcentaje")
	_verificar(hud_jugador_2.etiqueta_turbo.text == "Turbo:", "Título de turbo del segundo jugador")
	_verificar(hud_jugador_1.barra_energia.show_percentage, "El porcentaje sigue visible dentro de la barra de vida")
	_verificar(hud_jugador_1.barra_turbo.show_percentage, "El porcentaje sigue visible dentro de la barra de turbo")
	_verificar(hud_jugador_1._filas_izquierda.size() == 5, "Primera columna muestra cinco autos")
	_verificar(hud_jugador_1._filas_derecha.size() == 5, "Segunda columna muestra cinco autos")

	var filas_visibles := 0
	for fila in hud_jugador_1._filas_izquierda + hud_jugador_1._filas_derecha:
		if fila.visible:
			filas_visibles += 1
	_verificar(filas_visibles == carrera.cars.size(), "La clasificación muestra todos los autos")
	_verificar(
		hud_jugador_1.panel_clasificacion.offset_right
			<= hud_jugador_1.size.x + hud_jugador_1.panel_atajos.offset_left,
		"Los paneles superiores no se solapan en la vista del Jugador 1"
	)

	carrera.mostrar_banner_inferior("¡Avanzando a la Ronda 2 de la Copa!")
	_verificar(
		avisos.etiqueta.text == "¡Avanzando a la Ronda 2 de la Copa!"
			and not carrera.hud_toast_banner.visible,
		"El anuncio se enruta al banner global, no al banner local"
	)
	var rect_banner := avisos.panel.get_global_rect()
	var borde_inferior := minf(
		hud_jugador_1.panel_estado.get_global_rect().position.y,
		hud_jugador_2.panel_estado.get_global_rect().position.y
	)
	_verificar(
		is_equal_approx(rect_banner.get_center().x, tamano_vista.x * 0.5)
			and rect_banner.position.y >= tamano_vista.y * 0.58
			and rect_banner.end.y <= tamano_vista.y * 0.74
			and rect_banner.end.y < borde_inferior - 18.0,
		"El anuncio global queda centrado y por encima de ambas barras"
	)

	var aviso_largo := "💥 ¡Todos los vehículos humanos han sido destruidos! Fin de la partida."
	carrera.mostrar_banner_inferior(aviso_largo)
	var rect_banner_2p := avisos.panel.get_global_rect()
	_verificar(
		avisos.etiqueta.text == aviso_largo
			and rect_banner_2p.position.x >= 24.0
			and rect_banner_2p.end.x <= tamano_vista.x - 24.0,
		"El aviso largo respeta el ancho global seguro"
	)
	var aviso_extenso := "Aviso de prueba para comprobar el ajuste automático del texto. ".repeat(24)
	carrera.mostrar_banner_inferior(aviso_extenso)
	var rect_banner_extenso := avisos.panel.get_global_rect()
	_verificar(
		avisos.etiqueta.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
			and avisos.etiqueta.custom_minimum_size.x > 0.0,
		"El aviso extenso se envuelve al alcanzar el ancho seguro"
	)
	_verificar(
		rect_banner_extenso.position.x >= 24.0
			and rect_banner_extenso.end.x <= tamano_vista.x - 24.0
			and rect_banner_extenso.end.y < borde_inferior - 18.0,
		"El aviso envuelto conserva márgenes y no toca las barras"
	)

	carrera.race_config.local_player_count = 1
	carrera._configure_local_split_screen()
	carrera.mostrar_banner_inferior(aviso_largo)
	_verificar(not carrera.split_screen.enabled, "Los componentes globales se desactivan en 1P")
	_verificar(
		not carrera.hud_toast_banner.get_global_rect().intersects(
			carrera.hud_carrera.panel_estado.get_global_rect()
		),
		"El aviso largo no se solapa con el panel de estado en vista individual"
	)

	_finalizar()
	return true


func _verificar(condicion: bool, mensaje: String) -> void:
	if condicion:
		print("[OK] ", mensaje)
	else:
		print("[ERROR] ", mensaje)
		todo_correcto = false


func _finalizar() -> void:
	print("HUD_CARRERA_2J_RESULTADO=", todo_correcto)
	quit(0 if todo_correcto else 1)
