extends VehicleBody3D

var giro_maximo: float = 0.3
var velocidad_giro: float = 10.0
var potencia: float = 200.0

@onready var centro_de_masa: Node3D = $"centro de masa"


func _ready() -> void:
	center_of_mass = centro_de_masa.position


func _physics_process(delta: float) -> void:
	engine_force = Input.get_axis("ui_down", "ui_up") * potencia
	var factor_velocidad := clampf(linear_velocity.length() / 30.0, 0.0, 1.0)
	var giro_maximo_actual := lerpf(giro_maximo, giro_maximo * 0.3, factor_velocidad)
	var entrada_giro := Input.get_axis("ui_right", "ui_left")
	steering = lerpf(steering, entrada_giro * giro_maximo_actual, velocidad_giro * delta)
