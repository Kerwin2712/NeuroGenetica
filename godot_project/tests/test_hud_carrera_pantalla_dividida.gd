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
		"[TAB]: Modo Espectador",
		"[ESC]: Menú",
		"[G]: Guardar",
		"[I]: Telemetría",
		"[Q]: Árbol 3D / Sensores",
		"[F11]: Pantalla",
		"[H]: Ocultar leyenda",
	]
	var atajos_visibles: Array[String] = []
	for etiqueta in hud_jugador_1.get_node(
		"PanelAtajos/ContenidoAtajos/PanelExpandido/Atajos"
	).get_children():
		atajos_visibles.append(etiqueta.text)
	_verificar(atajos_visibles == atajos, "Se conservan los ocho atajos y el control H")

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

	carrera.match_state = carrera.MatchState.RACING
	carrera.traffic_light_step = 4
	carrera.hud_traffic_light.visible = true
	carrera.go_hide_timer_started = false
	carrera.go_hide_timer = 0.0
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
		carrera.hud_toast_label.text == "¡Avanzando a la Ronda 2 de la Copa!",
		"El banner unificado usa el mensaje corto y el número de ronda"
	)
	var ancho_hueco := hud_jugador_2.panel_estado.get_global_rect().position.x \
		- hud_jugador_1.panel_estado.get_global_rect().end.x
	var ancho_banner := carrera.hud_toast_banner.offset_right - carrera.hud_toast_banner.offset_left
	_verificar(
		ancho_banner <= ancho_hueco - 32.0,
		"El banner de ronda deja margen a ambos paneles en pantalla dividida"
	)

	var aviso_largo := "💥 ¡Todos los vehículos humanos han sido destruidos! Fin de la partida."
	carrera.mostrar_banner_inferior(aviso_largo)
	var rect_banner_2p := carrera.hud_toast_banner.get_global_rect()
	_verificar(
		rect_banner_2p.position.x >= hud_jugador_1.panel_estado.get_global_rect().end.x + 15.0
			and rect_banner_2p.end.x <= hud_jugador_2.panel_estado.get_global_rect().position.x - 15.0,
		"El aviso largo conserva el margen de seguridad en pantalla dividida"
	)
	var aviso_extenso := "Aviso de prueba para comprobar el ajuste automático del texto. ".repeat(24)
	carrera.mostrar_banner_inferior(aviso_extenso)
	var rect_banner_extenso := carrera.hud_toast_banner.get_global_rect()
	_verificar(
		carrera.hud_toast_label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
			and carrera.hud_toast_label.custom_minimum_size.x > 0.0,
		"El aviso extenso se envuelve al alcanzar el ancho seguro"
	)
	_verificar(
		rect_banner_extenso.position.x >= hud_jugador_1.panel_estado.get_global_rect().end.x + 15.0
			and rect_banner_extenso.end.x <= hud_jugador_2.panel_estado.get_global_rect().position.x - 15.0,
		"El aviso envuelto respeta el espacio entre ambos paneles"
	)

	carrera.race_config.local_player_count = 1
	carrera._configure_local_split_screen()
	carrera.mostrar_banner_inferior(aviso_largo)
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
