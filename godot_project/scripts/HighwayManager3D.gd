extends Node3D
class_name HighwayManager3D

# ==============================================================================
# MODO SUPERVIVENCIA AUTOPISTA INFINITA (ENDLESS HIGHWAY 3D)
# ==============================================================================
# - Autopista recta infinita de 4 carriles con reciclaje de segmentos en O(1).
# - Obstáculos dinámicos: Reductores de Velocidad (reductor_velocidad.tscn), Barreras
#   de tráfico colisionables y Obstáculos de Turbo destructibles (turbo_obstacle.tscn).
# - Tráfico de vehículos controlados por Redes Neuronales C++ (GodotBrain).
# - Progresión continua de velocidad y densidad de obstáculos con el tiempo.
# - Al morir el jugador (HP = 0) termina la partida con tabla de supervivencia.

signal exited_to_menu

enum State { COUNTDOWN, RUNNING, GAME_OVER }

const HIGHWAY_WIDTH: float = 24.0
const HALF_WIDTH: float = 12.0
const SEGMENT_LENGTH: float = 120.0
const SEGMENT_COUNT: int = 6
const LANE_CENTERS: Array[float] = [-9.0, -3.0, 3.0, 9.0]
const AI_CAR_COUNT: int = 6

const SPEED_REDUCER_SCENE: PackedScene = preload("res://scenes/obstacles/reductor_velocidad.tscn")
const TURBO_OBSTACLE_SCENE_PATH: String = "res://scenes/obstacles/turbo_obstacle.tscn"
const OIL_TRAP_SCENE_PATH: String = "res://scenes/Trampas/oil_trap.tscn"
const SPLIT_SCREEN_SCRIPT: Script = preload("res://scripts/SplitScreenManager3D.gd")
const DISTRIBUCION_BANNER_INFERIOR: Script = preload("res://scripts/ui/DistribucionBannerInferior.gd")

# La escena del obstáculo de turbo es GDScript (no depende de la clase C++),
# por lo que se puede cargar siempre sin riesgo de bloquear el modo Autopista.
var _turbo_obstacle_scene: PackedScene = null
# La trampa de aceite es una clase C++ (GDExtension); se carga de forma
# perezosa y protegida para no romper el modo si el DLL no está disponible.
var _oil_trap_scene: PackedScene = null

const AI_NAMES: Array[String] = [
	"IA Interceptor",
	"IA Relámpago",
	"IA Centella",
	"IA Cobra",
	"IA Furia",
	"IA Cometa"
]

var race_config: RaceConfig = null
var state: State = State.COUNTDOWN
var _exiting: bool = false

var car_scene: PackedScene = null
var player_car: RaceVehicle3D = null
var second_player_car: RaceVehicle3D = null
var ai_cars: Array[RaceVehicle3D] = []
var ai_weights_pool: Array[PackedFloat32Array] = []
var split_screen: SplitScreenManager3D = null

# Segmentos reciclables de autopista y suelo físico
var road_segments: Array[Node3D] = []
var floor_body: StaticBody3D = null
var obstacles_root: Node3D = null
var active_obstacles: Array[Node3D] = []

# Progresión y spawn
var countdown_time: float = 3.2
var traffic_step: int = -1
var elapsed_time: float = 0.0
var distance_m: float = 0.0
var start_z: float = 0.0
var speed_level: int = 1
var next_obstacle_z: float = -75.0
var cars_passed: int = 0
var obstacles_passed: int = 0
var best_speed_kmh: float = 0.0
var show_debug_rays: bool = false

var toast_timer: float = 0.0
var _hud_timer: float = 0.0

# Materiales reutilizables para obstáculos y segmentos (evita duplicarlos)
var _barrier_mat: StandardMaterial3D
var _stripe_mat: StandardMaterial3D
var _asphalt_mat: StandardMaterial3D
var _grass_mat: StandardMaterial3D
var _wall_mat: StandardMaterial3D
var _edge_line_mat: StandardMaterial3D
var _barrier_mesh: BoxMesh
var _barrier_stripe_mesh: BoxMesh
var _barrier_shape: BoxShape3D

# Nodos HUD (en Highway3D.tscn)
@onready var camera_rig: CameraRig3D = $CameraRig3D
@onready var hud_traffic_light: PanelContainer = $CanvasLayer/HUD/TrafficLightPanel
@onready var light_1: ColorRect = $CanvasLayer/HUD/TrafficLightPanel/VBox/LightsHBox/Light1
@onready var light_2: ColorRect = $CanvasLayer/HUD/TrafficLightPanel/VBox/LightsHBox/Light2
@onready var light_3: ColorRect = $CanvasLayer/HUD/TrafficLightPanel/VBox/LightsHBox/Light3
@onready var light_label: Label = $CanvasLayer/HUD/TrafficLightPanel/VBox/CountdownLabel

@onready var hud_dist_label: Label = $CanvasLayer/HUD/LeftPanel/VBox/DistLabel
@onready var hud_level_label: Label = $CanvasLayer/HUD/LeftPanel/VBox/LevelLabel
@onready var hud_score_label: Label = $CanvasLayer/HUD/LeftPanel/VBox/ScoreLabel
@onready var hud_team_label: Label = $CanvasLayer/HUD/LeftPanel/VBox/TeamLabel

