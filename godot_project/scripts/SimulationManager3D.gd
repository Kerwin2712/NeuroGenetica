extends Node3D
class_name SimulationManager3D

# Escena de carrera: consume una RaceConfig, instancia pista y vehículos, y
# ejecuta el flujo de competición. No contiene menú: al abandonar emite
# exited_to_menu y el SceneRouter libera esta escena.

signal exited_to_menu

const MaxHeap = preload("res://scripts/MaxHeap.gd")
const SPLIT_SCREEN_SCRIPT: Script = preload("res://scripts/SplitScreenManager3D.gd")
const DISTRIBUCION_BANNER_INFERIOR: Script = preload("res://scripts/ui/DistribucionBannerInferior.gd")
const GO_START_SPEED_THRESHOLD: float = 1.0
const POWER_PICKUP_SCENE_PATH: String = "res://scenes/Poderes/Generadores/oil_power_pickup.tscn"
const FREEZE_POWER_PICKUP_SCENE_PATH: String = "res://scenes/Poderes/Generadores/freeze_power_pickup.tscn"
const POWER_PICKUP_RESPAWN_TIME: float = 8.0
## Bases de bidón de aceite repartidas a lo largo del circuito (fracción de la
## línea central y desplazamiento lateral respecto al centro de pista).
const POWER_BASE_PLACEMENTS: Array[Dictionary] = [
	{"frac": 0.12, "lane_offset": -4.5},
	{"frac": 0.30, "lane_offset": 4.5},
	{"frac": 0.49, "lane_offset": -3.0},
	{"frac": 0.68, "lane_offset": 3.0},
	{"frac": 0.86, "lane_offset": -5.0}
]

enum MatchState {
	MENU,          # Reservado (la carrera ya no contiene menú)
	COUNTDOWN,     # Semáforo de salida (3.. 2.. 1.. ¡GO!)
	RACING,        # Carrera activa
	RESULTS        # Pantalla de resultados finales
}

enum GameMode {
	CUP_PLAYER,    # Modo Copa: Tú (Humano) compites contra 9 Redes Neuronales
	SPECTATOR_AI   # Modo Espectador: Solo Redes Neuronales con cámara libre
}

# Configuración de la partida. El SceneRouter la asigna antes de add_child().
var race_config: RaceConfig = null

var match_state: MatchState = MatchState.MENU
var current_game_mode: GameMode = GameMode.CUP_PLAYER
var current_car_count: int = 10
var cup_round: int = 1
var generation: int = 1
var round_timer: float = 0.0
var max_round_time: float = 90.0 # Segundos máximos antes de dar bandera a cuadros
var laps_to_win: int = 2

var cars: Array[RaceVehicle3D] = []
var cup_points: Dictionary = {}
var focused_car_idx: int = 0

var track: Track3D = null
var car_scene: PackedScene = null
var _exiting: bool = false
var split_screen: SplitScreenManager3D = null
var power_bases_root: Node3D = null
var _power_pickup_scene: PackedScene = null
var _freeze_power_pickup_scene: PackedScene = null

# Semáforo de salida
var countdown_time: float = 3.6
var traffic_light_step: int = -1
var go_hide_timer_started: bool = false
var go_hide_timer: float = 0.0

# Equipo rival (resuelto desde RaceConfig)
var current_team_name: String = "Escudería GT Pro"

var toast_message: String = ""
var toast_timer: float = 0.0
var show_telemetry_panel: bool = false
var show_debug_overlays: bool = false
var _hud_update_timer: float = 0.0

# Referencias a nodos
@onready var track_slot: Node3D = $TrackSlot
@onready var camera_rig: CameraRig3D = $CameraRig3D

# Nodos de Interfaz (HUD de carrera)
@onready var hud_traffic_light: PanelContainer = $CanvasLayer/HUD/TrafficLightPanel
@onready var light_1: ColorRect = $CanvasLayer/HUD/TrafficLightPanel/VBox/LightsHBox/Light1
@onready var light_2: ColorRect = $CanvasLayer/HUD/TrafficLightPanel/VBox/LightsHBox/Light2
@onready var light_3: ColorRect = $CanvasLayer/HUD/TrafficLightPanel/VBox/LightsHBox/Light3
@onready var light_label: Label = $CanvasLayer/HUD/TrafficLightPanel/VBox/CountdownLabel

@onready var hud_results_panel: PanelContainer = $CanvasLayer/HUD/ResultsPanel
@onready var results_title: Label = $CanvasLayer/HUD/ResultsPanel/VBox/TitleLabel
@onready var results_subtitle: Label = $CanvasLayer/HUD/ResultsPanel/VBox/SubtitleLabel
@onready var results_table: RichTextLabel = $CanvasLayer/HUD/ResultsPanel/VBox/Scroll/TableText

@onready var hud_carrera: HudCarrera3D = $CanvasLayer/HUD/HudCarrera
@onready var hud_toast_banner: PanelContainer = $CanvasLayer/HUD/ToastBanner
@onready var hud_toast_label: Label = $CanvasLayer/HUD/ToastBanner/ToastLabel

@onready var hud_telemetry_window: PanelContainer = $CanvasLayer/HUD/TelemetryWindow
@onready var hud_telemetry_text: RichTextLabel = $CanvasLayer/HUD/TelemetryWindow/VBox/Scroll/Text

