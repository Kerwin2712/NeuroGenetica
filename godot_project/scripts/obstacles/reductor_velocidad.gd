extends Area3D
class_name ReductorVelocidad

# Configuración del reductor de velocidad
@export_range(0.1, 1.0, 0.05) var max_speed_factor: float = 0.4
@export_range(1.0, 10.0, 0.25) var drag_multiplier: float = 3.0
@export_range(0.0, 5.0, 0.1) var recovery_time: float = 0.5
@export var affect_player: bool = true         # Afecta al jugador
@export var affect_ai: bool = true             # Afecta a las IAs

# Vehículos actualmente sobre el reductor
var active_cars: Dictionary = {}  # car_instance_id -> Car3D

func _ready() -> void:
	# Configurar área solo para detección, sin bloqueo físico
	monitoring = true
	monitorable = true
	# Capa 1 = vehículos (el RigidBody3D "Ball" de los coches)
	collision_layer = 0
	collision_mask = 1
	
	# Conectar señales
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)

func _exit_tree() -> void:
	for car_id in active_cars.keys():
		var car = active_cars[car_id]
		if is_instance_valid(car):
			car.remove_speed_modifier(self)
	active_cars.clear()

func _on_body_entered(body: Node3D) -> void:
	# El cuerpo que entra es el RigidBody3D "Ball" del coche
	# Buscar el Car3D padre
	var car = _find_car_from_body(body)
	if not car:
		return
	
	# Verificar si debemos afectar a este tipo de vehículo
	if car.is_player and not affect_player:
		return
	if not car.is_player and not affect_ai:
		return
	
	# Registrar coche activo
	var car_id = car.get_instance_id()
	if active_cars.has(car_id):
		return  # Ya registrado
	
	active_cars[car_id] = car
	
	# Aplicar modificador
	var config = {
		"max_speed_factor": max_speed_factor,
		"drag_multiplier": drag_multiplier,
		"recovery_time": recovery_time
	}
	car.add_speed_modifier(self, config)

func _on_body_exited(body: Node3D) -> void:
	var car = _find_car_from_body(body)
	if not car:
		return
	
	var car_id = car.get_instance_id()
	if not active_cars.has(car_id):
		return
	
	active_cars.erase(car_id)
	car.remove_speed_modifier(self)

func _physics_process(delta: float) -> void:
	# Limpieza de seguridad: verificar coches que ya no son válidos
	var to_remove: Array[int] = []
	for car_id in active_cars:
		var car = active_cars[car_id]
		if not is_instance_valid(car) or not car.is_alive:
			to_remove.append(car_id)
	
	for car_id in to_remove:
		var car = active_cars[car_id]
		active_cars.erase(car_id)
		if is_instance_valid(car):
			car.remove_speed_modifier(self)

func _find_car_from_body(body: Node3D) -> Car3D:
	"""Encuentra el Car3D a partir del cuerpo que colisiona (normalmente el RigidBody3D 'Ball')."""
	if not body:
		return null
	
	# El Ball es hijo directo del Car3D (CharacterBody3D raíz)
	var parent = body.get_parent()
	if parent and parent is Car3D:
		return parent as Car3D
	
	# Fallback: buscar hacia arriba en la jerarquía
	var current = body
	while current:
		if current is Car3D:
			return current as Car3D
		current = current.get_parent()
	
	return null