@onready var hud_hp_bar: ProgressBar = $CanvasLayer/HUD/RightPanel/VBox/HpBar
@onready var hud_turbo_label: Label = $CanvasLayer/HUD/RightPanel/VBox/TurboLabel
@onready var hud_turbo_bar: ProgressBar = $CanvasLayer/HUD/RightPanel/VBox/TurboBar
@onready var hud_speed_label: Label = $CanvasLayer/HUD/RightPanel/VBox/SpeedLabel
@onready var hud_status_label: Label = $CanvasLayer/HUD/RightPanel/VBox/StatusLabel
@onready var hud_cam_label: Label = $CanvasLayer/HUD/RightPanel/VBox/CamModeLabel

@onready var hud_toast_banner: PanelContainer = $CanvasLayer/HUD/ToastBanner
@onready var hud_toast_label: Label = $CanvasLayer/HUD/ToastBanner/ToastLabel

@onready var hud_results_panel: PanelContainer = $CanvasLayer/HUD/ResultsPanel
@onready var results_title: Label = $CanvasLayer/HUD/ResultsPanel/VBox/TitleLabel
@onready var results_subtitle: Label = $CanvasLayer/HUD/ResultsPanel/VBox/SubtitleLabel
@onready var results_table: RichTextLabel = $CanvasLayer/HUD/ResultsPanel/VBox/Scroll/TableText
@onready var btn_retry: Button = $CanvasLayer/HUD/ResultsPanel/VBox/ButtonsHBox/BtnRetry
@onready var btn_menu: Button = $CanvasLayer/HUD/ResultsPanel/VBox/ButtonsHBox/BtnReturnMenu

func _ready() -> void:
	randomize()
	if race_config == null:
		race_config = RaceConfig.default_config()
		race_config.mode_id = "endless"

	_init_shared_materials()
	_load_car_and_weights()
	_build_highway_world()
	_connect_buttons()
	_spawn_vehicles()
	_start_countdown()
	var vista := get_viewport()
	if not vista.size_changed.is_connected(_al_redimensionar_vista_banner):
		vista.size_changed.connect(_al_redimensionar_vista_banner)

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _init_shared_materials() -> void:
	_asphalt_mat = StandardMaterial3D.new()
	_asphalt_mat.albedo_color = Color(0.16, 0.17, 0.20)
	_asphalt_mat.roughness = 0.88

	_grass_mat = StandardMaterial3D.new()
	_grass_mat.albedo_color = Color(0.09, 0.30, 0.13)
	_grass_mat.roughness = 0.95

	_wall_mat = StandardMaterial3D.new()
	_wall_mat.albedo_color = Color(0.78, 0.20, 0.20)
	_wall_mat.roughness = 0.5

	_stripe_mat = StandardMaterial3D.new()
	_stripe_mat.albedo_color = Color(0.95, 0.95, 0.95)
	_stripe_mat.roughness = 0.4

	_edge_line_mat = StandardMaterial3D.new()
	_edge_line_mat.albedo_color = Color(0.98, 0.80, 0.18)
	_edge_line_mat.roughness = 0.4

	_barrier_mat = StandardMaterial3D.new()
	_barrier_mat.albedo_color = Color(0.92, 0.32, 0.10)
	_barrier_mat.roughness = 0.45

	_barrier_mesh = BoxMesh.new()
	_barrier_mesh.size = Vector3(4.4, 1.35, 1.3)
	_barrier_stripe_mesh = BoxMesh.new()
	_barrier_stripe_mesh.size = Vector3(4.46, 0.28, 1.36)
	_barrier_shape = BoxShape3D.new()
	_barrier_shape.size = Vector3(4.4, 1.5, 1.4)

func _load_car_and_weights() -> void:
	var vehicle_path := race_config.get_vehicle_scene()
	car_scene = load(vehicle_path) as PackedScene
	if car_scene == null:
		car_scene = load("res://scenes/vehicle_body_3d.tscn") as PackedScene

	ai_weights_pool.clear()
	var path := race_config.team_path
	if path != "" and FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		var data = JSON.parse_string(file.get_as_text())
		file.close()
		if data and data.has("cars"):
			for c_data in data["cars"]:
				var pw := PackedFloat32Array()
				for v in c_data.get("weights", []):
					pw.append(float(v))
				if pw.size() == 74:
					ai_weights_pool.append(pw)

	if ai_weights_pool.is_empty():
		# Fallback orientado correctamente para Godot 3D
		var b := GodotBrain.new()
		b.initialize_heuristic()
		ai_weights_pool.append(b.get_weights())

func _connect_buttons() -> void:
	if btn_retry and not btn_retry.pressed.is_connected(_retry_run):
		btn_retry.pressed.connect(_retry_run)
	if btn_menu and not btn_menu.pressed.is_connected(request_exit_to_menu):
		btn_menu.pressed.connect(request_exit_to_menu)

# ------------------------------------------------------------------------------
# Construcción de la Autopista Infinita (reciclaje de segmentos)
# ------------------------------------------------------------------------------

