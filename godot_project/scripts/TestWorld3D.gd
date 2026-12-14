extends Node3D

@onready var car: Car3D = $Car3D
@onready var camera: CameraRig3D = $CameraRig3D
@onready var health_label: Label = $CanvasLayer/HUD/HealthLabel
@onready var speed_label: Label = $CanvasLayer/HUD/SpeedLabel
@onready var turbo_label: Label = $CanvasLayer/HUD/TurboLabel
@onready var camera_label: Label = $CanvasLayer/HUD/CameraLabel


func _ready() -> void:
	car.is_player = true
	car.car_name = "Auto de prueba"
	car.car_id = 1

	camera.make_current()
	camera.current_mode = CameraRig3D.CameraMode.CHASE_CAM
	camera.target_car = car
	camera.is_player_driving = true
	camera_label.text = "Camara: tercera persona [V]"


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
	speed_label.text = "Velocidad: %.0f km/h" % abs(car.speed * 3.6)
	health_label.text = "Salud: %.0f%%" % car.health
	turbo_label.text = "Turbo: %.0f%%" % car.turbo


func reset_car() -> void:
	var spawn := Transform3D(
		Basis.IDENTITY,
		Vector3(0.0, 1.0, 8.0)
	)
	car.reset_car(spawn)
	camera.focus_on_car(car)


func update_camera_label() -> void:
	camera_label.text = "Camara: %s [V]" % camera.get_mode_name()
