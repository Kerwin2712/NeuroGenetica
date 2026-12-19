extends Area3D
class_name ReductorVelocidad

# Configuración del reductor de velocidad
@export_range(0.1, 1.0, 0.05) var max_speed_factor: float = 0.4
@export_range(1.0, 10.0, 0.25) var drag_multiplier: float = 3.0
@export_range(0.0, 5.0, 0.1) var recovery_time: float = 0.5
@export var affect_player: bool = true         # Afecta al jugador
@export var affect_ai: bool = true             # Afecta a las IAs

# Vehículos actualmente sobre el reductor
var active_cars: Dictionary = {}

func _ready() -> void:
	# Configurar área solo para detección, sin bloqueo físico
	monitoring = true
	monitorable = true
	# Capa 1 = vehículos (el RigidBody3D "Ball" de los coches)
	collision_layer = 0
	collision_mask = 1

	# Asegurar que la malla visual importada (Reductor.glb) no tenga colisiones sólidas
	# que puedan empujar o hacer levitar el Ball de los vehículos al pasar encima.
	var parent_node := get_parent()
	if parent_node:
		var visual := parent_node.get_node_or_null("Visual")
		if visual:
			_disable_visual_physics(visual)

	# Conectar señales
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)

func _disable_visual_physics(node: Node) -> void:
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 0
		(node as CollisionObject3D).collision_mask = 0
	elif node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	elif node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_visual_physics(child)

func _exit_tree() -> void:
	for car_id in active_cars.keys():
		var car = active_cars[car_id]
		if is_instance_valid(car):
			car.call("remove_speed_modifier", self)
	active_cars.clear()

func _on_body_entered(body: Node3D) -> void:
	# El cuerpo puede ser el vehículo o un cuerpo físico hijo, como el Ball de Car3D.
	var car = _find_vehicle_from_body(body)
	if not car:
		return
	
	# Verificar si debemos afectar a este tipo de vehículo
	if bool(car.get("is_player")) and not affect_player:
		return
	if not bool(car.get("is_player")) and not affect_ai:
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
	car.call("add_speed_modifier", self, config)

func _on_body_exited(body: Node3D) -> void:
	var car = _find_vehicle_from_body(body)
	if not car:
		return
	
	var car_id = car.get_instance_id()
	if not active_cars.has(car_id):
		return
	
	active_cars.erase(car_id)
	car.call("remove_speed_modifier", self)

func _physics_process(_delta: float) -> void:
	# Limpieza de seguridad: verificar coches que ya no son válidos
	var to_remove: Array[int] = []
	for car_id in active_cars:
		var car = active_cars[car_id]
		if not is_instance_valid(car) or not bool(car.get("is_alive")):
			to_remove.append(car_id)
	
	for car_id in to_remove:
		var car = active_cars[car_id]
		active_cars.erase(car_id)
		if is_instance_valid(car):
			car.call("remove_speed_modifier", self)

func _find_vehicle_from_body(body: Node3D) -> Node:
	"""Encuentra un vehículo compatible a partir del cuerpo que entra en el área."""
	if not body:
		return null

	var current = body
	while current:
		if (
			current.has_method("add_speed_modifier")
			and current.has_method("remove_speed_modifier")
			and current.get("is_player") != null
			and current.get("is_alive") != null
		):
			return current
		current = current.get_parent()
	return null