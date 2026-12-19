extends CharacterBody3D
class_name Car3D

# Identificación y configuración
@export var car_id: int = 1
@export var car_name: String = "Auto #1"
@export var car_color: Color = Color(0.2, 0.65, 1.0)
@export var is_player: bool = false
@export_range(-1, 1, 1) var manual_control_slot: int = 0

# Cerebro C++ (GDExtension)
var brain: GodotBrain

# Estado físico
var speed: float = 0.0
var max_speed: float = 42.0        # ~151 km/h en escala 3D (más ágil y rápido)
var max_reverse: float = 14.0
var acceleration: float = 34.0
var braking_power: float = 48.0
var friction: float = 11.0
@export_range(0.5, 6.0, 0.1) var steer_speed: float = 3.4
@export_range(0.0, 20.0, 0.5) var lateral_grip: float = 12.5

# Salud / Resistencia / Energía
var max_health: float = 100.0
var health: float = 100.0
var is_alive: bool = true
var is_frozen: bool = false
var _power_freeze_remaining: float = 0.0
var _power_freeze_total: float = 0.0
var _power_key_was_down: bool = false
var is_in_grass: bool = false
var track_ref: Track3D = null

# Sistema de modificadores de velocidad (reductores, boost, etc.)
var speed_modifiers: Dictionary = {}  # source -> {max_speed_factor, drag_multiplier, recovery_time, recovery_timer}
var effective_max_speed: float = 0.0  # Velocidad máxima efectiva actual (para sensores/IA)

# Sistema de Turbo (recurso del jugador que se consume al usarlo)
@export var turbo_max: float = 100.0                  # Capacidad máxima del tanque de turbo (%)
@export var turbo_boost_factor: float = 1.25          # +25% de velocidad máxima al usar turbo
@export var turbo_accel_boost_factor: float = 1.5      # +50% de fuerza de aceleración al usar turbo
@export var turbo_drain_rate: float = 20.0            # % de turbo consumido por segundo en uso
var turbo: float = 100.0                              # Turbo restante (%)
var turbo_active: bool = false                        # Verdadero mientras se aplica el impulso

# Sistema de Trampa de Aceite (parpadeo visual + inversión temporal del giro)
var oil_effect_remaining: float = 0.0    # Segundos restantes del efecto de aceite
var oil_effect_total: float = 0.0        # Duración total aplicada (para el fundido del overlay)
var oil_controls_inverted: bool = false  # Verdadero mientras el giro está invertido
var _oil_overlay: CanvasLayer = null     # Overlay de mancha resuelto por grupo
var _freeze_overlay: CanvasLayer = null

# Reaparición, invulnerabilidad temporal y antivuelco
@export_group("Reaparición y modo fantasma")
@export var respawn_enabled: bool = true
@export_range(0.0, 5.0, 0.05) var respawn_delay: float = 0.75
@export_range(0.0, 5.0, 0.05) var ghost_duration: float = 1.0
@export_range(0.0, 1.0, 0.01) var flip_check_dot: float = 0.2
@export_range(0.1, 5.0, 0.05) var flip_respawn_delay: float = 1.5
var is_respawning: bool = false
var is_ghost: bool = false
var ghost_time_remaining: float = 0.0
var _respawn_timer: float = 0.0
var _flipped_time: float = 0.0
var _respawn_key_was_down: bool = false
var _last_safe_transform: Transform3D = Transform3D.IDENTITY
var _has_last_safe_transform: bool = false
var _ghost_saved_ball_layer: int = 1
var _ghost_saved_ball_mask: int = 3
var _ghost_saved_root_layer: int = 1
var _ghost_saved_root_mask: int = 3
var _ghost_saved_area_mask: int = 3
var _ghost_saved_area_monitoring: bool = true
var _ghost_blink_timer: float = 0.0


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
## Progreso continuo de carrera en vueltas (vuelta + fracción de tramo).
var race_progress: float = 0.0
var race_finished: bool = false
var finish_time: float = -1.0
## Vueltas necesarias para terminar; 0 = sin condición de meta (entrenamiento).
var laps_to_finish: int = 0
var _previous_global_position: Vector3 = Vector3.ZERO
## Mayor progreso de carrera alcanzado: evita sumar metros al retroceder
## y volver a recorrer el mismo tramo.
var _max_race_progress: float = 0.0


# Referencias a nodos
@onready var sensors_node: Node3D = $Sensors
@onready var ray_front: RayCast3D = $Sensors/RayFront
@onready var ray_left: RayCast3D = $Sensors/RayLeft
@onready var ray_right: RayCast3D = $Sensors/RayRight
@onready var ray_left_far: RayCast3D = $Sensors/RayLeftFar
@onready var ray_right_far: RayCast3D = $Sensors/RayRightFar
@onready var ball: RigidBody3D = $Ball
@onready var ball_collision: CollisionShape3D = $Ball/CollisionShape3D
@onready var collision_area: Area3D = $CollisionArea
@onready var sports_car: Node3D = get_node_or_null("1980s Sports Car")
@onready var ground_ray: RayCast3D = get_node_or_null("1980s Sports Car/RayCast3D")
@onready var label_3d: Label3D = $Billboard/Label3D
@onready var smoke_particles: CPUParticles3D = $SmokeParticles
@onready var impact_controller: Node = $ImpactController
@onready var audio_vehiculo: Node = get_node_or_null("AudioVehiculo3D")

var sensor_rays: Array[RayCast3D] = []
var _sensor_inputs: PackedFloat32Array = PackedFloat32Array()
var sensor_debug_instance: MeshInstance3D = null
var sensor_debug_mesh: ImmediateMesh = null
var fallback_chassis_material: StandardMaterial3D = null
var debug_show_rays: bool = false
var _label_update_timer: float = 0.0
var _last_label_text: String = ""
var sphere_offset: Vector3 = Vector3(0.0, -0.381, 0.0)
var _locked_ball_y: float = 0.381
var impact_cooldowns: Dictionary = {}
@export_range(5.0, 60.0, 1.0) var steering_angle: float = 25.0

