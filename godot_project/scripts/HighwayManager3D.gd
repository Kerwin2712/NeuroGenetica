extends Node3D
class_name HighwayManager3D

# ==============================================================================
# MODO SUPERVIVENCIA AUTOPISTA INFINITA (ENDLESS HIGHWAY 3D)
# ==============================================================================
# - Autopista recta infinita de 4 carriles con reciclaje de segmentos en O(1).
# - Obstáculos dinámicos: Reductores de Velocidad (reductor_velocidad.tscn), Barreras
#   de tráfico colisionables y Obstáculos de Turbo destructibles (turbo_obstacle.tscn).
# - Bases de poderes reciclables: aceite y congelación para el inventario local.
# - Tráfico de vehículos controlados por Redes Neuronales C++ (GodotBrain).
# - Progresión continua de velocidad y densidad de obstáculos con el tiempo.
# - Al morir el jugador (HP = 0) termina la partida con tabla de supervivencia.
# - En 2 jugadores (pantalla dividida) cada humano tiene 3 vidas: pierde una al
#   quedarse sin salud o al alejarse demasiado del rival, reaparece detrás del
#   líder con 3 s de modo fantasma y gana automáticamente si elimina al otro.

signal exited_to_menu

enum State { COUNTDOWN, RUNNING, GAME_OVER }

const HIGHWAY_WIDTH: float = 24.0
const HALF_WIDTH: float = 12.0
const SEGMENT_LENGTH: float = 120.0
const SEGMENT_COUNT: int = 6
const LANE_CENTERS: Array[float] = [-9.0, -3.0, 3.0, 9.0]
const AI_CAR_COUNT: int = 6

# Sistema de vidas de la Autopista en pantalla dividida.
const VIDAS_INICIALES_2P: int = 3
const DURACION_FANTASMA_2P: float = 3.0
## Separación máxima en Z antes de considerar que un jugador se quedó atrás.
## Debe quedar por debajo de los 150 m de pista que se conservan detrás del líder.
const DISTANCIA_CRITICA_2P: float = 100.0
const RETRASO_REAPARICION_2P: float = 0.8
## La autopista avanza hacia -Z: reaparecer "detrás" del líder es sumar Z.
const DISTANCIA_REAPARICION_LIDER_2P: float = 18.0

const SPEED_REDUCER_SCENE: PackedScene = preload("res://scenes/obstacles/reductor_velocidad.tscn")
const TURBO_OBSTACLE_SCENE_PATH: String = "res://scenes/obstacles/turbo_obstacle.tscn"
const SPIKE_TRAP_SCENE_PATHS: Array[String] = ["res://scenes/Trampas/trampa_puas.tscn"]
const SPIKE_TRAP_SURFACE_Y: float = 0.02
const SPIKE_TRAP_CYCLE_LENGTH: float = 4.0
const POWER_PICKUP_SCENE_PATH: String = "res://scenes/Poderes/Generadores/oil_power_pickup.tscn"
const FREEZE_POWER_PICKUP_SCENE_PATH: String = "res://scenes/Poderes/Generadores/freeze_power_pickup.tscn"
const POWER_PICKUP_RESPAWN_TIME: float = 6.0
const SPLIT_SCREEN_SCRIPT: Script = preload("res://scripts/SplitScreenManager3D.gd")
const DISTRIBUCION_BANNER_INFERIOR: Script = preload("res://scripts/ui/DistribucionBannerInferior.gd")

# La escena del obstáculo de turbo es GDScript (no depende de la clase C++),
# por lo que se puede cargar siempre sin riesgo de bloquear el modo Autopista.
var _turbo_obstacle_scene: PackedScene = null
# La base de poderes usa clases nativas (GDExtension); se carga de forma
# perezosa y protegida para no romper el modo si el DLL no está disponible.
var _power_pickup_scene: PackedScene = null
var _freeze_power_pickup_scene: PackedScene = null

# Pool de escenas de trampas de púas (se carga de forma perezosa).
var _spike_trap_scenes: Array[PackedScene] = []
var _spike_trap_scenes_loaded: bool = false

## Probabilidad de que un carril bloqueado de la oleada sea trampa de púas.
## El resto se reparte entre turbo, reductor y barrera sólida.
@export_range(0.0, 0.5, 0.01) var spike_trap_spawn_probability: float = 0.14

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
var power_pickups_root: Node3D = null
var active_power_pickups: Array[Node3D] = []
var next_power_pickup_z: float = -90.0
var _power_pickup_spawn_index: int = 0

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

