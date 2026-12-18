extends Control
class_name HudCarrera3D

const FILAS_POR_COLUMNA: int = 5

@onready var panel_clasificacion: PanelContainer = $PanelClasificacion
@onready var panel_estado: PanelContainer = $PanelEstado
@onready var panel_atajos: PanelContainer = $PanelAtajos
@onready var panel_leyenda_expandido: VBoxContainer = $PanelAtajos/ContenidoAtajos/PanelExpandido
@onready var etiqueta_leyenda_contraida: Label = $PanelAtajos/ContenidoAtajos/IndicadorContraido
@onready var etiqueta_equipo: Label = $PanelClasificacion/Contenido/Cabecera/EquipoLabel
@onready var etiqueta_vueltas: Label = $PanelClasificacion/Contenido/Cabecera/VueltasLabel
@onready var columna_izquierda: VBoxContainer = $PanelClasificacion/Contenido/Columnas/ColumnaIzquierda
@onready var columna_derecha: VBoxContainer = $PanelClasificacion/Contenido/Columnas/ColumnaDerecha
@onready var etiqueta_velocidad: Label = $PanelEstado/Contenido/VelocidadLabel
@onready var etiqueta_vidas: Label = $PanelEstado/Contenido/VidasLabel
@onready var etiqueta_energia: Label = $PanelEstado/Contenido/EnergiaLabel
@onready var barra_energia: ProgressBar = $PanelEstado/Contenido/EnergiaBar
@onready var etiqueta_turbo: Label = $PanelEstado/Contenido/TurboLabel
@onready var barra_turbo: ProgressBar = $PanelEstado/Contenido/TurboBar
@onready var power_slots: PowerSlotsHud = $PowerSlotsHud

var _filas_izquierda: Array[Label] = []
var _filas_derecha: Array[Label] = []


func _ready() -> void:
	_crear_filas()
	_ajustar_paneles()


func _notification(que: int) -> void:
	if que == NOTIFICATION_RESIZED and is_node_ready():
		_ajustar_paneles()


func actualizar_datos(
	auto: RaceVehicle3D,
	vueltas_totales: int,
	nombre_equipo: String,
	clasificacion: Array[String]
) -> void:
	if not is_instance_valid(auto):
		return
	_actualizar_poderes(auto)

	etiqueta_equipo.text = "Rival: %s" % nombre_equipo
	etiqueta_vueltas.text = "Vuelta: %d/%d" % [auto.current_lap, vueltas_totales]
	etiqueta_velocidad.text = "Velocidad: %.0f km/h" % absf(auto.speed * 3.6)
	etiqueta_energia.text = "Vida/Resistencia:"
	barra_energia.value = auto.health
	barra_turbo.value = auto.turbo
	etiqueta_turbo.text = "Turbo:"
	etiqueta_turbo.modulate = Color(0.35, 0.85, 1.0) if auto.turbo_active else Color.WHITE
	_actualizar_clasificacion(clasificacion)


## Datos específicos de la Autopista 2P: vidas, nivel y tráfico IA en lugar de
## vueltas y rival de Copa.
func actualizar_autopista(
	auto: RaceVehicle3D,
	vidas: int,
	eliminado: bool,
	nivel: int,
	nombre_equipo: String,
	clasificacion: Array[String]
) -> void:
	if not is_instance_valid(auto):
		return

	_actualizar_poderes(auto)

	etiqueta_equipo.text = "Autopista · Nivel %d" % nivel
	etiqueta_vueltas.text = "🤖 %s" % nombre_equipo
	etiqueta_velocidad.text = "Velocidad: %.0f km/h" % absf(auto.speed * 3.6)
	etiqueta_energia.text = "Vida/Resistencia:"
	barra_energia.value = auto.health
	barra_turbo.value = auto.turbo
	etiqueta_turbo.text = "Turbo:"
	etiqueta_turbo.modulate = Color(0.35, 0.85, 1.0) if auto.turbo_active else Color.WHITE
	_actualizar_vidas(vidas, eliminado)
	_actualizar_clasificacion(clasificacion)


