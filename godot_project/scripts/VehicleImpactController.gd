extends Node
class_name VehicleImpactController

var car: Car3D
var ball: RigidBody3D
var previous_ball_velocity: Vector3 = Vector3.ZERO
var previous_velocity_history: Array[Vector3] = []
var active_pair_ids: Dictionary = {}
var damage_cooldowns: Dictionary = {}
var vehicle_profile: Resource

func _ready() -> void:
	initialize_controller()

func initialize_controller() -> void:
	car = get_parent() as Car3D
	if car and car.ball:
		ball = car.ball
		var profile_resource := load("res://resources/VehicleInteractionProfiles/vehicle_collision.tres") as Resource
		vehicle_profile = profile_resource.duplicate() if profile_resource else null
		previous_ball_velocity = ball.linear_velocity

		if not ball.body_entered.is_connected(_on_ball_body_entered):
			ball.body_entered.connect(_on_ball_body_entered)
		if not ball.body_exited.is_connected(_on_ball_body_exited):
			ball.body_exited.connect(_on_ball_body_exited)

func capture_pre_physics_velocity() -> void:
	if car == null or ball == null:
		initialize_controller()
	if not is_instance_valid(ball):
		return

	previous_velocity_history.insert(0, ball.linear_velocity)
	if previous_velocity_history.size() > 3:
		previous_velocity_history.resize(3)
	previous_ball_velocity = previous_velocity_history[0]

func get_previous_linear_velocity() -> Vector3:
	return previous_ball_velocity

func reset_controller() -> void:
	active_pair_ids.clear()
	damage_cooldowns.clear()
	previous_velocity_history.clear()
	if is_instance_valid(ball):
		previous_ball_velocity = ball.linear_velocity

func _physics_process(_delta: float) -> void:
	var invalid_pair_ids: Array[int] = []
	for pair_id in active_pair_ids:
		if not is_instance_id_valid(pair_id):
			invalid_pair_ids.append(pair_id)
	for pair_id in invalid_pair_ids:
		active_pair_ids.erase(pair_id)
		damage_cooldowns.erase(pair_id)

func _on_ball_body_entered(body: Node3D) -> void:
	if not car or not car.is_alive or car.is_ghost:
		return
	if body == ball:
		return

	var pair_id := body.get_instance_id()
	if active_pair_ids.has(pair_id):
		return
	active_pair_ids[pair_id] = true

	var now := Time.get_ticks_msec() / 1000.0
	var profile: Resource = _get_profile_for_body(body)
	var relative_speed: float = 0.0

	if body is RigidBody3D:
		var other_car := _find_car_from_body(body)
		if other_car and other_car != car:
			var other_velocity := Vector3.ZERO
			var other_controller := other_car.get_node_or_null("ImpactController")
			if other_controller:
				other_velocity = other_controller.get_previous_linear_velocity()
			else:
				other_velocity = (body as RigidBody3D).linear_velocity
			var own_velocity := previous_ball_velocity
			own_velocity.y = 0.0
			other_velocity.y = 0.0
			relative_speed = (own_velocity - other_velocity).length()
			profile = vehicle_profile
	else:
		var own_velocity := previous_ball_velocity
		own_velocity.y = 0.0
		relative_speed = own_velocity.length()

	if profile == null:
		return
	if damage_cooldowns.has(pair_id):
		var elapsed := now - float(damage_cooldowns[pair_id])
		if elapsed < profile.damage_cooldown:
			return

	var damage: float = float(profile.call("calculate_damage", relative_speed))
	if damage <= 0.0:
		return

	damage_cooldowns[pair_id] = now
	car.total_collisions += 1
	car.take_damage(damage)
	if car.has_method("reproducir_sonido_impacto"):
		car.call("reproducir_sonido_impacto", relative_speed)

func _on_ball_body_exited(body: Node3D) -> void:
	active_pair_ids.erase(body.get_instance_id())

func _get_profile_for_body(body: Node) -> Resource:
	if body == null:
		return null

	if body.has_method("get_vehicle_interaction_profile"):
		var profile = body.call("get_vehicle_interaction_profile")
		if profile is Resource:
			return profile

	if body.has_meta("vehicle_interaction_profile"):
		var profile = body.get_meta("vehicle_interaction_profile")
		if profile is Resource:
			return profile

	return null

func _find_car_from_body(body: Node) -> Car3D:
	var current := body
	while current:
		if current is Car3D:
			return current as Car3D
		current = current.get_parent()
	return null