func _ready():
	add_to_group("conductores_turbo")
	if brain == null:
		brain = GodotBrain.new()
	if impact_controller and impact_controller.has_method("initialize_controller"):
		impact_controller.initialize_controller()
	ball.gravity_scale = 0.0
	ball.axis_lock_linear_y = true
	if sports_car == null:
		# Si 1980s-sports-car.blend no pudo importarse (p. ej. sin Blender instalado),
		# construimos un coche 3D procedural completo para que nunca quede invisible.
		sports_car = _build_fallback_visual_car()
		add_child(sports_car)
	if ground_ray == null:
		# Respaldo si el .blend no fue importado (p. ej. sin Blender en modo headless)
		ground_ray = RayCast3D.new()
		ground_ray.target_position = Vector3(0.0, -2.5, 0.0)
		ground_ray.collision_mask = 3
		add_child(ground_ray)
	ground_ray.add_exception(ball)
	ball.contact_monitor = true
	ball.max_contacts_reported = 8
	if not ball.body_entered.is_connected(_on_ball_body_entered):
		ball.body_entered.connect(_on_ball_body_entered)
	if not collision_area.body_entered.is_connected(_on_collision_area_body_entered):
		collision_area.body_entered.connect(_on_collision_area_body_entered)

	sensor_rays = [ray_left_far, ray_left, ray_front, ray_right, ray_right_far]
	_sensor_inputs.resize(6)
	for ray in sensor_rays:
		if is_instance_valid(ray):
			ray.add_exception(ball)
	_setup_sensor_debug_mesh()
	_sync_sensor_rays_enabled()
	_previous_global_position = global_position
	_last_safe_transform = global_transform
	_has_last_safe_transform = true
	_ensure_power_system()

	update_label(true)


func _ensure_power_system() -> Node:
	var sistema := get_node_or_null("VehiclePowerSystem")
	if sistema == null:
		sistema = VehiclePowerSystem.new()
		sistema.name = "VehiclePowerSystem"
		add_child(sistema)
	# El input nativo se desactiva; la activación por jugador usa teclas físicas.
	sistema.set_process_unhandled_input(false)
	return sistema


func try_add_power(power: Variant) -> bool:
	var sistema := _ensure_power_system()
	if sistema.has_method("try_add_power"):
		return sistema.call("try_add_power", power)
	return false


func try_use_power() -> bool:
	var sistema := get_node_or_null("VehiclePowerSystem")
	if sistema != null and sistema.has_method("try_use_power"):
		return sistema.call("try_use_power")
	return false


func get_power_count() -> int:
	var sistema := get_node_or_null("VehiclePowerSystem")
	if sistema != null and sistema.has_method("get_power_count"):
		return int(sistema.call("get_power_count"))
	return 0


func has_power() -> bool:
	return get_power_count() > 0


func clear_powers() -> void:
	var sistema := get_node_or_null("VehiclePowerSystem")
	if sistema != null and sistema.has_method("clear_powers"):
		sistema.call("clear_powers")


func execute_freeze_power(definition: Resource) -> bool:
	if definition == null or definition.get("power_id") != &"freeze_effect":
		return false
	var duration_value: Variant = definition.get("effect_duration")
	if typeof(duration_value) != TYPE_FLOAT and typeof(duration_value) != TYPE_INT:
		return false
	var manager := get_parent()
	if manager == null or not manager.has_method("execute_freeze_power"):
		return false
	return bool(manager.call("execute_freeze_power", self, float(duration_value)))


func apply_temporary_freeze(duration: float) -> bool:
	if duration <= 0.0 or not is_alive or is_respawning or is_ghost or race_finished:
		return false
	_power_freeze_remaining = maxf(_power_freeze_remaining, duration)
	_power_freeze_total = maxf(_power_freeze_total, _power_freeze_remaining)
	is_frozen = true
	_update_freeze_overlay()
	return true


func _update_temporary_freeze(delta: float) -> void:
	if _power_freeze_remaining <= 0.0:
		return
	_power_freeze_remaining = maxf(0.0, _power_freeze_remaining - delta)
	_update_freeze_overlay()
	if _power_freeze_remaining > 0.0:
		return
	var manager := get_parent()
	if (
		manager != null
		and manager.has_method("can_expire_power_freeze")
		and not bool(manager.call("can_expire_power_freeze"))
	):
		return
	is_frozen = false


func clear_temporary_freeze() -> void:
	var was_power_frozen := _power_freeze_remaining > 0.0
	_power_freeze_remaining = 0.0
	_power_freeze_total = 0.0
	if was_power_frozen:
		is_frozen = false
	_update_freeze_overlay()


func _get_freeze_overlay() -> CanvasLayer:
	if is_instance_valid(_freeze_overlay):
		return _freeze_overlay
	var tree := get_tree()
	if tree == null:
		return null
	_freeze_overlay = tree.get_first_node_in_group("freeze_overlay") as CanvasLayer
	return _freeze_overlay


func _update_freeze_overlay() -> void:
	var overlay := _get_freeze_overlay()
	if overlay == null:
		return
	var slot := 1 if manual_control_slot == LocalPlayerControls3D.PlayerSlot.JUGADOR_2 else 0
	if is_player and overlay.has_method("set_freeze_progress_for_slot"):
		overlay.call(
			"set_freeze_progress_for_slot",
			slot,
			_power_freeze_remaining,
			_power_freeze_total
		)
	elif overlay.has_method("hide_freeze_for_slot"):
		overlay.call("hide_freeze_for_slot", slot)


func _update_power_input(can_use: bool) -> void:
	var slot := manual_control_slot if manual_control_slot >= 0 else LocalPlayerControls3D.PlayerSlot.JUGADOR_1
	var pressed := is_player and LocalPlayerControls3D.is_power_pressed(slot)
	if can_use and pressed and not _power_key_was_down:
		try_use_power()
	_power_key_was_down = pressed


