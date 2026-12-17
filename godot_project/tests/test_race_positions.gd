extends SceneTree

# Verifica el sistema de progreso real de carrera: puertas de checkpoint con
# dirección, vueltas, distance_traveled sin farming, orden de llegada y
# clasificación de resultados independiente del fitness.

var all_ok := true
var track: Track3D = null

class FakeCar:
	var race_finished: bool = false
	var finish_time: float = -1.0
	var race_progress: float = 0.0
	var is_alive: bool = true
	var car_id: int = 1


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _initialize() -> void:
	print("RACE_POSITIONS_BEGIN")
	call_deferred("_run")


func _set_vehicle_position(vehicle: Node3D, pos: Vector3) -> void:
	vehicle.global_position = pos
	if vehicle is Car3D:
		var car := vehicle as Car3D
		car.ball.global_position = Vector3(pos.x, car._locked_ball_y, pos.z)


func _step_vehicle(vehicle: Node3D, delta: float = 0.016) -> void:
	if vehicle is Car3D:
		(vehicle as Car3D)._physics_process(delta)
	elif vehicle is RaceVehicle3D:
		(vehicle as RaceVehicle3D)._physics_process(delta)


func _cross_checkpoint(vehicle: Node3D, cp_idx: int) -> void:
	var cp: Vector3 = track.checkpoints[cp_idx]
	var tangente: Vector3 = track.checkpoint_tangents[cp_idx]
	_set_vehicle_position(vehicle, cp - tangente * 2.0)
	_step_vehicle(vehicle)
	_set_vehicle_position(vehicle, cp + tangente * 2.0)
	_step_vehicle(vehicle)


# Coloca el vehículo en una posición y sincroniza la posición anterior para
# que el salto de prueba no se interprete como un cruce de puerta.
func _teleport_and_sync(vehicle: Node3D, pos: Vector3) -> void:
	_set_vehicle_position(vehicle, pos)
	vehicle._previous_global_position = Vector3(pos.x, 0.0, pos.z)
	_step_vehicle(vehicle)


func _run() -> void:
	var track_scene := load("res://scenes/tracks/ClassicTrack.tscn") as PackedScene
	track = track_scene.instantiate() as Track3D
	root.add_child(track)
	await process_frame

	_test_track_doors()
	_test_sorting()
	await _test_vehicle_progress(true)
	await _test_vehicle_progress(false)
	track.free()

	print("RACE_POSITIONS_RESULT=", all_ok)
	print("RACE_POSITIONS_END")
	quit(0 if all_ok else 1)


func _test_track_doors() -> void:
	print("-- Puertas de checkpoint y progreso en Track3D --")
	_check(track.checkpoints.size() > 2, "La pista genera checkpoints")
	_check(track.checkpoint_tangents.size() == track.checkpoints.size(), "Cada checkpoint tiene tangente de avance")
	_check(track.track_length > 100.0, "La pista calcula su longitud de línea central")

	var cp: Vector3 = track.checkpoints[0]
	var tangente: Vector3 = track.checkpoint_tangents[0]
	var normal := Vector3(-tangente.z, 0.0, tangente.x)
	var atras := cp - tangente * 2.0
	var adelante := cp + tangente * 2.0

	_check(track.checkpoint_crossed(atras, adelante, 0), "Cruzar la puerta hacia adelante cuenta")
	_check(not track.checkpoint_crossed(adelante, atras, 0), "Cruzarla marcha atrás no cuenta")
	var fuera_lateral := normal * (track.track_width * 0.5 + 4.0)
	_check(
		not track.checkpoint_crossed(atras + fuera_lateral, adelante + fuera_lateral, 0),
		"Cruzarla fuera de la calzada no cuenta"
	)

	var cp1: Vector3 = track.checkpoints[1]
	var medio := (cp + cp1) * 0.5
	var fraccion := track.get_checkpoint_fraction(medio, 0)
	_check(fraccion > 0.35 and fraccion < 0.65, "La fracción de tramo es continua entre checkpoints")

	_check(is_equal_approx(Track3D.puntuacion_progreso(1.0), Track3D.PROGRESO_POR_VUELTA), "Fitness de progreso comparte escala por vuelta")
	_check(is_equal_approx(Track3D.puntuacion_progreso(-0.5), 0.0), "El progreso negativo no suma puntos")


func _test_sorting() -> void:
	print("-- Clasificación de carrera --")
	var manager_script := load("res://scripts/SimulationManager3D.gd")
	var manager = manager_script.new()

	var terminado_lento := FakeCar.new()
	terminado_lento.car_id = 1
	terminado_lento.race_finished = true
	terminado_lento.finish_time = 20.0
	terminado_lento.race_progress = 2.0

	var terminado_rapido := FakeCar.new()
	terminado_rapido.car_id = 2
	terminado_rapido.race_finished = true
	terminado_rapido.finish_time = 15.0
	terminado_rapido.race_progress = 2.0

	var vivo := FakeCar.new()
	vivo.car_id = 3
	vivo.race_progress = 1.5
	vivo.is_alive = true

	var muerto := FakeCar.new()
	muerto.car_id = 4
	muerto.race_progress = 1.5
	muerto.is_alive = false

	var rezagado := FakeCar.new()
	rezagado.car_id = 5
	rezagado.race_progress = 0.4
	rezagado.is_alive = true

	var desordenados: Array = [terminado_lento, rezagado, muerto, terminado_rapido, vivo]
	var ordenados: Array = manager.sort_cars_by_race_position(desordenados)
	_check(ordenados[0] == terminado_rapido, "Primero gana el terminado con menor finish_time")
	_check(ordenados[1] == terminado_lento, "Después el otro terminado")
	_check(ordenados[2] == vivo, "No terminados se ordenan por race_progress y vivo antes que DEAD")
	_check(ordenados[3] == muerto, "El muerto con mismo progreso queda detrás del vivo")
	_check(ordenados[4] == rezagado, "El no terminado con menor progreso queda último")
	manager.free()


