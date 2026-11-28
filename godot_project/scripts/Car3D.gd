extends CharacterBody3D
class_name Car3D

# Identificación y configuración
@export var car_id: int = 1
@export var car_name: String = "Auto #1"
@export var car_color: Color = Color(0.2, 0.65, 1.0)
@export var is_player: bool = false

# Cerebro C++ (GDExtension)
var brain: GodotBrain

# Estado físico
var speed: float = 0.0
var max_speed: float = 38.0        # ~136 km/h en escala 3D
var max_reverse: float = 12.0
var acceleration: float = 24.0
var braking_power: float = 35.0
var friction: float = 10.0
@export_range(0.5, 6.0, 0.1) var steer_speed: float = 3.0
@export_range(0.0, 20.0, 0.5) var lateral_grip: float = 8.0

# Salud / Resistencia / Energía
var max_health: float = 100.0
var health: float = 100.0
var is_alive: bool = true
var is_frozen: bool = false
var is_in_grass: bool = false
var track_ref: Track3D = null

# Sistema de modificadores de velocidad (reductores, boost, etc.)
var speed_modifiers: Dictionary = {}  # source -> {max_speed_factor, drag_multiplier, recovery_time, recovery_timer}
var effective_max_speed: float = 0.0  # Velocidad máxima efectiva actual (para sensores/IA)


# Rendimiento y Carrera
var fitness: float = 0.0
var distance_traveled: float = 0.0
var current_lap: int = 0
var current_checkpoint: int = 0
var checkpoints_passed: int = 0
var current_lap_time: float = 0.0
var best_lap_time: float = 999.0
var top_speed_kmh: float = 0.0
var training_level: int = 1
var race_time: float = 0.0
var total_collisions: int = 0


# Referencias a nodos
@onready var ray_front: RayCast3D = $Sensors/RayFront
@onready var ray_left: RayCast3D = $Sensors/RayLeft
@onready var ray_right: RayCast3D = $Sensors/RayRight
@onready var ray_left_far: RayCast3D = $Sensors/RayLeftFar
@onready var ray_right_far: RayCast3D = $Sensors/RayRightFar
@onready var ball: RigidBody3D = $Ball
@onready var ball_collision: CollisionShape3D = $Ball/CollisionShape3D
@onready var collision_area: Area3D = $CollisionArea
@onready var sports_car: Node3D = $"1980s Sports Car"
@onready var ground_ray: RayCast3D = $"1980s Sports Car/RayCast3D"
@onready var label_3d: Label3D = $Billboard/Label3D
@onready var smoke_particles: CPUParticles3D = $SmokeParticles

var debug_show_rays: bool = false
var sphere_offset: Vector3 = Vector3(0.0, -0.381, 0.0)
var impact_cooldowns: Dictionary = {}
@export_range(5.0, 60.0, 1.0) var steering_angle: float = 23.0

func _ready():
	if brain == null:
		brain = GodotBrain.new()
	ball.gravity_scale = 0.0
	ball.axis_lock_linear_y = true
	ground_ray.add_exception(ball)
	ball.contact_monitor = true
	ball.max_contacts_reported = 8
	if not ball.body_entered.is_connected(_on_ball_body_entered):
		ball.body_entered.connect(_on_ball_body_entered)
	if not collision_area.body_entered.is_connected(_on_collision_area_body_entered):
		collision_area.body_entered.connect(_on_collision_area_body_entered)

	update_label()