func _build_fallback_visual_car() -> Node3D:
	var visual_root := Node3D.new()
	visual_root.name = "FallbackSportsCar"

	fallback_chassis_material = StandardMaterial3D.new()
	fallback_chassis_material.albedo_color = car_color
	fallback_chassis_material.roughness = 0.28
	fallback_chassis_material.metallic = 0.65

	# Chasis principal
	var chassis := MeshInstance3D.new()
	var chassis_box := BoxMesh.new()
	chassis_box.size = Vector3(1.9, 0.52, 4.2)
	chassis.mesh = chassis_box
	chassis.material_override = fallback_chassis_material
	chassis.position = Vector3(0.0, 0.48, 0.0)
	visual_root.add_child(chassis)

	# Cabina de vidrio
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.10, 0.14, 0.20, 0.92)
	glass_mat.roughness = 0.1
	glass_mat.metallic = 0.85

	var cabin := MeshInstance3D.new()
	var cabin_box := BoxMesh.new()
	cabin_box.size = Vector3(1.48, 0.42, 2.0)
	cabin.mesh = cabin_box
	cabin.material_override = glass_mat
	cabin.position = Vector3(0.0, 0.88, 0.15)
	visual_root.add_child(cabin)

	# Alerón trasero
	var spoiler := MeshInstance3D.new()
	var spoiler_box := BoxMesh.new()
	spoiler_box.size = Vector3(1.85, 0.08, 0.38)
	spoiler.mesh = spoiler_box
	spoiler.material_override = fallback_chassis_material
	spoiler.position = Vector3(0.0, 0.92, 1.85)
	visual_root.add_child(spoiler)

	# 4 ruedas
	var wheel_mat := StandardMaterial3D.new()
	wheel_mat.albedo_color = Color(0.10, 0.10, 0.11)
	wheel_mat.roughness = 0.85
	var wheel_cyl := CylinderMesh.new()
	wheel_cyl.top_radius = 0.36
	wheel_cyl.bottom_radius = 0.36
	wheel_cyl.height = 0.30
	for wp in [Vector3(-1.0, 0.36, -1.32), Vector3(1.0, 0.36, -1.32), Vector3(-1.0, 0.36, 1.32), Vector3(1.0, 0.36, 1.32)]:
		var wheel := MeshInstance3D.new()
		wheel.mesh = wheel_cyl
		wheel.material_override = wheel_mat
		wheel.position = wp
		wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		visual_root.add_child(wheel)

	# Faros delanteros (amarillos) y traseros (rojos)
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.95, 0.65)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.95, 0.65)
	head_mat.emission_energy_multiplier = 2.0
	var head_box := BoxMesh.new()
	head_box.size = Vector3(0.36, 0.14, 0.08)
	for x in [-0.62, 0.62]:
		var hl := MeshInstance3D.new()
		hl.mesh = head_box
		hl.material_override = head_mat
		hl.position = Vector3(x, 0.50, -2.11)
		visual_root.add_child(hl)

	var tail_mat := StandardMaterial3D.new()
	tail_mat.albedo_color = Color(1.0, 0.12, 0.12)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(1.0, 0.12, 0.12)
	tail_mat.emission_energy_multiplier = 2.0
	var tail_box := BoxMesh.new()
	tail_box.size = Vector3(0.42, 0.14, 0.08)
	for x in [-0.60, 0.60]:
		var tl := MeshInstance3D.new()
		tl.mesh = tail_box
		tl.material_override = tail_mat
		tl.position = Vector3(x, 0.52, 2.11)
		visual_root.add_child(tl)

	return visual_root

func _setup_sensor_debug_mesh():
	sensor_debug_mesh = ImmediateMesh.new()
	sensor_debug_instance = MeshInstance3D.new()
	sensor_debug_instance.name = "SensorDebugRays"
	sensor_debug_instance.mesh = sensor_debug_mesh
	sensor_debug_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sensor_debug_instance.visible = debug_show_rays

	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sensor_debug_instance.material_override = mat

	if sensors_node:
		sensors_node.add_child(sensor_debug_instance)
	else:
		add_child(sensor_debug_instance)

func _sync_sensor_rays_enabled():
	var need_rays := is_alive and ((not is_player) or debug_show_rays)
	for ray in sensor_rays:
		if is_instance_valid(ray):
			ray.enabled = need_rays

func set_debug_rays_visible(enabled: bool):
	debug_show_rays = enabled
	_sync_sensor_rays_enabled()
	if sensor_debug_instance:
		sensor_debug_instance.visible = enabled and is_alive
		if enabled and is_alive:
			update_debug_rays_mesh()
		else:
			sensor_debug_mesh.clear_surfaces()

func update_debug_rays_mesh():
	if not sensor_debug_mesh or not sensors_node:
		return
	sensor_debug_mesh.clear_surfaces()
	if not debug_show_rays or not is_alive:
		return

	const ORIGIN := Vector3(0.0, 0.15, 0.0)
	const NEAR_SQ: float = 10.5 * 10.5   # < 30% de 35m -> rojo
	const MID_SQ: float = 22.75 * 22.75  # < 65% de 35m -> amarillo
	const CROSS_SIZE: float = 0.45

	sensor_debug_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for ray in sensor_rays:
		if not is_instance_valid(ray):
			continue
		var end_local: Vector3
		var line_color: Color
		var did_hit: bool = ray.is_colliding()

		if did_hit:
			var hit_global = ray.get_collision_point()
			end_local = sensors_node.to_local(hit_global)
			end_local.y = ORIGIN.y
			var dist_sq = (hit_global - ray.global_position).length_squared()
			if dist_sq < NEAR_SQ:
				line_color = Color(1.0, 0.18, 0.18, 0.95)  # Peligro cercano
			elif dist_sq < MID_SQ:
				line_color = Color(1.0, 0.8, 0.12, 0.92)   # Distancia media
			else:
				line_color = Color(0.25, 1.0, 0.45, 0.85)  # Obstáculo lejano
		else:
			end_local = ray.target_position
			end_local.y = ORIGIN.y
			line_color = Color(0.15, 0.92, 0.65, 0.55)     # Camino despejado

		sensor_debug_mesh.surface_set_color(line_color)
		sensor_debug_mesh.surface_add_vertex(ORIGIN)
		sensor_debug_mesh.surface_set_color(line_color)
		sensor_debug_mesh.surface_add_vertex(end_local)

		# Pequeña cruz 3D en el punto exacto de impacto del sensor
		if did_hit:
			var hit_color = Color(1.0, 0.95, 0.95, 1.0)
			sensor_debug_mesh.surface_set_color(hit_color)
			sensor_debug_mesh.surface_add_vertex(end_local + Vector3(-CROSS_SIZE, 0, 0))
			sensor_debug_mesh.surface_set_color(hit_color)
			sensor_debug_mesh.surface_add_vertex(end_local + Vector3(CROSS_SIZE, 0, 0))

			sensor_debug_mesh.surface_set_color(hit_color)
			sensor_debug_mesh.surface_add_vertex(end_local + Vector3(0, -CROSS_SIZE, 0))
			sensor_debug_mesh.surface_set_color(hit_color)
			sensor_debug_mesh.surface_add_vertex(end_local + Vector3(0, CROSS_SIZE, 0))

			sensor_debug_mesh.surface_set_color(hit_color)
			sensor_debug_mesh.surface_add_vertex(end_local + Vector3(0, 0, -CROSS_SIZE))
			sensor_debug_mesh.surface_set_color(hit_color)
			sensor_debug_mesh.surface_add_vertex(end_local + Vector3(0, 0, CROSS_SIZE))
	sensor_debug_mesh.surface_end()

