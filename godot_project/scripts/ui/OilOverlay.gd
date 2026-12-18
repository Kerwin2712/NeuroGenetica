extends CanvasLayer

## Capa de interfaz de la "mancha de aceite" en pantalla.
##
## Se mantiene oculta por defecto y sólo la controla el vehículo del jugador
## cuando pisa una OilTrap. No bloquea clics (mouse_filter = IGNORE) y va por
## debajo del HUD.
##
## Los HUD de las pistas instancian `res://scenes/ui/oil_splatter_overlay.tscn`
## como hijo `Smudge`. Si falta, este script la crea dinámicamente. Para la
## pantalla dividida se crea `Smudge2` con otra instancia de la misma escena.
## Cada mancha conserva su propio `modulate.a`, así que el desvanecimiento de un
## jugador nunca afecta al del otro.
##
## Los parámetros visuales (textura, `blur_amount` y `max_splatter_alpha`) se
## editan en la escena reutilizable, no aquí. Este script sólo aplica el alfa
## del efecto sobre cada instancia.

const SPLATTER_SCENE: PackedScene = preload("res://scenes/ui/oil_splatter_overlay.tscn")
const FALLBACK_SHADER: Shader = preload("res://resources/shaders/oil_splatter_overlay.gdshader")
const FALLBACK_TEXTURE: Texture2D = preload("res://textures/ui/Mancha de Aceite/mancha_aceite.png")
const FALLBACK_MAX_SPLATTER_ALPHA: float = 0.85
const FALLBACK_BLUR_AMOUNT: float = 2.2
const SPLIT_MANAGER_NAME: String = "SplitScreenManager3D"

## Segundos finales del efecto en los que la mancha se desvanece hasta 0.0.
@export_range(0.05, 3.0, 0.05) var fade_out_time: float = 0.6
## Fuerza pantalla completa aunque exista un SplitScreenManager3D (tests / 1P).
@export var force_single_screen: bool = false

var _smudges: Array[Control] = []
var _slot_visible: Array[bool] = [false, false]
var _is_split_screen: bool = false
var _split_manager: Node = null


func _ready() -> void:
	_collect_smudges()
	detect_screen_mode()


## Recoge las manchas de la escena y crea la del Jugador 2 si no existe.
func _collect_smudges() -> void:
	_smudges.clear()
	var first: Control = get_node_or_null("Smudge") as Control
	if first == null:
		first = _instantiate_splatter()
		if first != null:
			first.name = "Smudge"
			add_child(first)
	if first == null:
		return
	_smudges.append(first)

	var second: Control = get_node_or_null("Smudge2") as Control
	if second == null:
		second = _instantiate_splatter()
		if second != null:
			second.name = "Smudge2"
			add_child(second)
	if second != null:
		_smudges.append(second)

	for smudge in _smudges:
		_prepare_smudge(smudge)


func _instantiate_splatter() -> Control:
	return SPLATTER_SCENE.instantiate() as Control


## Configura una mancha sin pisar los ajustes de la escena reutilizable:
## conserva textura, expand_mode, stretch_mode, rotación y material; sólo
## asegura el filtro de clics, el estado oculto y una copia local del material.
func _prepare_smudge(smudge: Control) -> void:
	smudge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	smudge.visible = false
	smudge.modulate = Color(1.0, 1.0, 1.0, 0.0)
	if smudge is TextureRect:
		var rect: TextureRect = smudge as TextureRect
		if rect.texture == null:
			rect.texture = FALLBACK_TEXTURE
	if smudge.material is ShaderMaterial:
		# Copia local para que un jugador no cambie el blur del otro.
		smudge.material = (smudge.material as ShaderMaterial).duplicate()
	elif smudge.material == null:
		smudge.material = _make_fallback_material()
	if smudge.has_method("apply_visual_settings"):
		smudge.call("apply_visual_settings")


## Material de respaldo para nodos de prueba que no traen la escena completa.
func _make_fallback_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FALLBACK_SHADER
	material.set_shader_parameter("blur_amount", FALLBACK_BLUR_AMOUNT)
	return material


## Detecta el modo de pantalla y recoloca las manchas.
func detect_screen_mode() -> void:
	_is_split_screen = _read_split_screen()
	_apply_layout()


