class_name ModeCatalog

# Catálogo de modalidades de juego.
# "steps" declara qué selecciones necesita cada modalidad antes de iniciar.
# Las modalidades no implementadas permanecen visibles con available=false.

const MODES := [
	{
		"id": "cup",
		"name": "🏆 Modo Copa",
		"description": "Tú conduces contra 9 redes neuronales. Puntos por ronda y evolución entre rondas.",
		"available": true,
		"steps": ["circuit", "vehicle", "team", "options"],
		"player_colors": true
	},
	{
		"id": "spectator",
		"name": "👁️ Modo Espectador IA",
		"description": "Carrera entre diez redes neuronales con cámara libre. Sin coche de jugador.",
		"available": true,
		"steps": ["circuit", "team", "options"]
	},
	{
		"id": "endless",
		"name": "🛣️ Supervivencia Autopista",
		"description": "Autopista infinita con obstáculos, reductores y tráfico controlado por redes neuronales. La velocidad sube progresivamente.",
		"available": true,
		"steps": ["vehicle", "team", "players"],
		"player_colors": true
	},
	{
		"id": "duel",
		"name": "🏁 Carrera Rápida 1v1",
		"description": "Duelo directo jugador contra una red neuronal. Todavía no implementada.",
		"available": false,
		"steps": ["circuit", "vehicle", "team", "options"],
		"player_colors": true
	}
]

static func all() -> Array:
	return MODES.duplicate(true)

static func find_mode(id: String) -> Dictionary:
	for mode in MODES:
		if String(mode["id"]) == id:
			return mode.duplicate(true)
	return {}

static func is_available(id: String) -> bool:
	var mode := find_mode(id)
	return not mode.is_empty() and bool(mode.get("available", false))

static func get_steps(id: String) -> Array:
	var mode := find_mode(id)
	if mode.is_empty():
		return []
	return mode.get("steps", [])