func _physics_process(delta: float):
	# El aceite se actualiza siempre, antes de los estados congelado/muerto: si
	# el temporizador se detuviera, la mancha en pantalla quedaría atascada.
	_update_temporary_freeze(delta)
	_update_oil_effect(delta)
	_update_respawn_state(delta)
	_update_power_input(
		is_alive and not is_frozen and not is_respawning and not is_ghost and not race_finished
	)

	if impact_controller:
		impact_controller.capture_pre_physics_velocity()

	if is_frozen:
		speed = 0.0
		velocity = Vector3.ZERO
		turbo_active = false
		ball.freeze = true
		ball.linear_velocity = Vector3.ZERO
		ball.angular_velocity = Vector3.ZERO
		_actualizar_audio_motor(delta, 0.0, 1.0, 0.0, false, true)
		if debug_show_rays and is_alive:
			update_debug_rays_mesh()
		return
	ball.freeze = false

	if not is_alive:
		if is_respawning:
			ball.linear_velocity = Vector3.ZERO
			ball.angular_velocity = Vector3.ZERO
		else:
			apply_drag(friction * 2.0)
			sync_with_ball()
		_detener_audio_motor()
		return

	race_time += delta

	# Actualizar modificadores de velocidad (recuperación, limpieza)
	_update_speed_modifiers(delta)

	# 1. Obtener entradas de conducción (Humano o Red Neuronal C++)
	var steer_input: float = 0.0
	var throttle_input: float = 0.0

	if is_player:
		var profile_slot := manual_control_slot if manual_control_slot >= 0 else LocalPlayerControls3D.PlayerSlot.JUGADOR_1
		var control_input := LocalPlayerControls3D.get_move_input(profile_slot)
		steer_input = control_input["steer"]
		throttle_input = control_input["throttle"]
	else:
		# Conducción autónoma con Red Neuronal
		var inputs = read_sensors()
		var outputs: PackedFloat32Array = brain.predict(inputs)
		if outputs.size() >= 2:
			steer_input = clamp(outputs[0], -1.0, 1.0)
			throttle_input = clamp(outputs[1], -1.0, 1.0)

	# Efecto de aceite: invertir el giro mientras esté activo
	if oil_controls_inverted:
		steer_input = -steer_input

	# 1b. Actualizar el turbo del jugador (se consume conforme a su uso)
	var profile_slot := manual_control_slot if manual_control_slot >= 0 else LocalPlayerControls3D.PlayerSlot.JUGADOR_1
	var turbo_pressed: bool = is_player and LocalPlayerControls3D.is_turbo_pressed(profile_slot)
	_update_turbo(delta, throttle_input, turbo_pressed)

	# Calcular valores efectivos considerando modificadores y turbo
	effective_max_speed = _get_effective_max_speed()
	var effective_drag_multiplier = _get_effective_drag_multiplier()

	# 2. Conducción en plano horizontal estricto (anti-levitación) y giro ágil
	var forward_flat := -global_transform.basis.z
	forward_flat.y = 0.0
	if forward_flat.length_squared() > 0.0001:
		forward_flat = forward_flat.normalized()
	var forward_speed = ball.linear_velocity.dot(forward_flat)
	_actualizar_audio_motor(delta, forward_speed, effective_max_speed, throttle_input, turbo_active)

	if ground_ray.is_colliding():
		if abs(forward_speed) > 0.4:
			var speed_factor = clampf(0.32 + (abs(forward_speed) / maxf(effective_max_speed, 1.0)) * 0.68, 0.0, 1.0)
			var reverse_factor = sign(forward_speed)
			var yaw_delta = steer_input * deg_to_rad(steering_angle) * steer_speed * speed_factor * reverse_factor * delta
			rotate_y(yaw_delta)

		apply_lateral_grip()
		apply_drive_force(throttle_input, effective_max_speed, effective_drag_multiplier)
		var target_tilt = clampf(-steer_input * abs(forward_speed) / 34.0, -0.10, 0.10)
		if is_instance_valid(sports_car):
			sports_car.rotation.z = lerp(sports_car.rotation.z, target_tilt, minf(8.0 * delta, 1.0))

	# Mantener el chasis siempre nivelado horizontalmente (evita inclinarse o levitar sobre reductores)
	rotation.x = 0.0
	rotation.z = 0.0
	sync_with_ball()

	# 3. Detección y penalización por salirse de la pista al pasto
	if track_ref:
		var on_track = track_ref.is_on_track(global_position)
		if not on_track:
			is_in_grass = true
			# Drena energía suavemente mientras esté fuera del asfalto
			take_damage(12.0 * delta)
			# Fricción fuerte del pasto que frena el auto (respetando modificadores)
			apply_drag(22.0 * effective_drag_multiplier)
		else:
			is_in_grass = false

	# 5. Registro de telemetría y paso por Checkpoints
	current_lap_time += delta
	var current_kmh = abs(speed * 3.6)
	if current_kmh > top_speed_kmh:
		top_speed_kmh = current_kmh

	if track_ref and track_ref.checkpoints.size() > 0:
		var total_checkpoints := track_ref.checkpoints.size()
		var target_idx := (current_checkpoint + 1) % total_checkpoints
		if track_ref.checkpoint_crossed(_previous_global_position, global_position, target_idx):
			current_checkpoint = target_idx
			checkpoints_passed += 1
			if current_checkpoint == 0:
				current_lap += 1
				if current_lap_time < best_lap_time:
					best_lap_time = current_lap_time
				current_lap_time = 0.0
				if laps_to_finish > 0 and current_lap >= laps_to_finish and not race_finished:
					race_finished = true
					finish_time = race_time

		var fraccion := track_ref.get_checkpoint_fraction(global_position, current_checkpoint)
		race_progress = float(current_lap) + (float(current_checkpoint) + fraccion) / float(total_checkpoints)
		if race_progress > _max_race_progress:
			distance_traveled += (race_progress - _max_race_progress) * track_ref.track_length
			_max_race_progress = race_progress
	else:
		race_progress = 0.0
		_max_race_progress = 0.0
		update_distance_traveled(delta)

	_previous_global_position = global_position
	if not is_ghost and global_transform.basis.y.normalized().dot(Vector3.UP) > 0.5 \
			and (track_ref == null or track_ref.is_on_track(global_position)):
		_last_safe_transform = global_transform
		_has_last_safe_transform = true
	# 6. Actualizar métricas de rendimiento (Fitness y Nivel de Entrenamiento)
	fitness = Track3D.puntuacion_progreso(race_progress) + (health * 1.5) - (total_collisions * 12.0)
	training_level = clamp(1 + int(fitness / 400.0), 1, 10)

	# Estancamiento: si tras 6s no avanza casi nada, pierde energía (solo con pista asignada)
	if track_ref != null and race_time > 6.0 and distance_traveled < 15.0:
		take_damage(20.0 * delta)

	if debug_show_rays:
		update_debug_rays_mesh()

	# Actualizar Label3D a ~5 Hz (evita 600 reconstrucciones/s de texto 3D en OpenGL)
	_label_update_timer += delta
	if _label_update_timer >= 0.20:
		_label_update_timer = 0.0
		update_label()

