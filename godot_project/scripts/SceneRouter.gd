extends Node

# Autoload: coordina las transiciones entre el menú y la escena de carrera.
# Solo una capa está poblada a la vez: al iniciar partida se libera el menú y
# al abandonar la carrera se libera la carrera antes de recrear el menú.

const MENU_SCENE_PATH := "res://scenes/Menu.tscn"
const RACE_SCENE_PATH := "res://scenes/Race3D.tscn"
const HIGHWAY_SCENE_PATH := "res://scenes/Highway3D.tscn"

var _menu_layer: Node = null
var _race_layer: Node = null
var _menu: Node = null
var _race: Node = null

func register_layers(menu_layer: Node, race_layer: Node) -> void:
	_menu_layer = menu_layer
	_race_layer = race_layer

func is_race_active() -> bool:
	return is_instance_valid(_race) and _race.is_inside_tree()

func has_menu() -> bool:
	return is_instance_valid(_menu) and _menu.is_inside_tree()

func show_menu() -> void:
	_free_race()
	Engine.time_scale = 1.0

	if not is_instance_valid(_menu) or not _menu.is_inside_tree():
		if _menu_layer == null:
			push_error("SceneRouter: MenuLayer no registrado")
			return
		var packed := load(MENU_SCENE_PATH) as PackedScene
		if packed == null:
			push_error("SceneRouter: no se pudo cargar " + MENU_SCENE_PATH)
			return
		_menu = packed.instantiate()
		_menu_layer.add_child(_menu)

func start_race(config: RaceConfig) -> bool:
	if config == null:
		push_error("SceneRouter: configuración nula")
		return false

	var errors := config.validate()
	if not errors.is_empty():
		push_error("SceneRouter: configuración inválida: " + " | ".join(PackedStringArray(errors)))
		return false

	if _race_layer == null:
		push_error("SceneRouter: RaceLayer no registrado")
		return false

	var target_scene_path := HIGHWAY_SCENE_PATH if config.mode_id == "endless" else RACE_SCENE_PATH
	var packed := load(target_scene_path) as PackedScene
	if packed == null:
		push_error("SceneRouter: no se pudo cargar " + target_scene_path)
		return false

	_free_race()
	_free_menu()
	Engine.time_scale = 1.0

	_race = packed.instantiate()
	# La configuración debe existir antes de add_child(): _ready() la consume.
	_race.set("race_config", config)
	_race.connect("exited_to_menu", Callable(self, "_on_race_exit"))
	_race_layer.add_child(_race)

	GameSession.store_config(config)
	return true

func _on_race_exit() -> void:
	show_menu()

func _free_race() -> void:
	if is_instance_valid(_race):
		if _race.is_connected("exited_to_menu", Callable(self, "_on_race_exit")):
			_race.disconnect("exited_to_menu", Callable(self, "_on_race_exit"))
		if _race.is_inside_tree():
			_race.get_parent().remove_child(_race)
		_race.queue_free()
	_race = null
	Engine.time_scale = 1.0

func _free_menu() -> void:
	if is_instance_valid(_menu):
		if _menu.is_inside_tree():
			_menu.get_parent().remove_child(_menu)
		_menu.queue_free()
	_menu = null
