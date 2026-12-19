extends VehicleBody3D
class_name RaceVehicle3D

var giro_maximo: float = 0.3
var velocidad_giro: float = 10.0
# Fuerza de motor por rueda motriz. Con 220 el vehículo tardaba ~3.8 s en pasar
# de 0 a 50 km/h; con 280 lo hace en ~2.85 s, dentro del límite de 3.2 s que
# exige tests/test_vehicle_body_acceleration.gd. Se sube la potencia (y no se
# baja la masa de 100 kg) para no alterar la respuesta a impactos ni la
# estabilidad, que también dependen de la masa.
var potencia: float = 280.0

@export var car_id: int = 1
@export var car_name: String = "Auto"
var car_color: Color = Color.WHITE
var track_ref: Track3D
var is_frozen: bool = false:
	set(value):
		is_frozen = value
		if is_inside_tree():
			_sync_sensor_rays_enabled()
			if value:
				engine_force = 0.0
				steering = 0.0
				linear_velocity = Vector3.ZERO
				angular_velocity = Vector3.ZERO
				_set_wheel_brakes(100.0)
			else:
				_set_wheel_brakes(0.0)
var is_in_grass: bool = false

@export_range(1.0, 1000.0, 1.0) var max_health: float = 100.0
var health: float = 100.0
var is_alive: bool = true
var _power_freeze_remaining: float = 0.0
var _power_freeze_total: float = 0.0
var _power_key_was_down: bool = false
var _freeze_overlay: CanvasLayer
var total_collisions: int = 0
@export var is_player: bool = false
@export_range(-1, 1, 1) var manual_control_slot: int = 0

var brain: GodotBrain
@export var max_speed: float = 42.0
@export_group("Estabilidad y centro de masa")
## Centro de masa en coordenadas locales del chasis. Se aplica siempre con
## CENTER_OF_MASS_MODE_CUSTOM. Bajarlo reduce el par de vuelco ante impactos
## laterales en las esquinas inferiores.
@export var centro_masa_local: Vector3 = Vector3(0.0, 0.05, 0.05)
## Par restaurador suave que endereza el chasis (ejes de cabeceo y balanceo).
@export_range(0.0, 2400.0, 10.0) var fuerza_estabilidad_balanceo: float = 720.0
## Amortiguación del balanceo y cabeceo para frenar inclinaciones bruscas tras
## un choque lateral sin volver rígido el giro.
@export_range(0.0, 240.0, 1.0) var amortiguacion_balanceo: float = 75.0
@export_group("Antivuelco")
## Impide que una colisión lateral pueda hacer girar el chasis sobre su eje
## longitudinal o longitudinal-inferior. Conserva el giro para seguir curvas.
@export var anti_volcadura_activa: bool = true
@export_range(0.0, 2400.0, 50.0) var fuerza_antivuelco: float = 1800.0
@export_range(0.0, 240.0, 10.0) var amortiguacion_antivuelco: float = 140.0
@export_group("Resistencia al soltar el acelerador")
## Desaceleración horizontal (m/s²) aplicada cuando no se acelera ni se frena.
## Simula freno motor y resistencia a la rodadura para detener el coche poco a poco.
@export_range(0.0, 20.0, 0.1) var coasting_deceleration: float = 3.0
## Velocidad horizontal (m/s) por debajo de la cual el coche deja de deslizarse
## cuando no hay entrada de aceleración.
@export_range(0.01, 1.0, 0.01) var coasting_stop_threshold: float = 0.1
@export_group("Turbo")
@export var turbo_max: float = 100.0
@export var turbo_boost_factor: float = 1.25
@export var turbo_accel_boost_factor: float = 1.5
@export var turbo_drain_rate: float = 20.0
## Empuje extra del turbo como proporción de `potencia`, aplicado directamente
## al centro de masa. En VehicleBody3D escalar `engine_force` sólo aumenta el
## par en las ruedas motrices y gran parte se pierde en patinaje y cabeceo del
## chasis, por lo que el turbo apenas se notaba; este empuje complementario
## (análogo a la fuerza central que ya usa Car3D) hace que el turbo acelere de
## forma clara sin alterar los factores documentados de velocidad/aceleración.
@export_range(0.0, 2.0, 0.05) var turbo_extra_force_factor: float = 2.0
var turbo: float = 100.0
var turbo_active: bool = false

