extends SceneTree

var all_ok := true
var test_world: Node


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		print("  [FAIL] ", description)


func _finish() -> void:
	print("VEHICLE_SELECTION_RESULT=", all_ok)
	print("VEHICLE_SELECTION_END")
	quit(0 if all_ok else 1)


func _initialize() -> void:
	print("VEHICLE_SELECTION_BEGIN")
	var packed_scene := load("res://scenes/TestWorld3D.tscn") as PackedScene
	_check(packed_scene != null, "Escena de pruebas carga")
	if packed_scene == null:
		_finish()
		return

	test_world = packed_scene.instantiate()
	root.add_child(test_world)
	call_deferred("_test_vehicle_choices")


func _test_vehicle_choices() -> void:
	await process_frame

	var selector := test_world.get_node("CanvasLayer/HUD/InfoPanel/VBox/VehicleSelector") as OptionButton
	var camera := test_world.get_node("CameraRig3D") as CameraRig3D
	_check(test_world.get("car") is VehicleBody3D, "VehicleBody3D está seleccionado al iniciar")
	_check(selector.item_count == 2, "Selector ofrece los dos vehículos")

	selector.select(1)
	test_world.call("_on_vehicle_selected", 1)
	var selected_vehicle: Node3D = test_world.get("car") as Node3D
	_check(selected_vehicle is VehicleBody3D, "Se puede cambiar a VehicleBody3D")
	_check(camera.target_car == selected_vehicle, "La cámara sigue al VehicleBody3D")
	_check(test_world.get_node("CanvasLayer/HUD/HealthLabel").visible, "Salud se muestra en VehicleBody3D")
	_check(test_world.get_node("CanvasLayer/HUD/TurboLabel").visible, "Turbo se muestra en VehicleBody3D")
	var body_vehicle := selected_vehicle as VehicleBody3D
	_check(body_vehicle != null, "El vehículo seleccionado es un VehicleBody3D válido")
	if body_vehicle != null:
		body_vehicle.turbo = 40.0
		body_vehicle.take_damage(25.0)
		test_world.call("_process", 0.0)
		_check(
			test_world.get_node("CanvasLayer/HUD/HealthLabel").text == "Salud: 75%",
			"El HUD muestra el daño recibido por VehicleBody3D"
		)
		_check(
			test_world.get_node("CanvasLayer/HUD/TurboLabel").text == "Turbo: 40%",
			"El HUD muestra el turbo de VehicleBody3D"
		)

	selector.select(0)
	test_world.call("_on_vehicle_selected", 0)
	selected_vehicle = test_world.get("car") as Node3D
	_check(selected_vehicle is Car3D, "Se puede volver a Car3D")
	_check(camera.target_car == selected_vehicle, "La cámara vuelve a seguir a Car3D")
	_check(test_world.get_node("CanvasLayer/HUD/HealthLabel").visible, "Salud vuelve a mostrarse en Car3D")
	_check(test_world.get_node("CanvasLayer/HUD/TurboLabel").visible, "Turbo vuelve a mostrarse en Car3D")

	_finish()
