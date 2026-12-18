extends Control
class_name PanelResultadosPantallaDividida

const ANCHO_MAXIMO_RELATIVO: float = 0.86
const MARGEN_LATERAL: float = 16.0
const MARGEN_SUPERIOR: float = 16.0
const MARGEN_BANNER: float = 14.0
const ALTO_MAXIMO_RELATIVO: float = 0.54
const ANCHO_COLUMNAS: Array[float] = [34.0, 165.0, 52.0, 84.0, 55.0, 59.0]
const TITULOS_COLUMNAS: Array[String] = [
	"Pos",
	"Piloto",
	"Vueltas",
	"Vel. Punta",
	"Salud",
	"Puntos",
]

@onready var panel: PanelContainer = $Panel
@onready var titulo: Label = $Panel/Contenido/Cabecera/Titulo
@onready var subtitulo: Label = $Panel/Contenido/Cabecera/Subtitulo
@onready var tabla_izquierda: GridContainer = $Panel/Contenido/Tablas/TablaIzquierda
@onready var tabla_derecha: GridContainer = $Panel/Contenido/Tablas/TablaDerecha
@onready var divisor_tablas: VSeparator = $Panel/Contenido/Tablas/DivisorTablas
@onready var boton_siguiente_ronda: Button = $Panel/Contenido/Botones/BotonSiguienteRonda
@onready var boton_reintentar: Button = $Panel/Contenido/Botones/BotonReintentar
@onready var boton_menu: Button = $Panel/Contenido/Botones/BotonMenu

var _limite_superior: float = 0.0
var _limite_inferior: float = 0.0
var _jugadores_izquierda: int = 0
var _jugadores_derecha: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_construir_cabeceras()
	_ajustar_posicion()


func _notification(que: int) -> void:
	if que == NOTIFICATION_RESIZED and is_node_ready():
		_ajustar_posicion()


func presentar_resultados(
	texto_titulo: String,
	texto_subtitulo: String,
	color_titulo: Color,
	autos_ordenados: Array,
	vueltas_totales: int,
	puntos_copa: Dictionary
) -> void:
	if not is_node_ready():
		push_error("No se puede mostrar el panel 2P antes de inicializar sus nodos.")
		return

	titulo.text = texto_titulo
	titulo.modulate = color_titulo
	subtitulo.text = texto_subtitulo
	_jugadores_izquierda = ceili(float(autos_ordenados.size()) / 2.0)
	_jugadores_derecha = autos_ordenados.size() - _jugadores_izquierda
	_construir_tabla(
		tabla_izquierda,
		autos_ordenados,
		0,
		_jugadores_izquierda,
		vueltas_totales,
		puntos_copa
	)
	_construir_tabla(
		tabla_derecha,
		autos_ordenados,
		_jugadores_izquierda,
		_jugadores_derecha,
		vueltas_totales,
		puntos_copa
	)
	divisor_tablas.visible = _jugadores_izquierda > 0 and _jugadores_derecha > 0
	visible = true
	_ajustar_posicion()


func ocultar() -> void:
	visible = false


func actualizar_limites(borde_inferior_superior: float, borde_superior_banner: float) -> void:
	_limite_superior = borde_inferior_superior
	_limite_inferior = borde_superior_banner
	_ajustar_posicion()


func _construir_cabeceras() -> void:
	for indice in range(TITULOS_COLUMNAS.size()):
		tabla_izquierda.add_child(_crear_celda(TITULOS_COLUMNAS[indice], indice, true))
		tabla_derecha.add_child(_crear_celda(TITULOS_COLUMNAS[indice], indice, true))


func _construir_tabla(
	tabla: GridContainer,
	autos_ordenados: Array,
	indice_inicial: int,
	cantidad: int,
	vueltas_totales: int,
	puntos_copa: Dictionary
) -> void:
	_limpiar_filas(tabla)
	for desplazamiento in range(cantidad):
		var indice_auto := indice_inicial + desplazamiento
		var auto := autos_ordenados[indice_auto] as RaceVehicle3D
		if not is_instance_valid(auto):
			push_error("La clasificación contiene un vehículo inválido.")
			continue

		var valores: Array[String] = [
			"%dº" % (indice_auto + 1),
			auto.car_name,
			"%d/%d" % [auto.current_lap, vueltas_totales] if vueltas_totales > 0 else "—",
			"%.0f km/h" % auto.top_speed_kmh,
			"%.0f%%" % auto.health if auto.is_alive else "DEAD",
			"%d pts" % int(puntos_copa.get(auto.car_id, 0)),
		]
		for columna in range(valores.size()):
			var celda := _crear_celda(valores[columna], columna, false)
			if columna == 1 and auto.is_player:
				celda.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
			elif columna == 4 and not auto.is_alive:
				celda.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
			tabla.add_child(celda)


func _crear_celda(texto: String, columna: int, es_cabecera: bool) -> Label:
	var celda := Label.new()
	celda.text = texto
	celda.custom_minimum_size = Vector2(ANCHO_COLUMNAS[columna], 0.0)
	celda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	celda.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	celda.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT if columna == 1 else HORIZONTAL_ALIGNMENT_CENTER
	)
	celda.autowrap_mode = TextServer.AUTOWRAP_OFF
	celda.mouse_filter = Control.MOUSE_FILTER_IGNORE
	celda.add_theme_font_size_override("font_size", 11 if es_cabecera else 12)
	if es_cabecera:
		celda.add_theme_color_override("font_color", Color(0.55, 0.82, 1.0))
	return celda


func _limpiar_filas(tabla: GridContainer) -> void:
	while tabla.get_child_count() > TITULOS_COLUMNAS.size():
		var fila := tabla.get_child(tabla.get_child_count() - 1)
		tabla.remove_child(fila)
		fila.free()


func _ajustar_posicion() -> void:
	if not is_node_ready():
		return
	var tamano_vista := get_viewport().get_visible_rect().size
	if tamano_vista.x <= 0.0 or tamano_vista.y <= 0.0:
		return

	var borde_superior := maxf(
		tamano_vista.y * 0.23,
		_limite_superior + MARGEN_SUPERIOR
	)
	var borde_inferior := minf(
		tamano_vista.y * ALTO_MAXIMO_RELATIVO,
		_limite_inferior - MARGEN_BANNER
	)
	var ancho := minf(
		tamano_vista.x * ANCHO_MAXIMO_RELATIVO,
		tamano_vista.x - MARGEN_LATERAL * 2.0
	)
	var alto_disponible := maxf(0.0, borde_inferior - borde_superior)
	var alto_contenido := panel.get_combined_minimum_size().y
	var alto := minf(alto_contenido, alto_disponible)

	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(ancho, 0.0)
	panel.offset_left = -ancho * 0.5
	panel.offset_right = ancho * 0.5
	panel.offset_top = borde_superior
	panel.offset_bottom = borde_superior + alto