var speed_modifiers: Dictionary = {}
var oil_effect_remaining: float = 0.0
var oil_effect_total: float = 0.0
var oil_controls_inverted: bool = false

@export_group("Reaparición y modo fantasma")
## Al agotar la salud o volcar, el vehículo reaparece automáticamente en pista.
@export var respawn_enabled: bool = true
## Permite la reaparición manual con R/P. La Autopista 2P lo desactiva porque
## las vidas y la reaparición automática sustituyen esa mecánica.
@export var manual_respawn_enabled: bool = true
## Tiempo que permanece destruido antes de reaparecer tras agotar la salud.
@export_range(0.0, 5.0, 0.05) var respawn_delay: float = 0.75
## Duración del modo fantasma/invulnerabilidad tras reaparecer.
@export_range(0.0, 5.0, 0.05) var ghost_duration: float = 1.0
## Umbral del producto punto entre la vertical del vehículo y UP para considerar vuelco.
@export_range(0.0, 1.0, 0.01) var flip_check_dot: float = 0.2
## Tiempo consecutivo volcado necesario para disparar el respawn automático.
@export_range(0.1, 5.0, 0.05) var flip_respawn_delay: float = 1.5
var is_respawning: bool = false
var is_ghost: bool = false
var ghost_time_remaining: float = 0.0
var _respawn_timer: float = 0.0
var _flipped_time: float = 0.0
var _respawn_key_was_down: bool = false
var _last_safe_transform: Transform3D = Transform3D.IDENTITY
var _has_last_safe_transform: bool = false
var _ghost_saved_collision_layer: int = 1
var _ghost_saved_collision_mask: int = 3
var _ghost_blink_timer: float = 0.0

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
## Progreso continuo de carrera en vueltas (vuelta + fracción de tramo).
var race_progress: float = 0.0
var race_finished: bool = false
var finish_time: float = -1.0
## Vueltas necesarias para terminar; 0 = sin condición de meta (entrenamiento).
var laps_to_finish: int = 0

var speed: float:
	get:
		var forward := global_transform.basis.z
		forward.y = 0.0
		return linear_velocity.dot(forward.normalized()) if forward.length_squared() > 0.0001 else 0.0
	set(value):
		var forward := global_transform.basis.z
		forward.y = 0.0
		linear_velocity = forward.normalized() * value if forward.length_squared() > 0.0001 else Vector3.ZERO

var velocity: Vector3:
	get:
		return linear_velocity
	set(value):
		linear_velocity = value

@onready var centro_de_masa: Node3D = $"centro de masa"
@onready var body_visual: MeshInstance3D = $"1980s-sports-car/1980s-sports-car_body"
@onready var audio_vehiculo: Node = get_node_or_null("AudioVehiculo3D")

var _previous_linear_velocity: Vector3 = Vector3.ZERO
var _previous_global_position: Vector3 = Vector3.ZERO
## Mayor progreso de carrera alcanzado: evita sumar metros al retroceder
## y volver a recorrer el mismo tramo.
var _max_race_progress: float = 0.0
var _impact_cooldowns: Dictionary = {}
var _vehicle_collision_profile: VehicleInteractionProfile
var _oil_overlay: CanvasLayer
var label_3d: Label3D
var debug_show_rays: bool = false
var sensor_debug_instance: MeshInstance3D
var sensor_debug_mesh: ImmediateMesh
var _label_update_timer: float = 0.0
var _last_label_text: String = ""
var sensor_rays: Array[RayCast3D] = []
var _raw_sensor_distances := PackedFloat32Array()
var _sensor_inputs := PackedFloat32Array()