# Vidas y eliminación de los jugadores humanos en Autopista 2P.
var vidas_jugador: Array[int] = [VIDAS_INICIALES_2P, VIDAS_INICIALES_2P]
var jugadores_eliminados: Array[bool] = [false, false]
var _esperando_reaparicion: Array[bool] = [false, false]
var _temporizador_reaparicion: Array[float] = [0.0, 0.0]
var _ganador_2p: int = -1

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
@onready var hud_principal: Control = $CanvasLayer/HUD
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
@onready var hud_power_label: Label = $CanvasLayer/HUD/RightPanel/VBox/PowerLabel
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

	power_pickups_root = Node3D.new()
	power_pickups_root.name = "PowerPickups"
	add_child(power_pickups_root)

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
	# Usar al rezagado evita reciclar asfalto que el segundo jugador aún ve.
	var pz := _z_rezagado_humano()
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
	_configurar_vehiculo_jugador(player_car)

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
			_configurar_vehiculo_jugador(second_player_car)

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


## Z del jugador humano más adelantado (menor Z, porque se avanza hacia -Z).
## Se usa para generar obstáculos y tráfico por delante de todos.
func _z_lider_humano() -> float:
	var z := INF
	if is_instance_valid(player_car):
		z = minf(z, player_car.global_position.z)
	if is_instance_valid(second_player_car):
		z = minf(z, second_player_car.global_position.z)
	return z if z < INF else 0.0


## Z del jugador humano más retrasado (mayor Z). Se usa para limpiar obstáculos,
## tráfico y segmentos sólo cuando ya quedaron detrás de ambos jugadores, de modo
## que el jugador rezagado nunca vea desaparecer elementos que aún tiene delante.
func _z_rezagado_humano() -> float:
	var z := -INF
	if is_instance_valid(player_car):
		z = maxf(z, player_car.global_position.z)
	if is_instance_valid(second_player_car):
		z = maxf(z, second_player_car.global_position.z)
	return z if z > -INF else 0.0


# ------------------------------------------------------------------------------
# Vidas y eliminación de la Autopista 2P
# ------------------------------------------------------------------------------

func _modo_dos_jugadores() -> bool:
	return race_config != null and race_config.local_player_count >= 2


func _es_modo_vidas_2p() -> bool:
	return _modo_dos_jugadores() and is_instance_valid(second_player_car)


## En 2P la reaparición por salud la controla el gestor (para descontar una vida)
## y la manual R/P queda desactivada. El modo fantasma dura 3 s.
func _configurar_vehiculo_jugador(car: RaceVehicle3D) -> void:
	if not is_instance_valid(car):
		return
	var modo_vidas := _modo_dos_jugadores()
	car.respawn_enabled = not modo_vidas
	car.manual_respawn_enabled = not modo_vidas
	if modo_vidas:
		car.ghost_duration = DURACION_FANTASMA_2P


func _jugador_por_slot(slot: int) -> RaceVehicle3D:
	if slot == 0:
		return player_car
	if slot == 1:
		return second_player_car
	return null


func _slot_de_jugador(car: RaceVehicle3D) -> int:
	if is_instance_valid(player_car) and car == player_car:
		return 0
	if is_instance_valid(second_player_car) and car == second_player_car:
		return 1
	return -1


func _jugador_activo(slot: int) -> bool:
	var car := _jugador_por_slot(slot)
	return (
		is_instance_valid(car)
		and car.is_alive
		and not jugadores_eliminados[slot]
		and not _esperando_reaparicion[slot]
	)


func _actualizar_vidas_2p(delta: float) -> void:
	for slot in range(2):
		var car := _jugador_por_slot(slot)
		if not is_instance_valid(car) or jugadores_eliminados[slot]:
			continue
		if _esperando_reaparicion[slot]:
			_temporizador_reaparicion[slot] -= delta
			if _temporizador_reaparicion[slot] <= 0.0:
				_reaparecer_jugador(slot)
			continue
		if not car.is_alive:
			_perder_vida(slot, "choque")
			if state != State.RUNNING:
				return

	# La pérdida por distancia sólo se evalúa cuando ambos pueden conducir.
	if not (_jugador_activo(0) and _jugador_activo(1)):
		return

	var z1 := player_car.global_position.z
	var z2 := second_player_car.global_position.z
	if absf(z1 - z2) <= DISTANCIA_CRITICA_2P:
		return
	# Avanzar es ir hacia -Z: el que tiene mayor Z es el que se quedó atrás.
	var atrasado := 0 if z1 > z2 else 1
	_perder_vida(atrasado, "distancia")