func _physics_process(delta: float):
	if is_frozen:
		speed = 0.0
		velocity = Vector3.ZERO
		ball.freeze = true
		ball.linear_velocity = Vector3.ZERO
		ball.angular_velocity = Vector3.ZERO
		return
	ball.freeze = false

	if not is_alive:
		apply_drag(friction * 2.0)
		sync_with_ball()
		return

	race_time += delta

	# Actualizar modificadores de velocidad (recuperación, limpieza)
	_update_speed_modifiers(delta)
	
	# Calcular valores efectivos considerando modificadores
	effective_max_speed = _get_effective_max_speed()
	var effective_drag_multiplier = _get_effective_drag_multiplier()

	# 1. Obtener entradas de conducción (Humano o Red Neuronal C++)
	var steer_input: float = 0.0
	var throttle_input: float = 0.0

	if is_player:
		# Conducción manual con teclado: soporte universal Flechas y WASD
		var steer: float = 0.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			steer += 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			steer -= 1.0
		steer_input = steer

		var throttle: float = 0.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			throttle += 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			throttle -= 1.0
		throttle_input = throttle
	else:
		# Conducción autónoma con Red Neuronal
		var inputs = read_sensors()
		var outputs: PackedFloat32Array = brain.predict(inputs)
		if outputs.size() >= 2:
			steer_input = clamp(outputs[0], -1.0, 1.0)
			throttle_input = clamp(outputs[1], -1.0, 1.0)

	# 2. Conducción con fuerza sobre la esfera y giro dependiente de la velocidad
	var forward_speed = ball.linear_velocity.dot(-global_transform.basis.z)
	if ground_ray.is_colliding():
		if abs(forward_speed) > 0.5:
			var speed_factor = clamp(abs(forward_speed) / effective_max_speed, 0.0, 1.0)
			var reverse_factor = sign(forward_speed)
			var yaw_delta = steer_input * deg_to_rad(steering_angle) * steer_speed * speed_factor * reverse_factor * delta
			var current_basis = global_transform.basis
			global_transform.basis = current_basis.rotated(current_basis.y, yaw_delta).orthonormalized()

		apply_lateral_grip()
		apply_drive_force(throttle_input, effective_max_speed, effective_drag_multiplier)
		var target_tilt = clamp(-steer_input * abs(forward_speed) / 30.0, -0.12, 0.12)
		sports_car.rotation.z = lerp(sports_car.rotation.z, target_tilt, min(6.0 * delta, 1.0))

		var normal = ground_ray.get_collision_normal().normalized()
		var aligned_transform = align_with_y(global_transform, normal)
		global_transform = global_transform.interpolate_with(aligned_transform, min(10.0 * delta, 1.0))

	sync_with_ball()

	# 3. Detección y penalización por salirse de la pista al pasto
	if track_ref:
		var on_track = track_ref.is_on_track(global_position)
		if not on_track:
			is_in_grass = true
			# Drena energía continuamente mientras esté fuera del asfalto
			take_damage(26.0 * delta)
			# Fricción extrema del pasto que frena el auto (con multiplicador de modificadores)
			apply_drag(22.0 * effective_drag_multiplier)
		else:
			is_in_grass = false

	# 5. Registro de telemetría y paso por Checkpoints
	current_lap_time += delta
	var current_kmh = abs(speed * 3.6)
	if current_kmh > top_speed_kmh:
		top_speed_kmh = current_kmh

	if track_ref and track_ref.checkpoints.size() > 0:
		var target_idx = (current_checkpoint + 1) % track_ref.checkpoints.size()
		var target_pos = track_ref.checkpoints[target_idx]
		if global_position.distance_to(target_pos) < track_ref.track_width * 0.75:
			current_checkpoint = target_idx
			checkpoints_passed += 1
			if current_checkpoint == 0:
				current_lap += 1
				if current_lap_time < best_lap_time:
					best_lap_time = current_lap_time
				current_lap_time = 0.0

	# 6. Actualizar métricas de rendimiento (Fitness y Nivel de Entrenamiento)
	update_distance_traveled(delta)
	fitness = distance_traveled + (current_lap * 3000.0) + (checkpoints_passed * 120.0) + (health * 1.5) - (total_collisions * 12.0)
	training_level = clamp(1 + int(fitness / 400.0), 1, 10)

	update_label()

func apply_drive_force(throttle_input: float, max_speed_limit: float = 0.0, drag_mult: float = 1.0):
	var forward = -global_transform.basis.z
	var forward_speed = ball.linear_velocity.dot(forward)
	var drive_force = 0.0
	var speed_limit = max_speed_limit if max_speed_limit > 0.0 else max_speed

	if throttle_input > 0.0:
		if forward_speed < speed_limit:
			drive_force = acceleration * throttle_input
		else:
			apply_speed_modifier_drag(forward_speed, speed_limit, drag_mult)
	elif throttle_input < 0.0:
		if forward_speed > 0.5:
			drive_force = -braking_power * abs(throttle_input)
		elif forward_speed > -max_reverse:
			drive_force = acceleration * 0.5 * throttle_input
	else:
		apply_drag(friction * drag_mult)

	ball.apply_central_force(forward * drive_force)