# Botones de la Pantalla de Resultados
@onready var btn_next_round: Button = $CanvasLayer/HUD/ResultsPanel/VBox/ButtonsHBox/BtnNextRound
@onready var btn_retry_race: Button = $CanvasLayer/HUD/ResultsPanel/VBox/ButtonsHBox/BtnRetryRace
@onready var btn_menu_return: Button = $CanvasLayer/HUD/ResultsPanel/VBox/ButtonsHBox/BtnReturnMenu

var time_scales = [1.0, 2.0, 4.0]
var time_scale_idx = 0

func _ready():
	if race_config == null:
		# Permite abrir Race3D.tscn directamente para depurar.
		race_config = RaceConfig.default_config()

	_apply_config()
	_instantiate_track()
	spawn_race_grid(current_car_count)
	_connect_hud_buttons()
	start_race_countdown()
	var vista := get_viewport()
	if not vista.size_changed.is_connected(_al_redimensionar_vista_banner):
		vista.size_changed.connect(_al_redimensionar_vista_banner)

func _exit_tree():
	# Nunca dejar el reloj acelerado al salir de la carrera.
	Engine.time_scale = 1.0

func _apply_config():
	laps_to_win = race_config.laps_to_win
	max_round_time = race_config.max_round_time
	current_car_count = race_config.car_count
	current_team_name = race_config.team_name
	current_game_mode = GameMode.SPECTATOR_AI if race_config.mode_id == "spectator" else GameMode.CUP_PLAYER

	var vehicle_path := race_config.get_vehicle_scene()
	car_scene = load(vehicle_path) as PackedScene
	if car_scene == null:
		push_error("RaceConfig: no se pudo cargar el vehículo " + vehicle_path)
		car_scene = load("res://scenes/vehicle_body_3d.tscn") as PackedScene

func _instantiate_track():
	var track_path := race_config.get_track_scene()
	var packed := load(track_path) as PackedScene
	if packed == null:
		push_error("RaceConfig: no se pudo cargar el circuito " + track_path)
		return
	track = packed.instantiate() as Track3D
	track_slot.add_child(track)


## Reconstruye las bases de poderes del circuito. Se llama al iniciar cada
## ronda/reintento para que todas las bases vuelvan a estar disponibles.
func _rebuild_power_bases() -> void:
	if power_bases_root == null:
		power_bases_root = Node3D.new()
		power_bases_root.name = "PowerBases"
		add_child(power_bases_root)
	for child in power_bases_root.get_children():
		power_bases_root.remove_child(child)
		child.queue_free()
	if track == null or track.centerline_points.is_empty():
		return
	if _power_pickup_scene == null:
		_power_pickup_scene = load(POWER_PICKUP_SCENE_PATH) as PackedScene
		if _power_pickup_scene == null:
			return
	var total := track.centerline_points.size()
	for i in range(POWER_BASE_PLACEMENTS.size()):
		var placement: Dictionary = POWER_BASE_PLACEMENTS[i]
		var idx := int(total * float(placement["frac"])) % total
		var curr: Vector3 = track.centerline_points[idx]
		var nxt: Vector3 = track.centerline_points[(idx + 1) % total]
		var dir := nxt - curr
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			continue
		dir = dir.normalized()
		var norm := Vector3(-dir.z, 0.0, dir.x)
		var is_freeze_power := i % 2 == 1
		var pickup_scene := _get_power_pickup_scene(is_freeze_power)
		if pickup_scene == null:
			continue
		var pickup := pickup_scene.instantiate() as Node3D
		if pickup == null:
			continue
		pickup.name = "PowerPickup_%d" % (i + 1)
		pickup.add_to_group("power_pickups")
		var allow_ai_pickup := not is_freeze_power
		if pickup.has_method("set_allow_ai_pickup"):
			pickup.call("set_allow_ai_pickup", allow_ai_pickup)
		else:
			pickup.set("allow_ai_pickup", allow_ai_pickup)
		pickup.set("respawn_time", POWER_PICKUP_RESPAWN_TIME)
		power_bases_root.add_child(pickup)
		var pos := track.to_global(curr + norm * float(placement["lane_offset"]))
		pos.y = 0.05
		pickup.global_position = pos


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
		match_state != MatchState.RACING
		or current_game_mode != GameMode.CUP_PLAYER
		or not is_instance_valid(source)
		or not source.is_player
		or not source.is_alive
		or source.is_respawning
		or source.is_ghost
		or duration <= 0.0
		or not cars.has(source)
	):
		return false
	var ordenados := sort_cars_by_race_position(cars)
	var source_index: int = ordenados.find(source)
	if source_index <= 0:
		return false
	var target := ordenados[source_index - 1] as RaceVehicle3D
	if (
		not is_instance_valid(target)
		or not target.is_alive
		or target.is_respawning
		or target.is_ghost
		or target.race_finished
	):
		return false
	return target.apply_temporary_freeze(duration)


func can_expire_power_freeze() -> bool:
	return match_state == MatchState.RACING


func _connect_hud_buttons():
	if btn_next_round and not btn_next_round.pressed.is_connected(advance_to_next_cup_round):
		btn_next_round.pressed.connect(advance_to_next_cup_round)
	if btn_retry_race and not btn_retry_race.pressed.is_connected(retry_current_race):
		btn_retry_race.pressed.connect(retry_current_race)
	if btn_menu_return and not btn_menu_return.pressed.is_connected(request_exit_to_menu):
		btn_menu_return.pressed.connect(request_exit_to_menu)