func _perder_vida(slot: int, motivo: String) -> void:
	if jugadores_eliminados[slot] or state != State.RUNNING:
		return
	vidas_jugador[slot] = maxi(0, vidas_jugador[slot] - 1)
	if vidas_jugador[slot] <= 0:
		_eliminar_jugador(slot)
		return

	_esperando_reaparicion[slot] = true
	_temporizador_reaparicion[slot] = RETRASO_REAPARICION_2P
	var car := _jugador_por_slot(slot)
	if is_instance_valid(car):
		car.engine_force = 0.0
		car.linear_velocity = Vector3.ZERO
	var causa := "se quedó atrás" if motivo == "distancia" else "destruyó su vehículo"
	mostrar_banner_inferior(
		"💥 El Jugador %d %s y pierde una vida. Le quedan %d." % [
			slot + 1, causa, vidas_jugador[slot]
		]
	)


func _reaparecer_jugador(slot: int) -> void:
	var car := _jugador_por_slot(slot)
	if not is_instance_valid(car):
		return
	var spawn_transform := _get_respawn_life_transform(slot)
	car.is_frozen = false
	car.respawn_for_life(spawn_transform, DURACION_FANTASMA_2P)
	# Entra ya en marcha para no perder de inmediato al líder.
	car.linear_velocity = Vector3(0.0, 0.0, -maxf(16.0, car.max_speed * 0.55))
	_esperando_reaparicion[slot] = false
	_temporizador_reaparicion[slot] = 0.0


## Reaparece detrás del rival si sigue en pista; si no, en el carril libre más
## cercano a su última posición. La orientación de la Autopista es hacia -Z.
func _get_respawn_life_transform(slot: int) -> Transform3D:
	var car := _jugador_por_slot(slot)
	var rival := _jugador_por_slot(1 - slot)
	var base_z := 0.0
	var base_x := 0.0
	if is_instance_valid(car):
		base_z = car.global_position.z + 10.0
		base_x = car.global_position.x
	if is_instance_valid(rival) and _jugador_activo(1 - slot):
		base_z = rival.global_position.z + DISTANCIA_REAPARICION_LIDER_2P
		base_x = rival.global_position.x

	var carriles := LANE_CENTERS.duplicate()
	carriles.sort_custom(func(a: float, b: float) -> bool:
		return absf(a - base_x) < absf(b - base_x)
	)
	var lane_x: float = carriles[0] if not carriles.is_empty() else 0.0
	for candidato in carriles:
		if not _respawn_point_blocked(candidato, base_z):
			lane_x = candidato
			break
	return Transform3D(Basis(Vector3.UP, PI), Vector3(lane_x, 0.25, base_z))


func _eliminar_jugador(slot: int) -> void:
	jugadores_eliminados[slot] = true
	_esperando_reaparicion[slot] = false
	_temporizador_reaparicion[slot] = 0.0
	var car := _jugador_por_slot(slot)
	if is_instance_valid(car):
		car.cancel_respawn()
		car.is_frozen = true
		car.engine_force = 0.0
		car.linear_velocity = Vector3.ZERO
	mostrar_banner_inferior("💀 ¡El Jugador %d quedó eliminado!" % (slot + 1))
	var otro := 1 - slot
	_ganador_2p = -1 if jugadores_eliminados[otro] else otro
	_show_game_over()


func _puntuacion_jugador(slot: int) -> int:
	var car := _jugador_por_slot(slot)
	if not is_instance_valid(car):
		return 0
	var distancia := maxf(0.0, start_z - car.global_position.z)
	return int(distancia) + vidas_jugador[slot] * 250


func _configure_local_split_screen() -> void:
	if race_config.local_player_count < 2 or not is_instance_valid(second_player_car):
		if split_screen:
			split_screen.disable()
		if is_instance_valid(hud_principal):
			hud_principal.visible = true
		return
	if split_screen == null:
		split_screen = SPLIT_SCREEN_SCRIPT.new()
		split_screen.name = "SplitScreenManager3D"
		add_child(split_screen)
	split_screen.configure([player_car, second_player_car], get_viewport())
	# En 2P el HUD individual se sustituye por los dos HUD de pantalla dividida.
	if is_instance_valid(hud_principal):
		hud_principal.visible = false
	_connect_split_screen_result_buttons()


