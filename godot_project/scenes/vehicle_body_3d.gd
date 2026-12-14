extends VehicleBody3D

var giro_maximo: float = 0.3
var velocidad_giro: float = 10.0
var potencia: float = 220.0

@export_range(1.0, 1000.0, 1.0) var max_health: float = 100.0
var health: float = 100.0
var is_alive: bool = true
var total_collisions: int = 0
@export var is_player: bool = false

var brain: GodotBrain
@export var max_speed: float = 42.0
@export var turbo_max: float = 100.0
@export var turbo_boost_factor: float = 1.25
@export var turbo_accel_boost_factor: float = 1.25
@export var turbo_drain_rate: float = 30.0
var turbo: float = 100.0
var turbo_active: bool = false

var speed_modifiers: Dictionary = {}
var oil_effect_remaining: float = 0.0
var oil_effect_total: float = 0.0
var oil_controls_inverted: bool = false

@onready var centro_de_masa: Node3D = $"centro de masa"

var _previous_linear_velocity: Vector3 = Vector3.ZERO
var _impact_cooldowns: Dictionary = {}
var _vehicle_collision_profile: VehicleInteractionProfile
var _oil_overlay: CanvasLayer
var sensor_rays: Array[RayCast3D] = []
var _sensor_inputs := PackedFloat32Array()


func _ready() -> void:
	center_of_mass = centro_de_masa.position
	if brain == null:
		brain = GodotBrain.new()
		brain.initialize_heuristic()
	sensor_rays = [
		$Sensors/RayLeftFar,
		$Sensors/RayLeft,
		$Sensors/RayFront,
		$Sensors/RayRight,
		$Sensors/RayRightFar
	]
	_sensor_inputs.resize(6)
	for ray in sensor_rays:
		ray.add_exception(self)
	contact_monitor = true
	max_contacts_reported = 8
	health = max_health
	_previous_linear_velocity = linear_velocity
	var profile_resource := load("res://resources/VehicleInteractionProfiles/vehicle_collision.tres") as VehicleInteractionProfile
	if profile_resource == null:
		push_error("No se pudo cargar el perfil de colisión del vehículo.")
	else:
		_vehicle_collision_profile = profile_resource.duplicate() as VehicleInteractionProfile
	turbo = turbo_max
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_update_oil_effect(delta)
	_update_speed_modifiers(delta)
	_previous_linear_velocity = linear_velocity
	var invalid_impact_ids: Array[int] = []
	for impact_id in _impact_cooldowns:
		if not is_instance_id_valid(impact_id):
			invalid_impact_ids.append(impact_id)
	for impact_id in invalid_impact_ids:
		_impact_cooldowns.erase(impact_id)

	if not is_alive:
		engine_force = 0.0
		steering = 0.0
		turbo_active = false
		return

	var throttle_input := 0.0
	var steering_input := 0.0
	if is_player:
		throttle_input = _get_control_axis("ui_down", "ui_up", KEY_S, KEY_W)
		steering_input = _get_control_axis("ui_right", "ui_left", KEY_D, KEY_A)
	else:
		var outputs := brain.predict(read_sensors())
		if outputs.size() >= 2:
			steering_input = clampf(outputs[0], -1.0, 1.0)
			throttle_input = clampf(outputs[1], -1.0, 1.0)
	_update_turbo(delta, throttle_input, is_player and Input.is_key_pressed(KEY_SHIFT))

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var forward_speed := linear_velocity.dot(forward)
	var speed_limit := _get_effective_max_speed()
	var brake_force := 0.0
	engine_force = throttle_input * _get_effective_acceleration()
	if forward_speed > speed_limit:
		brake_force = clampf(
			(forward_speed - speed_limit) * 100.0 * _get_effective_drag_multiplier(),
			0.0,
			1000.0
		)
		if throttle_input > 0.0:
			engine_force = 0.0
	_set_wheel_brakes(brake_force)

	var factor_velocidad := clampf(linear_velocity.length() / 30.0, 0.0, 1.0)
	var giro_maximo_actual := lerpf(giro_maximo, giro_maximo * 0.3, factor_velocidad)
	var entrada_giro := steering_input
	if oil_controls_inverted:
		entrada_giro = -entrada_giro
	steering = lerpf(steering, entrada_giro * giro_maximo_actual, velocidad_giro * delta)


func read_sensors() -> PackedFloat32Array:
	const MAX_RANGE := 35.0
	for index in range(sensor_rays.size()):
		var ray := sensor_rays[index]
		ray.force_raycast_update()
		if ray.is_colliding():
			var distance := ray.global_position.distance_to(ray.get_collision_point())
			_sensor_inputs[index] = clampf(distance / MAX_RANGE, 0.0, 1.0)
		else:
			_sensor_inputs[index] = 1.0

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var forward_speed := linear_velocity.dot(forward)
	var speed_limit := _get_effective_max_speed()
	_sensor_inputs[5] = clampf(forward_speed / maxf(speed_limit, 0.001), 0.0, 1.0)
	return _sensor_inputs