func _build_highway_world() -> void:
	# Suelo físico amplio que sigue al jugador en Z
	floor_body = StaticBody3D.new()
	floor_body.name = "HighwayFloor"
	floor_body.collision_layer = 2
	floor_body.collision_mask = 1
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(160.0, 1.0, SEGMENT_LENGTH * SEGMENT_COUNT + 200.0)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)
	add_child(floor_body)

	var seg_container := Node3D.new()
	seg_container.name = "RoadSegments"
	add_child(seg_container)

	road_segments.clear()
	for i in range(SEGMENT_COUNT):
		var seg := _create_road_segment(i)
		# Segmento 0 detrás/en la salida, segmentos 1..5 hacia -Z
		seg.position = Vector3(0.0, 0.0, (1 - i) * SEGMENT_LENGTH)
		seg_container.add_child(seg)
		road_segments.append(seg)

	obstacles_root = Node3D.new()
	obstacles_root.name = "DynamicObstacles"
	add_child(obstacles_root)

func _create_road_segment(index: int) -> Node3D:
	var seg := Node3D.new()
	seg.name = "Segment_%d" % index

	# Asfalto
	var road := MeshInstance3D.new()
	var road_mesh := PlaneMesh.new()
	road_mesh.size = Vector2(HIGHWAY_WIDTH, SEGMENT_LENGTH)
	road.mesh = road_mesh
	road.material_override = _asphalt_mat
	road.position = Vector3(0.0, 0.02, 0.0)
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seg.add_child(road)

	# Pasto a ambos lados
	var grass_mesh := PlaneMesh.new()
	grass_mesh.size = Vector2(90.0, SEGMENT_LENGTH)
	for side in [-1.0, 1.0]:
		var grass := MeshInstance3D.new()
		grass.mesh = grass_mesh
		grass.material_override = _grass_mat
		grass.position = Vector3(side * (HALF_WIDTH + 45.0), 0.0, 0.0)
		grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg.add_child(grass)

	# Líneas discontinuas divisorias de los 4 carriles (-6, 0, +6)
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.24, 0.03, 5.5)
	for lane_x in [-6.0, 0.0, 6.0]:
		var z_cursor := -SEGMENT_LENGTH * 0.5 + 6.0
		while z_cursor < SEGMENT_LENGTH * 0.5:
			var dash := MeshInstance3D.new()
			dash.mesh = dash_mesh
			dash.material_override = _stripe_mat
			dash.position = Vector3(lane_x, 0.04, z_cursor)
			dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			seg.add_child(dash)
			z_cursor += 12.0

	# Líneas amarillas continuas en los bordes
	var edge_mesh := BoxMesh.new()
	edge_mesh.size = Vector3(0.28, 0.03, SEGMENT_LENGTH)
	for side in [-1.0, 1.0]:
		var edge := MeshInstance3D.new()
		edge.mesh = edge_mesh
		edge.material_override = _edge_line_mat
		edge.position = Vector3(side * (HALF_WIDTH - 0.65), 0.04, 0.0)
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg.add_child(edge)

	# Muros laterales colisionables (capa 2 + grupo damage_obstacle)
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(1.2, 2.0, SEGMENT_LENGTH)
	var wall_shape := BoxShape3D.new()
	wall_shape.size = Vector3(1.4, 2.2, SEGMENT_LENGTH)

	for side in [-1.0, 1.0]:
		var wall_body := StaticBody3D.new()
		wall_body.collision_layer = 2
		wall_body.collision_mask = 1
		wall_body.add_to_group("damage_obstacle")
		wall_body.position = Vector3(side * (HALF_WIDTH + 0.6), 1.0, 0.0)

		var col := CollisionShape3D.new()
		col.shape = wall_shape
		wall_body.add_child(col)

		var vis := MeshInstance3D.new()
		vis.mesh = wall_mesh
		vis.material_override = _wall_mat
		wall_body.add_child(vis)

		seg.add_child(wall_body)

	return seg

func _recycle_road_segments() -> void:
	if not is_instance_valid(player_car):
		return
	var pz := player_car.global_position.z
	floor_body.global_position = Vector3(0.0, 0.0, pz - 120.0)

	# Encontrar el segmento más adelantado (Z más negativo)
	var min_z := INF
	for seg in road_segments:
		if seg.position.z < min_z:
			min_z = seg.position.z

	for seg in road_segments:
		# Si el segmento ya quedó > 1.2 longitudes detrás del jugador, moverlo al frente
		if seg.position.z > pz + SEGMENT_LENGTH * 1.25:
			min_z -= SEGMENT_LENGTH
			seg.position.z = min_z
			seg.reset_physics_interpolation()

# ------------------------------------------------------------------------------
# Vehículos (Jugador + 6 Autos IA con Redes Neuronales C++)
# ------------------------------------------------------------------------------

func _reserved_player_colors() -> Array[Color]:
	var reserved: Array[Color] = []
	if race_config == null:
		return reserved
	reserved.append(race_config.get_player_color(0))
	if race_config.local_player_count >= 2:
		reserved.append(race_config.get_player_color(1))
	return reserved


