extends Node3D

@onready var auto_jugador: Car3D = $Car3D
@onready var camara: CameraRig3D = $CameraRig3D


func _ready() -> void:
	auto_jugador.is_player = true
	camara.current_mode = CameraRig3D.CameraMode.CHASE_CAM
	camara.target_car = auto_jugador
	camara.is_player_driving = true
	camara.focus_on_car(auto_jugador, true)