func _connect_split_screen_result_buttons() -> void:
	if not _hay_pantalla_dividida() or not is_instance_valid(split_screen.resultados):
		return
	var panel_2p := split_screen.resultados
	if (
		is_instance_valid(panel_2p.boton_siguiente_ronda)
		and not panel_2p.boton_siguiente_ronda.pressed.is_connected(advance_to_next_cup_round)
	):
		panel_2p.boton_siguiente_ronda.pressed.connect(advance_to_next_cup_round)
	if (
		is_instance_valid(panel_2p.boton_reintentar)
		and not panel_2p.boton_reintentar.pressed.is_connected(retry_current_race)
	):
		panel_2p.boton_reintentar.pressed.connect(retry_current_race)
	if (
		is_instance_valid(panel_2p.boton_menu)
		and not panel_2p.boton_menu.pressed.is_connected(request_exit_to_menu)
	):
		panel_2p.boton_menu.pressed.connect(request_exit_to_menu)


func toggle_fullscreen():
	var mode = DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		mostrar_banner_inferior("🪟 Modo Ventana activado [F11 para pantalla completa]")
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		mostrar_banner_inferior("🖥️ Pantalla Completa activada [F11 para ventana]")

# -------------------------------------------------------------
# Transiciones de Estados de Carrera
# -------------------------------------------------------------

func request_exit_to_menu():
	if _exiting:
		return
	_exiting = true
	Engine.time_scale = 1.0
	set_process(false)
	exited_to_menu.emit()

func start_race_countdown():
	match_state = MatchState.COUNTDOWN
	hud_results_panel.visible = false
	if _hay_pantalla_dividida():
		split_screen.ocultar_resultados()
	results_title.visible = true
	hud_toast_banner.visible = false
	toast_timer = 0.0
	go_hide_timer_started = false
	go_hide_timer = 0.0

	# Mostrar HUD de carrera y Semáforo
	hud_traffic_light.visible = true

	# Cargar equipo de IA seleccionado y reiniciar en parrilla
	apply_team_weights()
	for car in cars:
		car.laps_to_finish = laps_to_win
	apply_game_mode_to_cars()
	_configure_local_split_screen()
	_rebuild_power_bases()

	# Configurar semáforo y congelar autos
	countdown_time = 3.6
	traffic_light_step = -1
	update_traffic_light_visuals(0)
	freeze_all_cars(true)

	round_timer = 0.0

func _process(delta: float):
	# Temporizador para avisos flotantes (Toast)
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0 and hud_toast_label:
			hud_toast_label.get_parent().visible = false

	# Semáforo de salida
	if match_state == MatchState.COUNTDOWN:
		process_traffic_light(delta)
		return

	# Carrera activa
	if match_state == MatchState.RACING:
		if _hay_pantalla_dividida():
			split_screen.observar_arranque_contador(_algun_jugador_humano_arranco())
		else:
			_update_go_panel_auto_hide(delta)
		round_timer += delta

		# Comprobar fin de carrera (vueltas o destrucción del jugador)
		check_race_finish_conditions()
		if match_state != MatchState.RACING:
			return

		var alive_count = 0
		for car in cars:
			if car.is_alive or car.is_respawning: alive_count += 1

		# Actualizar HUD a 10 Hz (evita recalcular strings y leaderboard cada frame)
		_hud_update_timer += delta
		if _hud_update_timer >= 0.10:
			_hud_update_timer = 0.0
			update_hud()

		if alive_count == 0 or round_timer >= max_round_time:
			show_race_results()

func process_traffic_light(delta: float):
	countdown_time -= delta

	if countdown_time > 2.0:
		if traffic_light_step != 1:
			traffic_light_step = 1
			update_traffic_light_visuals(1)
	elif countdown_time > 1.0:
		if traffic_light_step != 2:
			traffic_light_step = 2
			update_traffic_light_visuals(2)
	elif countdown_time > 0.0:
		if traffic_light_step != 3:
			traffic_light_step = 3
			update_traffic_light_visuals(3)
	else:
		if traffic_light_step != 4:
			traffic_light_step = 4
			update_traffic_light_visuals(4)
			# ¡¡SALIDA / GO!! Descongelar vehículos
			freeze_all_cars(false)
			match_state = MatchState.RACING
			mostrar_banner_inferior("🚦 ¡¡BANDERAZO DE SALIDA!! ¡ACELERA!")

func _update_go_panel_auto_hide(delta: float) -> void:
	if traffic_light_step != 4 or match_state != MatchState.RACING or not hud_traffic_light.visible:
		return

	if not go_hide_timer_started:
		for auto in cars:
			if (
				auto.is_player
				and auto.is_alive
				and absf(auto.speed) > GO_START_SPEED_THRESHOLD
			):
				go_hide_timer_started = true
				break

	if go_hide_timer_started:
		go_hide_timer += delta
		if go_hide_timer >= 3.0:
			hud_traffic_light.visible = false

func update_traffic_light_visuals(step: int):
	if _hay_pantalla_dividida():
		split_screen.actualizar_contador_salida(step)
		return

	var dark_color = Color(0.15, 0.15, 0.15)
	var red_color = Color(1.0, 0.1, 0.1)
	var green_color = Color(0.1, 1.0, 0.2)

	match step:
		0:
			light_1.color = dark_color
			light_2.color = dark_color
			light_3.color = dark_color
			light_label.text = "¡PREPARADOS!"
			light_label.modulate = Color.WHITE
		1:
			light_1.color = red_color
			light_2.color = dark_color
			light_3.color = dark_color
			light_label.text = "3"
			light_label.modulate = red_color
		2:
			light_1.color = red_color
			light_2.color = red_color
			light_3.color = dark_color
			light_label.text = "2"
			light_label.modulate = red_color
		3:
			light_1.color = red_color
			light_2.color = red_color
			light_3.color = red_color
			light_label.text = "1"
			light_label.modulate = red_color
		4:
			light_1.color = green_color
			light_2.color = green_color
			light_3.color = green_color
			light_label.text = "¡¡GO!!"
			light_label.modulate = green_color