func _spawn_vehicles() -> void:
	if is_instance_valid(player_car):
		player_car.queue_free()
	if is_instance_valid(second_player_car):
		second_player_car.queue_free()
	second_player_car = null
	for c in ai_cars:
		if is_instance_valid(c):
			c.queue_free()
	ai_cars.clear()

	# Jugador en carril central derecho mirando hacia -Z
	player_car = car_scene.instantiate() as RaceVehicle3D
	if player_car == null:
		push_error("No se pudo crear el vehículo de autopista configurado.")
		return
	player_car.remove_embedded_camera()
	add_child(player_car)
	player_car.track_ref = null
	player_car.car_id = 1
	player_car.car_name = "TÚ (Autopista)"
	player_car.is_player = true
	player_car.manual_control_slot = 0
	player_car.set_car_color(race_config.get_player_color(0))
	player_car.brain = GodotBrain.new()
	player_car.set_debug_rays_visible(show_debug_rays)

	if race_config.local_player_count >= 2:
		second_player_car = car_scene.instantiate() as RaceVehicle3D
		if second_player_car == null:
			push_error("No se pudo crear el segundo vehículo de autopista.")
		else:
			second_player_car.remove_embedded_camera()
			add_child(second_player_car)
			second_player_car.track_ref = null
			second_player_car.car_id = 2
			second_player_car.car_name = "TÚ (Jugador 2)"
			second_player_car.is_player = true
			second_player_car.manual_control_slot = 1
			second_player_car.set_car_color(race_config.get_player_color(1))
			second_player_car.brain = GodotBrain.new()
			second_player_car.set_debug_rays_visible(show_debug_rays)

	# 6 rivales IA repartidos por delante del jugador
	var ai_palette := ColorCatalog.shuffled_ai_palette(_reserved_player_colors())
	if ai_palette.is_empty():
		ai_palette = [Color.WHITE]
	for i in range(AI_CAR_COUNT):
		var ai := car_scene.instantiate() as RaceVehicle3D
		if ai == null:
			push_error("No se pudo crear un vehículo IA de autopista.")
			return
		ai.remove_embedded_camera()
		add_child(ai)
		ai.track_ref = null
		ai.car_id = i + 2
		ai.car_name = AI_NAMES[i % AI_NAMES.size()]
		ai.is_player = false
		ai.set_car_color(ai_palette[i % ai_palette.size()])
		ai.brain = GodotBrain.new()
		ai.brain.set_weights(ai_weights_pool[i % ai_weights_pool.size()])
		ai.set_debug_rays_visible(show_debug_rays)
		ai_cars.append(ai)

func _place_vehicles_for_start() -> void:
	start_z = 0.0
	var body_basis := Basis(Vector3.UP, PI)
	var player_t := Transform3D(body_basis, Vector3(LANE_CENTERS[2], 0.25, 0.0))
	player_car.max_speed = 44.0        # ~158 km/h iniciales -> sube hasta ~280 km/h
	player_car.potencia = 220.0
	player_car.velocidad_giro = 3.8
	player_car.reset_car(player_t)
	player_car.is_frozen = true

	if is_instance_valid(second_player_car):
		var second_t := Transform3D(body_basis, Vector3(LANE_CENTERS[1], 0.25, 0.0))
		second_player_car.max_speed = 44.0
		second_player_car.potencia = 220.0
		second_player_car.velocidad_giro = 3.8
		second_player_car.reset_car(second_t)
		second_player_car.is_frozen = true

	_configure_local_split_screen()

	for i in range(ai_cars.size()):
		var lane_x: float = LANE_CENTERS[i % LANE_CENTERS.size()]
		var spawn_z: float = -35.0 - float(i) * 34.0
		var ai_t := Transform3D(body_basis, Vector3(lane_x, 0.25, spawn_z))
		ai_cars[i].max_speed = 32.0 + float(i % 3) * 3.5
		ai_cars[i].potencia = 165.0
		ai_cars[i].velocidad_giro = 3.8
		ai_cars[i].reset_car(ai_t)
		ai_cars[i].is_frozen = true

	camera_rig.current_mode = CameraRig3D.CameraMode.CHASE_CAM
	camera_rig.is_player_driving = true
	camera_rig.focus_on_car(player_car, true)


## Calcula y entrega al vehículo una posición segura en la autopista: unos
## metros detrás del punto del accidente, en el carril más cercano libre.
func get_respawn_transform(car: Node3D) -> Transform3D:
	var origin := car.global_position if is_instance_valid(car) else Vector3.ZERO
	var spawn_z := origin.z + 10.0
	var candidate_lanes := LANE_CENTERS.duplicate()
	candidate_lanes.sort_custom(func(a: float, b: float) -> bool:
		return absf(a - origin.x) < absf(b - origin.x)
	)
	var lane_x: float = candidate_lanes[0] if not candidate_lanes.is_empty() else 0.0
	for candidate in candidate_lanes:
		if not _respawn_point_blocked(candidate, spawn_z):
			lane_x = candidate
			break
	return Transform3D(Basis(Vector3.UP, PI), Vector3(lane_x, 0.25, spawn_z))