func _connect_split_screen_result_buttons() -> void:
	if not _hay_pantalla_dividida() or not is_instance_valid(split_screen.resultados):
		return
	var panel_2p := split_screen.resultados
	if is_instance_valid(panel_2p.boton_siguiente_ronda):
		# La Autopista no tiene rondas: sólo reintentar o volver al menú.
		panel_2p.boton_siguiente_ronda.visible = false
	if (
		is_instance_valid(panel_2p.boton_reintentar)
		and not panel_2p.boton_reintentar.pressed.is_connected(_retry_run)
	):
		panel_2p.boton_reintentar.pressed.connect(_retry_run)
	if (
		is_instance_valid(panel_2p.boton_menu)
		and not panel_2p.boton_menu.pressed.is_connected(request_exit_to_menu)
	):
		panel_2p.boton_menu.pressed.connect(request_exit_to_menu)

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
	# Los coches IA se generan por delante del líder, pero sólo se reciclan cuando
	# ya quedaron detrás del jugador rezagado: así el segundo jugador no ve
	# desaparecer tráfico que todavía tiene delante.
	var pz_lider := _z_lider_humano()
	var pz_rezagado := _z_rezagado_humano()
	var ai_base_speed := _get_ai_target_speed()

	for i in range(ai_cars.size()):
		var ai := ai_cars[i]
		if not is_instance_valid(ai):
			continue

		# Mantener la velocidad máxima de las IAs escalando con el nivel actual
		ai.max_speed = ai_base_speed + float(i % 3) * 3.2
		ai.potencia = 121.0 + float(speed_level - 1) * 9.9

		# Si la IA quedó atrás del jugador rezagado, se estrelló detrás o se alejó
		# demasiado por delante del líder: reciclarla adelante.
		var behind := ai.global_position.z > pz_rezagado + 45.0
		var too_far := ai.global_position.z < pz_lider - 260.0
		var dead_behind := (not ai.is_alive) and ai.global_position.z > pz_rezagado + 18.0
		var stalled := ai.is_alive and ai.speed < 2.0 and ai.global_position.z > pz_rezagado + 15.0

		if behind or too_far or dead_behind or stalled:
			if behind or dead_behind:
				cars_passed += 1
			_respawn_ai_ahead(ai, i, pz_lider)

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
	# Generar por delante del líder, pero limpiar sólo lo que ya quedó detrás
	# del jugador rezagado: así ningún jugador ve desaparecer obstáculos.
	var pz_lider := _z_lider_humano()
	var pz_rezagado := _z_rezagado_humano()

	# Generar nuevas oleadas por delante del líder hasta 260m adelante
	var spawn_horizon := pz_lider - 260.0
	while next_obstacle_z > spawn_horizon:
		_spawn_obstacle_wave(next_obstacle_z)
		# El espaciado se reduce progresivamente con el nivel (más intenso, siempre pasable)
		var min_gap := maxf(30.0, 56.0 - float(speed_level - 1) * 4.2)
		var max_gap := maxf(46.0, 78.0 - float(speed_level - 1) * 5.0)
		next_obstacle_z -= randf_range(min_gap, max_gap)

	# Limpiar obstáculos que quedaron detrás de todos los jugadores
	var kept: Array[Node3D] = []
	for obs in active_obstacles:
		if not is_instance_valid(obs):
			continue
		if obs.global_position.z > pz_rezagado + 35.0:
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
		# El aceite ya no aparece de forma automática en las oleadas. ~16% Turbo
		# destructible, ~30% Reductores, ~14% Trampas de púas (configurable) y
		# ~40% Barreras sólidas. La oleada siempre deja carriles libres.
		var roll := randf()
		var spike_upper := 0.46 + clampf(spike_trap_spawn_probability, 0.0, 0.5)
		if roll < 0.16:
			_spawn_turbo_obstacle(Vector3(lane_x, 0.0, z_pos))
		elif roll < 0.46:
			_spawn_speed_reducer(Vector3(lane_x, 0.06, z_pos))
		elif roll < spike_upper:
			_spawn_spike_trap(Vector3(lane_x, 0.0, z_pos))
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

