extends Node3D

const CAR3D_SCENE: PackedScene = preload("res://scenes/Car3D.tscn")
const VEHICLE_BODY_SCENE: PackedScene = preload("res://scenes/vehicle_body_3d.tscn")

@onready var car: Node3D = $Car3D
@onready var camera: CameraRig3D = $CameraRig3D
@onready var health_label: Label = $CanvasLayer/HUD/HealthLabel
@onready var speed_label: Label = $CanvasLayer/HUD/SpeedLabel
@onready var turbo_label: Label = $CanvasLayer/HUD/TurboLabel
@onready var camera_label: Label = $CanvasLayer/HUD/CameraLabel
@onready var vehicle_selector: OptionButton = $CanvasLayer/HUD/InfoPanel/VBox/VehicleSelector


func _ready() -> void:
	vehicle_selector.add_item("Carro clásico (Car3D)", 0)
	vehicle_selector.add_item("Vehículo nuevo (VehicleBody3D)", 1)
	vehicle_selector.select(0)
	vehicle_selector.item_selected.connect(_on_vehicle_selected)

	if car is Car3D:
		car.is_player = true
		car.car_name = "Auto de prueba"
		car.car_id = 1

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
	elif event is InputEventKey and event.pressed and event.keycode == KEY_R:
		reset_car()


func _process(_delta: float) -> void:
	if car is Car3D:
		speed_label.text = "Velocidad: %.0f km/h" % abs(car.speed * 3.6)
		health_label.text = "Salud: %.0f%%" % car.health
		turbo_label.text = "Turbo: %.0f%%" % car.turbo
	elif car is VehicleBody3D:
		speed_label.text = "Velocidad: %.0f km/h" % (car.linear_velocity.length() * 3.6)


func reset_car() -> void:
	if car is Car3D:
		var spawn := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 8.0))
		car.reset_car(spawn)
	elif car is VehicleBody3D:
		var spawn := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, 8.0))
		car.global_transform = spawn
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.engine_force = 0.0
		car.steering = 0.0
		car.sleeping = false
	camera.focus_on_car(car, true)


func _on_vehicle_selected(index: int) -> void:
	if index < 0 or index > 1:
		push_error("La selección de vehículo no es válida.")
		return
	if (index == 0 and car is Car3D) or (index == 1 and car is VehicleBody3D):
		return

	var next_car: Node3D
	if index == 0:
		var new_car := CAR3D_SCENE.instantiate() as Car3D
		new_car.is_player = true
		new_car.car_name = "Auto de prueba"
		new_car.car_id = 1
		new_car.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 8.0))
		next_car = new_car
	else:
		var new_vehicle := VEHICLE_BODY_SCENE.instantiate() as VehicleBody3D
		var built_in_camera := new_vehicle.get_node_or_null("CameraRig3D")
		if built_in_camera != null:
			new_vehicle.remove_child(built_in_camera)
			built_in_camera.queue_free()
		new_vehicle.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, 8.0))
		next_car = new_vehicle

	remove_child(car)
	car.queue_free()
	car = next_car
	add_child(car)

	camera.target_car = car
	camera.current_mode = CameraRig3D.CameraMode.CHASE_CAM
	camera.is_player_driving = true
	camera.make_current()
	camera.focus_on_car(car, true)
	camera_label.text = "Cámara: tercera persona [V]"
	_update_vehicle_hud()


func _update_vehicle_hud() -> void:
	var supports_car3d_stats := car is Car3D
	health_label.visible = supports_car3d_stats
	turbo_label.visible = supports_car3d_stats


func update_camera_label() -> void:
	camera_label.text = "Cámara: %s [V]" % camera.get_mode_name()