func check_race_finish_conditions():
	# En Modo Copa, la carrera sigue mientras el jugador humano siga en pista.
	# Termina si mueren todos los humanos o si todos los humanos cruzan meta.
	if current_game_mode == GameMode.CUP_PLAYER:
		var local_players_alive := false
		var local_players_total := 0
		var local_players_finished := 0
		for car in cars:
			if not car.is_player:
				continue
			local_players_total += 1
			if car.is_alive or car.is_respawning:
				local_players_alive = true
			if car.race_finished:
				local_players_finished += 1
		if not local_players_alive:
			mostrar_banner_inferior("💥 ¡Todos los vehículos humanos han sido destruidos! Fin de la partida.")
			show_race_results()
			return
		if local_players_total > 0 and local_players_finished >= local_players_total:
			show_race_results()
			return

	# Termina cuando todos los coches vivos hayan cruzado la meta.
	var all_alive_finished := true
	var alive_total := 0
	for car in cars:
		if car.is_alive or car.is_respawning:
			alive_total += 1
			if not car.race_finished:
				all_alive_finished = false
				break
	if alive_total > 0 and all_alive_finished:
		show_race_results()
		return
	if alive_total == 0:
		show_race_results()


# Devuelve una copia de la lista ordenada por clasificación real de carrera:
# 1) terminados por finish_time ascendente;
# 2) no terminados por race_progress descendente (vivos antes que DEAD en empate);
# 3) desempate estable por car_id.
func sort_cars_by_race_position(cars_list: Array) -> Array:
	var ordenados: Array = cars_list.duplicate()
	ordenados.sort_custom(_compare_race_position)
	return ordenados


func _compare_race_position(a, b) -> bool:
	var a_finished: bool = a.race_finished
	var b_finished: bool = b.race_finished
	if a_finished != b_finished:
		return a_finished
	if a_finished and b_finished and not is_equal_approx(a.finish_time, b.finish_time):
		return a.finish_time < b.finish_time
	if not is_equal_approx(a.race_progress, b.race_progress):
		return a.race_progress > b.race_progress
	if a.is_alive != b.is_alive:
		return a.is_alive
	return a.car_id < b.car_id

func show_race_results():
	match_state = MatchState.RESULTS
	freeze_all_cars(true)
	hud_results_panel.visible = not _hay_pantalla_dividida()

	# Clasificación real de carrera: orden de llegada y progreso en pista,
	# no fitness (que se reserva para evolución de la IA).
	var sorted_cars: Array = sort_cars_by_race_position(cars)

	var winner = sorted_cars[0]
	var player_car = get_player_car()
	var player_pos = sorted_cars.find(player_car) + 1

	if current_game_mode == GameMode.CUP_PLAYER:
		if player_car and not player_car.is_alive and not player_car.is_respawning:
			results_title.text = "💥 VEHÍCULO DESTRUIDO"
			results_title.modulate = Color(1.0, 0.3, 0.3)
			results_subtitle.text = "Tu energía llegó a cero. La partida ha terminado."
		elif player_pos == 1:
			results_title.text = "🏆 ¡¡VICTORIA ÉPICA!! ¡ERES EL CAMPEÓN!"
			results_title.modulate = Color(1.0, 0.85, 0.2)
			results_subtitle.text = "¡Has derrotado a todas las Redes Neuronales en la Ronda %d!" % cup_round
		elif player_pos in [2, 3]:
			results_title.text = "🥈 ¡PODIO CONSEGUIDO! (Posición %dº)" % player_pos
			results_title.modulate = Color(0.85, 0.88, 0.95)
			results_subtitle.text = "Excelente carrera contra la %s." % current_team_name
		else:
			results_title.text = "🏁 CARRERA FINALIZADA (Posición %dº)" % player_pos
			results_title.modulate = Color(0.9, 0.9, 0.9)
			results_subtitle.text = "Buen esfuerzo en la Ronda %d de la Copa." % cup_round
	else:
		results_title.text = "🏁 GANADOR: %s" % winner.car_name
		results_title.modulate = winner.car_color
		results_subtitle.text = "Mejor red neuronal de la Generación %d." % generation

	# Asignar puntos de Copa (25, 18, 15, 12, 10...)
	var pts_table = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1]
	for i in range(min(sorted_cars.size(), pts_table.size())):
		var cid = sorted_cars[i].car_id
		cup_points[cid] = cup_points.get(cid, 0) + pts_table[i]

	# Tabla de clasificación
	var table_text = "[table=6]"
	table_text += "[cell][b]Pos[/b][/cell][cell][b]Piloto[/b][/cell][cell][b]Vueltas[/b][/cell][cell][b]Vel. Punta[/b][/cell][cell][b]Estado[/b][/cell][cell][b]Puntos[/b][/cell]"

	for i in range(sorted_cars.size()):
		var c = sorted_cars[i]
		var tag = " [color=yellow](TÚ)[/color]" if c.is_player else ""
		var status := ""
		if c.race_finished:
			status = "🏁 %.2fs" % c.finish_time
		elif not c.is_alive:
			status = "[color=red]DEAD[/color]"
		else:
			status = "%.0f%% HP" % c.health
		var pts = cup_points.get(c.car_id, 0)
		table_text += "[cell]%dº[/cell][cell]%s%s[/cell][cell]%d[/cell][cell]%.0f km/h[/cell][cell]%s[/cell][cell]%d pts[/cell]" % [
			i + 1, c.car_name, tag, c.current_lap, c.top_speed_kmh, status, pts
		]
	table_text += "[/table]"
	results_table.text = table_text

	var titulo_resultados := results_title.text
	if current_game_mode == GameMode.CUP_PLAYER and player_car and not player_car.is_alive and not player_car.is_respawning:
		titulo_resultados += " — ¡Todos los vehículos humanos han sido destruidos! Fin de la partida."
	results_title.visible = false
	mostrar_banner_inferior(titulo_resultados)
	toast_timer = 0.0
	if _hay_pantalla_dividida():
		split_screen.presentar_resultados(
			results_title.text,
			results_subtitle.text,
			results_title.modulate,
			sorted_cars,
			laps_to_win,
			cup_points
		)