func apply_speed_modifier_drag(forward_speed: float, speed_limit: float, drag_mult: float) -> void:
	if forward_speed <= speed_limit:
		return
	var excess_speed = forward_speed - speed_limit
	var deceleration = friction * drag_mult + excess_speed * 2.5
	apply_drag(deceleration)

func apply_drag(deceleration: float):
	var horizontal_velocity = ball.linear_velocity
	horizontal_velocity.y = 0.0
	if horizontal_velocity.length_squared() > 0.01:
		ball.apply_central_force(-horizontal_velocity.normalized() * deceleration * ball.mass)

func apply_lateral_grip():
	var right = global_transform.basis.x
	var lateral_speed = ball.linear_velocity.dot(right)
	ball.apply_central_force(-right * lateral_speed * lateral_grip * ball.mass)

func sync_with_ball():
	global_position = ball.global_position + sphere_offset
	velocity = ball.linear_velocity
	speed = velocity.dot(-global_transform.basis.z)

func update_distance_traveled(delta: float) -> void:
	distance_traveled += abs(speed) * delta

func align_with_y(transform: Transform3D, new_y: Vector3) -> Transform3D:
	var right = (-transform.basis.z).cross(new_y).normalized()
	if right.length_squared() < 0.001:
		return transform
	transform.basis.x = right
	transform.basis.y = new_y
	transform.basis.z = right.cross(new_y).normalized()
	return transform.orthonormalized()


func read_sensors() -> PackedFloat32Array:
	var inputs = PackedFloat32Array()
	var rays = [ray_left_far, ray_left, ray_front, ray_right, ray_right_far]
	var max_range = 35.0

	for ray in rays:
		if ray.is_colliding():
			var hit_pos = ray.get_collision_point()
			var dist = (hit_pos - ray.global_position).length()
			inputs.append(clamp(dist / max_range, 0.0, 1.0))
		else:
			inputs.append(1.0)

	# Entrada 6: Velocidad actual normalizada (usa velocidad máxima efectiva para IA)
	var speed_limit = effective_max_speed if effective_max_speed > 0.0 else max_speed
	inputs.append(clamp(speed / speed_limit, 0.0, 1.0))
	return inputs

func _on_ball_body_entered(body: Node3D):
	register_body_impact(body)

func _on_collision_area_body_entered(body: Node3D):
	register_body_impact(body)

func register_body_impact(body: Node3D):
	if body == ball:
		return

	# El suelo y los objetos visuales no son colisiones de impacto.
	# Solo los otros vehículos y los muros del circuito generan daño.
	if body is StaticBody3D:
		var parent = body.get_parent()
		if not (parent is Track3D):
			return

	var other_car = body.get_parent() as Car3D
	if other_car and other_car != self and car_id > other_car.car_id:
		return

	var impact_velocity = ball.linear_velocity
	impact_velocity.y = 0.0
	if body is RigidBody3D:
		var other_velocity = (body as RigidBody3D).linear_velocity
		other_velocity.y = 0.0
		impact_velocity -= other_velocity
	var impact_speed = impact_velocity.length()
	if impact_speed <= 2.0:
		return

	var body_id = body.get_instance_id()
	var now = Time.get_ticks_msec()
	if now < int(impact_cooldowns.get(body_id, 0)):
		return
	impact_cooldowns[body_id] = now + 500

	total_collisions += 1
	var damage = (impact_speed * 1.4) + 3.0
	take_damage(damage)
	if other_car and other_car != self:
		other_car.take_damage(damage * 0.7)

func take_damage(amount: float):
	if not is_alive:
		return

	health = max(0.0, health - amount)

	if health <= 0.0:
		die()

func die():
	is_alive = false
	health = 0.0
	speed = 0.0
	speed_modifiers.clear()
	if smoke_particles:
		smoke_particles.emitting = true
	update_label()

func reset_car(spawn_transform: Transform3D):
	var grounded_transform = spawn_transform
	grounded_transform.origin.y = 0.0
	global_transform = grounded_transform
	ball.freeze = false
	ball.global_transform = grounded_transform
	var sphere_shape = ball_collision.shape as SphereShape3D
	ball.global_position.y = sphere_shape.radius - ball_collision.position.y
	sphere_offset = grounded_transform.origin - ball.global_position
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.sleeping = false
	speed = 0.0
	velocity = Vector3.ZERO
	health = max_health
	is_alive = true
	distance_traveled = 0.0
	fitness = 0.0
	race_time = 0.0
	current_lap = 0
	current_checkpoint = 0
	checkpoints_passed = 0
	current_lap_time = 0.0
	total_collisions = 0
	speed_modifiers.clear()
	effective_max_speed = 0.0

	if smoke_particles:
		smoke_particles.emitting = false
	sports_car.rotation.z = 0.0
	update_label()

