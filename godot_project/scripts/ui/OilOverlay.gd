extends CanvasLayer

## Capa de interfaz de la "mancha de aceite" en pantalla.
##
## Se mantiene oculta por defecto y sólo la controla el vehículo del jugador
## cuando pisa una OilTrap. No bloquea clics (mouse_filter = IGNORE) y la mancha
## es un TextureRect con un degradado radial: se ve como una salpicadura sucia
## y deja legible el HUD (esta capa va por debajo de la capa del HUD). Se puede
## sustituir la textura del nodo "Smudge" por una imagen real de aceite.

## Opacidad máxima de la mancha.
@export_range(0.0, 1.0, 0.01) var max_alpha: float = 0.5
## Segundos finales del efecto en los que la mancha se desvanece.
@export_range(0.05, 3.0, 0.05) var fade_out_time: float = 0.6
## Tinte de la mancha (el alfa lo controla el efecto).
@export var smudge_color: Color = Color(0.03, 0.025, 0.008, 1.0)

var _smudge: Control = null

func _ready() -> void:
	_smudge = get_node_or_null("Smudge") as Control
	if _smudge == null:
		return
	_smudge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_smudge.visible = false
	_smudge.modulate = Color(smudge_color.r, smudge_color.g, smudge_color.b, 0.0)

## Llamado por los vehículos mientras el efecto esté activo.
## `remaining` y `total` están en segundos; el alfa decae en los últimos
## `fade_out_time` segundos para que desaparezca suavemente.
func set_oil_progress(remaining: float, total: float) -> void:
	if _smudge == null:
		return
	if remaining <= 0.0:
		hide_oil_smudge()
		return
	_smudge.visible = true
	_smudge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := clampf(remaining / maxf(fade_out_time, 0.001), 0.0, 1.0)
	_smudge.modulate = Color(smudge_color.r, smudge_color.g, smudge_color.b, max_alpha * fade)

func hide_oil_smudge() -> void:
	if _smudge == null:
		return
	_smudge.visible = false
	_smudge.modulate = Color(smudge_color.r, smudge_color.g, smudge_color.b, 0.0)

func is_smudge_visible() -> bool:
	return _smudge != null and _smudge.visible
