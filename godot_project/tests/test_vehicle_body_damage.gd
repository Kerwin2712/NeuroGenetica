extends SceneTree

var all_ok := true
var vehicle: VehicleBody3D


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _initialize() -> void:
	print("VEHICLE_BODY_DAMAGE_BEGIN")
	call_deferred("_test_damage")


func _test_damage() -> void:
	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	vehicle = vehicle_scene.instantiate() as VehicleBody3D
	root.add_child(vehicle)
	await process_frame

	_check(vehicle.contact_monitor, "VehicleBody3D supervisa sus contactos")
	_check(vehicle.body_entered.is_connected(vehicle._on_body_entered), "El vehículo conecta la detección de impactos")
	_check(vehicle.health == vehicle.max_health, "La salud inicia al máximo")

	var ground := StaticBody3D.new()
	root.add_child(ground)
	vehicle._previous_linear_velocity = Vector3(20.0, 0.0, 0.0)
	vehicle._on_body_entered(ground)
	_check(vehicle.health == vehicle.max_health, "El contacto con el suelo no causa daño")

	var barrier_scene := load("res://scenes/obstacles/barrera_concreto.tscn") as PackedScene
	var barrier := barrier_scene.instantiate()
	root.add_child(barrier)
	vehicle._previous_linear_velocity = Vector3(20.0, 0.0, 0.0)
	vehicle._on_body_entered(barrier)
	_check(vehicle.health < vehicle.max_health, "Un impacto fuerte con una barrera causa daño")
	_check(vehicle.total_collisions == 1, "El impacto se registra una sola vez")

	var health_after_impact: float = vehicle.health
	vehicle._on_body_entered(barrier)
	_check(vehicle.health == health_after_impact, "El tiempo de espera evita daño repetido")

	var other_vehicle := vehicle_scene.instantiate() as VehicleBody3D
	root.add_child(other_vehicle)
	vehicle._previous_linear_velocity = Vector3(20.0, 0.0, 0.0)
	vehicle._on_body_entered(other_vehicle)
	_check(vehicle.health < health_after_impact, "La velocidad relativa entre vehículos causa daño")

	vehicle.take_damage(vehicle.max_health)
	_check(not vehicle.is_alive and vehicle.health == 0.0, "La salud agotada destruye el vehículo")
	_check(vehicle.engine_force == 0.0, "El vehículo destruido deja de acelerar")
	vehicle.take_damage(10.0)
	_check(vehicle.health == 0.0, "El vehículo destruido no recibe más daño")

	var spawn := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, 8.0))
	vehicle.reset_car(spawn)
	_check(vehicle.is_alive and vehicle.health == vehicle.max_health, "Reiniciar restaura la salud y el estado")
	_check(vehicle.total_collisions == 0, "Reiniciar limpia el contador de impactos")

	print("VEHICLE_BODY_DAMAGE_RESULT=", all_ok)
	print("VEHICLE_BODY_DAMAGE_END")
	quit(0 if all_ok else 1)