func _respawn_point_blocked(lane_x: float, z_pos: float) -> bool:
	for obstacle in active_obstacles:
		if is_instance_valid(obstacle):
			if absf(obstacle.global_position.x - lane_x) < 3.2 \
					and absf(obstacle.global_position.z - z_pos) < 9.0:
				return true
	for vehicle in _all_vehicles():
		if is_instance_valid(vehicle):
			if absf(vehicle.global_position.x - lane_x) < 3.2 \
					and absf(vehicle.global_position.z - z_pos) < 8.0:
				return true
	return false


func _all_vehicles() -> Array[RaceVehicle3D]:
	var vehicles: Array[RaceVehicle3D] = []
	if is_instance_valid(player_car):
		vehicles.append(player_car)
	if is_instance_valid(second_player_car):
		vehicles.append(second_player_car)
	for ai in ai_cars:
		if is_instance_valid(ai):
			vehicles.append(ai)
	return vehicles


func _configure_local_split_screen() -> void:
	if race_config.local_player_count < 2 or not is_instance_valid(second_player_car):
		if split_screen:
			split_screen.disable()
		return
	if split_screen == null:
		split_screen = SPLIT_SCREEN_SCRIPT.new()
		split_screen.name = "SplitScreenManager3D"
		add_child(split_screen)
	split_screen.configure([player_car, second_player_car], get_viewport())

func _hay_pantalla_dividida() -> bool:
	return is_instance_valid(split_screen) and split_screen.enabled

func _algun_jugador_humano_arranco() -> bool:
	if (
		is_instance_valid(player_car)
		and player_car.is_alive
		and absf(player_car.speed) > 1.0
	):
		return true
	return (
		is_instance_valid(second_player_car)
		and second_player_car.is_alive
		and absf(second_player_car.speed) > 1.0
	)

func _update_ai_traffic() -> void:
	if not is_instance_valid(player_car):
		return
	var pz := player_car.global_position.z
	var ai_base_speed := _get_ai_target_speed()

	for i in range(ai_cars.size()):
		var ai := ai_cars[i]
		if not is_instance_valid(ai):
			continue

		# Mantener la velocidad máxima de las IAs escalando con el nivel actual
		ai.max_speed = ai_base_speed + float(i % 3) * 3.2
		ai.potencia = 121.0 + float(speed_level - 1) * 9.9

		# Si la IA quedó atrás del jugador, se estrelló atrás o se alejó demasiado: reciclarla adelante
		var behind := ai.global_position.z > pz + 45.0
		var too_far := ai.global_position.z < pz - 260.0
		var dead_behind := (not ai.is_alive) and ai.global_position.z > pz + 18.0
		var stalled := ai.is_alive and ai.speed < 2.0 and ai.global_position.z > pz - 10.0

		if behind or too_far or dead_behind or stalled:
			if behind or dead_behind:
				cars_passed += 1
			_respawn_ai_ahead(ai, i, pz)

func _respawn_ai_ahead(ai: RaceVehicle3D, idx: int, player_z: float) -> void:
	var spawn_z := player_z - randf_range(125.0, 220.0)
	var chosen_lane := LANE_CENTERS[randi() % LANE_CENTERS.size()]

	# Evitar superponer el auto IA encima de otro coche o barrera cercana
	for _attempt in range(4):
		var blocked := false
		for other in ai_cars:
			if other != ai and is_instance_valid(other):
				if abs(other.global_position.x - chosen_lane) < 3.5 and abs(other.global_position.z - spawn_z) < 16.0:
					blocked = true
					break
		if not blocked:
			break
		chosen_lane = LANE_CENTERS[(randi() + idx) % LANE_CENTERS.size()]
		spawn_z -= 18.0

	var t := Transform3D(Basis(Vector3.UP, PI), Vector3(chosen_lane, 0.25, spawn_z))
	ai.reset_car(t)
	ai.is_frozen = false
	# Incorporar el auto ya en marcha para un tráfico natural
	ai.linear_velocity = Vector3(0.0, 0.0, -(ai.max_speed * 0.65))
	ai.set_debug_rays_visible(show_debug_rays)

# ------------------------------------------------------------------------------
# Obstáculos Dinámicos (Reductores de Velocidad + Barreras de Tráfico)
# ------------------------------------------------------------------------------

func _clear_obstacles() -> void:
	for obs in active_obstacles:
		if is_instance_valid(obs):
			obs.queue_free()
	active_obstacles.clear()
	next_obstacle_z = -70.0

func _update_obstacles() -> void:
	if not is_instance_valid(player_car):
		return
	var pz := player_car.global_position.z

	# Generar nuevas oleadas por delante del jugador hasta 260m adelante
	var spawn_horizon := pz - 260.0
	while next_obstacle_z > spawn_horizon:
		_spawn_obstacle_wave(next_obstacle_z)
		# El espaciado se reduce progresivamente con el nivel (más intenso, siempre pasable)
		var min_gap := maxf(30.0, 56.0 - float(speed_level - 1) * 4.2)
		var max_gap := maxf(46.0, 78.0 - float(speed_level - 1) * 5.0)
		next_obstacle_z -= randf_range(min_gap, max_gap)

	# Limpiar obstáculos que quedaron detrás
	var kept: Array[Node3D] = []
	for obs in active_obstacles:
		if not is_instance_valid(obs):
			continue
		if obs.global_position.z > pz + 35.0:
			obstacles_passed += 1
			obs.queue_free()
		else:
			kept.append(obs)
	active_obstacles = kept