func apply_drive_force(throttle_input: float, max_speed_limit: float = 0.0, drag_mult: float = 1.0):
	var forward = -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() > 0.0001:
		forward = forward.normalized()
	var forward_speed = ball.linear_velocity.dot(forward)
	var drive_force = 0.0
	var speed_limit = max_speed_limit if max_speed_limit > 0.0 else max_speed
	# El turbo también entrega más fuerza de aceleración para alcanzar antes el nuevo tope
	var accel_mult: float = turbo_accel_boost_factor if turbo_active else 1.0

	if throttle_input > 0.0:
		if forward_speed < speed_limit:
			drive_force = acceleration * throttle_input * accel_mult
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

func _update_turbo(delta: float, throttle_input: float, turbo_pressed: bool) -> void:
	"""Consume el turbo del jugador mientras mantiene la tecla y acelera."""
	if not is_player or not turbo_pressed or throttle_input <= 0.0 or turbo <= 0.0:
		turbo_active = false
		return

	turbo_active = true
	turbo = maxf(0.0, turbo - turbo_drain_rate * delta)
	if turbo <= 0.0:
		turbo_active = false

func recharge_turbo(percent: float) -> void:
	"""Recarga el turbo en un porcentaje (puntos porcentuales) sin pasarse del máximo."""
	turbo = clampf(turbo + percent, 0.0, turbo_max)

# --- Sistema de Trampa de Aceite ---

func apply_oil_effect(duration: float) -> void:
	"""Aplica (o reinicia) el efecto de aceite sobre este vehículo.
	La primera vez invierte el giro; si ya estaba activo sólo reinicia el
	temporizador para no volver a invertir los controles."""
	var clamped_duration := maxf(duration, 0.0)
	if not is_alive or is_ghost or clamped_duration <= 0.0:
		return
	oil_controls_inverted = true
	oil_effect_remaining = clamped_duration
	oil_effect_total = clamped_duration
	if is_player:
		_update_oil_overlay()

func is_under_oil_effect() -> bool:
	"""Verdadero mientras el vehículo sufre el efecto de aceite."""
	return oil_effect_remaining > 0.0

func clear_oil_effect() -> void:
	"""Cancela inmediatamente el efecto de aceite y su mancha en pantalla."""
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
	if is_instance_valid(_oil_overlay):
		return _oil_overlay
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree == null:
		return null
	_oil_overlay = tree.get_first_node_in_group("oil_overlay") as CanvasLayer
	return _oil_overlay

## Slot de la mancha en pantalla: el Jugador 2 usa la mitad derecha (1).
func _get_oil_overlay_slot() -> int:
	return 1 if manual_control_slot == 1 else 0

func _update_oil_overlay() -> void:
	var overlay := _get_oil_overlay()
	if overlay == null:
		return
	var slot := _get_oil_overlay_slot()
	if overlay.has_method("set_oil_progress_for_slot"):
		overlay.call("set_oil_progress_for_slot", slot, oil_effect_remaining, oil_effect_total)
	elif overlay.has_method("set_oil_progress"):
		overlay.call("set_oil_progress", oil_effect_remaining, oil_effect_total)

func _exit_tree() -> void:
	if not is_player:
		return
	var freeze_overlay := _get_freeze_overlay()
	if freeze_overlay != null and freeze_overlay.has_method("hide_freeze_for_slot"):
		freeze_overlay.call("hide_freeze_for_slot", _get_oil_overlay_slot())
	var overlay := _get_oil_overlay()
	if overlay == null:
		return
	var slot := _get_oil_overlay_slot()
	if overlay.has_method("hide_oil_smudge_for_slot"):
		overlay.call("hide_oil_smudge_for_slot", slot)
	elif overlay.has_method("hide_oil_smudge"):
		overlay.call("hide_oil_smudge")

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
	right.y = 0.0
	if right.length_squared() > 0.0001:
		right = right.normalized()
	var lateral_speed = ball.linear_velocity.dot(right)
	ball.apply_central_force(-right * lateral_speed * lateral_grip * ball.mass)

