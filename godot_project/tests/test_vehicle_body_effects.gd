extends SceneTree

var all_ok := true
var vehicle: VehicleBody3D
var overlay: CanvasLayer


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _finish() -> void:
	print("VEHICLE_BODY_EFFECTS_RESULT=", all_ok)
	print("VEHICLE_BODY_EFFECTS_END")
	quit(0 if all_ok else 1)


## Simula una tecla física (el vehículo nuevo lee teclas físicas A/D/W/S,
## no acciones del mapa de entrada). Devuelve void y actualiza el estado real
## de Input, de modo que `LocalPlayerControls3D` reciba la entrada.
func _press_physical_key(keycode: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = pressed
	Input.parse_input_event(event)
	# Godot acumula los eventos de entrada hasta el final del frame; hay que
	# forzar su aplicación para que `is_physical_key_pressed` los vea.
	Input.flush_buffered_events()


func _initialize() -> void:
	print("VEHICLE_BODY_EFFECTS_BEGIN")
	call_deferred("_test_effects")


func _test_effects() -> void:
	overlay = CanvasLayer.new()
	overlay.set_script(load("res://scripts/ui/OilOverlay.gd"))
	overlay.add_to_group("oil_overlay")
	var smudge := ColorRect.new()
	smudge.name = "Smudge"
	overlay.add_child(smudge)
	root.add_child(overlay)

	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	vehicle = vehicle_scene.instantiate() as VehicleBody3D
	vehicle.is_player = true
	root.add_child(vehicle)
	await process_frame

	_test_turbo()
	_test_speed_reducer()
	_test_oil()
	_test_reset_clears_effects()
	_finish()


func _test_turbo() -> void:
	var obstacle_scene := load("res://scenes/obstacles/turbo_obstacle.tscn") as PackedScene
	var obstacle := obstacle_scene.instantiate()
	obstacle.set("destroy_disappear_delay", 10.0)
	root.add_child(obstacle)
	vehicle.turbo = 30.0
	obstacle.call("_on_body_entered", vehicle)
	_check(is_equal_approx(vehicle.turbo, 55.0), "El obstáculo recarga turbo en VehicleBody3D")

	vehicle._update_turbo(0.5, 1.0, true)
	_check(vehicle.turbo_active and is_equal_approx(vehicle.turbo, 45.0), "El turbo consume 10 % en medio segundo al acelerar")
	_check(is_equal_approx(vehicle._get_effective_acceleration(), vehicle.potencia * 1.5), "El turbo aumenta la aceleración un 50 %")
	_check(is_equal_approx(vehicle._get_effective_max_speed(), vehicle.max_speed * 1.25), "El turbo aumenta la velocidad máxima")
	vehicle._update_turbo(0.1, 0.0, true)
	_check(not vehicle.turbo_active, "El turbo se desactiva al dejar de acelerar")

	vehicle.turbo = vehicle.turbo_max - 5.0
	vehicle.recharge_turbo(20.0)
	_check(is_equal_approx(vehicle.turbo, vehicle.turbo_max), "La recarga no supera el máximo de turbo")


func _test_speed_reducer() -> void:
	var reducer_scene := load("res://scenes/obstacles/reductor_velocidad.tscn") as PackedScene
	var reducer_root := reducer_scene.instantiate()
	root.add_child(reducer_root)
	var reducer := reducer_root.get_node("Detector") as ReductorVelocidad
	reducer.call("_on_body_entered", vehicle)

	_check(reducer.active_cars.has(vehicle.get_instance_id()), "El reductor reconoce VehicleBody3D")
	_check(vehicle.speed_modifiers.has(reducer.get_instance_id()), "El reductor aplica su modificador al vehículo")
	_check(is_equal_approx(vehicle._get_effective_max_speed(), vehicle.max_speed * reducer.max_speed_factor), "El reductor limita la velocidad máxima")
	_check(is_equal_approx(vehicle._get_effective_drag_multiplier(), reducer.drag_multiplier), "El reductor aumenta el arrastre")

	vehicle.linear_velocity = Vector3(0.0, 0.0, 20.0)
	_press_physical_key(KEY_W, true)
	vehicle._physics_process(1.0 / 60.0)
	_press_physical_key(KEY_W, false)
	_check(vehicle.engine_force == 0.0, "El reductor corta el motor al superar su límite")
	_check(vehicle.get_node("VehicleWheel3D").brake > 0.0, "El reductor frena si el vehículo supera su límite")

	reducer.call("_on_body_exited", vehicle)
	_check(is_equal_approx(vehicle.speed_modifiers[reducer.get_instance_id()].recovery_timer, reducer.recovery_time), "Al salir empieza la recuperación")
	vehicle._update_speed_modifiers(reducer.recovery_time * 0.5)
	_check(is_equal_approx(vehicle._get_effective_max_speed(), vehicle.max_speed * 0.7), "La velocidad se recupera progresivamente")
	vehicle._update_speed_modifiers(reducer.recovery_time * 0.5)
	_check(vehicle.speed_modifiers.is_empty(), "El modificador se elimina al completar la recuperación")


func _test_oil() -> void:
	var trap_scene := load("res://scenes/obstacles/oil_trap.tscn") as PackedScene
	var trap := trap_scene.instantiate()
	trap.set("effect_duration", 2.0)
	trap.set("consume_on_trigger", false)
	root.add_child(trap)
	trap.call("_on_body_entered", vehicle)

	_check(vehicle.is_under_oil_effect(), "La trampa de aceite afecta a VehicleBody3D")
	_check(vehicle.oil_controls_inverted, "El aceite invierte la dirección")
	_check(overlay.call("is_smudge_visible"), "El aceite muestra la mancha al jugador")

	# Referencia sin aceite: con la tecla A el giro sale en sentido positivo.
	vehicle.clear_oil_effect()
	vehicle.steering = 0.0
	_press_physical_key(KEY_A, true)
	vehicle._physics_process(1.0 / 60.0)
	var normal_steering: float = vehicle.steering
	_press_physical_key(KEY_A, false)
	_check(normal_steering > 0.0, "Sin aceite el giro responde en el sentido normal")

	# Con aceite, la misma entrada produce el giro contrario.
	vehicle.apply_oil_effect(2.0)
	vehicle.steering = 0.0
	_press_physical_key(KEY_A, true)
	vehicle._physics_process(1.0 / 60.0)
	var inverted_steering: float = vehicle.steering
	_press_physical_key(KEY_A, false)
	_check(inverted_steering < 0.0, "El aceite invierte el giro durante la conducción")
	_check(is_equal_approx(inverted_steering, -normal_steering), "La inversión del giro es simétrica")

	vehicle._update_oil_effect(1.0)
	_check(vehicle.is_under_oil_effect(), "El aceite permanece activo hasta agotar su tiempo")
	vehicle._update_oil_effect(1.0)
	_check(not vehicle.is_under_oil_effect() and not vehicle.oil_controls_inverted, "El aceite termina y restaura la dirección")
	_check(not overlay.call("is_smudge_visible"), "La mancha desaparece al terminar el aceite")


func _test_reset_clears_effects() -> void:
	vehicle.turbo = 10.0
	vehicle.add_speed_modifier(self, {"max_speed_factor": 0.5})
	vehicle.apply_oil_effect(5.0)
	vehicle.reset_car(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 8.0)))

	_check(is_equal_approx(vehicle.turbo, vehicle.turbo_max), "Reiniciar restaura el turbo")
	_check(vehicle.speed_modifiers.is_empty(), "Reiniciar elimina los modificadores de velocidad")
	_check(not vehicle.is_under_oil_effect(), "Reiniciar cancela el aceite")
	_check(not overlay.call("is_smudge_visible"), "Reiniciar oculta la mancha de aceite")
