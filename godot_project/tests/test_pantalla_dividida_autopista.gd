extends SceneTree

var tiempo := 0.0
var autopista: HighwayManager3D
var todo_correcto := true


func _initialize() -> void:
	var configuracion := RaceConfig.default_config()
	configuracion.mode_id = "endless"
	configuracion.local_player_count = 2
	autopista = load("res://scenes/Highway3D.tscn").instantiate() as HighwayManager3D
	autopista.race_config = configuracion
	root.add_child(autopista)


func _process(delta: float) -> bool:
	tiempo += delta
	if tiempo < 0.3:
		return false

	_verificar(autopista.split_screen != null and autopista.split_screen.enabled, "Autopista 2P activa")
	if autopista.split_screen == null or not autopista.split_screen.enabled:
		_finalizar()
		return true

	var contador := autopista.split_screen.contador_salida
	var avisos := autopista.split_screen.avisos
	_verificar(not autopista.hud_traffic_light.visible, "Semáforo individual oculto en Autopista 2P")
	_verificar(
		contador != null and avisos != null
			and autopista.split_screen._capa_contador.layer == 2
			and autopista.split_screen._capa_avisos.layer == 3,
		"Componentes globales independientes presentes"
	)
	if contador == null or avisos == null:
		_finalizar()
		return true

	autopista._update_traffic_light(4)
	_verificar(contador.etiqueta.text == "¡¡GO!!", "El contador 2P muestra GO")
	autopista.player_car.speed = 0.0
	autopista.second_player_car.speed = 0.0
	autopista.split_screen.observar_arranque_contador(autopista._algun_jugador_humano_arranco())
	contador._process(3.1)
	_verificar(contador.panel.visible, "GO espera el primer arranque humano")
	autopista.second_player_car.speed = 1.1
	autopista.split_screen.observar_arranque_contador(autopista._algun_jugador_humano_arranco())
	_verificar(contador.temporizador_iniciado, "J2 puede iniciar el temporizador GO")

	autopista.mostrar_banner_inferior("¡AUTOPISTA ABIERTA! Aviso global de prueba.")
	_verificar(
		avisos.etiqueta.text == "¡AUTOPISTA ABIERTA! Aviso global de prueba."
			and not autopista.hud_toast_banner.visible,
		"Los anuncios de Autopista llegan al banner global"
	)
	autopista.state = autopista.State.GAME_OVER
	autopista.mostrar_banner_inferior("Fin de prueba")
	_verificar(avisos._persistente, "El anuncio final permanece visible")

	_finalizar()
	return true


func _verificar(condicion: bool, mensaje: String) -> void:
	if condicion:
		print("[OK] ", mensaje)
	else:
		print("[ERROR] ", mensaje)
		todo_correcto = false


func _finalizar() -> void:
	print("PANTALLA_DIVIDIDA_AUTOPISTA_RESULTADO=", todo_correcto)
	quit(0 if todo_correcto else 1)