func _ready() -> void:
	add_to_group("conductores_turbo")
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = centro_masa_local
	if is_instance_valid(centro_de_masa):
		centro_de_masa.position = centro_masa_local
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
	_raw_sensor_distances.resize(5)
	_sensor_inputs.resize(6)
	for ray in sensor_rays:
		ray.add_exception(self)
	_sync_sensor_rays_enabled()
	contact_monitor = true
	max_contacts_reported = 8
	health = max_health
	_previous_linear_velocity = linear_velocity
	_previous_global_position = global_position
	var profile_resource := load("res://resources/VehicleInteractionProfiles/vehicle_collision.tres") as VehicleInteractionProfile
	if profile_resource == null:
		push_error("No se pudo cargar el perfil de colisión del vehículo.")
	else:
		_vehicle_collision_profile = profile_resource.duplicate() as VehicleInteractionProfile
	turbo = turbo_max
	_create_race_label()
	_setup_sensor_debug_mesh()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_last_safe_transform = global_transform
	_has_last_safe_transform = true
	var sistema_poderes := get_node_or_null("VehiclePowerSystem")
	if sistema_poderes != null:
		# El input nativo se desactiva; la activación usa teclas físicas por ranura.
		sistema_poderes.set_process_unhandled_input(false)


func try_add_power(power: Variant) -> bool:
	var sistema := get_node_or_null("VehiclePowerSystem")
	if sistema != null and sistema.has_method("try_add_power"):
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


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if is_frozen or not is_alive:
		return

	var body_basis := state.transform.basis.orthonormalized()
	var angular_velocity_local := body_basis.inverse() * state.angular_velocity
	var upright_error_global := body_basis.y.cross(Vector3.UP)
	var restoring_force := fuerza_estabilidad_balanceo
	var damping_force := amortiguacion_balanceo
	if anti_volcadura_activa:
		restoring_force = fuerza_antivuelco
		damping_force = amortiguacion_antivuelco

	var restoring_torque_local := body_basis.inverse() * upright_error_global * restoring_force
	restoring_torque_local.y = 0.0

	var damping_torque_local := Vector3(
		-angular_velocity_local.x * damping_force,
		0.0,
		-angular_velocity_local.z * damping_force
	)
	state.apply_torque(body_basis * (restoring_torque_local + damping_torque_local))

	if anti_volcadura_activa:
		# El choque puede comunicar giro longitudinal (volcadura) o lateral
		# (cabeceo). Se eliminan ambos componentes antes de que se amplifiquen
		# por la suspensión y se conserva sólo el giro vertical para poder girar.
		angular_velocity_local.x = 0.0
		angular_velocity_local.z = 0.0
		state.angular_velocity = body_basis * Vector3(
			0.0,
			angular_velocity_local.y,
			0.0
		)


