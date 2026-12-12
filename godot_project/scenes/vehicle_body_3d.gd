extends VehicleBody3D
var giro_maximo:float = 0.3
var velocidad_giro:float = 10
var potencia:int = 200
@onready var centro_de_masa: Node3D = $"centro de masa"

func _ready() :
 center_of_mass = centro_de_masa.position

func _physics_process(delta: float):
 engine_force = Input.get_axis("reversa","acelerar") * potencia
 steering = lerp(steering, Input.get_axis("derecha","izquierda")*giro_maximo, velocidad_giro * delta)
