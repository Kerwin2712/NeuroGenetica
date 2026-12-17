extends SceneTree

# Verifica la personalización de color del jugador:
# - catálogo independiente de colores de jugador e IA,
# - selector visible en Copa y Autopista, con P2 sólo al elegir 2 jugadores,
# - persistencia de los colores en RaceConfig/GameSession y aplicación real
#   sobre los vehículos de Copa y Autopista,
# - paleta de IA exclusiva para los rivales.

var all_ok := true
var app: Node = null
var router = null


func _initialize() -> void:
	print("COLOR_PERSONALIZACION_BEGIN")
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _run() -> void:
	_test_catalog()
	_test_race_config()
	await _test_menu_y_carreras()

	if is_instance_valid(app):
		app.queue_free()
	await process_frame

	print("COLOR_PERSONALIZACION_RESULT=", all_ok)
	print("COLOR_PERSONALIZACION_END")
	quit(0 if all_ok else 1)


func _test_catalog() -> void:
	print("-- Catálogo de colores --")
	var default_entry := ColorCatalog.find_player_color(ColorCatalog.DEFAULT_PLAYER_COLOR_ID)
	_check(String(default_entry.get("id", "")) == "rojo", "El color por defecto del jugador 1 es Rojo")
	_check(
		ColorCatalog.default_player_color().is_equal_approx(ColorCatalog.player_color_at(0)),
		"El índice por defecto apunta al Rojo del catálogo"
	)
	_check(ColorCatalog.all_player_colors().size() >= 8, "El catálogo de jugador ofrece varios colores")

	var ia_palette := ColorCatalog.ai_palette()
	_check(not ia_palette.is_empty(), "La paleta de IA no está vacía")
	for color in ia_palette:
		_check(ColorCatalog.is_ai_color(color), "Cada color de IA pertenece a la paleta de IA")

	var reserved: Array[Color] = [ColorCatalog.AI_COLORS[0]["color"]]
	var filtered := ColorCatalog.ai_palette(reserved)
	var reserved_present := false
	for color in filtered:
		if color.is_equal_approx(reserved[0]):
			reserved_present = true
	_check(not reserved_present, "La paleta de IA evita los colores reservados por jugadores")


func _test_race_config() -> void:
	print("-- RaceConfig y GameSession --")
	var config := RaceConfig.default_config()
	_check(config.player1_color.is_equal_approx(ColorCatalog.default_player_color()), "RaceConfig inicia con Rojo para P1")
	_check(config.get_player_color(0).is_equal_approx(ColorCatalog.default_player_color()), "get_player_color(0) devuelve P1")

	var verde := ColorCatalog.find_player_color("verde")["color"] as Color
	var rosa := ColorCatalog.find_player_color("rosa")["color"] as Color
	config.set_player_color(0, verde)
	config.set_player_color(1, rosa)
	_check(config.get_player_color(0).is_equal_approx(verde), "set_player_color actualiza P1")
	_check(config.get_player_color(1).is_equal_approx(rosa), "set_player_color actualiza P2")
	_check(config.validate().is_empty(), "La configuración con colores sigue siendo válida")
	_check(bool(ModeCatalog.find_mode("cup").get("player_colors", false)), "Copa incluye selección de color")
	_check(bool(ModeCatalog.find_mode("duel").get("player_colors", false)), "Carrera Rápida incluye selección de color")
	_check(bool(ModeCatalog.find_mode("endless").get("player_colors", false)), "Autopista incluye selección de color")