func _physics_process(delta: float) -> void:
	_update_temporary_freeze(delta)
	_update_oil_effect(delta)
	_update_speed_modifiers(delta)
	_update_respawn_state(delta)
	_update_power_input(
		is_alive and not is_frozen and not is_respawning and not is_ghost and not race_finished
	)
	_previous_linear_velocity = linear_velocity
	var invalid_impact_ids: Array[int] = []
	for impact_id in _impact_cooldowns:
		if not is_instance_id_valid(impact_id):
			invalid_impact_ids.append(impact_id)
	for impact_id in invalid_impact_ids:
		_impact_cooldowns.erase(impact_id)

	if is_frozen:
		engine_force = 0.0
		steering = 0.0
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		turbo_active = false
		_set_wheel_brakes(100.0)
		_actualizar_audio_motor(delta, 0.0, 1.0, 0.0, false, true)
		if debug_show_rays and is_alive:
			_update_sensor_debug_mesh()
		return

	if not is_alive:
		engine_force = 0.0
		steering = 0.0
		turbo_active = false
		_set_wheel_brakes(100.0)
		_detener_audio_motor()
		update_label()
		return

	race_time += delta
	var throttle_input := 0.0
	var steering_input := 0.0
	var profile_slot := manual_control_slot if manual_control_slot >= 0 else LocalPlayerControls3D.PlayerSlot.JUGADOR_1
	if is_player:
		var control_input := LocalPlayerControls3D.get_move_input(profile_slot)
		steering_input = control_input["steer"]
		throttle_input = control_input["throttle"]
	else:
		var forward_speed_sensor := _collect_raw_ray_distances()
		var outputs := brain.decide_from_sensors(
			_raw_sensor_distances,
			forward_speed_sensor,
			_get_effective_max_speed(),
			35.0
		)
		if outputs.size() >= 2:
			steering_input = outputs[0]
			throttle_input = outputs[1]
	_update_turbo(delta, throttle_input, is_player and LocalPlayerControls3D.is_turbo_pressed(profile_slot))

	var forward := global_transform.basis.z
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
	_apply_coasting_deceleration(delta, throttle_input)
	_actualizar_audio_motor(delta, forward_speed, speed_limit, throttle_input, turbo_active)
	# El turbo suma un empuje directo al centro de masa cuando el motor está
	# entregando fuerza (no frena contra el límite ni empuja en vacío).
	if turbo_active and engine_force > 0.0:
		apply_central_force(forward * potencia * turbo_extra_force_factor)

	var factor_velocidad := clampf(linear_velocity.length() / 30.0, 0.0, 1.0)
	var giro_maximo_actual := lerpf(giro_maximo, giro_maximo * 0.3, factor_velocidad)
	# El aceite invierte la entrada de giro justo antes de aplicarla a las
	# ruedas del VehicleBody3D. Se centraliza en un método para que jugador e
	# IA compartan el mismo comportamiento y sea fácil de verificar.
	var entrada_giro := _get_oil_adjusted_steering(steering_input)
	steering = lerpf(steering, entrada_giro * giro_maximo_actual, velocidad_giro * delta)

	var effective_drag := _get_effective_drag_multiplier()
	if track_ref != null:
		is_in_grass = not track_ref.is_on_track(global_position)
		if is_in_grass:
			take_damage(12.0 * delta)
			var horizontal_velocity := linear_velocity
			horizontal_velocity.y = 0.0
			if horizontal_velocity.length_squared() > 0.0001:
				apply_central_force(-horizontal_velocity.normalized() * 22.0 * effective_drag)
	else:
		is_in_grass = false

	current_lap_time += delta
	var current_kmh := absf(speed * 3.6)
	top_speed_kmh = maxf(top_speed_kmh, current_kmh)

	if track_ref != null and not track_ref.checkpoints.is_empty():
		var total_checkpoints := track_ref.checkpoints.size()
		var target_idx := (current_checkpoint + 1) % total_checkpoints
		if track_ref.checkpoint_crossed(_previous_global_position, global_position, target_idx):
			current_checkpoint = target_idx
			checkpoints_passed += 1
			if current_checkpoint == 0:
				current_lap += 1
				best_lap_time = minf(best_lap_time, current_lap_time)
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

	_previous_global_position = global_position
	if not is_ghost and global_transform.basis.y.normalized().dot(Vector3.UP) > 0.5 \
			and (track_ref == null or track_ref.is_on_track(global_position)):
		_last_safe_transform = global_transform
		_has_last_safe_transform = true
	fitness = brain.compute_race_fitness(race_progress, health, total_collisions)
	training_level = brain.compute_training_level(fitness)
	if track_ref != null and race_time > 6.0 and distance_traveled < 15.0:
		take_damage(20.0 * delta)

	if debug_show_rays:
		_update_sensor_debug_mesh()
	_label_update_timer += delta
	if _label_update_timer >= 0.20:
		_label_update_timer = 0.0
		update_label()


func _sync_sensor_rays_enabled() -> void:
	var need_rays := is_alive and not is_frozen and ((not is_player) or debug_show_rays)
	for ray in sensor_rays:
		if is_instance_valid(ray):
			ray.enabled = need_rays


func set_debug_rays_visible(enabled: bool) -> void:
	debug_show_rays = enabled
	_sync_sensor_rays_enabled()
	if is_instance_valid(sensor_debug_instance):
		sensor_debug_instance.visible = enabled
	if not enabled and is_instance_valid(sensor_debug_mesh):
		sensor_debug_mesh.clear_surfaces()