func sync_with_ball():
	# Bloquear estrictamente la altura Y del Ball y del vehículo para impedir cualquier levitación
	if absf(ball.global_position.y - _locked_ball_y) > 0.002:
		ball.global_position.y = _locked_ball_y
	if absf(ball.linear_velocity.y) > 0.001:
		ball.linear_velocity.y = 0.0
	global_position = Vector3(ball.global_position.x, 0.0, ball.global_position.z)
	velocity = Vector3(ball.linear_velocity.x, 0.0, ball.linear_velocity.z)
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	speed = velocity.dot(fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD)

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


# Lectura optimizada de sensores de distancia
# - Multiplicación por inverso para evitar divisiones repetidas en el pipeline gráfico
# - Comprobación por distancia al cuadrado para descarte rápido y reducción de overhead
func read_sensors() -> PackedFloat32Array:
	const MAX_RANGE: float = 35.0
	const MAX_RANGE_SQ: float = MAX_RANGE * MAX_RANGE
	const INV_MAX_RANGE: float = 1.0 / MAX_RANGE

	for i in range(sensor_rays.size()):
		var ray := sensor_rays[i]
		if ray.is_colliding():
			var hit_pos = ray.get_collision_point()
			var diff = hit_pos - ray.global_position
			var dist_sq = diff.length_squared()
			if dist_sq < MAX_RANGE_SQ:
				_sensor_inputs[i] = clampf(sqrt(dist_sq) * INV_MAX_RANGE, 0.0, 1.0)
			else:
				_sensor_inputs[i] = 1.0
		else:
			_sensor_inputs[i] = 1.0

	# Entrada 6: Velocidad actual normalizada (usa velocidad máxima efectiva para IA)
	var speed_limit = effective_max_speed if effective_max_speed > 0.0 else max_speed
	_sensor_inputs[5] = clampf(speed / speed_limit, 0.0, 1.0)
	return _sensor_inputs

func _on_ball_body_entered(body: Node3D):
	register_body_impact(body)

func _on_collision_area_body_entered(body: Node3D):
	register_body_impact(body)

func register_body_impact(body: Node3D):
	if body == ball or not is_alive or is_ghost:
		return

	# Los obstaculos con perfil de interaccion (barreras, otros vehiculos) los
	# resuelve VehicleImpactController; aqui solo se danan muros y obstaculos
	# genericos para no aplicar el dano dos veces.
	if _has_interaction_profile(body):
		return

	# El suelo y los objetos visuales no son colisiones de impacto.
	# Solo muros del circuito y obstáculos marcados generan daño aquí.
	if body is StaticBody3D:
		var parent = body.get_parent()
		if not (parent is Track3D) and not body.is_in_group("damage_obstacle"):
			return

	# Los choques entre vehículos ya los calcula VehicleImpactController.
	if body.get_parent() is Car3D:
		return

	var impact_velocity = ball.linear_velocity
	impact_velocity.y = 0.0
	if body is RigidBody3D:
		var other_velocity = (body as RigidBody3D).linear_velocity
		other_velocity.y = 0.0
		impact_velocity -= other_velocity
	var impact_speed = impact_velocity.length()
	# Sin impacto real (roces) no hay daño.
	if impact_speed <= 4.0:
		return

	var body_id = body.get_instance_id()
	var now = Time.get_ticks_msec()
	if now < int(impact_cooldowns.get(body_id, 0)):
		return
	impact_cooldowns[body_id] = now + 650

	total_collisions += 1
	# Daño moderado y acotado contra muros para evitar muertes instantáneas por roces
	take_damage(clampf((impact_speed * 0.30) + 1.5, 2.0, 14.0))
	reproducir_sonido_impacto(impact_speed)

func _has_interaction_profile(body: Node) -> bool:
	if body == null:
		return false
	if body.has_method("get_vehicle_interaction_profile"):
		return true
	return body.has_meta("vehicle_interaction_profile")

func take_damage(amount: float):
	if not is_alive or is_ghost:
		return

	health = max(0.0, health - amount)

	if health <= 0.0:
		die()

func die():
	if not is_alive:
		return
	clear_temporary_freeze()
	if is_ghost:
		_exit_ghost()
	is_alive = false
	health = 0.0
	speed = 0.0
	velocity = Vector3.ZERO
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	turbo_active = false
	_detener_audio_motor()
	_sync_sensor_rays_enabled()
	if is_instance_valid(ground_ray):
		ground_ray.enabled = false
	speed_modifiers.clear()
	clear_oil_effect()
	if impact_controller and impact_controller.has_method("reset_controller"):
		impact_controller.reset_controller()
	if smoke_particles:
		smoke_particles.emitting = true
	if sensor_debug_instance:
		sensor_debug_instance.visible = false
	if fallback_chassis_material:
		fallback_chassis_material.albedo_color = Color(0.18, 0.18, 0.18)
	_flipped_time = 0.0
	clear_powers()
	if respawn_enabled:
		is_respawning = true
		_respawn_timer = maxf(respawn_delay, 0.0)
	else:
		is_respawning = false
		_respawn_timer = 0.0
	update_label(true)


# -------------------------------------------------------------
# Reaparición, invulnerabilidad temporal y antivuelco
# -------------------------------------------------------------

## Solicita manualmente la reaparición del vehículo (tecla R/P o llamada directa).
## La reaparición manual NO regenera la salud: sólo reubica al vehículo y activa
## el modo fantasma, para que no se pueda usar como cura gratuita.
func request_respawn() -> void:
	if not is_alive or is_respawning or is_frozen or is_ghost or race_finished:
		return
	_respawn_now(false)


