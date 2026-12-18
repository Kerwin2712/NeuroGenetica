extends SceneTree

# Verificación temporal de la navegación real del menú (botones y pantallas).

var t := 0.0
var stage := 0
var app: Node = null
var router = null
var all_ok := true

func _initialize() -> void:
	app = load("res://scenes/AppRoot.tscn").instantiate()
	root.add_child(app)
	router = root.get_node("SceneRouter")

func _process(delta: float) -> bool:
	t += delta

	if stage == 0 and t > 0.3:
		stage = 1
		var menu: Node = app.get_node("MenuLayer").get_child(0)

		var play := _find_button(menu, "JUGAR")
		_check(play != null and not play.disabled, "Menú principal: botón JUGAR disponible")
		_check(_find_button(menu, "OPCIONES") != null and _find_button(menu, "OPCIONES").disabled, "Opciones marcadas como próximamente")

		play.emit_signal("pressed")
		var mode_buttons := _find_buttons(menu, "JUGAR")
		var soon_buttons := _find_buttons(menu, "PRÓXIMAMENTE")
		_check(mode_buttons.size() == 3, "Modalidades jugables: 3 (real=%d)" % mode_buttons.size())
		_check(soon_buttons.size() == 0, "Sin modalidades próximamente (real=%d)" % soon_buttons.size())
		for button in soon_buttons:
			_check(button.disabled, "Botón próximamente deshabilitado")

		mode_buttons[0].emit_signal("pressed")
		_check(_count_type(menu, "OptionButton") == 5, "Copa: circuito + vehículo + escudería + colores P1/P2")
		_check(_count_type(menu, "SpinBox") == 3, "Copa: vueltas + tiempo máximo + jugadores")

		var start := _find_button(menu, "INICIAR PARTIDA")
		_check(start != null and not start.disabled, "Copa: botón iniciar habilitado")
		start.emit_signal("pressed")
		_check(router.is_race_active(), "El menú inicia la carrera")
		_check(app.get_node("RaceLayer").get_child_count() == 1, "RaceLayer poblado desde el menú")

	elif stage == 1 and t > 1.2:
		stage = 2
		var race: Node = app.get_node("RaceLayer").get_child(0)
		_check(race.cars.size() == 10, "Copa desde menú: 10 coches")
		_check(race.cars[0].is_player, "Copa desde menú: jugador presente")
		_check(race.match_state == race.MatchState.COUNTDOWN, "Copa desde menú: cuenta regresiva")
		race.request_exit_to_menu()

	elif stage == 2 and t > 1.6:
		stage = 3
		_check(app.get_node("MenuLayer").get_child_count() == 1, "Menú recreado tras la carrera")
		var menu: Node = app.get_node("MenuLayer").get_child(0)

		_find_button(menu, "JUGAR").emit_signal("pressed")
		var mode_buttons := _find_buttons(menu, "JUGAR")
		_check(mode_buttons.size() == 3, "Navegación repetida funciona")
		mode_buttons[1].emit_signal("pressed") # Espectador

		_check(_count_type(menu, "OptionButton") == 2, "Espectador: circuito + escudería (sin vehículo)")
		_check(_count_type(menu, "SpinBox") == 3, "Espectador: vueltas + tiempo máximo + jugadores")
		_find_button(menu, "INICIAR PARTIDA").emit_signal("pressed")

		_check(router.is_race_active(), "Espectador inicia desde el menú")
		var race: Node = app.get_node("RaceLayer").get_child(0)
		_check(race.cars.size() == 10, "Espectador: 10 coches")
		_check(not race.cars[0].is_player, "Espectador: sin jugador")
		_check(_count_cars(root) == 10, "Sin duplicar coches en la segunda partida")

	elif stage == 3 and t > 2.0:
		stage = 4
		var race: Node = app.get_node("RaceLayer").get_child(0)
		race.request_exit_to_menu()
		_check(app.get_node("RaceLayer").get_child_count() == 0, "Segunda carrera liberada")
		_check(app.get_node("MenuLayer").get_child_count() == 1, "Menú disponible de nuevo")
		_check(Engine.time_scale == 1.0, "time_scale restaurado")
		_check(_count_cars(root) == 0, "Sin coches huérfanos en el árbol")
		_check(_count_tracks(root) == 0, "Sin pistas huérfanas en el árbol")

	elif stage == 4 and t > 2.4:
		stage = 5
		print("UI_ORPHANS=", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		print("UI_RESULT=", all_ok)
		print("UI_END")
		quit(0 if all_ok else 1)
		return true

	return false

func _check(cond: bool, label: String) -> void:
	if cond:
		print("  [OK] ", label)
	else:
		print("  [FAIL] ", label)
		all_ok = false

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

func _count_type(node: Node, type_name: String) -> int:
	var count := 0
	if type_name == "OptionButton" and node is OptionButton:
		count += 1
	elif type_name == "SpinBox" and node is SpinBox:
		count += 1
	for child in node.get_children():
		count += _count_type(child, type_name)
	return count

func _count_cars(node: Node) -> int:
	var count := 1 if node is RaceVehicle3D else 0
	for child in node.get_children():
		count += _count_cars(child)
	return count

func _count_tracks(node: Node) -> int:
	var count := 1 if node is Track3D else 0
	for child in node.get_children():
		count += _count_tracks(child)
	return count
