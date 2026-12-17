class_name RaceConfig
extends Resource

# Descripción completa de una partida, construida por el menú y consumida por
# la escena de carrera. No instancia nada por sí misma: solo guarda datos y
# resuelve rutas de recursos a través de los catálogos.

@export var mode_id: String = "cup"
@export var circuit_id: String = "classic"
@export var vehicle_id: String = "gt_standard"

# Escudería rival. Se guardan los datos ya resueltos para no depender del
# catálogo dentro de la carrera (los índices cambian si se guardan equipos).
@export var team_index: int = 1
@export var team_name: String = ""
@export var team_path: String = ""
@export var team_tier: int = 1

@export var laps_to_win: int = 2
@export var max_round_time: float = 90.0
@export var car_count: int = 10
@export_range(1, 2, 1) var local_player_count: int = 1

# Colores elegidos por los jugadores en el menú. El valor por defecto es el
# Rojo del catálogo para el jugador 1 y el Azul para el jugador 2.
@export var player1_color: Color = ColorCatalog.default_player_color()
@export var player2_color: Color = ColorCatalog.default_player_2_color()

func get_player_color(slot: int) -> Color:
	return player1_color if slot <= 0 else player2_color

func set_player_color(slot: int, color: Color) -> void:
	if slot <= 0:
		player1_color = color
	else:
		player2_color = color

func get_track_scene() -> String:
	return TrackCatalog.get_scene_path(circuit_id)

func get_vehicle_scene() -> String:
	return VehicleCatalog.get_scene_path(vehicle_id)

func requires_circuit() -> bool:
	return "circuit" in ModeCatalog.get_steps(mode_id)

func requires_vehicle() -> bool:
	return "vehicle" in ModeCatalog.get_steps(mode_id)

func validate() -> Array[String]:
	var errors: Array[String] = []

	var mode := ModeCatalog.find_mode(mode_id)
	if mode.is_empty():
		errors.append("modalidad desconocida (%s)" % mode_id)
	elif not bool(mode.get("available", false)):
		errors.append("modalidad no disponible todavía (%s)" % mode_id)

	if requires_circuit():
		if not TrackCatalog.exists(circuit_id):
			errors.append("circuito desconocido (%s)" % circuit_id)
		elif get_track_scene() == "":
			errors.append("el circuito no define escena")

	if requires_vehicle():
		if not VehicleCatalog.exists(vehicle_id):
			errors.append("vehículo desconocido (%s)" % vehicle_id)
		elif get_vehicle_scene() == "":
			errors.append("el vehículo no define escena")

	if team_path != "":
		if not FileAccess.file_exists(team_path):
			errors.append("no se encuentra la escudería: %s" % team_path)
	elif team_tier < 0 or team_tier > 3:
		errors.append("escudería sin archivo y con tier inválido")
	elif team_name == "":
		errors.append("escudería sin nombre")

	if car_count < 2 or car_count > 10:
		errors.append("cantidad de coches fuera de rango (2-10)")
	if laps_to_win < 1 or laps_to_win > 20:
		errors.append("vueltas fuera de rango (1-20)")
	if max_round_time < 30.0 or max_round_time > 600.0:
		errors.append("tiempo máximo fuera de rango (30-600 s)")
	if local_player_count < 1 or local_player_count > 2:
		errors.append("cantidad de jugadores locales fuera de rango (1-2)")

	return errors

static func default_config() -> RaceConfig:
	var config := RaceConfig.new()
	config.mode_id = "cup"
	config.circuit_id = "classic"
	config.vehicle_id = "gt_standard"

	var teams := TeamCatalog.all()
	var index := TeamCatalog.default_index()
	index = clampi(index, 0, max(0, teams.size() - 1))
	if not teams.is_empty():
		var team: Dictionary = teams[index]
		config.team_index = index
		config.team_name = String(team.get("name", "Escudería IA"))
		config.team_path = String(team.get("path", ""))
		config.team_tier = int(team.get("tier", 1))

	return config
