class_name TeamCatalog

# Catálogo de escuderías rivales: equipos de fábrica + equipos guardados por
# el usuario. Se comparte entre el menú (para listar) y la carrera (para
# resolver la ruta de los pesos). No contiene lógica de carrera.

const DEFAULT_TEAMS := [
	{"name": "🔰 Fácil — Escudería Novatos", "path": "res://saved_teams/Escuderia_Novatos.json", "tier": 0},
	{"name": "🏎️ Media — Escudería GT Pro", "path": "res://saved_teams/Escuderia_GT_Pro.json", "tier": 1},
	{"name": "👑 Difícil — Escudería Élite", "path": "res://saved_teams/Escuderia_Elite_Leyendas.json", "tier": 2},
	{"name": "🔥 Extremo — Escudería Maestros IA", "path": "res://saved_teams/Escuderia_Maestros_IA.json", "tier": 3}
]

static func all() -> Array:
	var teams: Array = []

	for item in DEFAULT_TEAMS:
		if FileAccess.file_exists(String(item["path"])):
			teams.append(item.duplicate(true))
		else:
			# Sin archivo: la carrera generará cerebros según el tier.
			teams.append({"name": item["name"], "path": "", "tier": item["tier"]})

	var user_dir := "user://saved_teams"
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(user_dir)):
		var dir := DirAccess.open(user_dir)
		if dir:
			dir.list_dir_begin()
			var file_name := dir.get_next()
			while file_name != "":
				if not dir.current_is_dir() and file_name.ends_with(".json"):
					teams.append({
						"name": "📂 Guardado: " + file_name.get_basename(),
						"path": user_dir + "/" + file_name,
						"tier": 3
					})
				file_name = dir.get_next()
			dir.list_dir_end()

	return teams

static func default_index() -> int:
	# Por defecto: Escudería GT Pro (índice 1 en los equipos de fábrica).
	return 1 if DEFAULT_TEAMS.size() > 1 else 0