func _setup_sensor_debug_mesh() -> void:
	sensor_debug_mesh = ImmediateMesh.new()
	sensor_debug_instance = MeshInstance3D.new()
	sensor_debug_instance.name = "SensorDebug"
	sensor_debug_instance.mesh = sensor_debug_mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.albedo_color = Color(0.2, 0.85, 1.0)
	sensor_debug_instance.material_override = material
	sensor_debug_instance.visible = debug_show_rays
	add_child(sensor_debug_instance)


func _update_sensor_debug_mesh() -> void:
	if not is_instance_valid(sensor_debug_mesh):
		return
	sensor_debug_mesh.clear_surfaces()
	sensor_debug_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for ray in sensor_rays:
		if not is_instance_valid(ray):
			continue
		var start := to_local(ray.global_position)
		var end := to_local(ray.get_collision_point()) if ray.is_colliding() \
			else to_local(ray.to_global(ray.target_position))
		sensor_debug_mesh.surface_add_vertex(start)
		sensor_debug_mesh.surface_add_vertex(end)
	sensor_debug_mesh.surface_end()


func _create_race_label() -> void:
	label_3d = Label3D.new()
	label_3d.name = "RaceLabel"
	label_3d.position = Vector3(0.0, 2.0, 0.0)
	label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_3d.font_size = 32
	label_3d.pixel_size = 0.005
	label_3d.outline_size = 6
	add_child(label_3d)
	update_label(true)


func update_label(force: bool = false) -> void:
	if not is_instance_valid(label_3d):
		return
	var label_text: String
	var label_color: Color
	if is_alive:
		var prefix := "⭐ [TÚ]\n" if is_player else ""
		var grass_warning := " ⚠️[PASTO]" if is_in_grass else ""
		var slow_warning := " 🐢" if not speed_modifiers.is_empty() else ""
		var oil_warning := " 🛢️[ACEITE]" if oil_controls_inverted else ""
		label_text = "%s%s\n[%.0f%% HP]%s%s%s %.0f km/h" % [
			prefix, car_name, health, grass_warning, slow_warning, oil_warning, absf(speed * 3.6)
		]
		label_color = Color(1.0, 0.9, 0.2) if is_player else car_color
		if is_in_grass:
			label_color = Color(1.0, 0.3, 0.2)
		elif health <= 30.0:
			label_color = Color(1.0, 0.3, 0.3)
	else:
		label_text = "%s\n[DESTRUIDO]" % car_name
		label_color = Color(0.6, 0.6, 0.6)
	if force or label_text != _last_label_text:
		_last_label_text = label_text
		label_3d.text = label_text
	label_3d.modulate = label_color


func set_car_color(new_color: Color) -> void:
	car_color = new_color
	if is_instance_valid(body_visual):
		_apply_vehicle_color(body_visual)
	update_label(true)