func advance_to_next_cup_round():
	cup_round += 1
	generation += 1

	# Selección Elitista Óptima en O(k log N) con Max-Heap
	var num_elites = max(2, int(cars.size() * 0.25))
	var elite_heap = MaxHeap.new()
	for car in cars:
		elite_heap.push(car, car.fitness)
	var elite_cars: Array = elite_heap.get_top_k(num_elites)

	var new_brains: Array[GodotBrain] = []
	for i in range(num_elites):
		var elite = GodotBrain.new()
		elite.set_weights(elite_cars[i].brain.get_weights())
		new_brains.append(elite)

	while new_brains.size() < cars.size():
		var pA = new_brains[randi() % num_elites]
		var pB = new_brains[randi() % num_elites]
		var child = pA.crossover(pB)
		child.mutate(0.10, 0.20)
		new_brains.append(child)

	var grid_transforms = track.get_starting_grid_transforms(cars.size())
	for i in range(cars.size()):
		cars[i].brain = new_brains[i]
		cars[i].reset_car(_body_spawn_transform(grid_transforms[i]))

	start_race_countdown()
	mostrar_banner_inferior("¡Avanzando a la Ronda %d de la Copa!" % cup_round)

func retry_current_race():
	var grid_transforms = track.get_starting_grid_transforms(cars.size())
	for i in range(cars.size()):
		cars[i].reset_car(_body_spawn_transform(grid_transforms[i]))
	start_race_countdown()

# -------------------------------------------------------------
# Gestión de Autos y Modos
# -------------------------------------------------------------

func _reserved_player_colors() -> Array[Color]:
	var reserved: Array[Color] = []
	if race_config == null or current_game_mode != GameMode.CUP_PLAYER:
		return reserved
	reserved.append(race_config.get_player_color(0))
	if race_config.local_player_count >= 2:
		reserved.append(race_config.get_player_color(1))
	return reserved

func _apply_ai_colors() -> void:
	var palette := ColorCatalog.shuffled_ai_palette(_reserved_player_colors())
	if palette.is_empty():
		palette = [Color(0.85, 0.85, 0.85)]
	var ai_index := 0
	for car in cars:
		if car.is_player:
			continue
		car.set_car_color(palette[ai_index % palette.size()])
		ai_index += 1

func apply_game_mode_to_cars():
	if cars.is_empty():
		return

	for car in cars:
		car.is_player = false
		car.manual_control_slot = -1

	if current_game_mode == GameMode.CUP_PLAYER:
		cars[0].is_player = true
		cars[0].car_name = "TÚ (Jugador 1)"
		cars[0].manual_control_slot = 0
		cars[0].set_car_color(race_config.get_player_color(0))
		cars[0]._sync_sensor_rays_enabled()
		cars[0].update_label(true)
		if race_config.local_player_count >= 2 and cars.size() > 1:
			cars[1].is_player = true
			cars[1].car_name = "TÚ (Jugador 2)"
			cars[1].manual_control_slot = 1
			cars[1].set_car_color(race_config.get_player_color(1))
			cars[1]._sync_sensor_rays_enabled()
			cars[1].update_label(true)
		focused_car_idx = 0
		camera_rig.current_mode = CameraRig3D.CameraMode.CHASE_CAM
		camera_rig.is_player_driving = true
		camera_rig.focus_on_car(cars[0], true)
	else:
		for i in range(cars.size()):
			if cars[i].car_name.begins_with("TÚ"):
				cars[i].car_name = "Auto #%d (IA)" % (i + 1)
			cars[i]._sync_sensor_rays_enabled()
			cars[i].update_label(true)
		camera_rig.current_mode = CameraRig3D.CameraMode.OVERVIEW_ISOMETRIC
		camera_rig.is_player_driving = false
		camera_rig.focus_on_car(cars[focused_car_idx])

	_apply_ai_colors()

func _configure_local_split_screen():
	if current_game_mode != GameMode.CUP_PLAYER or race_config.local_player_count < 2:
		if is_instance_valid(split_screen):
			split_screen.disable()
		hud_carrera.visible = true
		hud_traffic_light.visible = true
		update_hud()
		return
	if split_screen == null:
		split_screen = SPLIT_SCREEN_SCRIPT.new()
		split_screen.name = "SplitScreenManager3D"
		add_child(split_screen)
	split_screen.configure([cars[0], cars[1]], get_viewport())
	_connect_split_screen_result_buttons()
	hud_carrera.visible = false
	hud_traffic_light.visible = false
	hud_toast_banner.visible = false
	split_screen.ocultar_resultados()
	update_hud()


