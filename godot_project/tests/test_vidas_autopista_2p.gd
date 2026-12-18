extends SceneTree

# Verificación del sistema de vidas de la Autopista en pantalla dividida (2P):
# - 3 vidas iniciales, respawn controlado por el gestor y R/P desactivado.
# - Pérdida de vida por salud (HP = 0) y por quedarse atrás en Z.
# - Reaparición detrás del líder con 3 s de modo fantasma e invulnerabilidad.
# - Eliminación definitiva y victoria automática del jugador restante.
# - HUD de pantalla dividida con vidas/eliminado y reinicio con reintentar.

var tiempo := 0.0
var fase := 0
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
	if fase == 0:
		tiempo += delta
		if tiempo < 0.35:
			return false
		fase = 1
		_ejecutar_pruebas()
		return true
	return false


func _ejecutar_pruebas() -> void:
	var p1 := autopista.player_car
	var p2 := autopista.second_player_car
	_verificar(p1 != null and p2 != null, "Autopista 2P crea ambos vehículos")
	if p1 == null or p2 == null:
		_finalizar()
		return

	# Configuración inicial del modo de vidas.
	_verificar(
		autopista.vidas_jugador[0] == 3 and autopista.vidas_jugador[1] == 3,
		"Cada jugador empieza con 3 vidas"
	)
	_verificar(
		not autopista.jugadores_eliminados[0] and not autopista.jugadores_eliminados[1],
		"Ningún jugador empieza eliminado"
	)
	_verificar(
		not p1.respawn_enabled and not p2.respawn_enabled,
		"El gestor controla la reaparición por salud en 2P"
	)
	_verificar(
		not p1.manual_respawn_enabled and not p2.manual_respawn_enabled,
		"La reaparición manual R/P está desactivada en Autopista 2P"
	)
	_verificar(
		is_equal_approx(p1.ghost_duration, 3.0) and is_equal_approx(p2.ghost_duration, 3.0),
		"El modo fantasma dura 3 s en ambos vehículos"
	)
	_verificar(not autopista.hud_principal.visible, "El HUD individual se oculta en 2P")
	_verificar(
		autopista.split_screen != null and autopista.split_screen.enabled,
		"La pantalla dividida está activa"
	)

	# Saltar el conteo inicial y colocar ambos coches en pista.
	autopista.state = HighwayManager3D.State.RUNNING
	p1.is_frozen = false
	p2.is_frozen = false
	p1.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-3.0, 0.25, 0.0))
	p2.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(3.0, 0.25, 0.0))
	p1.linear_velocity = Vector3.ZERO
	p2.linear_velocity = Vector3.ZERO

	# 1) Pérdida de vida por salud (HP = 0).
	p1.die()
	autopista._actualizar_vidas_2p(0.0)
	_verificar(autopista.vidas_jugador[0] == 2, "HP a 0 descuenta 1 vida (quedan 2)")
	_verificar(not autopista.jugadores_eliminados[0], "Con vidas restantes no se elimina")
	_verificar(autopista._esperando_reaparicion[0], "La reaparición queda pendiente")
	_verificar(not p1.is_alive, "El vehículo sigue destruido hasta reaparecer")

	autopista._temporizador_reaparicion[0] = 0.0
	autopista._actualizar_vidas_2p(0.01)
	_verificar(p1.is_alive, "Reaparece automáticamente al vencer el retraso")
	_verificar(is_equal_approx(p1.health, p1.max_health), "La reaparición restaura la salud")
	_verificar(p1.is_ghost, "Reaparece en modo fantasma")
	_verificar(p1.ghost_time_remaining >= 2.99, "El fantasma dura 3 s tras HP a 0")
	_verificar(p1.collision_layer == 0, "Fantasma sin colisión con vehículos ni obstáculos")
	_verificar(p1.global_position.z > p2.global_position.z, "Reaparece detrás del líder")
	_verificar(not autopista._esperando_reaparicion[0], "Termina la espera de reaparición")
	_verificar(autopista.vidas_jugador[0] == 2, "Reaparecer no descuenta vidas extra")

	p1._update_respawn_state(2.9)
	_verificar(p1.is_ghost, "Sigue siendo fantasma antes de los 3 s")
	p1._update_respawn_state(0.2)
	_verificar(not p1.is_ghost, "El modo fantasma termina a los 3 s")
	_verificar(p1.collision_layer == 1, "Recupera su capa de colisión al salir del fantasma")

	# 2) Pérdida de vida por distancia excesiva entre jugadores.
	p1.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-3.0, 0.25, 0.0))
	p2.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(3.0, 0.25, 110.0))
	p1.linear_velocity = Vector3.ZERO
	p2.linear_velocity = Vector3.ZERO
	autopista._actualizar_vidas_2p(0.01)
	_verificar(
		autopista.vidas_jugador[1] == 2,
		"Alejarse más del límite descuenta 1 vida al rezagado"
	)
	_verificar(autopista.vidas_jugador[0] == 2, "El líder no pierde vida por distancia")
	_verificar(autopista._esperando_reaparicion[1], "El rezagado queda pendiente de reaparición")

	autopista._temporizador_reaparicion[1] = 0.0
	autopista._actualizar_vidas_2p(0.01)
	_verificar(p2.is_alive and p2.is_ghost, "El rezagado reaparece con modo fantasma")
	_verificar(p2.ghost_time_remaining >= 2.99, "El fantasma dura 3 s tras pérdida por distancia")
	_verificar(
		p2.global_position.z > p1.global_position.z,
		"El rezagado reaparece detrás del líder"
	)
	_verificar(
		absf(p2.global_position.z - p1.global_position.z)
			<= HighwayManager3D.DISTANCIA_REAPARICION_LIDER_2P + 1.0,
		"Reaparece a poca distancia detrás del líder"
	)

	# 3) HUD de pantalla dividida con vidas.
	autopista._update_split_hud()
	var hud0 := autopista.split_screen._huds[0]
	var hud1 := autopista.split_screen._huds[1]
	_verificar(
		hud0.etiqueta_vidas.visible and hud1.etiqueta_vidas.visible,
		"Los HUD 2P muestran las vidas"
	)
	_verificar(hud0.etiqueta_vidas.text.contains("2"), "El HUD del J1 muestra sus 2 vidas")
	_verificar(hud1.etiqueta_vidas.text.contains("2"), "El HUD del J2 muestra sus 2 vidas")

	# 4) Eliminación definitiva y victoria automática del rival.
	autopista.vidas_jugador[1] = 1
	p2.die()
	autopista._actualizar_vidas_2p(0.01)
	_verificar(autopista.vidas_jugador[1] == 0, "Al agotar las vidas el contador llega a 0")
	_verificar(autopista.jugadores_eliminados[1], "El jugador sin vidas queda eliminado")
	_verificar(
		autopista.state == HighwayManager3D.State.GAME_OVER,
		"La partida termina al eliminar a un jugador"
	)
	_verificar(autopista._ganador_2p == 0, "El jugador restante gana automáticamente")
	_verificar(p2.is_frozen, "El jugador eliminado queda inmóvil")
	_verificar(
		autopista.split_screen.resultados.visible,
		"Se muestra el panel de resultados 2P"
	)
	_verificar(
		autopista.split_screen.resultados.titulo.text.contains("JUGADOR 1"),
		"El resultado anuncia al ganador"
	)
	_verificar(
		not autopista.split_screen.resultados.boton_siguiente_ronda.visible,
		"La Autopista no ofrece siguiente ronda"
	)

	autopista._update_split_hud()
	_verificar(
		hud1.etiqueta_vidas.visible and hud1.etiqueta_vidas.text.contains("ELIMINADO"),
		"El HUD del jugador eliminado lo marca como ELIMINADO"
	)

	# 5) Reintentar reinicia vidas, eliminados, ganador y resultados.
	autopista._retry_run()
	_verificar(
		autopista.state == HighwayManager3D.State.COUNTDOWN,
		"Reintentar vuelve al conteo inicial"
	)
	_verificar(
		autopista.vidas_jugador[0] == 3 and autopista.vidas_jugador[1] == 3,
		"Reintentar restaura las 3 vidas"
	)
	_verificar(
		not autopista.jugadores_eliminados[0] and not autopista.jugadores_eliminados[1],
		"Reintentar limpia las eliminaciones"
	)
	_verificar(autopista._ganador_2p == -1, "Reintentar limpia el ganador")
	_verificar(
		not autopista.split_screen.resultados.visible,
		"Reintentar oculta el panel de resultados"
	)

	_finalizar()


func _verificar(condicion: bool, mensaje: String) -> void:
	if condicion:
		print("[OK] ", mensaje)
	else:
		print("[ERROR] ", mensaje)
		todo_correcto = false


func _finalizar() -> void:
	print("VIDAS_AUTOPISTA_2P_RESULT=", todo_correcto)
	quit(0 if todo_correcto else 1)