func _update_respawn_state(delta: float) -> void:
	if is_frozen:
		return

	if not is_alive:
		if is_respawning:
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				_respawn_now(true)
		return

	if is_ghost:
		ghost_time_remaining = maxf(0.0, ghost_time_remaining - delta)
		_update_ghost_visual(delta)
		if ghost_time_remaining <= 0.0:
			_exit_ghost()

	if is_player:
		var profile_slot := manual_control_slot if manual_control_slot >= 0 else LocalPlayerControls3D.PlayerSlot.JUGADOR_1
		var respawn_pressed := LocalPlayerControls3D.is_respawn_pressed(profile_slot)
		if respawn_pressed and not _respawn_key_was_down and not is_ghost:
			request_respawn()
		_respawn_key_was_down = respawn_pressed
	else:
		_respawn_key_was_down = false

	if not is_alive or is_ghost:
		return

	var upright_dot := global_transform.basis.y.normalized().dot(Vector3.UP)
	if upright_dot < flip_check_dot:
		_flipped_time += delta
		if _flipped_time >= flip_respawn_delay:
			_flipped_time = 0.0
			_respawn_now(true)
	else:
		_flipped_time = 0.0


## `restore_health` es true para reapariciones automáticas (salud agotada o
## vuelco prolongado) y false para la reaparición manual.
func _respawn_now(restore_health: bool = true) -> void:
	if is_frozen:
		return
	var spawn_transform := _get_respawn_transform()
	_apply_respawn_transform(spawn_transform)
	is_respawning = false
	_respawn_timer = 0.0
	is_alive = true
	if restore_health:
		health = max_health
	speed = 0.0
	velocity = Vector3.ZERO
	turbo_active = false
	speed_modifiers.clear()
	effective_max_speed = 0.0
	clear_oil_effect()
	_flipped_time = 0.0
	_last_safe_transform = spawn_transform
	_has_last_safe_transform = true
	if impact_controller and impact_controller.has_method("reset_controller"):
		impact_controller.reset_controller()
	if smoke_particles:
		smoke_particles.emitting = false
	if is_instance_valid(sports_car):
		sports_car.rotation.z = 0.0
	if fallback_chassis_material:
		fallback_chassis_material.albedo_color = car_color
	if sensor_debug_instance:
		sensor_debug_instance.visible = debug_show_rays
	if is_instance_valid(ground_ray):
		ground_ray.enabled = true
	_sync_sensor_rays_enabled()
	_enter_ghost()
	_label_update_timer = 0.0
	update_label(true)


func _get_respawn_transform() -> Transform3D:
	var parent := get_parent()
	if parent != null and parent.has_method("get_respawn_transform"):
		var candidate = parent.call("get_respawn_transform", self)
		if candidate is Transform3D:
			return candidate
	if _has_last_safe_transform:
		return _last_safe_transform
	var fallback := global_transform
	var forward := -fallback.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.000001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var z_axis := -forward
	var x_axis := Vector3.UP.cross(z_axis)
	if x_axis.length_squared() < 0.000001:
		x_axis = Vector3.RIGHT
	fallback.basis = Basis(x_axis.normalized(), Vector3.UP, z_axis)
	fallback.origin.y = 0.0
	return fallback


func _apply_respawn_transform(spawn_transform: Transform3D) -> void:
	var grounded_transform := spawn_transform
	grounded_transform.origin.y = 0.0
	global_transform = grounded_transform
	ball.freeze = false
	ball.global_transform = grounded_transform
	var sphere_shape := ball_collision.shape as SphereShape3D
	if sphere_shape != null:
		_locked_ball_y = sphere_shape.radius - ball_collision.position.y
	ball.global_position.y = _locked_ball_y
	sphere_offset = grounded_transform.origin - ball.global_position
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.sleeping = false
	reset_physics_interpolation()
	ball.reset_physics_interpolation()
	_previous_global_position = grounded_transform.origin


func _enter_ghost() -> void:
	if not is_ghost:
		_ghost_saved_ball_layer = ball.collision_layer
		_ghost_saved_ball_mask = ball.collision_mask
		_ghost_saved_root_layer = collision_layer
		_ghost_saved_root_mask = collision_mask
		if is_instance_valid(collision_area):
			_ghost_saved_area_mask = collision_area.collision_mask
			_ghost_saved_area_monitoring = collision_area.monitoring
	is_ghost = true
	ghost_time_remaining = maxf(ghost_duration, 0.0)
	ball.collision_layer = 0
	ball.collision_mask = _ghost_saved_ball_mask & 2
	collision_layer = 0
	collision_mask = _ghost_saved_root_mask & 2
	if is_instance_valid(collision_area):
		collision_area.collision_mask = 0
		collision_area.monitoring = false
	_ghost_blink_timer = 0.0
	_apply_ghost_visual(0.25)
	if ghost_time_remaining <= 0.0:
		_exit_ghost()


func _exit_ghost() -> void:
	if not is_ghost:
		return
	is_ghost = false
	ghost_time_remaining = 0.0
	if is_instance_valid(ball):
		ball.collision_layer = _ghost_saved_ball_layer
		ball.collision_mask = _ghost_saved_ball_mask
	collision_layer = _ghost_saved_root_layer
	collision_mask = _ghost_saved_root_mask
	if is_instance_valid(collision_area):
		collision_area.collision_mask = _ghost_saved_area_mask
		collision_area.monitoring = _ghost_saved_area_monitoring
	_apply_ghost_visual(0.0)
	update_label(true)


func _update_ghost_visual(delta: float) -> void:
	# Parpadeo sutil y continuo mientras dura la invulnerabilidad temporal.
	_ghost_blink_timer += delta
	var blink_on := fmod(_ghost_blink_timer, 0.18) < 0.09
	_apply_ghost_visual(0.25 if blink_on else 0.70)


func _apply_ghost_visual(transparency: float) -> void:
	if is_instance_valid(sports_car):
		_apply_ghost_transparency(sports_car, transparency)


func _apply_ghost_transparency(node: Node, transparency: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).transparency = transparency
	for child in node.get_children():
		_apply_ghost_transparency(child, transparency)