func _load_spike_trap_scenes() -> Array[PackedScene]:
	if _spike_trap_scenes_loaded:
		return _spike_trap_scenes
	_spike_trap_scenes_loaded = true
	_spike_trap_scenes.clear()
	for path in SPIKE_TRAP_SCENE_PATHS:
		var scene := load(path) as PackedScene
		if scene != null:
			_spike_trap_scenes.append(scene)
	return _spike_trap_scenes

func _spawn_spike_trap(pos: Vector3) -> void:
	var scenes := _load_spike_trap_scenes()
	if scenes.is_empty():
		return
	var trap := scenes[randi_range(0, scenes.size() - 1)].instantiate() as Node3D
	if trap == null:
		return
	trap.name = "SpikeTrap"
	trap.set("start_delay", randf_range(0.0, SPIKE_TRAP_CYCLE_LENGTH))
	# Se fija la altura del asfalto antes de entrar al árbol para que la
	# alineación automática entierre el cubo y deje sólo la salida al ras.
	trap.position = Vector3(pos.x, SPIKE_TRAP_SURFACE_Y, pos.z)
	obstacles_root.add_child(trap)
	if trap.has_method("align_top_to_surface"):
		trap.call("align_top_to_surface", SPIKE_TRAP_SURFACE_Y)
	active_obstacles.append(trap)

# ------------------------------------------------------------------------------
# Bases de Poderes Reciclables
# ------------------------------------------------------------------------------

func _clear_power_pickups() -> void:
	for pickup in active_power_pickups:
		if is_instance_valid(pickup):
			pickup.queue_free()
	active_power_pickups.clear()
	next_power_pickup_z = -90.0
	_power_pickup_spawn_index = 0


## Genera bases de poderes por delante del líder y libera las que ya quedaron
## detrás de todos los jugadores, con la misma lógica que obstáculos y tráfico.
func _update_power_pickups() -> void:
	if not is_instance_valid(player_car):
		return
	if power_pickups_root == null:
		return
	var pz_lider := _z_lider_humano()
	var pz_rezagado := _z_rezagado_humano()

	var spawn_horizon := pz_lider - 320.0
	while next_power_pickup_z > spawn_horizon:
		_spawn_power_pickup(next_power_pickup_z)
		var spacing := maxf(115.0, 175.0 - float(speed_level - 1) * 7.0)
		next_power_pickup_z -= randf_range(spacing * 0.85, spacing * 1.15)

	var kept: Array[Node3D] = []
	for pickup in active_power_pickups:
		if not is_instance_valid(pickup):
			continue
		if pickup.global_position.z > pz_rezagado + 35.0:
			pickup.queue_free()
		else:
			kept.append(pickup)
	active_power_pickups = kept


func _spawn_power_pickup(z_pos: float) -> void:
	var is_freeze_power := _power_pickup_spawn_index % 2 == 1
	var pickup_scene := _get_power_pickup_scene(is_freeze_power)
	if pickup_scene == null:
		return
	var lanes := LANE_CENTERS.duplicate()
	lanes.shuffle()
	var spawn_z := z_pos
	var lane_x: float = lanes[0]
	for intento in range(6):
		var candidato: float = lanes[intento % lanes.size()]
		if _power_pickup_lane_free(candidato, spawn_z):
			lane_x = candidato
			break
		if intento == lanes.size() - 1:
			# Si los cuatro carriles están ocupados, adelantar la base un tramo.
			spawn_z -= 22.0
	var pickup := pickup_scene.instantiate() as Node3D
	if pickup == null:
		return
	_power_pickup_spawn_index += 1
	pickup.add_to_group("power_pickups")
	var allow_ai_pickup := not is_freeze_power
	if pickup.has_method("set_allow_ai_pickup"):
		pickup.call("set_allow_ai_pickup", allow_ai_pickup)
	else:
		pickup.set("allow_ai_pickup", allow_ai_pickup)
	pickup.set("respawn_time", POWER_PICKUP_RESPAWN_TIME)
	power_pickups_root.add_child(pickup)
	pickup.position = Vector3(lane_x, 0.0, spawn_z)
	active_power_pickups.append(pickup)


