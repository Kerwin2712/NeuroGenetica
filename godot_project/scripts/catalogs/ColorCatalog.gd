class_name ColorCatalog

# Catálogo editable de colores para vehículos.
# PLAYER_COLORS alimenta los selectores del menú y la paleta de las IAs es
# independiente: los rivales nunca usan los colores reservados por los jugadores.

const DEFAULT_PLAYER_COLOR_ID := "rojo"
const DEFAULT_PLAYER_2_COLOR_ID := "azul"

const PLAYER_COLORS := [
	{"id": "rojo", "name": "Rojo", "color": Color(0.90, 0.16, 0.16)},
	{"id": "azul", "name": "Azul", "color": Color(0.16, 0.45, 0.95)},
	{"id": "verde", "name": "Verde", "color": Color(0.20, 0.80, 0.30)},
	{"id": "amarillo", "name": "Naranja", "color": Color(0.98, 1.0, 0.0, 1.0)},
	{"id": "morado", "name": "Morado", "color": Color(0.62, 0.22, 0.88)},
	{"id": "turquesa", "name": "Turquesa", "color": Color(0.199, 0.932, 0.932, 1.0)},
	{"id": "rosa", "name": "Rosa", "color": Color(0.98, 0.35, 0.65)},
	{"id": "negro", "name": "Negro", "color": Color(0.12, 0.12, 0.14)}
]

const AI_COLORS := [
	{"id": "ia_celeste", "name": "Celeste IA", "color": Color(0.25, 0.65, 1.00)},
	{"id": "ia_lima", "name": "Lima IA", "color": Color(0.55, 0.90, 0.20)},
	{"id": "ia_ambar", "name": "Ámbar IA", "color": Color(1.00, 0.62, 0.12)},
	{"id": "ia_violeta", "name": "Violeta IA", "color": Color(0.72, 0.32, 0.95)},
	{"id": "ia_turquesa", "name": "Turquesa IA", "color": Color(0.12, 0.88, 0.88)},
	{"id": "ia_coral", "name": "Coral IA", "color": Color(1.00, 0.36, 0.42)},
	{"id": "ia_menta", "name": "Menta IA", "color": Color(0.38, 0.92, 0.68)},
	{"id": "ia_arena", "name": "Arena IA", "color": Color(0.86, 0.78, 0.48)}
]


static func all_player_colors() -> Array:
	return PLAYER_COLORS.duplicate(true)


static func find_player_color(id: String) -> Dictionary:
	for entry in PLAYER_COLORS:
		if String(entry["id"]) == id:
			return entry.duplicate(true)
	return {}


static func player_color_at(index: int) -> Color:
	if PLAYER_COLORS.is_empty():
		return Color.WHITE
	return PLAYER_COLORS[posmod(index, PLAYER_COLORS.size())]["color"]


static func default_player_index() -> int:
	return maxi(0, index_of_player_color_id(DEFAULT_PLAYER_COLOR_ID))


static func default_player_2_index() -> int:
	return maxi(0, index_of_player_color_id(DEFAULT_PLAYER_2_COLOR_ID))


static func default_player_color() -> Color:
	return player_color_at(default_player_index())


static func default_player_2_color() -> Color:
	return player_color_at(default_player_2_index())


static func index_of_player_color_id(id: String) -> int:
	for i in range(PLAYER_COLORS.size()):
		if String(PLAYER_COLORS[i]["id"]) == id:
			return i
	return -1


static func index_of_player_color(color: Color) -> int:
	for i in range(PLAYER_COLORS.size()):
		if colors_match(PLAYER_COLORS[i]["color"], color):
			return i
	return -1


static func colors_match(a: Color, b: Color) -> bool:
	return a.is_equal_approx(b)


static func ai_palette(reserved_colors: Array[Color] = []) -> Array[Color]:
	var palette: Array[Color] = []
	for entry in AI_COLORS:
		var color: Color = entry["color"]
		var blocked := false
		for reserved in reserved_colors:
			if colors_match(color, reserved):
				blocked = true
				break
		if not blocked:
			palette.append(color)

	# Si el usuario reservó toda la paleta IA, se conserva la paleta completa
	# para no dejar a los rivales sin color.
	if palette.is_empty():
		for entry in AI_COLORS:
			palette.append(entry["color"])
	return palette


static func shuffled_ai_palette(reserved_colors: Array[Color] = []) -> Array[Color]:
	var palette := ai_palette(reserved_colors)
	palette.shuffle()
	return palette


static func is_ai_color(color: Color) -> bool:
	for entry in AI_COLORS:
		if colors_match(entry["color"], color):
			return true
	return false