## Revisa el modo sólo cuando cambia; se llama al mostrar una mancha.
func _refresh_screen_mode() -> void:
	var now_split: bool = _read_split_screen()
	if now_split != _is_split_screen:
		_is_split_screen = now_split
		_apply_layout()


func _read_split_screen() -> bool:
	if force_single_screen:
		return false
	var manager: Node = _resolve_split_manager()
	if manager == null:
		return false
	return bool(manager.get("enabled"))


func _resolve_split_manager() -> Node:
	if is_instance_valid(_split_manager):
		return _split_manager
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	_split_manager = tree.root.find_child(SPLIT_MANAGER_NAME, true, false)
	return _split_manager


## Coloca cada mancha en su mitad (split) o a pantalla completa (1P).
func _apply_layout() -> void:
	for i in range(_smudges.size()):
		var smudge: Control = _smudges[i]
		if not is_instance_valid(smudge):
			continue
		if _is_split_screen:
			if i == 0:
				_set_half(smudge, 0.0, 0.5)
			elif i == 1:
				_set_half(smudge, 0.5, 1.0)
			else:
				smudge.visible = false
		else:
			if i == 0:
				_set_half(smudge, 0.0, 1.0)
			else:
				smudge.visible = false
				if i < _slot_visible.size():
					_slot_visible[i] = false


func _set_half(smudge: Control, left: float, right: float) -> void:
	smudge.anchor_left = left
	smudge.anchor_right = right
	smudge.anchor_top = 0.0
	smudge.anchor_bottom = 1.0
	smudge.offset_left = 0.0
	smudge.offset_right = 0.0
	smudge.offset_top = 0.0
	smudge.offset_bottom = 0.0


## Compatibilidad 1P: actualiza la mancha del Jugador 1.
func set_oil_progress(remaining: float, total: float) -> void:
	set_oil_progress_for_slot(0, remaining, total)


## Actualiza la mancha de un jugador (0 = Jugador 1, 1 = Jugador 2).
func set_oil_progress_for_slot(slot: int, remaining: float, total: float) -> void:
	_refresh_screen_mode()
	var index: int = 1 if slot >= 1 else 0
	if index == 1 and not _is_split_screen:
		# El Jugador 2 sólo existe en pantalla dividida.
		_hide_slot(index)
		return
	var smudge: Control = _get_smudge(index)
	if smudge == null:
		return
	if remaining <= 0.0 or total <= 0.0:
		_hide_slot(index)
		return
	var fade: float = clampf(remaining / maxf(fade_out_time, 0.001), 0.0, 1.0)
	var alpha: float = _get_slot_max_alpha(index) * fade
	smudge.visible = true
	smudge.modulate = Color(1.0, 1.0, 1.0, alpha)
	_slot_visible[index] = true


## Opacidad máxima configurada en la instancia de la escena reutilizable.
func _get_slot_max_alpha(index: int) -> float:
	var smudge: Control = _get_smudge(index)
	if smudge != null and "max_splatter_alpha" in smudge:
		return clampf(float(smudge.get("max_splatter_alpha")), 0.0, 1.0)
	return FALLBACK_MAX_SPLATTER_ALPHA


func hide_oil_smudge() -> void:
	for i in range(_smudges.size()):
		_hide_slot(i)


func hide_oil_smudge_for_slot(slot: int) -> void:
	_hide_slot(1 if slot >= 1 else 0)


func is_smudge_visible() -> bool:
	for i in range(_smudges.size()):
		if i < _slot_visible.size() and _slot_visible[i]:
			return true
	return false


func is_smudge_visible_for_slot(slot: int) -> bool:
	var index: int = 1 if slot >= 1 else 0
	return index < _slot_visible.size() and _slot_visible[index]


func _get_smudge(index: int) -> Control:
	if index < 0 or index >= _smudges.size():
		return null
	var smudge: Control = _smudges[index]
	if not is_instance_valid(smudge):
		return null
	return smudge


func _hide_slot(index: int) -> void:
	if index < 0 or index >= _slot_visible.size():
		return
	_slot_visible[index] = false
	var smudge: Control = _get_smudge(index)
	if smudge == null:
		return
	smudge.visible = false
	smudge.modulate = Color(1.0, 1.0, 1.0, 0.0)