func reset_car(spawn_transform: Transform3D):
	clear_temporary_freeze()
	_power_key_was_down = false
	is_frozen = false
	if is_ghost:
		_exit_ghost()
	is_ghost = false
	is_respawning = false
	ghost_time_remaining = 0.0
	_respawn_timer = 0.0
	_flipped_time = 0.0
	_respawn_key_was_down = false
	clear_powers()
	if is_instance_valid(sports_car):
		_apply_ghost_visual(0.0)
	var grounded_transform = spawn_transform
	grounded_transform.origin.y = 0.0
	global_transform = grounded_transform
	ball.freeze = false
	ball.global_transform = grounded_transform
	var sphere_shape = ball_collision.shape as SphereShape3D
	_locked_ball_y = sphere_shape.radius - ball_collision.position.y
	ball.global_position.y = _locked_ball_y
	sphere_offset = grounded_transform.origin - ball.global_position
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.sleeping = false
	reset_physics_interpolation()
	ball.reset_physics_interpolation()
	speed = 0.0
	velocity = Vector3.ZERO
	health = max_health
	turbo = turbo_max
	turbo_active = false
	is_alive = true
	distance_traveled = 0.0
	fitness = 0.0
	race_time = 0.0
	current_lap = 0
	current_checkpoint = 0
	checkpoints_passed = 0
	current_lap_time = 0.0
	race_progress = 0.0
	race_finished = false
	finish_time = -1.0
	_previous_global_position = grounded_transform.origin
	_max_race_progress = 0.0
	_last_safe_transform = grounded_transform
	_has_last_safe_transform = true
	total_collisions = 0
	speed_modifiers.clear()
	effective_max_speed = 0.0
	clear_oil_effect()
	_detener_audio_motor()
	if impact_controller:
		impact_controller.reset_controller()

	if smoke_particles:
		smoke_particles.emitting = false
	if is_instance_valid(sports_car):
		sports_car.rotation.z = 0.0
	if fallback_chassis_material:
		fallback_chassis_material.albedo_color = car_color
	if sensor_debug_instance:
		sensor_debug_instance.visible = debug_show_rays
	if is_instance_valid(ground_ray):
		ground_ray.enabled = true
	_sync_sensor_rays_enabled()
	_label_update_timer = 0.0
	update_label(true)

func set_car_color(new_color: Color):
	car_color = new_color
	if fallback_chassis_material:
		fallback_chassis_material.albedo_color = new_color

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
		if not is_instance_valid(mod.source):
			to_remove.append(source_id)
			continue
		if mod.recovery_timer > 0.0:
			mod.recovery_timer -= delta
			if mod.recovery_timer <= 0.0:
				to_remove.append(source_id)
	for sid in to_remove:
		speed_modifiers.erase(sid)

func _get_effective_max_speed() -> float:
	"""Calcula la velocidad máxima efectiva combinando modificadores y turbo activos."""
	var min_factor = 1.0
	for mod in speed_modifiers.values():
		var factor = mod.max_speed_factor
		if mod.recovery_timer > 0.0:
			var recovery_progress = 1.0 - (mod.recovery_timer / mod.recovery_time)
			factor = lerp(mod.max_speed_factor, 1.0, recovery_progress)
		min_factor = min(min_factor, factor)
	var turbo_mult: float = turbo_boost_factor if (turbo_active and is_player) else 1.0
	return max_speed * min_factor * turbo_mult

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

func update_label(force: bool = false):
	if not label_3d:
		return
	var new_text: String
	var new_color: Color
	if is_alive:
		var prefix = "⭐ [TÚ]\n" if is_player else ""
		var grass_warn = " ⚠️[PASTO]" if is_in_grass else ""
		var slow_warn = " 🐢" if speed_modifiers.size() > 0 else ""
		var oil_warn = " 🛢️[ACEITE]" if oil_controls_inverted else ""
		new_text = "%s%s\n[%.0f%% HP]%s%s%s %.0f km/h" % [prefix, car_name, health, grass_warn, slow_warn, oil_warn, abs(speed * 3.6)]
		if is_player:
			new_color = Color(1.0, 0.9, 0.2)
		elif is_in_grass:
			new_color = Color(1.0, 0.3, 0.2)
		elif health > 60.0:
			new_color = Color(0.4, 1.0, 0.4)
		elif health > 30.0:
			new_color = Color(1.0, 0.9, 0.3)
		else:
			new_color = Color(1.0, 0.3, 0.3)
	else:
		new_text = "%s\n[DESTRUIDO]" % car_name
		new_color = Color(0.6, 0.6, 0.6)

	if force or new_text != _last_label_text:
		_last_label_text = new_text
		label_3d.text = new_text
	label_3d.modulate = new_color


## Reproduce el impacto metálico 3D del vehículo con la fuerza del choque.
func reproducir_sonido_impacto(velocidad_relativa: float) -> void:
	if not is_instance_valid(audio_vehiculo):
		return
	if audio_vehiculo.has_method("reproducir_impacto"):
		var intensidad := clampf(velocidad_relativa / 32.0, 0.2, 1.0)
		audio_vehiculo.call("reproducir_impacto", intensidad)


func _actualizar_audio_motor(
	delta: float,
	velocidad_actual: float,
	limite_velocidad: float,
	aceleracion_entrada: float,
	turbo_activo: bool,
	congelado: bool = false
) -> void:
	if not is_instance_valid(audio_vehiculo):
		return
	if not audio_vehiculo.has_method("actualizar_motor"):
		return
	var velocidad_normalizada := 0.0
	if limite_velocidad > 0.001:
		velocidad_normalizada = clampf(absf(velocidad_actual) / limite_velocidad, 0.0, 1.0)
	audio_vehiculo.call(
		"actualizar_motor",
		delta,
		is_player,
		is_alive,
		congelado,
		velocidad_normalizada,
		clampf(maxf(aceleracion_entrada, 0.0), 0.0, 1.0),
		turbo_activo and is_alive and not congelado
	)


func _detener_audio_motor() -> void:
	if is_instance_valid(audio_vehiculo) and audio_vehiculo.has_method("detener_motor"):
		audio_vehiculo.call("detener_motor")
