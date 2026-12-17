extends Node

# Estado de sesión compartido entre el menú y la carrera.
# Autoload: no contiene nodos de juego ni lógica de carrera.

var last_config: RaceConfig = null

# Copia defensiva para reutilizar la última configuración en el menú.
func store_config(config: RaceConfig) -> void:
	if config == null:
		return
	var copy := RaceConfig.new()
	copy.mode_id = config.mode_id
	copy.circuit_id = config.circuit_id
	copy.vehicle_id = config.vehicle_id
	copy.team_index = config.team_index
	copy.team_name = config.team_name
	copy.team_path = config.team_path
	copy.team_tier = config.team_tier
	copy.laps_to_win = config.laps_to_win
	copy.max_round_time = config.max_round_time
	copy.car_count = config.car_count
	copy.local_player_count = config.local_player_count
	copy.player1_color = config.player1_color
	copy.player2_color = config.player2_color
	last_config = copy
