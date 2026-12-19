extends SceneTree

# Verificación del efecto de la Trampa de Aceite (OilTrap, clase C++).
# Comprueba: valores por defecto, inversión de controles, reinicio del
# temporizador, consumo del charco y mancha en pantalla sólo para el jugador.

var stage := 0
var t := 0.0
var all_ok := true

var car_packed: PackedScene
var player_car: RaceVehicle3D
var ai_car: RaceVehicle3D
var trap_consume: Node
var trap_persistent: Node
var overlay: CanvasLayer

func _check(cond: bool, label: String) -> void:
	if cond:
		print("  [OK] ", label)
	else:
		all_ok = false
		print("  [FAIL] ", label)

func _finish() -> void:
	print("OIL_TRAP_RESULT=", all_ok)
	print("OIL_TRAP_END")
	quit(0 if all_ok else 1)

func _make_overlay() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "OilOverlay"
	layer.set_script(load("res://scripts/ui/OilOverlay.gd"))
	layer.add_to_group("oil_overlay")
	var smudge := ColorRect.new()
	smudge.name = "Smudge"
	layer.add_child(smudge)
	return layer

func _initialize() -> void:
	print("OIL_TRAP_BEGIN")

	overlay = _make_overlay()
	root.add_child(overlay)

	car_packed = load("res://scenes/vehicle_body_3d.tscn")
	_check(car_packed != null, "vehicle_body_3d.tscn carga")
	if car_packed == null:
		_finish()
		return

	player_car = car_packed.instantiate() as RaceVehicle3D
	player_car.is_player = true
	root.add_child(player_car)

	var trap_packed: PackedScene = load("res://scenes/Trampas/oil_trap.tscn")
	_check(trap_packed != null, "oil_trap.tscn carga")
	if trap_packed == null:
		_finish()
		return

	# Los charcos se colocan lejos de los autos para no autoactivarse por física;
	# la interacción se invoca explícitamente con el cuerpo del vehículo.
	trap_consume = trap_packed.instantiate()
	_check(trap_consume.get_script() == null, "OilTrap es clase nativa C++ (sin script GDScript)")
	trap_consume.position = Vector3(100, 0, 0)
	root.add_child(trap_consume)

	_check(is_equal_approx(float(trap_consume.get("effect_duration")), 5.0), "effect_duration por defecto 5.0")
	_check(bool(trap_consume.get("consume_on_trigger")) == true, "consume_on_trigger por defecto true")
	_check(is_equal_approx(float(trap_consume.get("disappear_delay")), 1.5), "disappear_delay por defecto 1.5")

	trap_consume.set("effect_duration", 0.8)
	_check(is_equal_approx(float(trap_consume.get("effect_duration")), 0.8), "effect_duration editable")
	trap_consume.set("disappear_delay", 1.5)
	_check(is_equal_approx(float(trap_consume.get("disappear_delay")), 1.5), "disappear_delay editable")

	var trap_visual = trap_consume.get_node_or_null("VisualContainer")
	_check(trap_visual != null, "VisualContainer presente para poder sustituir el modelo")

	trap_persistent = trap_packed.instantiate()
	trap_persistent.set("consume_on_trigger", false)
	trap_persistent.set("effect_duration", 2.0)
	trap_persistent.position = Vector3(200, 0, 0)
	root.add_child(trap_persistent)
	_check(bool(trap_persistent.get("consume_on_trigger")) == false, "consume_on_trigger editable a false")

func _process(delta: float) -> bool:
	t += delta

	if stage == 0 and t > 0.15:
		stage = 1
		trap_consume.call("_on_body_entered", player_car)
		_check(player_car.is_under_oil_effect(), "El jugador queda afectado al pisar el charco")
		_check(player_car.oil_controls_inverted, "Los controles del jugador se invierten")
		_check(overlay.call("is_smudge_visible"), "La mancha aparece para el jugador")

		# Reiniciar el temporizador mientras ya está afectado.
		player_car.apply_oil_effect(1.0)
		_check(player_car.oil_effect_remaining > 0.9, "El temporizador se reinicia al pisar otro aceite")
		_check(player_car.oil_controls_inverted, "Los controles siguen invertidos sin doble inversión")

	elif stage == 1 and t > 0.45:
		stage = 2
		var consume_area := trap_consume.get_node_or_null("Area3D") as Area3D
		_check(is_instance_valid(trap_consume), "El charco sigue existiendo durante disappear_delay")
		_check(consume_area != null and consume_area.monitoring, "El Area3D del charco sigue activo durante disappear_delay")
		_check(bool(trap_consume.get_node("VisualContainer").visible), "El visual del charco sigue visible durante disappear_delay")
		_check(player_car.is_under_oil_effect(), "El efecto sigue activo durante su duración")

	elif stage == 2 and t > 1.45:
		stage = 3
		_check(is_instance_valid(trap_consume), "El charco aún no ha desaparecido justo antes de 1.5 s")
		_check(not player_car.is_under_oil_effect(), "El efecto termina al agotarse el tiempo")
		_check(not player_car.oil_controls_inverted, "Los controles vuelven a la normalidad")
		_check(not overlay.call("is_smudge_visible"), "La mancha desaparece al terminar")

		# Crear el auto IA ahora y disparar el charco persistente.
		ai_car = car_packed.instantiate() as RaceVehicle3D
		ai_car.is_player = false
		root.add_child(ai_car)
		ai_car.global_position = Vector3(40, 0.381, 0)

	elif stage == 3 and t > 1.8:
		stage = 4
		_check(not is_instance_valid(trap_consume), "El charco con consume_on_trigger=true se libera a los 1.5 s")
		trap_persistent.call("_on_body_entered", ai_car)
		_check(ai_car.is_under_oil_effect(), "Un auto IA también sufre el aceite")
		_check(ai_car.oil_controls_inverted, "Al auto IA se le invierten los controles")
		_check(not overlay.call("is_smudge_visible"), "El aceite de la IA NO mancha la pantalla del jugador")

	elif stage == 4 and t > 1.95:
		stage = 5
		_check(is_instance_valid(trap_persistent), "El charco con consume_on_trigger=false permanece")

		# La mancha no debe quedarse atascada si el jugador muere con aceite.
		player_car.apply_oil_effect(5.0)
		_check(overlay.call("is_smudge_visible"), "La mancha reaparece al volver a pisar aceite")
		player_car.die()
		_check(not player_car.is_under_oil_effect(), "Morir cancela el efecto de aceite")
		_check(not overlay.call("is_smudge_visible"), "Morir retira la mancha de la pantalla")

	elif stage == 5 and t > 2.1:
		stage = 6
		_check(not overlay.call("is_smudge_visible"), "La mancha sigue oculta tras morir")
		_finish()

	return false