func set_car_color(new_color: Color):
	car_color = new_color

# --- Sistema de modificadores de velocidad ---

func add_speed_modifier(source: Object, config: Dictionary) -> void:
	"""Registra un modificador de velocidad desde una fuente (ej. obstáculo reductor)."""
	if not source:
		return
	var source_id = source.get_instance_id()
	speed_modifiers[source_id] = {
		"source": source,
		"max_speed_factor": config.get("max_speed_factor", 1.0),
		"drag_multiplier": config.get("drag_multiplier", 1.0),
		"recovery_time": max(0.0, config.get("recovery_time", 0.5)),
		"recovery_timer": 0.0
	}

func remove_speed_modifier(source: Object) -> void:
	"""Retira un modificador de velocidad. Inicia recuperación progresiva si se configura."""
	if not source:
		return
	var source_id = source.get_instance_id()
	if speed_modifiers.has(source_id):
		# Si hay tiempo de recuperación, no eliminamos inmediatamente sino que marcamos para fade-out
		var mod = speed_modifiers[source_id]
		var recovery_time = mod.recovery_time
		if recovery_time > 0.0:
			mod.recovery_timer = recovery_time
		else:
			speed_modifiers.erase(source_id)

func _update_speed_modifiers(delta: float) -> void:
	"""Actualiza temporizadores de recuperación y limpia modificadores expirados."""
	var to_remove: Array[int] = []
	for source_id in speed_modifiers:
		var mod = speed_modifiers[source_id]
		# Verificar que la fuente sigue siendo válida
		if not is_instance_valid(mod.source):
			to_remove.append(source_id)
			continue
		# Actualizar timer de recuperación
		if mod.recovery_timer > 0.0:
			mod.recovery_timer -= delta
			if mod.recovery_timer <= 0.0:
				to_remove.append(source_id)
	for sid in to_remove:
		speed_modifiers.erase(sid)

func _get_effective_max_speed() -> float:
	"""Calcula la velocidad máxima efectiva combinando todos los modificadores activos."""
	var min_factor = 1.0
	for mod in speed_modifiers.values():
		# Durante recuperación, interpolar el factor hacia 1.0
		var factor = mod.max_speed_factor
		if mod.recovery_timer > 0.0:
			var recovery_progress = 1.0 - (mod.recovery_timer / mod.recovery_time)
			factor = lerp(mod.max_speed_factor, 1.0, recovery_progress)
		min_factor = min(min_factor, factor)
	return max_speed * min_factor

func _get_effective_drag_multiplier() -> float:
	"""Calcula el multiplicador de arrastre efectivo combinando todos los modificadores."""
	var max_mult = 1.0
	for mod in speed_modifiers.values():
		var mult = mod.drag_multiplier
		if mod.recovery_timer > 0.0:
			var recovery_progress = 1.0 - (mod.recovery_timer / mod.recovery_time)
			mult = lerp(mod.drag_multiplier, 1.0, recovery_progress)
		max_mult = max(max_mult, mult)
	return max_mult

func update_label():
	if label_3d:
		if is_alive:
			var prefix = "⭐ [TÚ]\n" if is_player else ""
			var grass_warn = " ⚠️[PASTO]" if is_in_grass else ""
			label_3d.text = "%s%s\n[%.0f%% HP]%s %.0f km/h" % [prefix, car_name, health, grass_warn, abs(speed * 3.6)]
			if is_player:
				label_3d.modulate = Color(1.0, 0.9, 0.2)
			elif is_in_grass:
				label_3d.modulate = Color(1.0, 0.3, 0.2)
			elif health > 60.0:
				label_3d.modulate = Color(0.4, 1.0, 0.4)
			elif health > 30.0:
				label_3d.modulate = Color(1.0, 0.9, 0.3)
			else:
				label_3d.modulate = Color(1.0, 0.3, 0.3)
		else:
			label_3d.text = "%s\n[DESTRUIDO]" % car_name
			label_3d.modulate = Color(0.6, 0.6, 0.6)
