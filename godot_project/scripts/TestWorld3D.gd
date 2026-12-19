extends Node3D

const CAR3D_SCENE: PackedScene = preload("res://scenes/Car3D.tscn")
const VEHICLE_BODY_SCENE: PackedScene = preload("res://scenes/vehicle_body_3d.tscn")
const FREEZE_POWER_PICKUP_SCENE: PackedScene = preload("res://scenes/Poderes/Generadores/freeze_power_pickup.tscn")
const SPLIT_SCREEN_SCRIPT: Script = preload("res://scripts/SplitScreenManager3D.gd")

@onready var car: Node3D = $Car3D
@onready var camera: CameraRig3D = $CameraRig3D
@onready var health_label: Label = $CanvasLayer/HUD/HealthLabel
@onready var speed_label: Label = $CanvasLayer/HUD/SpeedLabel
@onready var turbo_label: Label = $CanvasLayer/HUD/TurboLabel
@onready var camera_label: Label = $CanvasLayer/HUD/CameraLabel
@onready var vehicle_selector: OptionButton = $CanvasLayer/HUD/InfoPanel/VBox/VehicleSelector
@onready var player_count_selector: OptionButton = $CanvasLayer/HUD/InfoPanel/VBox/PlayerCountSelector

var second_car: Node3D = null
var player_count: int = 1
var split_screen: SplitScreenManager3D = null


func _ready() -> void:
	vehicle_selector.add_item("Carro clásico (Car3D)", 0)
	vehicle_selector.add_item("Vehículo nuevo (VehicleBody3D)", 1)
	vehicle_selector.select(1)
	vehicle_selector.item_selected.connect(_on_vehicle_selected)

	player_count_selector.add_item("1 jugador", 1)
	player_count_selector.add_item("2 jugadores", 2)
	player_count_selector.select(0)
	player_count_selector.item_selected.connect(_on_player_count_selected)

	if car is Car3D:
		car.is_player = true
		car.car_name = "Auto de prueba"
		car.car_id = 1
		car.manual_control_slot = LocalPlayerControls3D.PlayerSlot.JUGADOR_1
	elif car is VehicleBody3D:
		car.is_player = true
		car.car_name = "Auto de prueba"
		car.car_id = 1
		car.manual_control_slot = LocalPlayerControls3D.PlayerSlot.JUGADOR_1
		var built_in_camera := car.get_node_or_null("CameraRig3D")
		if built_in_camera != null:
			car.remove_child(built_in_camera)
			built_in_camera.queue_free()

	split_screen = SPLIT_SCREEN_SCRIPT.new()
	split_screen.name = "SplitScreenManager3D"
	add_child(split_screen)

	var freeze_pickup := FREEZE_POWER_PICKUP_SCENE.instantiate() as Node3D
	if freeze_pickup == null:
		push_error("No se pudo crear la base de congelación del mundo de pruebas.")
	else:
		freeze_pickup.name = "FreezePowerPickupTest"
		freeze_pickup.position = Vector3(0.0, 0.05, 0.0)
		add_child(freeze_pickup)

	camera.make_current()
	camera.current_mode = CameraRig3D.CameraMode.CHASE_CAM
	camera.target_car = car
	camera.is_player_driving = true
	camera_label.text = "Cámara: tercera persona [V]"
	_update_vehicle_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_select"):
		reset_car()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_V:
		camera.cycle_camera_mode()
		camera.is_player_driving = true
		update_camera_label()
	# [F5] reinicia la escena de pruebas; [R] queda reservado para reaparecer.
	elif event is InputEventKey and event.pressed and event.keycode == KEY_F5:
		reset_car()


func _process(_delta: float) -> void:
	if car is Car3D:
		speed_label.text = "Velocidad: %.0f km/h" % abs(car.speed * 3.6)
		health_label.text = "Salud: %.0f%%" % car.health
		turbo_label.text = "Turbo: %.0f%%" % car.turbo
	elif car is VehicleBody3D:
		speed_label.text = "Velocidad: %.0f km/h" % (car.linear_velocity.length() * 3.6)
		health_label.text = "Salud: %.0f%%" % car.health
		turbo_label.text = "Turbo: %.0f%%" % car.turbo


func reset_car() -> void:
	if car is Car3D:
		var spawn := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 8.0))
		car.reset_car(spawn)
	elif car is VehicleBody3D:
		var spawn := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, 8.0))
		car.reset_car(spawn)
	if is_instance_valid(second_car):
		if second_car is Car3D:
			second_car.reset_car(Transform3D(Basis.IDENTITY, Vector3(3.0, 0.0, 8.0)))
		elif second_car is VehicleBody3D:
			second_car.reset_car(Transform3D(Basis(Vector3.UP, PI), Vector3(3.0, 0.0, 8.0)))
	camera.focus_on_car(car, true)
	split_screen.update_targets([car, second_car] if is_instance_valid(second_car) else [car])


