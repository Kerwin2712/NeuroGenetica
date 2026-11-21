class_name TrackCatalog

# Catálogo de circuitos. Cada entrada identifica la escena que se instanciará
# únicamente al comenzar la partida (nunca al arrancar el juego).
# Por ahora solo existe el circuito procedural original.

const TRACKS := [
	{
		"id": "classic",
		"name": "Circuito Clásico",
		"description": "Trazado procedural original generado al iniciar la carrera.",
		"scene": "res://scenes/tracks/ClassicTrack.tscn"
	}
]

static func all() -> Array:
	return TRACKS.duplicate(true)

static func find_track(id: String) -> Dictionary:
	for track in TRACKS:
		if String(track["id"]) == id:
			return track.duplicate(true)
	return {}

static func exists(id: String) -> bool:
	return not find_track(id).is_empty()

static func get_scene_path(id: String) -> String:
	var track := find_track(id)
	if track.is_empty():
		return ""
	return String(track.get("scene", ""))
