extends Control

# Menú principal independiente del entorno de carrera.
# Construye su interfaz por código para no arrastrar nodos 3D y solo pide al
# SceneRouter que cargue la escena de competición cuando la partida es válida.

const COLOR_ACCENT := Color(1.0, 0.74, 0.18)
const COLOR_TEXT := Color(0.93, 0.95, 0.98)
const COLOR_MUTED := Color(0.62, 0.68, 0.78)
const COLOR_ERROR := Color(1.0, 0.38, 0.38)
const PANEL_BG := Color(0.055, 0.07, 0.105, 0.97)

var _screen_root: Control = null
var _current_screen := "main"
var _error_label: Label = null

var _selected_mode_id := "cup"
var _selected_circuit := "classic"
var _selected_vehicle := "gt_standard"
var _selected_team := 1
var _laps := 2
var _max_time := 90.0
var _local_player_count := 1
var _player1_color_index := 0
var _player2_color_index := 1
var _player_color_options: Array[OptionButton] = []
var _player_color_previews: Array[ColorRect] = []
var _player2_color_row: HBoxContainer = null

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_player1_color_index = ColorCatalog.default_player_index()
	_player2_color_index = ColorCatalog.default_player_2_index()
	_build_background()

	_screen_root = Control.new()
	_screen_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen_root)

	_restore_session()
	_show_main_screen()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	if (event as InputEventKey).keycode != KEY_ESCAPE:
		return
	if _current_screen == "config":
		_show_mode_screen()
	elif _current_screen == "modes":
		_show_main_screen()

# -------------------------------------------------------------
# Construcción de interfaz
# -------------------------------------------------------------

func _build_background() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.055, 0.085)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var band := ColorRect.new()
	band.color = Color(0.1, 0.16, 0.26)
	band.set_anchors_preset(Control.PRESET_TOP_WIDE)
	band.offset_bottom = 6.0
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.set_corner_radius_all(14)
	style.set_border_width_all(2)
	style.border_color = Color(0.2, 0.42, 0.68, 0.75)
	style.set_content_margin_all(26)
	return style

func _new_screen(min_size: Vector2) -> VBoxContainer:
	for child in _screen_root.get_children():
		_screen_root.remove_child(child)
		child.queue_free()

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_root.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.custom_minimum_size = min_size
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return box

func _title(text: String, font_size: int = 30) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", COLOR_ACCENT)
	return label

func _text_label(text: String, font_size: int = 13, color: Color = COLOR_MUTED) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _button(text: String, height: int = 44) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, height)
	button.add_theme_font_size_override("font_size", 15)
	return button

func _add_option_row(box: VBoxContainer, label_text: String, control: Control, hint: String = "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	var label := _text_label(label_text, 14, COLOR_TEXT)
	label.custom_minimum_size = Vector2(170, 0)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)

	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	box.add_child(row)

	if hint != "":
		box.add_child(_text_label(hint, 11))

func _make_option(items: Array, default_index: int = 0) -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(0, 36)
	for i in range(items.size()):
		option.add_item(String(items[i]["name"]), i)
	option.selected = clampi(default_index, 0, max(0, items.size() - 1))
	return option

func _add_player_colors_section(box: VBoxContainer) -> void:
	var section := VBoxContainer.new()
	section.name = "PlayerColorsSection"
	section.add_theme_constant_override("separation", 6)
	section.add_child(_text_label("Color de los jugadores", 13, COLOR_TEXT))
	section.add_child(_make_player_color_row(0))
	section.add_child(_make_player_color_row(1))
	box.add_child(section)
	_update_player_color_visibility()