## Vincula las ranuras de poder con el inventario del vehículo y le indica la
## tecla correspondiente a su ranura de control (J1 o J2).
func _actualizar_poderes(auto: RaceVehicle3D) -> void:
	if not is_instance_valid(auto) or not is_instance_valid(power_slots):
		return
	var sistema_poderes := auto.get_node_or_null("VehiclePowerSystem")
	if not is_instance_valid(sistema_poderes):
		return
	var slot := auto.manual_control_slot if auto.manual_control_slot >= 0 else 0
	power_slots.vincular_sistema(sistema_poderes, slot)


func _actualizar_vidas(vidas: int, eliminado: bool) -> void:
	if not is_instance_valid(etiqueta_vidas):
		return
	etiqueta_vidas.visible = true
	if eliminado:
		etiqueta_vidas.text = "💀 ELIMINADO"
		etiqueta_vidas.modulate = Color(1.0, 0.35, 0.3)
		return
	var corazones := ""
	for _i in range(maxi(vidas, 0)):
		corazones += "❤️"
	if corazones.is_empty():
		corazones = "—"
	etiqueta_vidas.text = "Vidas: %s (%d)" % [corazones, vidas]
	etiqueta_vidas.modulate = Color(1.0, 0.55, 0.65) if vidas <= 1 else Color.WHITE


func alternar_leyenda() -> void:
	panel_leyenda_expandido.visible = not panel_leyenda_expandido.visible
	etiqueta_leyenda_contraida.visible = not panel_leyenda_expandido.visible
	call_deferred("_ajustar_paneles")


func _crear_filas() -> void:
	for indice in range(FILAS_POR_COLUMNA):
		_filas_izquierda.append(_crear_fila(columna_izquierda))
		_filas_derecha.append(_crear_fila(columna_derecha))


func _crear_fila(contenedor: VBoxContainer) -> Label:
	var fila := Label.new()
	fila.add_theme_font_size_override("font_size", 9)
	fila.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila.visible = false
	contenedor.add_child(fila)
	return fila


func _actualizar_clasificacion(clasificacion: Array[String]) -> void:
	var cantidad_izquierda := ceili(float(clasificacion.size()) / 2.0)
	for indice in range(_filas_izquierda.size()):
		_configurar_fila(
			_filas_izquierda[indice],
			clasificacion[indice] if indice < cantidad_izquierda else ""
		)
	for indice in range(_filas_derecha.size()):
		var indice_clasificacion := cantidad_izquierda + indice
		_configurar_fila(
			_filas_derecha[indice],
			clasificacion[indice_clasificacion] if indice_clasificacion < clasificacion.size() else ""
		)
	_ajustar_paneles()


func _configurar_fila(fila: Label, texto: String) -> void:
	fila.text = texto
	fila.visible = not texto.is_empty()


func _ajustar_paneles() -> void:
	var ancho_vista := size.x
	var ancho_disponible := maxf(120.0, (ancho_vista - 44.0) * 0.5)
	var tamano_clasificacion := panel_clasificacion.get_combined_minimum_size()
	var tamano_atajos := panel_atajos.get_combined_minimum_size()
	var ancho_clasificacion := minf(294.0, minf(ancho_disponible, tamano_clasificacion.x))
	var ancho_atajos := minf(ancho_disponible, tamano_atajos.x)

	panel_clasificacion.offset_left = 16.0
	panel_clasificacion.offset_top = 16.0
	panel_clasificacion.offset_right = 16.0 + ancho_clasificacion
	panel_clasificacion.offset_bottom = 16.0 + tamano_clasificacion.y

	panel_atajos.offset_left = -16.0 - ancho_atajos
	panel_atajos.offset_top = 16.0
	panel_atajos.offset_right = -16.0
	panel_atajos.offset_bottom = 16.0 + tamano_atajos.y

	panel_estado.offset_left = 16.0
	panel_estado.offset_top = -146.0
	panel_estado.offset_right = 16.0 + ancho_clasificacion
	panel_estado.offset_bottom = -16.0