func execute_freeze_power(source: Node3D, duration: float) -> bool:
	if player_count < 2 or duration <= 0.0 or not is_instance_valid(source):
		return false
	var target: Node3D = null
	if source == car:
		target = second_car
	elif source == second_car:
		target = car
	if not is_instance_valid(target) or not target.has_method("apply_temporary_freeze"):
		return false
	return bool(target.call("apply_temporary_freeze", duration))


func can_expire_power_freeze() -> bool:
	return true


func _on_vehicle_selected(index: int) -> void:
	if index < 0 or index > 1:
		push_error("La selección de vehículo no es válida.")
		return
	if (index == 0 and car is Car3D) or (index == 1 and car is VehicleBody3D):
		return
	_replace_primary_and_optional_second(index)
	_update_vehicle_hud()


func _on_player_count_selected(index: int) -> void:
	match index:
		0:
			_set_player_count(1)
		1:
			_set_player_count(2)
		_:
			push_error("La cantidad de jugadores no es válida.")


func _set_player_count(count: int) -> void:
	if count < 1 or count > 2:
		push_error("Sólo se admite uno o dos jugadores locales.")
		return
	player_count = count

	if count == 1:
		if is_instance_valid(second_car):
			remove_child(second_car)
			second_car.queue_free()
			second_car = null
		if car is Car3D:
			car.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 8.0))
		elif car is VehicleBody3D:
			car.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, 8.0))
		if split_screen:
			split_screen.disable()
		camera.target_car = car
		camera.make_current()
		camera.focus_on_car(car, true)
		return

	if not is_instance_valid(second_car):
		second_car = _instantiate_vehicle(car is VehicleBody3D)
		add_child(second_car)
	_configure_two_player_positions()
	split_screen.configure([car, second_car], get_viewport())


func _replace_primary_and_optional_second(vehicle_index: int) -> void:
	var has_second := is_instance_valid(second_car)
	var next_car := _instantiate_vehicle(vehicle_index == 1)
	remove_child(car)
	car.queue_free()
	car = next_car
	add_child(car)

	if has_second:
		var next_second := _instantiate_vehicle(vehicle_index == 1)
		remove_child(second_car)
		second_car.queue_free()
		second_car = next_second
		add_child(second_car)
		_configure_two_player_positions()

	if is_instance_valid(second_car):
		_configure_two_player_positions()
	else:
		_configure_one_player_position()

	camera.target_car = car
	camera.current_mode = CameraRig3D.CameraMode.CHASE_CAM
	camera.is_player_driving = true
	camera.make_current()
	camera.focus_on_car(car, true)
	camera_label.text = "Cámara: tercera persona [V]"
	if split_screen:
		if is_instance_valid(second_car):
			split_screen.configure([car, second_car], get_viewport())
		else:
			split_screen.disable()


func _instantiate_vehicle(use_vehicle_body: bool) -> Node3D:
	if not use_vehicle_body:
		var new_car := CAR3D_SCENE.instantiate() as Car3D
		new_car.is_player = true
		new_car.car_name = "Auto de prueba"
		new_car.car_id = 1
		new_car.manual_control_slot = LocalPlayerControls3D.PlayerSlot.JUGADOR_1
		return new_car

	var new_vehicle := VEHICLE_BODY_SCENE.instantiate() as VehicleBody3D
	new_vehicle.is_player = true
	new_vehicle.manual_control_slot = LocalPlayerControls3D.PlayerSlot.JUGADOR_1
	var built_in_camera := new_vehicle.get_node_or_null("CameraRig3D")
	if built_in_camera != null:
		new_vehicle.remove_child(built_in_camera)
		built_in_camera.queue_free()
	return new_vehicle


func _configure_one_player_position() -> void:
	if car is Car3D:
		car.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 8.0))
	elif car is VehicleBody3D:
		car.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, 8.0))
	if car is Node:
		car.manual_control_slot = LocalPlayerControls3D.PlayerSlot.JUGADOR_1


func _configure_two_player_positions() -> void:
	if car is Car3D:
		car.transform = Transform3D(Basis.IDENTITY, Vector3(-3.0, 0.0, 8.0))
	elif car is VehicleBody3D:
		car.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-3.0, 0.0, 8.0))
	car.manual_control_slot = LocalPlayerControls3D.PlayerSlot.JUGADOR_1

	if is_instance_valid(second_car):
		if second_car is Car3D:
			second_car.transform = Transform3D(Basis.IDENTITY, Vector3(3.0, 0.0, 8.0))
		elif second_car is VehicleBody3D:
			second_car.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(3.0, 0.0, 8.0))
		second_car.manual_control_slot = LocalPlayerControls3D.PlayerSlot.JUGADOR_2


func _update_vehicle_hud() -> void:
	health_label.visible = true
	turbo_label.visible = true


func update_camera_label() -> void:
	camera_label.text = "Cámara: %s [V]" % camera.get_mode_name()