func _hay_pantalla_dividida() -> bool:
	return is_instance_valid(split_screen) and split_screen.enabled


func _algun_jugador_humano_arranco() -> bool:
	for auto in cars:
		if (
			is_instance_valid(auto)
			and auto.is_player
			and auto.is_alive
			and absf(auto.speed) > GO_START_SPEED_THRESHOLD
		):
			return true
	return false


func freeze_all_cars(freeze: bool):
	for car in cars:
		if freeze:
			car.speed = 0.0
			car.velocity = Vector3.ZERO
		car.is_frozen = freeze

func apply_team_weights():
	if race_config == null:
		return

	var file_path := race_config.team_path

	if file_path != "" and FileAccess.file_exists(file_path):
		var file = FileAccess.open(file_path, FileAccess.READ)
		var text = file.get_as_text()
		file.close()

		var data = JSON.parse_string(text)
		if data and data.has("cars"):
			var car_list = data["cars"]
			for i in range(min(cars.size(), car_list.size())):
				var c_data = car_list[i]
				var w_array: Array = c_data.get("weights", [])
				var packed_w = PackedFloat32Array()
				for w in w_array:
					packed_w.append(float(w))
				cars[i].brain.set_weights(packed_w)
				if not cars[i].is_player and c_data.has("name"):
					cars[i].car_name = c_data["name"]
	else:
		# Generar en caliente según tier
		var tier = race_config.team_tier
		for car in cars:
			if tier == 0:
				car.brain.randomize(-1.0, 1.0)
			elif tier == 1:
				car.brain.initialize_heuristic()
				car.brain.mutate(0.08, 0.12)
			elif tier == 2:
				car.brain.initialize_heuristic()
				car.brain.mutate(0.03, 0.06)

	var grid_transforms = track.get_starting_grid_transforms(cars.size())
	for i in range(cars.size()):
		cars[i].reset_car(_body_spawn_transform(grid_transforms[i]))

func spawn_race_grid(count: int):
	for car in cars:
		car.queue_free()
	cars.clear()

	if track == null or car_scene == null:
		push_error("No se puede crear la parrilla: falta circuito o vehículo.")
		return

	var grid_transforms = track.get_starting_grid_transforms(count)
	var initial_ai_palette := ColorCatalog.shuffled_ai_palette(_reserved_player_colors())
	if initial_ai_palette.is_empty():
		initial_ai_palette = [Color.WHITE]

	for i in range(count):
		var car = car_scene.instantiate() as RaceVehicle3D
		if car == null:
			push_error("No se pudo crear un RaceVehicle3D desde la escena configurada.")
			return
		car.remove_embedded_camera()
		add_child(car)
		car.track_ref = track
		car.laps_to_finish = laps_to_win
		car.car_id = i + 1
		car.car_name = "Auto #%d" % (i + 1)
		car.set_car_color(initial_ai_palette[i % initial_ai_palette.size()])

		car.brain = GodotBrain.new()
		car.brain.initialize_heuristic()

		car.reset_car(_body_spawn_transform(grid_transforms[i]))
		car.set_debug_rays_visible(show_debug_overlays)
		cars.append(car)
		cup_points[car.car_id] = 0

	focused_car_idx = 0
	update_camera_target()

func get_player_car() -> RaceVehicle3D:
	for c in cars:
		if c.is_player: return c
	return null

func get_focused_car() -> RaceVehicle3D:
	if focused_car_idx >= 0 and focused_car_idx < cars.size():
		return cars[focused_car_idx]
	return null

func _body_spawn_transform(car_transform: Transform3D) -> Transform3D:
	var body_transform := car_transform
	body_transform.basis = Basis(Vector3.UP, PI) * body_transform.basis
	return body_transform


## Calcula y entrega al vehículo una posición segura en pista para reaparecer:
## unos metros detrás del último checkpoint superado, mirando hacia delante.
func get_respawn_transform(car: Node3D) -> Transform3D:
	if track == null or track.checkpoints.is_empty():
		return car.global_transform if car != null else Transform3D.IDENTITY
	var index := 0
	if car != null and car.get("current_checkpoint") != null:
		index = clampi(int(car.current_checkpoint), 0, track.checkpoints.size() - 1)
	var forward := Vector3.FORWARD
	if index < track.checkpoint_tangents.size():
		forward = track.checkpoint_tangents[index]
	forward.y = 0.0
	if forward.length_squared() < 0.000001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var spawn_position := track.checkpoints[index] - forward * 5.0
	spawn_position.y = 0.25
	return _facing_transform_for_vehicle(car, spawn_position, forward)


func _facing_transform_for_vehicle(car: Node, position: Vector3, forward: Vector3) -> Transform3D:
	# RaceVehicle3D tiene el frente en +Z; Car3D lo tiene en -Z.
	var z_axis := forward if car is RaceVehicle3D else -forward
	var x_axis := Vector3.UP.cross(z_axis)
	if x_axis.length_squared() < 0.000001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	return Transform3D(Basis(x_axis, Vector3.UP, z_axis), position)

func cycle_focused_car(direction: int):
	if cars.is_empty(): return
	focused_car_idx = (focused_car_idx + direction + cars.size()) % cars.size()
	update_camera_target()
	update_hud()

func update_camera_target():
	var car = get_focused_car()
	if car and camera_rig:
		camera_rig.focus_on_car(car)