func _get_control_axis(
	negative_action: StringName,
	positive_action: StringName,
	negative_key: Key,
	positive_key: Key
) -> float:
	var negative_pressed := Input.is_physical_key_pressed(negative_key)
	var positive_pressed := Input.is_physical_key_pressed(positive_key)
	if negative_pressed or positive_pressed:
		return float(positive_pressed) - float(negative_pressed)
	return Input.get_axis(negative_action, positive_action)


func _update_turbo(delta: float, throttle_input: float, turbo_pressed: bool) -> void:
	if not is_player or not turbo_pressed or throttle_input <= 0.0 or turbo <= 0.0:
		turbo_active = false
		return

	turbo_active = true
	turbo = maxf(0.0, turbo - turbo_drain_rate * delta)
	if turbo <= 0.0:
		turbo_active = false


func recharge_turbo(percent: float) -> void:
	if is_alive:
		turbo = clampf(turbo + percent, 0.0, turbo_max)


func _get_effective_acceleration() -> float:
	return potencia * (turbo_accel_boost_factor if turbo_active and is_player else 1.0)


func _get_effective_max_speed() -> float:
	var min_factor := 1.0
	for modifier in speed_modifiers.values():
		var factor: float = modifier.max_speed_factor
		if modifier.recovery_timer > 0.0:
			var progress: float = 1.0 - modifier.recovery_timer / modifier.recovery_time
			factor = lerpf(modifier.max_speed_factor, 1.0, progress)
		min_factor = minf(min_factor, factor)
	var turbo_multiplier := turbo_boost_factor if turbo_active and is_player else 1.0
	return max_speed * min_factor * turbo_multiplier


func _get_effective_drag_multiplier() -> float:
	var max_multiplier := 1.0
	for modifier in speed_modifiers.values():
		var multiplier: float = modifier.drag_multiplier
		if modifier.recovery_timer > 0.0:
			var progress: float = 1.0 - modifier.recovery_timer / modifier.recovery_time
			multiplier = lerpf(modifier.drag_multiplier, 1.0, progress)
		max_multiplier = maxf(max_multiplier, multiplier)
	return max_multiplier


func add_speed_modifier(source: Object, config: Dictionary) -> void:
	if not is_alive or not is_instance_valid(source):
		return

	var source_id := source.get_instance_id()
	var recovery_time := maxf(float(config.get("recovery_time", 0.5)), 0.0)
	speed_modifiers[source_id] = {
		"source": source,
		"max_speed_factor": float(config.get("max_speed_factor", 1.0)),
		"drag_multiplier": float(config.get("drag_multiplier", 1.0)),
		"recovery_time": recovery_time,
		"recovery_timer": 0.0
	}


func remove_speed_modifier(source: Object) -> void:
	if not is_instance_valid(source):
		return

	var source_id := source.get_instance_id()
	if not speed_modifiers.has(source_id):
		return

	var modifier: Dictionary = speed_modifiers[source_id]
	var recovery_time: float = modifier.recovery_time
	if recovery_time > 0.0:
		modifier.recovery_timer = recovery_time
	else:
		speed_modifiers.erase(source_id)


func _update_speed_modifiers(delta: float) -> void:
	var expired_ids: Array[int] = []
	for source_id in speed_modifiers:
		var modifier: Dictionary = speed_modifiers[source_id]
		if not is_instance_valid(modifier.source):
			expired_ids.append(source_id)
		elif modifier.recovery_timer > 0.0:
			modifier.recovery_timer -= delta
			if modifier.recovery_timer <= 0.0:
				expired_ids.append(source_id)
	for source_id in expired_ids:
		speed_modifiers.erase(source_id)


func apply_oil_effect(duration: float) -> void:
	var clamped_duration := maxf(duration, 0.0)
	if not is_alive or clamped_duration <= 0.0:
		return

	oil_controls_inverted = true
	oil_effect_remaining = clamped_duration
	oil_effect_total = clamped_duration
	if is_player:
		_update_oil_overlay()


func is_under_oil_effect() -> bool:
	return oil_effect_remaining > 0.0


func clear_oil_effect() -> void:
	oil_effect_remaining = 0.0
	oil_effect_total = 0.0
	oil_controls_inverted = false
	if is_player:
		_update_oil_overlay()


func _update_oil_effect(delta: float) -> void:
	if oil_effect_remaining <= 0.0:
		return

	oil_effect_remaining = maxf(0.0, oil_effect_remaining - delta)
	if oil_effect_remaining <= 0.0:
		oil_controls_inverted = false
	if is_player:
		_update_oil_overlay()


