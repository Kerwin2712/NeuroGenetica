extends Control
class_name ContadorSalidaPantallaDividida

const DURACION_OCULTADO: float = 3.0

@onready var panel: PanelContainer = $Panel
@onready var luz_1: ColorRect = $Panel/Contenido/Luces/Luz1
@onready var luz_2: ColorRect = $Panel/Contenido/Luces/Luz2
@onready var luz_3: ColorRect = $Panel/Contenido/Luces/Luz3
@onready var etiqueta: Label = $Panel/Contenido/Estado

var paso_actual: int = 0
var temporizador_iniciado: bool = false
var tiempo_transcurrido: float = 0.0
var _borde_inferior_paneles_superiores: float = 0.0
var _texto_preparacion: String = "¡PREPARADOS!"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actualizar_paso(0)
	_ajustar_posicion()


func _notification(que: int) -> void:
	if que == NOTIFICATION_RESIZED and is_node_ready():
		_ajustar_posicion()


func actualizar_paso(paso: int, texto_preparacion: String = "¡PREPARADOS!") -> void:
	paso_actual = clampi(paso, 0, 4)
	panel.visible = true
	if paso_actual == 0:
		temporizador_iniciado = false
		tiempo_transcurrido = 0.0
		_texto_preparacion = texto_preparacion

	var oscuro := Color(0.15, 0.15, 0.15)
	var rojo := Color(1.0, 0.1, 0.1)
	var verde := Color(0.1, 1.0, 0.2)
	luz_1.color = oscuro
	luz_2.color = oscuro
	luz_3.color = oscuro

	match paso_actual:
		0:
			etiqueta.text = _texto_preparacion
			etiqueta.modulate = Color.WHITE
		1:
			luz_1.color = rojo
			etiqueta.text = "3"
			etiqueta.modulate = rojo
		2:
			luz_1.color = rojo
			luz_2.color = rojo
			etiqueta.text = "2"
			etiqueta.modulate = rojo
		3:
			luz_1.color = rojo
			luz_2.color = rojo
			luz_3.color = rojo
			etiqueta.text = "1"
			etiqueta.modulate = rojo
		4:
			luz_1.color = verde
			luz_2.color = verde
			luz_3.color = verde
			etiqueta.text = "¡¡GO!!"
			etiqueta.modulate = verde


func observar_arranque(cualquier_jugador_arranco: bool) -> void:
	if (
		paso_actual != 4
		or not panel.visible
		or temporizador_iniciado
		or not cualquier_jugador_arranco
	):
		return
	temporizador_iniciado = true


func actualizar_limite_superior(borde_inferior: float) -> void:
	_borde_inferior_paneles_superiores = borde_inferior
	_ajustar_posicion()


func _process(delta: float) -> void:
	if not temporizador_iniciado or not panel.visible:
		return
	tiempo_transcurrido += delta
	if tiempo_transcurrido >= DURACION_OCULTADO:
		panel.visible = false


func _ajustar_posicion() -> void:
	if not is_node_ready():
		return
	var tamano_vista := get_viewport().get_visible_rect().size
	if tamano_vista.x <= 0.0 or tamano_vista.y <= 0.0:
		return

	var alto := maxf(88.0, panel.get_combined_minimum_size().y)
	var ancho := maxf(220.0, panel.get_combined_minimum_size().x)
	var centro_minimo := maxf(
		tamano_vista.y * 0.23 + alto * 0.5,
		_borde_inferior_paneles_superiores + 14.0 + alto * 0.5
	)
	var centro_maximo := tamano_vista.y * 0.46 - alto * 0.5
	var centro_y := tamano_vista.y * 0.34
	if centro_minimo <= centro_maximo:
		centro_y = clampf(centro_y, centro_minimo, centro_maximo)
	else:
		centro_y = centro_minimo

	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.offset_left = -ancho * 0.5
	panel.offset_right = ancho * 0.5
	panel.offset_top = centro_y - alto * 0.5
	panel.offset_bottom = centro_y + alto * 0.5
