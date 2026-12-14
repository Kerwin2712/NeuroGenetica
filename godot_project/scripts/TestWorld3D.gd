extends Node3D

@onready var car: VehicleBody3D = $GD3DPlayer
@onready var camera: CameraRig3D = $GD3DPlayer/CameraRig3D
@onready var speed_label: Label = $CanvasLayer/HUD/SpeedLabel
@onready var camera_label: Label = $CanvasLayer/HUD/CameraLabel


func _ready() -> void:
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
	speed_label.text = "Velocidad: %.0f km/h" % (car.linear_velocity.length() * 3.6)


func reset_car() -> void:
	var spawn := Transform3D(
		Basis.IDENTITY,
		Vector3(-11.0, 0.0, -3.0)
	)
	car.global_transform = spawn
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.engine_force = 0.0
	car.steering = 0.0
	car.sleeping = false
	camera.focus_on_car(car, true)


func update_camera_label() -> void:
	camera_label.text = "Camara: %s [V]" % camera.get_mode_name()
