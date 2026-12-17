extends Control
class_name AvisosPantallaDividida

const DURACION_AVISO: float = 4.0
const ANCHO_MAXIMO_PROPORCIONAL: float = 0.78
const MARGEN_HORIZONTAL: float = 24.0
const SEPARACION_PANEL_INFERIOR: float = 18.0

@onready var panel: PanelContainer = $Panel
@onready var etiqueta: Label = $Panel/Texto

var _tiempo_restante: float = 0.0
var _persistente: bool = false
var _borde_superior_paneles_inferiores: float = -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiqueta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _notification(que: int) -> void:
	if que == NOTIFICATION_RESIZED and is_node_ready():
		_ajustar_posicion()


func mostrar(mensaje: String, persistente: bool = false) -> void:
	etiqueta.text = mensaje
	_persistente = persistente
	_tiempo_restante = 0.0 if persistente else DURACION_AVISO
	visible = true
	_ajustar_posicion()


func actualizar_limite_inferior(borde_superior: float) -> void:
	_borde_superior_paneles_inferiores = borde_superior
	_ajustar_posicion()


func _process(delta: float) -> void:
	if not visible or _persistente:
		return
	_tiempo_restante -= delta
	if _tiempo_restante <= 0.0:
		visible = false


func _ajustar_posicion() -> void:
	if not is_node_ready():
		return
	var tamano_vista := get_viewport().get_visible_rect().size
	if tamano_vista.x <= 0.0 or tamano_vista.y <= 0.0:
		return

	etiqueta.autowrap_mode = TextServer.AUTOWRAP_OFF
	etiqueta.custom_minimum_size = Vector2.ZERO
	etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var estilo := panel.get_theme_stylebox("panel")
	var relleno := estilo.get_minimum_size() if is_instance_valid(estilo) else Vector2.ZERO
	var ancho_maximo := minf(
		tamano_vista.x - MARGEN_HORIZONTAL * 2.0,
		tamano_vista.x * ANCHO_MAXIMO_PROPORCIONAL
	)
	var ancho_texto_natural := etiqueta.get_combined_minimum_size().x
	var ancho := minf(ancho_texto_natural + relleno.x, ancho_maximo)
	var ancho_texto := maxf(1.0, ancho - relleno.x)
	if ancho_texto_natural > ancho_texto:
		etiqueta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		etiqueta.custom_minimum_size.x = ancho_texto
	var alto := maxf(52.0, etiqueta.get_combined_minimum_size().y + relleno.y)

	var centro_minimo := tamano_vista.y * 0.58 + alto * 0.5
	var centro_maximo := tamano_vista.y * 0.74 - alto * 0.5
	if _borde_superior_paneles_inferiores >= 0.0:
		centro_maximo = minf(
			centro_maximo,
			_borde_superior_paneles_inferiores
				- SEPARACION_PANEL_INFERIOR
				- alto * 0.5
		)
	var centro_y := tamano_vista.y * 0.66
	if centro_minimo <= centro_maximo:
		centro_y = clampf(centro_y, centro_minimo, centro_maximo)
	else:
		centro_y = centro_maximo

	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.offset_left = -ancho * 0.5
	panel.offset_right = ancho * 0.5
	panel.offset_top = centro_y - alto * 0.5
	panel.offset_bottom = centro_y + alto * 0.5