func _get_power_pickup_scene(is_freeze_power: bool) -> PackedScene:
	if is_freeze_power:
		if _freeze_power_pickup_scene == null:
			_freeze_power_pickup_scene = load(FREEZE_POWER_PICKUP_SCENE_PATH) as PackedScene
		if _freeze_power_pickup_scene == null:
			push_error("No se pudo cargar la base de poder de congelación.")
		return _freeze_power_pickup_scene
	if _power_pickup_scene == null:
		_power_pickup_scene = load(POWER_PICKUP_SCENE_PATH) as PackedScene
	if _power_pickup_scene == null:
		push_error("No se pudo cargar la base de poder de aceite.")
	return _power_pickup_scene


func execute_freeze_power(source: RaceVehicle3D, duration: float) -> bool:
	if (
		state != State.RUNNING
		or not is_instance_valid(source)
		or not source.is_player
		or not source.is_alive
		or source.is_respawning
		or source.is_ghost
		or duration <= 0.0
	):
		return false
	var source_z := source.global_position.z
	var target: RaceVehicle3D = null
	for candidate in [player_car, second_player_car]:
		if (
			not is_instance_valid(candidate)
			or candidate == source
			or not candidate.is_player
			or not candidate.is_alive
			or candidate.is_respawning
			or candidate.is_ghost
			or candidate.race_finished
			or candidate.global_position.z >= source_z
		):
			continue
		if target == null or candidate.global_position.z > target.global_position.z:
			target = candidate
	if target == null:
		return false
	return target.apply_temporary_freeze(duration)


func can_expire_power_freeze() -> bool:
	return state == State.RUNNING


func _power_pickup_lane_free(lane_x: float, z_pos: float) -> bool:
	for obs in active_obstacles:
		if not is_instance_valid(obs):
			continue
		if absf(obs.global_position.x - lane_x) < 3.2 \
				and absf(obs.global_position.z - z_pos) < 9.0:
			return false
	for pickup in active_power_pickups:
		if not is_instance_valid(pickup):
			continue
		if absf(pickup.global_position.x - lane_x) < 4.0 \
				and absf(pickup.global_position.z - z_pos) < 28.0:
			return false
	# Evitar colocar una base encima de un vehículo que ya ocupa ese carril.
	if is_instance_valid(player_car) and _vehiculo_cerca_de_punto(player_car, lane_x, z_pos):
		return false
	if is_instance_valid(second_player_car) and _vehiculo_cerca_de_punto(second_player_car, lane_x, z_pos):
		return false
	for ai in ai_cars:
		if is_instance_valid(ai) and _vehiculo_cerca_de_punto(ai, lane_x, z_pos):
			return false
	return true


func _vehiculo_cerca_de_punto(vehiculo: Node3D, lane_x: float, z_pos: float) -> bool:
	var pos := vehiculo.global_position
	return absf(pos.x - lane_x) < 3.5 and absf(pos.z - z_pos) < 9.0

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

	# Reiniciar vidas y eliminaciones de la Autopista 2P.
	vidas_jugador = [VIDAS_INICIALES_2P, VIDAS_INICIALES_2P]
	jugadores_eliminados = [false, false]
	_esperando_reaparicion = [false, false]
	_temporizador_reaparicion = [0.0, 0.0]
	_ganador_2p = -1

	_clear_obstacles()
	_clear_power_pickups()
	# Recolocar segmentos en el origen antes de empezar
	for i in range(road_segments.size()):
		road_segments[i].position = Vector3(0.0, 0.0, (1 - i) * SEGMENT_LENGTH)
	_place_vehicles_for_start()
	if _hay_pantalla_dividida():
		split_screen.ocultar_resultados()
	# Pre-generar las primeras oleadas visibles a lo lejos
	_update_obstacles()
	_update_power_pickups()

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

	# En Autopista 2P las vidas sustituyen al fin inmediato por destrucción:
	# una muerte o una separación excesiva descuentan vida y reubican al jugador.
	if _es_modo_vidas_2p():
		_actualizar_vidas_2p(delta)
		if state != State.RUNNING:
			return
	else:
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

	# Reciclar carretera, obstáculos, bases de poderes y tráfico IA
	_recycle_road_segments()
	_update_obstacles()
	_update_power_pickups()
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


## Actualiza los dos HUD de pantalla dividida con vidas, salud y clasificación
## en vivo de la Autopista.
func _update_split_hud() -> void:
	if not is_instance_valid(split_screen) or not split_screen.enabled:
		return
	var equipo := "Tráfico IA"
	if race_config != null and not race_config.team_name.is_empty():
		equipo = race_config.team_name
	split_screen.actualizar_huds_autopista(
		speed_level,
		equipo,
		_clasificacion_autopista(),
		vidas_jugador,
		jugadores_eliminados
	)