# -------------------------------------------------------------
# Guardado de Generaciones y Reinicio Completo
# -------------------------------------------------------------

func save_current_generation():
	var dir_path = "user://saved_teams"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))

	var time_dict = Time.get_datetime_dict_from_system()
	var filename = "Equipo_Gen%d_%02d%02d_%02d%02d.json" % [
		generation, time_dict["month"], time_dict["day"], time_dict["hour"], time_dict["minute"]
	]
	var full_path = dir_path + "/" + filename

	var team_data = {
		"team_name": "Generación %d (Ronda %d)" % [generation, cup_round],
		"generation": generation,
		"cup_round": cup_round,
		"car_count": cars.size(),
		"date": Time.get_datetime_string_from_system(),
		"cars": []
	}

	for car in cars:
		var weights_array = []
		for w in car.brain.get_weights():
			weights_array.append(w)

		team_data["cars"].append({
			"car_id": car.car_id,
			"name": car.car_name,
			"top_speed": car.top_speed_kmh,
			"best_lap": car.best_lap_time,
			"training_level": car.training_level,
			"fitness": car.fitness,
			"weights": weights_array
		})

	var json_text = JSON.stringify(team_data, "\t")
	var file = FileAccess.open(full_path, FileAccess.WRITE)
	if file:
		file.store_string(json_text)
		file.close()
		# El menú relee el catálogo al recrearse, así que el equipo aparecerá allí.
		mostrar_banner_inferior("💾 ¡Generación guardada con éxito!: %s" % filename)
	else:
		mostrar_banner_inferior("❌ Error al guardar el archivo.")

func reset_entire_simulation():
	round_timer = 0.0
	cup_round = 1
	generation = 1
	cup_points.clear()

	var grid_transforms = track.get_starting_grid_transforms(cars.size())
	for i in range(cars.size()):
		cars[i].reset_car(_body_spawn_transform(grid_transforms[i]))
		cup_points[cars[i].car_id] = 0

	apply_team_weights()
	apply_game_mode_to_cars()
	start_race_countdown()
	mostrar_banner_inferior("🔄 ¡SIMULACIÓN REINICIADA! (Ronda 1, Gen 1, Puntos a 0)")

# -------------------------------------------------------------
# HUD y Atajos de Teclado
# -------------------------------------------------------------

func _unhandled_input(event: InputEvent):
	if not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return

	var key = (event as InputEventKey).keycode
	if key == KEY_H:
		var control_enfocado := get_viewport().gui_get_focus_owner()
		if control_enfocado is LineEdit or control_enfocado is TextEdit:
			return
		if split_screen and split_screen.enabled:
			split_screen.alternar_leyendas()
		elif hud_carrera:
			hud_carrera.alternar_leyenda()
		return

	# Escape: Abandonar la carrera y volver al menú
	if key == KEY_ESCAPE:
		request_exit_to_menu()
		return

	# F11: Pantalla completa / Ventana
	elif key == KEY_F11:
		toggle_fullscreen()

	# F3: Visualizar u ocultar las divisiones del Árbol Espacial (SpatialTree3D) y sensores de los autos
	elif key == KEY_F3:
		if track:
			show_debug_overlays = track.toggle_spatial_tree_debug()
			for car in cars:
				car.set_debug_rays_visible(show_debug_overlays)
			mostrar_banner_inferior("🔲 Divisiones 3D y Sensores: " + ("ACTIVADOS (Cuadrantes + Rayos de sensores)" if show_debug_overlays else "DESACTIVADAS") + " [Tecla F3]")

	# TAB: Alternar entre MODO JUGADOR y ESPECTADOR
	if key == KEY_TAB:
		if current_game_mode == GameMode.CUP_PLAYER:
			current_game_mode = GameMode.SPECTATOR_AI
		else:
			current_game_mode = GameMode.CUP_PLAYER
		apply_game_mode_to_cars()
		update_hud()

	# F5 o Shift + R: Reiniciar todo desde cero
	elif key == KEY_F5 or (key == KEY_R and event.shift_pressed):
		reset_entire_simulation()

	# F6: Forzar siguiente carrera / Fin de ronda (R queda para reaparecer)
	elif key == KEY_F6 and match_state == MatchState.RACING:
		show_race_results()

	# G: Guardar generación
	elif key == KEY_G:
		save_current_generation()

	# I: Telemetría detallada
	elif key == KEY_I:
		toggle_telemetry_window()

	# C: Cambiar auto enfocado
	elif key == KEY_C:
		if event.shift_pressed:
			cycle_focused_car(-1)
		else:
			cycle_focused_car(1)

	# V: Alternar perspectiva de cámara
	elif key == KEY_V:
		camera_rig.cycle_camera_mode()
		update_hud()

	# T: Velocidad de simulación (Espacio queda reservado al poder del Jugador 1)
	elif key == KEY_T:
		time_scale_idx = (time_scale_idx + 1) % time_scales.size()
		Engine.time_scale = time_scales[time_scale_idx]
		update_hud()

func toggle_telemetry_window():
	show_telemetry_panel = not show_telemetry_panel
	if hud_telemetry_window:
		hud_telemetry_window.visible = show_telemetry_panel
		if show_telemetry_panel:
			update_telemetry_panel()