func _apply_vehicle_color(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			for surface in range(mesh_instance.mesh.get_surface_count()):
				var material := mesh_instance.get_active_material(surface)
				if material is BaseMaterial3D:
					var tinted_material := (material as BaseMaterial3D).duplicate() as BaseMaterial3D
					tinted_material.albedo_color = car_color
					mesh_instance.set_surface_override_material(surface, tinted_material)


func remove_embedded_camera() -> void:
	var embedded_camera := get_node_or_null("CameraRig3D")
	if embedded_camera != null:
		remove_child(embedded_camera)
		embedded_camera.free()

func _collect_raw_ray_distances() -> float:
	const MAX_RANGE := 35.0
	if _raw_sensor_distances.size() != sensor_rays.size():
		_raw_sensor_distances.resize(sensor_rays.size())
	for index in range(sensor_rays.size()):
		var ray := sensor_rays[index]
		ray.force_raycast_update()
		if ray.is_colliding():
			_raw_sensor_distances[index] = ray.global_position.distance_to(ray.get_collision_point())
		else:
			_raw_sensor_distances[index] = MAX_RANGE

	var forward := global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	return linear_velocity.dot(forward)


func read_sensors() -> PackedFloat32Array:
	const MAX_RANGE := 35.0
	var forward_speed := _collect_raw_ray_distances()
	_sensor_inputs = brain.normalize_sensors(
		_raw_sensor_distances,
		forward_speed,
		_get_effective_max_speed(),
		MAX_RANGE
	)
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


## Devuelve la entrada de giro ya corregida por la trampa de aceite.
## Mientras el efecto está activo se invierte la dirección; el valor se aplica
## justo antes de mover las ruedas para que la inversión sea real en el
## VehicleBody3D (no sólo un cambio de variable interna).
func _get_oil_adjusted_steering(entrada: float) -> float:
	if oil_controls_inverted:
		return -entrada
	return entrada


func apply_oil_effect(duration: float) -> void:
	var clamped_duration := maxf(duration, 0.0)
	if not is_alive or is_ghost or clamped_duration <= 0.0:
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


func _set_wheel_brakes(force: float) -> void:
	for child in get_children():
		if child is VehicleWheel3D:
			child.brake = force


## Freno motor / resistencia a la rodadura cuando no hay entrada de aceleración.
## Se aplica igual al jugador y a la IA sin tocar sensores ni la salida neuronal;
## una entrada negativa (freno/reversa) o positiva desactiva la resistencia.
func _apply_coasting_deceleration(_delta: float, throttle_input: float) -> void:
	if not is_zero_approx(throttle_input):
		return

	var horizontal_velocity := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var horizontal_speed := horizontal_velocity.length()
	if horizontal_speed <= 0.0:
		return

	if horizontal_speed < coasting_stop_threshold:
		# Cancelar sólo la velocidad horizontal deja el coche detenido sin
		# alterar la componente vertical. Se usa un impulso (no una asignación
		# directa de linear_velocity) para no interferir con la suspensión.
		apply_central_impulse(Vector3(-horizontal_velocity.x, 0.0, -horizontal_velocity.z) * mass)
		return

	var deceleration := maxf(coasting_deceleration, 0.0) * _get_effective_drag_multiplier()
	if deceleration <= 0.0:
		return

	apply_central_force(-horizontal_velocity.normalized() * deceleration * mass)


func _on_body_entered(body: Node) -> void:
	if not is_alive or is_ghost or body == self:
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
	reproducir_sonido_impacto(relative_speed)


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
	if not is_alive or is_ghost or amount <= 0.0:
		return

	health = maxf(0.0, health - amount)
	if health <= 0.0:
		die()


func die() -> void:
	if not is_alive:
		return
	clear_temporary_freeze()

	if is_ghost:
		_exit_ghost()
	is_alive = false
	health = 0.0
	engine_force = 0.0
	steering = 0.0
	turbo_active = false
	speed_modifiers.clear()
	clear_oil_effect()
	_set_wheel_brakes(100.0)
	_detener_audio_motor()
	_sync_sensor_rays_enabled()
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

	if is_player and manual_respawn_enabled:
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
	_respawn_at(_get_respawn_transform(), restore_health, -1.0)


## Reaparición gestionada por el modo Autopista (pérdida de vida por salud o
## distancia): reubica en una posición segura, restaura salud y aplica el
## modo fantasma durante `ghost_seconds`.
func respawn_for_life(spawn_transform: Transform3D, ghost_seconds: float = 3.0) -> void:
	_respawn_at(spawn_transform, true, ghost_seconds)


## Cancela una reaparición pendiente (usado al eliminar definitivamente a un
## jugador sin vidas).
func cancel_respawn() -> void:
	is_respawning = false
	_respawn_timer = 0.0
	_flipped_time = 0.0


func _respawn_at(spawn_transform: Transform3D, restore_health: bool, ghost_seconds: float) -> void:
	if is_frozen:
		return
	_apply_respawn_transform(spawn_transform)
	is_respawning = false
	_respawn_timer = 0.0
	is_alive = true
	if restore_health:
		health = max_health
	engine_force = 0.0
	steering = 0.0
	turbo_active = false
	speed_modifiers.clear()
	clear_oil_effect()
	_impact_cooldowns.clear()
	_set_wheel_brakes(0.0)
	_flipped_time = 0.0
	_last_safe_transform = spawn_transform
	_has_last_safe_transform = true
	_sync_sensor_rays_enabled()
	_enter_ghost(ghost_seconds)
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
	var forward := fallback.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.000001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var x_axis := Vector3.UP.cross(forward)
	if x_axis.length_squared() < 0.000001:
		x_axis = Vector3.RIGHT
	fallback.basis = Basis(x_axis.normalized(), Vector3.UP, forward)
	fallback.origin.y = 0.25
	return fallback


func _apply_respawn_transform(spawn_transform: Transform3D) -> void:
	freeze = false
	global_transform = spawn_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	engine_force = 0.0
	steering = 0.0
	sleeping = false
	reset_physics_interpolation()
	_previous_linear_velocity = Vector3.ZERO
	_previous_global_position = spawn_transform.origin


func _enter_ghost(duration_override: float = -1.0) -> void:
	if not is_ghost:
		_ghost_saved_collision_layer = collision_layer
		_ghost_saved_collision_mask = collision_mask
	is_ghost = true
	ghost_time_remaining = (
		duration_override if duration_override >= 0.0 else maxf(ghost_duration, 0.0)
	)
	# Capa 0: otros vehículos y áreas de obstáculos dejan de detectar al coche.
	# Máscara limitada a la capa 2 (pista/suelo) para no atravesar el asfalto.
	collision_layer = 0
	collision_mask = _ghost_saved_collision_mask & 2
	_ghost_blink_timer = 0.0
	_apply_ghost_visual(0.25)
	if ghost_time_remaining <= 0.0:
		_exit_ghost()


func _exit_ghost() -> void:
	if not is_ghost:
		return
	is_ghost = false
	ghost_time_remaining = 0.0
	collision_layer = _ghost_saved_collision_layer
	collision_mask = _ghost_saved_collision_mask
	_apply_ghost_visual(0.0)
	update_label(true)


func _update_ghost_visual(delta: float) -> void:
	# Parpadeo sutil y continuo mientras dura la invulnerabilidad temporal.
	_ghost_blink_timer += delta
	var blink_on := fmod(_ghost_blink_timer, 0.18) < 0.09
	_apply_ghost_visual(0.25 if blink_on else 0.70)


func _apply_ghost_visual(transparency: float) -> void:
	if is_instance_valid(body_visual):
		body_visual.transparency = transparency


func reset_car(spawn_transform: Transform3D) -> void:
	clear_temporary_freeze()
	_power_key_was_down = false
	if is_ghost:
		_exit_ghost()
	is_ghost = false
	is_respawning = false
	ghost_time_remaining = 0.0
	_respawn_timer = 0.0
	_flipped_time = 0.0
	_respawn_key_was_down = false
	clear_powers()
	if is_instance_valid(body_visual):
		body_visual.transparency = 0.0
	is_frozen = false
	global_transform = spawn_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	engine_force = 0.0
	steering = 0.0
	sleeping = false
	health = max_health
	is_alive = true
	total_collisions = 0
	is_in_grass = false
	fitness = 0.0
	distance_traveled = 0.0
	current_lap = 0
	current_checkpoint = 0
	checkpoints_passed = 0
	current_lap_time = 0.0
	best_lap_time = 999.0
	top_speed_kmh = 0.0
	training_level = 1
	race_time = 0.0
	race_progress = 0.0
	race_finished = false
	finish_time = -1.0
	_previous_global_position = spawn_transform.origin
	_max_race_progress = 0.0
	_last_safe_transform = spawn_transform
	_has_last_safe_transform = true
	turbo = turbo_max
	turbo_active = false
	speed_modifiers.clear()
	clear_oil_effect()
	_impact_cooldowns.clear()
	_set_wheel_brakes(0.0)
	_detener_audio_motor()
	reset_physics_interpolation()
	_label_update_timer = 0.0
	_sync_sensor_rays_enabled()
	update_label(true)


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
