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

	var atajos := [
		"[WASD]: Conducir",
		"[Shift]: Turbo",
		"[TAB]: Modo Espectador",
		"[ESC]: Menú",
		"[G]: Guardar",
		"[I]: Telemetría",
		"[Q]: Árbol 3D / Sensores",
		"[F11]: Pantalla",
	]
	var atajos_visibles: Array[String] = []
	for etiqueta in hud_jugador_1.get_node("PanelAtajos/Atajos").get_children():
		atajos_visibles.append(etiqueta.text)
	_verificar(atajos_visibles == atajos, "Se conservan los ocho atajos solicitados")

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
