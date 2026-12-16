extends SceneTree

const ESCENA_VEHICULO: PackedScene = preload("res://scenes/vehicle_body_3d.tscn")
const SCRIPT_DESENFOQUE: Script = preload("res://scripts/ui/DesenfoqueTurbo.gd")

var todas_correctas: bool = true


func _initialize() -> void:
	call_deferred("_probar_efecto_visual")


func _comprobar(condicion: bool, descripcion: String) -> void:
	if condicion:
		print("  [OK] ", descripcion)
	else:
		todas_correctas = false
		push_error("  [FAIL] " + descripcion)


func _probar_efecto_visual() -> void:
	var desenfoque = SCRIPT_DESENFOQUE.new()
	root.add_child(desenfoque)
	_comprobar(desenfoque.layer == 0, "El desenfoque queda debajo del HUD")

	var vehiculo := ESCENA_VEHICULO.instantiate() as RaceVehicle3D
	vehiculo.is_player = false
	root.add_child(vehiculo)
	_comprobar(vehiculo.is_in_group("conductores_turbo"), "VehicleBody3D se registra para el efecto")
	vehiculo.turbo_active = true
	desenfoque._process(0.1)
	var pantalla := desenfoque.get_node("Desenfoque") as ColorRect
	_comprobar(not pantalla.visible, "El turbo de un vehículo IA no activa el desenfoque")

	vehiculo.is_player = true
	desenfoque._process(0.1)
	var material_desenfoque := pantalla.material as ShaderMaterial
	_comprobar(pantalla.visible, "El desenfoque aparece con el turbo del jugador")
	_comprobar(
		float(material_desenfoque.get_shader_parameter("intensidad_efecto")) > 0.0,
		"La intensidad del desenfoque aumenta al activar el turbo"
	)

	var camara := CameraRig3D.new()
	camara.current_mode = CameraRig3D.CameraMode.OVERVIEW_ISOMETRIC
	camara.smooth_speed = 1000.0
	camara.is_player_driving = true
	camara.target_car = vehiculo
	root.add_child(camara)
	vehiculo.turbo_active = false
	camara._physics_process(1.0)
	var posicion_sin_turbo := camara.global_position
	vehiculo.turbo_active = true
	camara._physics_process(0.1)
	_comprobar(
		camara.global_position.distance_to(posicion_sin_turbo) > 0.001,
		"La cámara recibe una sacudida sutil durante el turbo"
	)
	vehiculo.turbo_active = false
	camara._physics_process(1.0)
	_comprobar(
		camara.global_position.distance_to(posicion_sin_turbo) < 0.001,
		"La cámara vuelve suavemente a su posición al terminar el turbo"
	)

	var segundo_vehiculo := ESCENA_VEHICULO.instantiate() as RaceVehicle3D
	root.add_child(segundo_vehiculo)
	var pantalla_dividida := SplitScreenManager3D.new()
	root.add_child(pantalla_dividida)
	pantalla_dividida.configure([vehiculo, segundo_vehiculo], root)
	_comprobar(
		pantalla_dividida.layer < desenfoque.layer,
		"El desenfoque también queda sobre la vista dividida y debajo del HUD"
	)
	pantalla_dividida.disable()

	desenfoque._process(1.0)
	_comprobar(not pantalla.visible, "El desenfoque desaparece al desactivar el turbo")

	print("EFECTO_VISUAL_TURBO_RESULTADO=", todas_correctas)
	vehiculo.queue_free()
	segundo_vehiculo.queue_free()
	camara.queue_free()
	pantalla_dividida.queue_free()
	desenfoque.queue_free()
	await process_frame
	quit(0 if todas_correctas else 1)