func _test_vehicle_progress(is_race_vehicle: bool) -> void:
	var etiqueta := "RaceVehicle3D" if is_race_vehicle else "Car3D"
	print("-- Progreso de carrera en %s --" % etiqueta)
	var vehicle
	if is_race_vehicle:
		var scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
		vehicle = scene.instantiate() as RaceVehicle3D
	else:
		var scene := load("res://scenes/Car3D.tscn") as PackedScene
		vehicle = scene.instantiate() as Car3D
	root.add_child(vehicle)
	await process_frame

	vehicle.set_physics_process(false)
	if vehicle is Car3D:
		(vehicle as Car3D).is_frozen = false
		(vehicle as Car3D).is_player = true
	else:
		(vehicle as RaceVehicle3D).is_player = true
	vehicle.track_ref = track
	vehicle.laps_to_finish = 2
	var spawn := Transform3D(Basis.IDENTITY, track.checkpoints[0] - track.checkpoint_tangents[0] * 4.0)
	vehicle.reset_car(spawn)
	_check(vehicle.race_progress == 0.0 and not vehicle.race_finished, "Reiniciar deja progreso en cero y sin terminar")

	# Cruce hacia adelante del primer checkpoint objetivo (índice 1)
	var cp1: Vector3 = track.checkpoints[1]
	var t1: Vector3 = track.checkpoint_tangents[1]
	_set_vehicle_position(vehicle, cp1 - t1 * 2.0)
	_step_vehicle(vehicle)
	_set_vehicle_position(vehicle, cp1 + t1 * 2.0)
	_step_vehicle(vehicle)
	_check(vehicle.current_checkpoint == 1, "Cruzar una puerta hacia adelante avanza al siguiente checkpoint")
	_check(vehicle.checkpoints_passed == 1, "Se registra el paso por checkpoint")
	_check(vehicle.race_progress > 0.0, "El progreso de carrera aumenta al cruzar")
	_check(
		is_equal_approx(vehicle.fitness, Track3D.puntuacion_progreso(vehicle.race_progress) + vehicle.health * 1.5 - vehicle.total_collisions * 12.0),
		"El fitness usa la base compartida de progreso"
	)

	# Retroceder dentro del mismo tramo no suma distancia, y volver a avanzar
	# sobre el tramo ya contado tampoco la duplica.
	var distancia_antes: float = vehicle.distance_traveled
	var progreso_antes: float = vehicle.race_progress
	_set_vehicle_position(vehicle, cp1 - t1 * 2.0)
	_step_vehicle(vehicle)
	_check(vehicle.distance_traveled <= distancia_antes + 0.001, "Retroceder no suma distancia recorrida")
	_set_vehicle_position(vehicle, cp1 + t1 * 2.0)
	_step_vehicle(vehicle)
	_check(vehicle.distance_traveled <= distancia_antes + 0.001, "Reavanzar un tramo ya contado no duplica distancia")
	_check(vehicle.race_progress >= progreso_antes - 0.001, "El progreso no se pierde al volver a la posición previa")

	# Marcha atrás no avanza el siguiente checkpoint ni suma metros
	var cp2: Vector3 = track.checkpoints[2]
	var t2: Vector3 = track.checkpoint_tangents[2]
	_teleport_and_sync(vehicle, cp2 + t2 * 2.0)
	var distancia_tras_adelante: float = vehicle.distance_traveled
	_set_vehicle_position(vehicle, cp2 - t2 * 2.0)
	_step_vehicle(vehicle)
	_check(vehicle.current_checkpoint == 1, "Cruzar una puerta marcha atrás no avanza")
	_check(vehicle.distance_traveled <= distancia_tras_adelante + 0.001, "Retroceder no suma distancia recorrida")

	# Fuera de la calzada no cuenta
	var normal2 := Vector3(-t2.z, 0.0, t2.x)
	var fuera := normal2 * (track.track_width * 0.5 + 4.0)
	_teleport_and_sync(vehicle, cp2 - t2 * 2.0 + fuera)
	_set_vehicle_position(vehicle, cp2 + t2 * 2.0 + fuera)
	_step_vehicle(vehicle)
	_check(vehicle.current_checkpoint == 1, "Cruzar una puerta fuera de la pista no avanza")

	# Vuelta completa y bandera a cuadros
	vehicle.reset_car(spawn)
	vehicle.set_physics_process(false)
	var total_cp := track.checkpoints.size()
	var objetivo := 1 % total_cp
	for i in range(total_cp):
		_cross_checkpoint(vehicle, objetivo)
		objetivo = (objetivo + 1) % total_cp
	_check(vehicle.current_lap == 1, "Completar todas las puertas suma una vuelta")
	_check(vehicle.current_checkpoint == 0, "Tras la vuelta el siguiente objetivo reinicia en meta")
	_check(not vehicle.race_finished, "Con 1 vuelta de 2 todavía no termina")

	for i in range(total_cp):
		_cross_checkpoint(vehicle, objetivo)
		objetivo = (objetivo + 1) % total_cp
	_check(vehicle.current_lap == 2, "Completar la segunda vuelta alcanza laps_to_finish")
	_check(vehicle.race_finished, "Al cruzar meta en la vuelta final se marca race_finished")
	_check(vehicle.finish_time >= 0.0, "Se registra finish_time al terminar")
	_check(vehicle.race_progress >= 1.9, "El progreso final refleja las dos vueltas")
	_check(vehicle.distance_traveled > 0.0, "La distancia recorrida se acumula sólo por avance real")

	vehicle.free()