func update_telemetry_panel():
	if not hud_telemetry_text: return
	var text = "[b]📊 TELEMETRÍA Y NIVEL DE ENTRENAMIENTO:[/b]\n"
	text += "Ronda: %d | Gen: %d | Equipo rival: [color=yellow]%s[/color]\n\n" % [cup_round, generation, current_team_name]
	text += "[table=7]"
	text += "[cell][b]Auto[/b][/cell][cell][b]Nivel[/b][/cell][cell][b]Vel. Punta[/b][/cell][cell][b]Vueltas[/b][/cell][cell][b]Mejor Vuelta[/b][/cell][cell][b]Salud[/b][/cell][cell][b]Puntos[/b][/cell]"

	# Clasificación real de carrera (orden de llegada y progreso en pista)
	var sorted: Array = sort_cars_by_race_position(cars)

	for c in sorted:
		var name_str = c.car_name + (" (TÚ)" if c.is_player else "")
		var level_str = "⭐ Nv.%d" % c.training_level
		var speed_str = "%.0f km/h" % c.top_speed_kmh
		var laps_str = "%d/%d" % [c.current_lap, laps_to_win]
		var lap_time_str = ("%.2fs" % c.best_lap_time) if c.best_lap_time < 900.0 else "--"
		var hp_str = ("%.0f%%" % c.health) if c.is_alive else "[color=red]DEAD[/color]"
		var pts_str = "%d pts" % cup_points.get(c.car_id, 0)
		text += "[cell]%s[/cell][cell]%s[/cell][cell]%s[/cell][cell]%s[/cell][cell]%s[/cell][cell]%s[/cell][cell]%s[/cell]" % [
			name_str, level_str, speed_str, laps_str, lap_time_str, hp_str, pts_str
		]
	text += "[/table]\n"

	# Estadísticas de Estructuras de Datos Avanzadas (Programación 3 - Kerwin Quintero)
	if track and track.spatial_tree:
		var metrics = track.spatial_tree.get_metrics_summary()
		text += "\n[b]🌳 ESTRUCTURAS DE DATOS Y OPTIMIZACIÓN (Programación 3):[/b]\n"
		text += "• [color=cyan]SpatialTree3D[/color]: Nodos=%d | Consultas=%d | Ramas podadas=%d [O(log N)]\n" % [
			metrics["total_nodes"], metrics["total_queries"], metrics["pruned_branches"]
		]
		text += "• [color=green]Max-Heap[/color]: Montículo binario activo para selección de élite [O(k log N)]\n"
		text += "• [color=yellow]Sensores Optimizados[/color]: Evaluación por distancia al cuadrado (d²) sin sqrt redundante\n"

	text += "\n[color=gray]Pulsa [I] para cerrar.[/color]"
	hud_telemetry_text.text = text

func mostrar_banner_inferior(mensaje: String) -> void:
	if _hay_pantalla_dividida():
		split_screen.mostrar_anuncio_global(mensaje, match_state == MatchState.RESULTS)
		return

	toast_message = mensaje
	toast_timer = 4.0
	if not is_instance_valid(hud_toast_banner) or not is_instance_valid(hud_toast_label):
		push_error("No se pudo mostrar el aviso inferior: faltan nodos del HUD.")
		return

	_distribuir_banner_inferior()


func _distribuir_banner_inferior() -> void:
	if not is_instance_valid(hud_toast_banner) or not is_instance_valid(hud_toast_label):
		return

	var ancho_pantalla := get_viewport().get_visible_rect().size.x
	var borde_izquierdo := 16.0
	var borde_derecho := ancho_pantalla - 16.0
	var centro_x := ancho_pantalla * 0.5

	if split_screen and split_screen.enabled and split_screen._huds.size() >= 2:
		var hud_izquierdo := split_screen._huds[0]
		var hud_derecho := split_screen._huds[1]
		if is_instance_valid(hud_izquierdo) and is_instance_valid(hud_derecho):
			borde_izquierdo = hud_izquierdo.panel_estado.get_global_rect().end.x + 16.0
			borde_derecho = hud_derecho.panel_estado.get_global_rect().position.x - 16.0
			centro_x = (borde_izquierdo + borde_derecho) * 0.5
	elif is_instance_valid(hud_carrera) and is_instance_valid(hud_carrera.panel_estado):
		borde_izquierdo = hud_carrera.panel_estado.get_global_rect().end.x + 16.0

	DISTRIBUCION_BANNER_INFERIOR.configurar(
		hud_toast_banner,
		hud_toast_label,
		toast_message,
		borde_izquierdo,
		borde_derecho,
		centro_x
	)

func _al_redimensionar_vista_banner() -> void:
	if is_instance_valid(hud_toast_banner) and hud_toast_banner.visible:
		call_deferred("_distribuir_banner_inferior")

func update_hud():
	var autos_ordenados: Array[String] = []
	var autos_clasificados: Array = sort_cars_by_race_position(cars)
	for indice in range(autos_clasificados.size()):
		var auto: RaceVehicle3D = autos_clasificados[indice]
		var estado := "🏁 %.2fs" % auto.finish_time if auto.race_finished else (
			"DEAD" if not auto.is_alive else "%.0f%% HP" % auto.health
		)
		autos_ordenados.append("%dº Auto #%d (%s)" % [
			indice + 1,
			auto.car_id,
			estado,
		])

	var auto_enfocado := get_focused_car()
	if hud_carrera and auto_enfocado:
		hud_carrera.actualizar_datos(auto_enfocado, laps_to_win, current_team_name, autos_ordenados)
	if split_screen and split_screen.enabled:
		split_screen.actualizar_huds(laps_to_win, current_team_name, autos_ordenados)

	if show_telemetry_panel:
		update_telemetry_panel()