func _spawn_obstacle_wave(z_pos: float) -> void:
	# Elegir carriles para la oleada dejando SIEMPRE al menos 1 o 2 carriles libres
	var lanes := LANE_CENTERS.duplicate()
	lanes.shuffle()

	var max_blocked := 1 if speed_level <= 1 else (2 if speed_level <= 4 else 3)
	var count := randi_range(1, max_blocked)

	for i in range(count):
		var lane_x: float = lanes[i]
		# ~15% Turbo destructible, ~12% Trampas de aceite, ~30% Reductores
		# y ~43% Barreras sólidas.
		var roll := randf()
		if roll < 0.15:
			_spawn_turbo_obstacle(Vector3(lane_x, 0.0, z_pos))
		elif roll < 0.27:
			_spawn_oil_trap(Vector3(lane_x, 0.0, z_pos))
		elif roll < 0.57:
			_spawn_speed_reducer(Vector3(lane_x, 0.06, z_pos))
		else:
			_spawn_traffic_barrier(Vector3(lane_x, 0.0, z_pos))

func _spawn_speed_reducer(pos: Vector3) -> void:
	var reducer := SPEED_REDUCER_SCENE.instantiate() as Node3D
	if reducer == null:
		return
	obstacles_root.add_child(reducer)
	reducer.position = pos
	reducer.scale = Vector3(1.9, 1.0, 1.4)
	active_obstacles.append(reducer)

func _spawn_turbo_obstacle(pos: Vector3) -> void:
	if _turbo_obstacle_scene == null:
		_turbo_obstacle_scene = load(TURBO_OBSTACLE_SCENE_PATH) as PackedScene
		if _turbo_obstacle_scene == null:
			return
	var obstacle := _turbo_obstacle_scene.instantiate() as Node3D
	if obstacle == null:
		return
	obstacles_root.add_child(obstacle)
	obstacle.position = pos
	active_obstacles.append(obstacle)

func _spawn_oil_trap(pos: Vector3) -> void:
	if _oil_trap_scene == null:
		_oil_trap_scene = load(OIL_TRAP_SCENE_PATH) as PackedScene
		if _oil_trap_scene == null:
			return
	var oil := _oil_trap_scene.instantiate() as Node3D
	if oil == null:
		return
	obstacles_root.add_child(oil)
	oil.position = pos
	active_obstacles.append(oil)