func _make_player_color_row(slot: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Player%dColorRow" % (slot + 1)
	row.add_theme_constant_override("separation", 12)

	var label := _text_label("Color Jugador %d" % (slot + 1), 14, COLOR_TEXT)
	label.custom_minimum_size = Vector2(170, 0)
	row.add_child(label)

	var colors := ColorCatalog.all_player_colors()
	var option := OptionButton.new()
	option.name = "Player%dColorSelector" % (slot + 1)
	option.custom_minimum_size = Vector2(0, 36)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(colors.size()):
		option.add_item(String(colors[i]["name"]), i)
	var selected := _player1_color_index if slot == 0 else _player2_color_index
	option.selected = clampi(selected, 0, maxi(0, colors.size() - 1))
	option.item_selected.connect(_on_player_color_selected.bind(slot))
	row.add_child(option)

	var preview := ColorRect.new()
	preview.name = "Player%dColorPreview" % (slot + 1)
	preview.custom_minimum_size = Vector2(34, 34)
	preview.color = ColorCatalog.player_color_at(option.selected)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(preview)

	_player_color_options.append(option)
	_player_color_previews.append(preview)
	if slot == 1:
		_player2_color_row = row
	return row

func _on_player_color_selected(index: int, slot: int) -> void:
	if slot == 0:
		_player1_color_index = index
	else:
		_player2_color_index = index
	if slot >= 0 and slot < _player_color_previews.size():
		var preview := _player_color_previews[slot]
		if is_instance_valid(preview):
			preview.color = ColorCatalog.player_color_at(index)

func _update_player_color_visibility() -> void:
	if is_instance_valid(_player2_color_row):
		_player2_color_row.visible = _local_player_count >= 2

# -------------------------------------------------------------
# Pantallas
# -------------------------------------------------------------

func _show_main_screen() -> void:
	_current_screen = "main"
	var box := _new_screen(Vector2(580, 430))

	box.add_child(_title("🏎️ NEUROGENETICA 3D", 32))
	box.add_child(_text_label("Carreras con redes neuronales evolutivas · C++ GDExtension", 13))
	box.add_child(HSeparator.new())

	var play := _button("▶  JUGAR", 54)
	play.add_theme_color_override("font_color", COLOR_TEXT)
	play.pressed.connect(_show_mode_screen)
	box.add_child(play)

	var options := _button("⚙  OPCIONES  [Próximamente]", 40)
	options.disabled = true
	box.add_child(options)

	var quit := _button("✖  SALIR", 40)
	quit.pressed.connect(_quit_game)
	box.add_child(quit)

	box.add_child(_text_label("El circuito y los vehículos se crean únicamente al iniciar una partida.", 11))

func _show_mode_screen() -> void:
	_current_screen = "modes"
	var box := _new_screen(Vector2(760, 560))
	box.add_child(_title("SELECCIONA UNA MODALIDAD", 24))
	box.add_child(HSeparator.new())

	for mode in ModeCatalog.all():
		var available := bool(mode.get("available", false))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		info.add_child(_text_label(String(mode.get("name", "")), 17, COLOR_TEXT))
		info.add_child(_text_label(String(mode.get("description", "")), 12))
		row.add_child(info)

		var action := _button("JUGAR" if available else "PRÓXIMAMENTE", 42)
		action.custom_minimum_size = Vector2(190, 42)
		action.disabled = not available
		if available:
			action.pressed.connect(_show_config_screen.bind(String(mode.get("id", ""))))
		row.add_child(action)

		box.add_child(row)
		box.add_child(HSeparator.new())

	var back := _button("← VOLVER", 38)
	back.pressed.connect(_show_main_screen)
	box.add_child(back)

func _show_config_screen(mode_id: String) -> void:
	_current_screen = "config"
	_selected_mode_id = mode_id
	_player_color_options.clear()
	_player_color_previews.clear()
	_player2_color_row = null
	var mode := ModeCatalog.find_mode(mode_id)
	var steps: Array = mode.get("steps", [])

	var box := _new_screen(Vector2(780, 640))
	box.add_child(_title(String(mode.get("name", "Partida")).to_upper(), 22))
	box.add_child(_text_label(String(mode.get("description", "")), 12))
	box.add_child(HSeparator.new())

	if "circuit" in steps:
		var tracks := TrackCatalog.all()
		var circuit_opt := _make_option(tracks, _index_by_id(tracks, "id", _selected_circuit))
		circuit_opt.item_selected.connect(_on_circuit_selected)
		_add_option_row(box, "Circuito", circuit_opt)
		box.add_child(_text_label("Solo hay un circuito disponible; se genera al iniciar la partida.", 11))

	if "vehicle" in steps:
		var vehicles := VehicleCatalog.all()
		var vehicle_opt := _make_option(vehicles, _index_by_id(vehicles, "id", _selected_vehicle))
		vehicle_opt.item_selected.connect(_on_vehicle_selected)
		_add_option_row(box, "Vehículo", vehicle_opt)
		box.add_child(_text_label("Todos los vehículos comparten la misma física; la selección queda preparada para modelos futuros.", 11))

	if "team" in steps:
		var teams := TeamCatalog.all()
		var team_index := clampi(_selected_team, 0, max(0, teams.size() - 1))
		var team_opt := _make_option(teams, team_index)
		team_opt.item_selected.connect(_on_team_selected)
		_add_option_row(box, "Escudería rival", team_opt)
		box.add_child(_text_label("Equipos de fábrica y generaciones guardadas por el usuario (.json).", 11))

	if "players" in steps:
		var players_box := VBoxContainer.new()
		players_box.custom_minimum_size = Vector2(180, 0)
		players_box.add_theme_constant_override("separation", 4)
		players_box.add_child(_text_label("Jugadores locales", 13, COLOR_TEXT))
		var players_spin := SpinBox.new()
		players_spin.custom_minimum_size = Vector2(140, 0)
		players_spin.min_value = 1
		players_spin.max_value = 2
		players_spin.step = 1
		players_spin.value = _local_player_count
		players_spin.value_changed.connect(_on_local_player_count_changed)
		players_box.add_child(players_spin)
		box.add_child(players_box)

	if "options" in steps:
		var options_row := HBoxContainer.new()
		options_row.add_theme_constant_override("separation", 28)

		var laps_box := VBoxContainer.new()
		laps_box.custom_minimum_size = Vector2(180, 0)
		laps_box.add_theme_constant_override("separation", 4)
		laps_box.add_child(_text_label("Vueltas para ganar", 13, COLOR_TEXT))
		var laps_spin := SpinBox.new()
		laps_spin.custom_minimum_size = Vector2(140, 0)
		laps_spin.min_value = 1
		laps_spin.max_value = 5
		laps_spin.step = 1
		laps_spin.value = _laps
		laps_spin.value_changed.connect(_on_laps_changed)
		laps_box.add_child(laps_spin)
		options_row.add_child(laps_box)

		var time_box := VBoxContainer.new()
		time_box.custom_minimum_size = Vector2(180, 0)
		time_box.add_theme_constant_override("separation", 4)
		time_box.add_child(_text_label("Tiempo máximo (s)", 13, COLOR_TEXT))
		var time_spin := SpinBox.new()
		time_spin.custom_minimum_size = Vector2(140, 0)
		time_spin.min_value = 30
		time_spin.max_value = 300
		time_spin.step = 10
		time_spin.value = _max_time
		time_spin.value_changed.connect(_on_time_changed)
		time_box.add_child(time_spin)
		options_row.add_child(time_box)

		var players_box := VBoxContainer.new()
		players_box.custom_minimum_size = Vector2(180, 0)
		players_box.add_theme_constant_override("separation", 4)
		players_box.add_child(_text_label("Jugadores locales", 13, COLOR_TEXT))
		var players_spin := SpinBox.new()
		players_spin.custom_minimum_size = Vector2(140, 0)
		players_spin.min_value = 1
		players_spin.max_value = 2
		players_spin.step = 1
		players_spin.value = _local_player_count
		players_spin.value_changed.connect(_on_local_player_count_changed)
		players_box.add_child(players_spin)
		options_row.add_child(players_box)

		box.add_child(options_row)

	if bool(mode.get("player_colors", false)):
		_add_player_colors_section(box)

	_error_label = _text_label("", 12, COLOR_ERROR)
	box.add_child(_error_label)

	var start := _button("🚦 INICIAR PARTIDA", 50)
	start.add_theme_color_override("font_color", COLOR_TEXT)
	start.pressed.connect(_start_selected_race)
	box.add_child(start)

	var back := _button("← VOLVER A MODALIDADES", 38)
	back.pressed.connect(_show_mode_screen)
	box.add_child(back)

# -------------------------------------------------------------
# Selecciones y arranque
# -------------------------------------------------------------

func _on_circuit_selected(index: int) -> void:
	var tracks := TrackCatalog.all()
	if index >= 0 and index < tracks.size():
		_selected_circuit = String(tracks[index]["id"])

func _on_vehicle_selected(index: int) -> void:
	var vehicles := VehicleCatalog.all()
	if index >= 0 and index < vehicles.size():
		_selected_vehicle = String(vehicles[index]["id"])

func _on_team_selected(index: int) -> void:
	_selected_team = index

func _on_laps_changed(value: float) -> void:
	_laps = int(value)

func _on_time_changed(value: float) -> void:
	_max_time = float(value)

func _on_local_player_count_changed(value: float) -> void:
	_local_player_count = clampi(int(value), 1, 2)
	_update_player_color_visibility()

func _start_selected_race() -> void:
	var teams := TeamCatalog.all()
	if teams.is_empty():
		_show_error("No hay escuderías disponibles para iniciar la partida.")
		return

	_selected_team = clampi(_selected_team, 0, teams.size() - 1)
	var team: Dictionary = teams[_selected_team]

	var config := RaceConfig.new()
	config.mode_id = _selected_mode_id
	config.circuit_id = _selected_circuit
	config.vehicle_id = _selected_vehicle
	config.team_index = _selected_team
	config.team_name = String(team.get("name", ""))
	config.team_path = String(team.get("path", ""))
	config.team_tier = int(team.get("tier", 1))
	config.laps_to_win = _laps
	config.max_round_time = _max_time
	config.car_count = 10
	config.local_player_count = _local_player_count
	config.player1_color = ColorCatalog.player_color_at(_player1_color_index)
	config.player2_color = ColorCatalog.player_color_at(_player2_color_index)

	var errors := config.validate()
	if not errors.is_empty():
		_show_error("No se puede iniciar: " + " | ".join(PackedStringArray(errors)))
		return

	if not SceneRouter.start_race(config):
		_show_error("No se pudo cargar la escena de carrera.")

func _show_error(message: String) -> void:
	if _error_label != null and is_instance_valid(_error_label):
		_error_label.text = message

func _restore_session() -> void:
	var config := GameSession.last_config
	if config == null:
		return
	_selected_mode_id = config.mode_id
	_selected_circuit = config.circuit_id
	_selected_vehicle = config.vehicle_id
	_selected_team = config.team_index
	_laps = config.laps_to_win
	_max_time = config.max_round_time
	_local_player_count = clampi(config.local_player_count, 1, 2)
	_player1_color_index = _color_index_or_default(config.player1_color, ColorCatalog.default_player_index())
	_player2_color_index = _color_index_or_default(config.player2_color, ColorCatalog.default_player_2_index())

func _color_index_or_default(color: Color, fallback: int) -> int:
	var index := ColorCatalog.index_of_player_color(color)
	return index if index >= 0 else fallback

func _index_by_id(items: Array, key: String, value: String) -> int:
	for i in range(items.size()):
		if String(items[i].get(key, "")) == value:
			return i
	return 0

func _quit_game() -> void:
	get_tree().quit()