func _test_menu_y_carreras() -> void:
	print("-- Menú y carrera de Copa --")
	app = load("res://scenes/AppRoot.tscn").instantiate()
	root.add_child(app)
	router = root.get_node("SceneRouter")
	await process_frame
	await process_frame

	var menu: Node = app.get_node("MenuLayer").get_child(0)
	_find_button(menu, "JUGAR").emit_signal("pressed")
	var mode_buttons := _find_buttons(menu, "JUGAR")
	_check(mode_buttons.size() == 3, "El menú ofrece 3 modalidades jugables")
	mode_buttons[0].emit_signal("pressed") # Copa

	var p1_selector := menu.find_child("Player1ColorSelector", true, false) as OptionButton
	var p2_selector := menu.find_child("Player2ColorSelector", true, false) as OptionButton
	var p2_row := menu.find_child("Player2ColorRow", true, false) as Control
	var section := menu.find_child("PlayerColorsSection", true, false) as Control
	var spins := _find_by_type(menu, "SpinBox") as Array
	var players_spin := spins[2] as SpinBox if spins.size() >= 3 else null

	_check(p1_selector != null, "Copa muestra selector de color para el jugador 1")
	_check(p2_selector != null, "Copa crea el selector de color para el jugador 2")
	_check(p2_row != null and not p2_row.visible, "Con 1 jugador, el selector de P2 permanece oculto")
	_check(p1_selector != null and p1_selector.selected == ColorCatalog.default_player_index(), "P1 parte con Rojo seleccionado")
	_check(p1_selector != null and p1_selector.get_item_text(p1_selector.selected) == "Rojo", "El selector muestra el nombre Rojo")
	_check(section != null and players_spin != null, "Copa contiene sección de colores y cantidad de jugadores")

	await process_frame
	if section != null and players_spin != null:
		_check(section.global_position.y > players_spin.global_position.y, "El selector de color queda debajo de la cantidad de jugadores")

	if players_spin != null:
		players_spin.value = 2
	_check(p2_row != null and p2_row.visible, "Al elegir 2 jugadores aparece el selector de P2")

	var verde_idx := ColorCatalog.index_of_player_color_id("verde")
	var rosa_idx := ColorCatalog.index_of_player_color_id("rosa")
	var preview1 := menu.find_child("Player1ColorPreview", true, false) as ColorRect
	if p1_selector != null:
		p1_selector.select(verde_idx)
		p1_selector.item_selected.emit(verde_idx)
	if p2_selector != null:
		p2_selector.select(rosa_idx)
		p2_selector.item_selected.emit(rosa_idx)
	_check(
		preview1 != null and preview1.color.is_equal_approx(ColorCatalog.player_color_at(verde_idx)),
		"La vista previa de P1 refleja el color elegido"
	)

	var start := _find_button(menu, "INICIAR PARTIDA")
	_check(start != null and not start.disabled, "Copa: botón iniciar disponible")
	if start != null:
		start.emit_signal("pressed")
	_check(router.is_race_active(), "La carrera de Copa inicia desde el menú")
	await process_frame
	await process_frame

	var race: Node = app.get_node("RaceLayer").get_child(0)
	_check(race.cars.size() == 10, "Copa: 10 coches en pista")
	_check(race.cars[0].is_player and race.cars[1].is_player, "Copa: dos jugadores humanos en pista")
	_check(
		race.cars[0].car_color.is_equal_approx(ColorCatalog.player_color_at(verde_idx)),
		"El coche de P1 recibe el color elegido (Verde)"
	)
	_check(
		race.cars[1].car_color.is_equal_approx(ColorCatalog.player_color_at(rosa_idx)),
		"El coche de P2 recibe el color elegido (Rosa)"
	)
	var ia_solo_colores_ia := true
	var ia_count := 0
	for car in race.cars:
		if car.is_player:
			continue
		ia_count += 1
		if not ColorCatalog.is_ai_color(car.car_color):
			ia_solo_colores_ia = false
	_check(ia_count == 8, "Copa: 8 rivales IA")
	_check(ia_solo_colores_ia, "Los rivales IA usan exclusivamente colores de IA")

	var game_session: Node = root.get_node("GameSession")
	var stored: RaceConfig = game_session.get("last_config") as RaceConfig
	_check(stored != null, "GameSession guarda la última configuración")
	if stored != null:
		_check(
			stored.player1_color.is_equal_approx(ColorCatalog.player_color_at(verde_idx))
				and stored.player2_color.is_equal_approx(ColorCatalog.player_color_at(rosa_idx)),
			"GameSession conserva los colores personalizados"
		)
		_check(stored.local_player_count == 2, "GameSession conserva la cantidad de jugadores")

	var old_race: Node = app.get_node("RaceLayer").get_child(0)
	old_race.request_exit_to_menu()
	await process_frame
	await process_frame
	_check(app.get_node("MenuLayer").get_child_count() == 1, "Menú recreado al salir de Copa")

	print("-- Restauración y Autopista --")
	menu = app.get_node("MenuLayer").get_child(0)
	_find_button(menu, "JUGAR").emit_signal("pressed")
	mode_buttons = _find_buttons(menu, "JUGAR")
	mode_buttons[0].emit_signal("pressed") # Copa de nuevo
	p1_selector = menu.find_child("Player1ColorSelector", true, false) as OptionButton
	p2_selector = menu.find_child("Player2ColorSelector", true, false) as OptionButton
	p2_row = menu.find_child("Player2ColorRow", true, false) as Control
	_check(p1_selector != null and p1_selector.selected == verde_idx, "Al volver al menú se restaura el color de P1")
	_check(p2_selector != null and p2_selector.selected == rosa_idx, "Al volver al menú se restaura el color de P2")
	_check(p2_row != null and p2_row.visible, "Al volver con 2 jugadores, P2 sigue visible")

	_find_button(menu, "VOLVER A MODALIDADES").emit_signal("pressed")
	mode_buttons = _find_buttons(menu, "JUGAR")
	mode_buttons[2].emit_signal("pressed") # Autopista
	p1_selector = menu.find_child("Player1ColorSelector", true, false) as OptionButton
	p2_selector = menu.find_child("Player2ColorSelector", true, false) as OptionButton
	p2_row = menu.find_child("Player2ColorRow", true, false) as Control
	section = menu.find_child("PlayerColorsSection", true, false) as Control
	spins = _find_by_type(menu, "SpinBox") as Array
	players_spin = spins[0] as SpinBox if spins.size() >= 1 else null
	_check(p1_selector != null and p2_selector != null, "Autopista muestra selectores de color P1 y P2")
	_check(p2_row != null and p2_row.visible, "Autopista con 2 jugadores muestra el selector de P2")

	await process_frame
	if section != null and players_spin != null:
		_check(section.global_position.y > players_spin.global_position.y, "Autopista coloca los colores debajo de la cantidad de jugadores")

	var amarillo_idx := ColorCatalog.index_of_player_color_id("amarillo")
	var turquesa_idx := ColorCatalog.index_of_player_color_id("turquesa")
	if p1_selector != null:
		p1_selector.select(amarillo_idx)
		p1_selector.item_selected.emit(amarillo_idx)
	if p2_selector != null:
		p2_selector.select(turquesa_idx)
		p2_selector.item_selected.emit(turquesa_idx)

	start = _find_button(menu, "INICIAR PARTIDA")
	if start != null:
		start.emit_signal("pressed")
	_check(router.is_race_active(), "La partida de Autopista inicia desde el menú")
	await process_frame
	await process_frame

	var highway: Node = app.get_node("RaceLayer").get_child(0)
	_check(highway.player_car != null, "Autopista instancia el coche del jugador")
	_check(
		highway.player_car != null
			and highway.player_car.car_color.is_equal_approx(ColorCatalog.player_color_at(amarillo_idx)),
		"El coche de P1 en Autopista recibe Amarillo"
	)
	_check(
		highway.second_player_car != null
			and highway.second_player_car.car_color.is_equal_approx(ColorCatalog.player_color_at(turquesa_idx)),
		"El coche de P2 en Autopista recibe Turquesa"
	)
	var highway_ia_ok: bool = highway.ai_cars.size() == 6
	for ai in highway.ai_cars:
		if not ColorCatalog.is_ai_color(ai.car_color):
			highway_ia_ok = false
	_check(highway_ia_ok, "El tráfico IA de Autopista usa exclusivamente colores de IA")

	highway.request_exit_to_menu()
	await process_frame


func _find_buttons(node: Node, text_part: String) -> Array:
	var found := []
	if node is Button and text_part in (node as Button).text:
		found.append(node)
	for child in node.get_children():
		found.append_array(_find_buttons(child, text_part))
	return found


func _find_button(node: Node, text_part: String) -> Button:
	var buttons := _find_buttons(node, text_part)
	return buttons[0] if buttons.size() > 0 else null


func _find_by_type(node: Node, type_name: String) -> Array:
	var found := []
	if type_name == "SpinBox" and node is SpinBox:
		found.append(node)
	elif type_name == "OptionButton" and node is OptionButton:
		found.append(node)
	for child in node.get_children():
		found.append_array(_find_by_type(child, type_name))
	return found