func _clasificacion_autopista() -> Array[String]:
	var autos := _all_vehicles()
	autos.sort_custom(func(a: RaceVehicle3D, b: RaceVehicle3D) -> bool:
		return a.global_position.z < b.global_position.z
	)
	var filas: Array[String] = []
	for indice in range(autos.size()):
		var auto := autos[indice]
		var slot := _slot_de_jugador(auto)
		var estado := ""
		if slot >= 0:
			if jugadores_eliminados[slot]:
				estado = "💀 ELIMINADO"
			elif _esperando_reaparicion[slot]:
				estado = "⏳ SIN VEHÍCULO"
			else:
				estado = "❤️ x%d" % vidas_jugador[slot]
		else:
			estado = "IA" if auto.is_alive else "IA 💥"
		filas.append("%dº %s — %s" % [indice + 1, auto.car_name, estado])
	return filas


func _update_hud() -> void:
	if _hay_pantalla_dividida():
		_update_split_hud()
		return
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
		if hud_power_label:
			var cantidad_poderes: int = player_car.get_power_count() if player_car.has_method("get_power_count") else 0
			if cantidad_poderes > 0:
				hud_power_label.text = "✨ Poder listo [Espacio / E] x%d" % cantidad_poderes
				hud_power_label.modulate = Color(1.0, 0.86, 0.3)
			else:
				hud_power_label.text = "✨ Sin poder (recoge las bases)"
				hud_power_label.modulate = Color(0.72, 0.76, 0.82)
		if hud_speed_label:
			hud_speed_label.text = "Velocidad: %.0f km/h  |  Máx: %.0f km/h" % [absf(player_car.speed * 3.6), best_speed_kmh]
		if hud_status_label:
			if player_car.speed_modifiers.size() > 0:
				hud_status_label.text = "🐢 ¡REDUCTOR ACTIVO! Velocidad reducida"
				hud_status_label.modulate = Color(1.0, 0.55, 0.2)
			else:
				hud_status_label.text = "🎮 [WASD / Flechas · Shift: Turbo · R/P: Reaparecer · Espacio/E: Bidón] Esquiva tráfico y barreras"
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
	if _es_modo_vidas_2p():
		_mostrar_fin_vidas_2p()
		return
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


## Resultado de la Autopista 2P: victoria automática del jugador que sigue con
## vidas cuando el otro queda eliminado.
func _mostrar_fin_vidas_2p() -> void:
	var titulo := "🤝 EMPATE EN LA AUTOPISTA"
	var color := Color(0.85, 0.88, 0.95)
	if _ganador_2p == 0 or _ganador_2p == 1:
		titulo = "🏆 ¡GANA EL JUGADOR %d!" % (_ganador_2p + 1)
		if race_config != null:
			color = race_config.get_player_color(_ganador_2p)
	var subtitulo := "Supervivencia de %.1f s · Nivel %d · %.0f m recorridos." % [
		elapsed_time, speed_level, distance_m
	]
	mostrar_banner_inferior("%s — %s" % [titulo, subtitulo])

	if not _hay_pantalla_dividida() or not is_instance_valid(split_screen.resultados):
		return
	var orden: Array = []
	if _ganador_2p == 1:
		orden = [second_player_car, player_car]
	else:
		orden = [player_car, second_player_car]
	var puntos := {}
	if is_instance_valid(player_car):
		puntos[player_car.car_id] = _puntuacion_jugador(0)
	if is_instance_valid(second_player_car):
		puntos[second_player_car.car_id] = _puntuacion_jugador(1)
	split_screen.presentar_resultados(titulo, subtitulo, color, orden, 0, puntos)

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
	elif key == KEY_F3:
		show_debug_rays = not show_debug_rays
		if is_instance_valid(player_car):
			player_car.set_debug_rays_visible(show_debug_rays)
		for ai in ai_cars:
			if is_instance_valid(ai):
				ai.set_debug_rays_visible(show_debug_rays)
		mostrar_banner_inferior("📡 Sensores 3D de IA: " + ("ACTIVADOS" if show_debug_rays else "DESACTIVADOS") + " [Tecla F3]")
	elif key == KEY_V:
		camera_rig.cycle_camera_mode()
		_update_hud()
	elif (key == KEY_F5 or (key == KEY_R and event.shift_pressed)) and state == State.RUNNING:
		_retry_run()