func _get_oil_overlay() -> CanvasLayer:
	if not is_inside_tree():
		return null
	if is_instance_valid(_oil_overlay):
		return _oil_overlay
	var tree := get_tree()
	if tree == null:
		return null
	_oil_overlay = tree.get_first_node_in_group("oil_overlay") as CanvasLayer
	return _oil_overlay


func _update_oil_overlay() -> void:
	var overlay := _get_oil_overlay()
	if overlay != null and overlay.has_method("set_oil_progress"):
		overlay.call("set_oil_progress", oil_effect_remaining, oil_effect_total)


func _exit_tree() -> void:
	if not is_player:
		return
	var overlay := _get_oil_overlay()
	if overlay != null and overlay.has_method("hide_oil_smudge"):
		overlay.call("hide_oil_smudge")


func _set_wheel_brakes(force: float) -> void:
	for child in get_children():
		if child is VehicleWheel3D:
			child.brake = force


func _on_body_entered(body: Node) -> void:
	if not is_alive or body == self:
		return

	var vehicle_owner := _find_vehicle_owner(body)
	var profile := _get_interaction_profile(body)
	if profile == null and vehicle_owner != null and vehicle_owner != self:
		profile = _vehicle_collision_profile

	var is_damage_wall := false
	if profile == null and body is StaticBody3D:
		var parent := body.get_parent()
		is_damage_wall = parent is Track3D or body.is_in_group("damage_obstacle")
		if not is_damage_wall:
			return
	elif profile == null:
		return

	var own_velocity := _previous_linear_velocity
	own_velocity.y = 0.0
	var other_velocity := _get_other_velocity(body, vehicle_owner)
	other_velocity.y = 0.0
	var relative_speed := (own_velocity - other_velocity).length()

	var damage: float
	var cooldown_seconds: float
	if profile != null:
		damage = profile.calculate_damage(relative_speed)
		cooldown_seconds = profile.damage_cooldown
	else:
		if relative_speed <= 4.0:
			return
		damage = clampf((relative_speed * 0.30) + 1.5, 2.0, 14.0)
		cooldown_seconds = 0.65

	if damage <= 0.0:
		return

	var impact_id := vehicle_owner.get_instance_id() if vehicle_owner != null else body.get_instance_id()
	var now := Time.get_ticks_msec()
	if _impact_cooldowns.has(impact_id):
		var elapsed := (now - int(_impact_cooldowns[impact_id])) / 1000.0
		if elapsed < cooldown_seconds:
			return

	_impact_cooldowns[impact_id] = now
	total_collisions += 1
	take_damage(damage)


func _get_interaction_profile(body: Node) -> VehicleInteractionProfile:
	var current: Node = body
	while current != null:
		if current.has_method("get_vehicle_interaction_profile"):
			var profile = current.call("get_vehicle_interaction_profile")
			if profile is VehicleInteractionProfile:
				return profile
		if current.has_meta("vehicle_interaction_profile"):
			var profile = current.get_meta("vehicle_interaction_profile")
			if profile is VehicleInteractionProfile:
				return profile
		current = current.get_parent()
	return null


func _find_vehicle_owner(body: Node) -> Node3D:
	var current: Node = body
	while current != null:
		if current is VehicleBody3D or current is Car3D:
			return current as Node3D
		current = current.get_parent()
	return null


func _get_other_velocity(body: Node, vehicle_owner: Node3D) -> Vector3:
	if vehicle_owner is VehicleBody3D:
		return vehicle_owner.linear_velocity
	if vehicle_owner is Car3D:
		var controller := vehicle_owner.get_node_or_null("ImpactController")
		if controller != null and controller.has_method("get_previous_linear_velocity"):
			return controller.call("get_previous_linear_velocity")
		return vehicle_owner.velocity
	if body is RigidBody3D:
		return body.linear_velocity
	if body is CharacterBody3D:
		return body.velocity
	return Vector3.ZERO


func take_damage(amount: float) -> void:
	if not is_alive or amount <= 0.0:
		return

	health = maxf(0.0, health - amount)
	if health <= 0.0:
		die()


func die() -> void:
	if not is_alive:
		return

	is_alive = false
	health = 0.0
	engine_force = 0.0
	steering = 0.0
	turbo_active = false
	speed_modifiers.clear()
	clear_oil_effect()
	_set_wheel_brakes(100.0)


func reset_car(spawn_transform: Transform3D) -> void:
	global_transform = spawn_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	engine_force = 0.0
	steering = 0.0
	sleeping = false
	health = max_health
	is_alive = true
	total_collisions = 0
	turbo = turbo_max
	turbo_active = false
	speed_modifiers.clear()
	clear_oil_effect()
	_impact_cooldowns.clear()
	_set_wheel_brakes(0.0)
	reset_physics_interpolation()