func _spawn_traffic_barrier(pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "TrafficBarrier"
	body.collision_layer = 2
	body.collision_mask = 1
	body.add_to_group("damage_obstacle")
	body.position = pos + Vector3(0.0, 0.68, 0.0)

	var col := CollisionShape3D.new()
	col.shape = _barrier_shape
	body.add_child(col)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = _barrier_mesh
	mesh_inst.material_override = _barrier_mat
	body.add_child(mesh_inst)

	var stripe := MeshInstance3D.new()
	stripe.mesh = _barrier_stripe_mesh
	stripe.material_override = _stripe_mat
	stripe.position = Vector3(0.0, 0.25, 0.0)
	body.add_child(stripe)

	obstacles_root.add_child(body)
	active_obstacles.append(body)

# ------------------------------------------------------------------------------
# Progresión de Velocidad y Bucle Principal
# ------------------------------------------------------------------------------

func _get_player_target_max_speed() -> float:
	# Arranca en 44 m/s (~158 km/h) y escala progresivamente hasta 78 m/s (~280 km/h)
	return minf(78.0, 44.0 + elapsed_time * 0.55)

func _get_ai_target_speed() -> float:
	var tier_bonus := float(race_config.team_tier) * 3.0 if race_config else 3.0
	return minf(64.0, 30.0 + tier_bonus + elapsed_time * 0.38)

func _start_countdown() -> void:
	state = State.COUNTDOWN
	elapsed_time = 0.0
	distance_m = 0.0
	speed_level = 1
	cars_passed = 0
	obstacles_passed = 0
	best_speed_kmh = 0.0
	countdown_time = 3.2
	traffic_step = -1

	_clear_obstacles()
	# Recolocar segmentos en el origen antes de empezar
	for i in range(road_segments.size()):
		road_segments[i].position = Vector3(0.0, 0.0, (1 - i) * SEGMENT_LENGTH)
	_place_vehicles_for_start()
	# Pre-generar las primeras oleadas visibles a lo lejos
	_update_obstacles()

	hud_results_panel.visible = false
	results_title.visible = true
	hud_toast_banner.visible = false
	toast_timer = 0.0
	hud_traffic_light.visible = not _hay_pantalla_dividida()
	_update_traffic_light(0)
	_update_hud()

func _retry_run() -> void:
	_start_countdown()

func request_exit_to_menu() -> void:
	if _exiting:
		return
	_exiting = true
	Engine.time_scale = 1.0
	set_process(false)
	exited_to_menu.emit()

func _process(delta: float) -> void:
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0 and hud_toast_label:
			hud_toast_label.get_parent().visible = false

	if state == State.COUNTDOWN:
		_process_countdown(delta)
		return

	if state != State.RUNNING:
		return

	if _hay_pantalla_dividida():
		split_screen.observar_arranque_contador(_algun_jugador_humano_arranco())

	elapsed_time += delta

	# Verificar fin inmediato sólo si ningún jugador local puede volver a pista
	# (un vehículo destruido con reaparición pendiente sigue participando).
	var any_local_player_active := is_instance_valid(player_car) \
			and (player_car.is_alive or player_car.is_respawning)
	if is_instance_valid(second_player_car) \
			and (second_player_car.is_alive or second_player_car.is_respawning):
		any_local_player_active = true
	if not any_local_player_active:
		_show_game_over()
		return

	# Actualizar distancia y velocidad punta
	var traveled := maxf(0.0, start_z - player_car.global_position.z)
	if traveled > distance_m:
		distance_m = traveled
	var cur_kmh := absf(player_car.speed * 3.6)
	if cur_kmh > best_speed_kmh:
		best_speed_kmh = cur_kmh

	# Progresión continua de velocidad del jugador
	player_car.max_speed = _get_player_target_max_speed()
	player_car.potencia = minf(330.0, 220.0 + float(speed_level - 1) * 16.5)

	var new_level := 1 + int(elapsed_time / 15.0)
	if new_level > speed_level:
		speed_level = new_level
		mostrar_banner_inferior(
			"⚡ NIVEL %d — ¡Velocidad y tráfico aumentados! (Máx: %.0f km/h)" % [
				speed_level,
				player_car.max_speed * 3.6,
			]
		)

	# Reciclar carretera, obstáculos y tráfico IA
	_recycle_road_segments()
	_update_obstacles()
	_update_ai_traffic()

	# Actualizar HUD a 10 Hz
	_hud_timer += delta
	if _hud_timer >= 0.10:
		_hud_timer = 0.0
		_update_hud()

func _process_countdown(delta: float) -> void:
	countdown_time -= delta
	if countdown_time > 2.0:
		if traffic_step != 1:
			traffic_step = 1
			_update_traffic_light(1)
	elif countdown_time > 1.0:
		if traffic_step != 2:
			traffic_step = 2
			_update_traffic_light(2)
	elif countdown_time > 0.0:
		if traffic_step != 3:
			traffic_step = 3
			_update_traffic_light(3)
	else:
		if traffic_step != 4:
			traffic_step = 4
			_update_traffic_light(4)
			player_car.is_frozen = false
			if is_instance_valid(second_player_car):
				second_player_car.is_frozen = false
			for ai in ai_cars:
				ai.is_frozen = false
				ai.linear_velocity = Vector3(0.0, 0.0, -18.0)
			state = State.RUNNING
			mostrar_banner_inferior(
				"🛣️ ¡AUTOPISTA ABIERTA! Esquiva obstáculos y rivales IA."
			)

	if countdown_time <= -2.0:
		hud_traffic_light.visible = false

func _update_traffic_light(step: int) -> void:
	if _hay_pantalla_dividida():
		split_screen.actualizar_contador_salida(step, "¡AUTOPISTA!")
		return

	var dark := Color(0.15, 0.15, 0.15)
	var red := Color(1.0, 0.1, 0.1)
	var green := Color(0.1, 1.0, 0.2)
	match step:
		0:
			light_1.color = dark; light_2.color = dark; light_3.color = dark
			light_label.text = "¡AUTOPISTA!"; light_label.modulate = Color.WHITE
		1:
			light_1.color = red; light_2.color = dark; light_3.color = dark
			light_label.text = "3"; light_label.modulate = red
		2:
			light_1.color = red; light_2.color = red; light_3.color = dark
			light_label.text = "2"; light_label.modulate = red
		3:
			light_1.color = red; light_2.color = red; light_3.color = red
			light_label.text = "1"; light_label.modulate = red
		4:
			light_1.color = green; light_2.color = green; light_3.color = green
			light_label.text = "¡¡GO!!"; light_label.modulate = green

func _get_score() -> int:
	return int(distance_m) + (cars_passed * 150) + (obstacles_passed * 40) + ((speed_level - 1) * 300)

func _update_hud() -> void:
	if hud_dist_label:
		hud_dist_label.text = "🛣️ Distancia: %.0f m  |  ⏱️ %.1fs" % [distance_m, elapsed_time]
	if hud_level_label:
		hud_level_label.text = "⚡ Nivel %d (Tope: %.0f km/h)" % [speed_level, player_car.max_speed * 3.6 if is_instance_valid(player_car) else 130.0]
	if hud_score_label:
		hud_score_label.text = "🏆 Puntaje: %d  (🚗 %d IA | 🚧 %d Obst.)" % [_get_score(), cars_passed, obstacles_passed]
	if hud_team_label:
		hud_team_label.text = "🤖 Tráfico IA: %s" % race_config.team_name

	if is_instance_valid(player_car):
		if hud_hp_bar:
			hud_hp_bar.value = player_car.health
		if hud_turbo_bar:
			hud_turbo_bar.value = player_car.turbo
		if hud_turbo_label:
			if player_car.turbo_active:
				hud_turbo_label.text = "Turbo [Shift]: %.0f%% 🔥 ACTIVO" % player_car.turbo
				hud_turbo_label.modulate = Color(0.35, 0.85, 1.0)
			else:
				hud_turbo_label.text = "Turbo [Shift]: %.0f%%" % player_car.turbo
				hud_turbo_label.modulate = Color.WHITE
		if hud_speed_label:
			hud_speed_label.text = "Velocidad: %.0f km/h  |  Máx: %.0f km/h" % [absf(player_car.speed * 3.6), best_speed_kmh]
		if hud_status_label:
			if player_car.speed_modifiers.size() > 0:
				hud_status_label.text = "🐢 ¡REDUCTOR ACTIVO! Velocidad reducida"
				hud_status_label.modulate = Color(1.0, 0.55, 0.2)
			else:
				hud_status_label.text = "🎮 [WASD / Flechas · Shift: Turbo · R/P: Reaparecer] Esquiva tráfico y barreras"
				hud_status_label.modulate = Color(0.35, 1.0, 0.45)
	if hud_cam_label:
		hud_cam_label.text = "%s [Tecla V]" % camera_rig.get_mode_name()

func _show_game_over() -> void:
	state = State.GAME_OVER
	if is_instance_valid(player_car):
		player_car.is_frozen = true
	if is_instance_valid(second_player_car):
		second_player_car.is_frozen = true
	for ai in ai_cars:
		if is_instance_valid(ai):
			ai.is_frozen = true

	hud_traffic_light.visible = false
	hud_results_panel.visible = true
	results_title.text = "💥 FIN DE SUPERVIVENCIA"
	results_title.modulate = Color(1.0, 0.35, 0.3)
	results_subtitle.text = "Sobreviviste %.1f s alcanzando el Nivel %d en la Autopista." % [elapsed_time, speed_level]

	var table := "[table=2]"
	table += "[cell][b]Métrica[/b][/cell][cell][b]Resultado[/b][/cell]"
	table += "[cell]🛣️ Distancia recorrida[/cell][cell][b]%.0f metros[/b][/cell]" % distance_m
	table += "[cell]⏱️ Tiempo sobrevivido[/cell][cell][b]%.1f segundos[/b][/cell]" % elapsed_time
	table += "[cell]⚡ Nivel de velocidad alcanzado[/cell][cell][b]Nivel %d[/b][/cell]" % speed_level
	table += "[cell]🏎️ Velocidad punta[/cell][cell][b]%.0f km/h[/b][/cell]" % best_speed_kmh
	table += "[cell]🤖 Autos IA esquivados[/cell][cell][b]%d[/b][/cell]" % cars_passed
	table += "[cell]🚧 Obstáculos superados[/cell][cell][b]%d[/b][/cell]" % obstacles_passed
	table += "[cell]🏆 Puntuación final[/cell][cell][color=yellow][b]%d pts[/b][/color][/cell]" % _get_score()
	table += "[/table]"
	results_table.text = table
	results_title.visible = false
	mostrar_banner_inferior(results_title.text)
	toast_timer = 0.0

func mostrar_banner_inferior(mensaje: String) -> void:
	if _hay_pantalla_dividida():
		split_screen.mostrar_anuncio_global(mensaje, state == State.GAME_OVER)
		return

	toast_timer = 3.5
	if not is_instance_valid(hud_toast_banner) or not is_instance_valid(hud_toast_label):
		push_error("No se pudo mostrar el aviso inferior: faltan nodos del HUD.")
		return

	_distribuir_banner_inferior(mensaje)

func _distribuir_banner_inferior(mensaje: String = "") -> void:
	if not is_instance_valid(hud_toast_banner) or not is_instance_valid(hud_toast_label):
		return

	if not mensaje.is_empty():
		hud_toast_label.text = mensaje
	DISTRIBUCION_BANNER_INFERIOR.configurar(
		hud_toast_banner,
		hud_toast_label,
		hud_toast_label.text,
		16.0,
		get_viewport().get_visible_rect().size.x - 16.0,
		get_viewport().get_visible_rect().size.x * 0.5
	)

func _al_redimensionar_vista_banner() -> void:
	if is_instance_valid(hud_toast_banner) and hud_toast_banner.visible:
		call_deferred("_distribuir_banner_inferior")

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).keycode

	if key == KEY_ESCAPE:
		request_exit_to_menu()
	elif key == KEY_F11:
		var mode := DisplayServer.window_get_mode()
		if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif key == KEY_Q:
		show_debug_rays = not show_debug_rays
		if is_instance_valid(player_car):
			player_car.set_debug_rays_visible(show_debug_rays)
		for ai in ai_cars:
			if is_instance_valid(ai):
				ai.set_debug_rays_visible(show_debug_rays)
		mostrar_banner_inferior("📡 Sensores 3D de IA: " + ("ACTIVADOS" if show_debug_rays else "DESACTIVADOS") + " [Tecla Q]")
	elif key == KEY_V:
		camera_rig.cycle_camera_mode()
		_update_hud()
	elif (key == KEY_F5 or (key == KEY_R and event.shift_pressed)) and state == State.RUNNING:
		_retry_run()
