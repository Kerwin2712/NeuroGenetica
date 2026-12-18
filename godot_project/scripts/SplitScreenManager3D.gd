extends CanvasLayer
class_name SplitScreenManager3D

const CAMERA_SCRIPT: Script = preload("res://scripts/CameraRig3D.gd")
const ESCENA_CONTADOR_2P: PackedScene = preload(
	"res://scenes/ui/contador_salida_pantalla_dividida.tscn"
)
const ESCENA_AVISOS_2P: PackedScene = preload(
	"res://scenes/ui/avisos_pantalla_dividida.tscn"
)
const ESCENA_RESULTADOS_2P: PackedScene = preload(
	"res://scenes/ui/panel_resultados_pantalla_dividida.tscn"
)
const CAPA_CONTADOR_2P: int = 2
const CAPA_AVISOS_2P: int = 3
const CAPA_RESULTADOS_2P: int = 4

var _containers: Array[SubViewportContainer] = []
var _viewports: Array[SubViewport] = []
var _cameras: Array[CameraRig3D] = []
var _cars: Array[Node3D] = []
var _huds: Array[HudCarrera3D] = []
var _hud_layer: CanvasLayer = null
var _capa_contador: CanvasLayer = null
var _capa_avisos: CanvasLayer = null
var _capa_resultados: CanvasLayer = null
var _vista_fuente: Viewport = null
var contador_salida: ContadorSalidaPantallaDividida = null
var avisos: AvisosPantallaDividida = null
var resultados: PanelResultadosPantallaDividida = null
var enabled: bool = false
var _borde_inferior_paneles_superiores: float = 0.0


func configure(cars: Array, source_viewport: Viewport) -> void:
	_clear()
	_cars.clear()

	for car in cars:
		if is_instance_valid(car):
			_cars.append(car)

	if _cars.size() < 2:
		enabled = false
		layer = 1
		return

	layer = -1
	enabled = true
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "HUDJugadores"
	_hud_layer.layer = 1
	get_parent().add_child(_hud_layer)

	for i in range(2):
		var container := SubViewportContainer.new()
		container.name = "VistaJugador%d" % (i + 1)
		container.stretch = true
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if i == 0:
			container.anchor_right = 0.5
		else:
			container.anchor_left = 0.5
		add_child(container)

		var viewport := SubViewport.new()
		viewport.name = "ViewportJugador%d" % (i + 1)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		viewport.world_3d = source_viewport.world_3d
		viewport.transparent_bg = false
		container.add_child(viewport)

		var camera := Camera3D.new()
		camera.name = "CamaraJugador%d" % (i + 1)
		camera.set_script(CAMERA_SCRIPT)
		camera.current_mode = CameraRig3D.CameraMode.CHASE_CAM
		camera.target_car = _cars[i]
		camera.is_player_driving = true
		camera.fov = 65.0
		viewport.add_child(camera)
		camera.make_current()
		camera.focus_on_car(_cars[i], true)

		var hud := preload("res://scenes/ui/hud_carrera_3d.tscn").instantiate() as HudCarrera3D
		hud.name = "HudJugador%d" % (i + 1)
		hud.anchor_left = 0.0 if i == 0 else 0.5
		hud.anchor_right = 0.5 if i == 0 else 1.0
		hud.anchor_top = 0.0
		hud.anchor_bottom = 1.0
		hud.offset_left = 0.0
		hud.offset_right = 0.0
		hud.offset_top = 0.0
		hud.offset_bottom = 0.0
		_hud_layer.add_child(hud)

		_containers.append(container)
		_viewports.append(viewport)
		_cameras.append(camera)
		_huds.append(hud)

	_set_primary_camera_visibility(false)
	_crear_componentes_globales()
	if not source_viewport.size_changed.is_connected(_programar_ajuste_componentes):
		source_viewport.size_changed.connect(_programar_ajuste_componentes)
	_vista_fuente = source_viewport
	call_deferred("_actualizar_posiciones_componentes")


func disable() -> void:
	_clear()
	enabled = false
	layer = 1
	_set_primary_camera_visibility(true)


func update_targets(cars: Array) -> void:
	if not enabled:
		return
	_cars.clear()
	for car in cars:
		if is_instance_valid(car):
			_cars.append(car)
	for i in range(mini(_cameras.size(), _cars.size())):
		_cameras[i].target_car = _cars[i]


func actualizar_huds(vueltas_totales: int, nombre_equipo: String, clasificacion: Array[String]) -> void:
	if not enabled:
		return
	for i in range(mini(_huds.size(), _cars.size())):
		if is_instance_valid(_huds[i]) and is_instance_valid(_cars[i]):
			_huds[i].actualizar_datos(
				_cars[i] as RaceVehicle3D,
				vueltas_totales,
				nombre_equipo,
				clasificacion
			)


## Actualiza los HUD de la Autopista 2P con vidas, eliminación y clasificación.
func actualizar_huds_autopista(
	nivel: int,
	nombre_equipo: String,
	clasificacion: Array[String],
	vidas: Array[int],
	eliminados: Array[bool]
) -> void:
	if not enabled:
		return
	for i in range(mini(_huds.size(), _cars.size())):
		if not is_instance_valid(_huds[i]) or not is_instance_valid(_cars[i]):
			continue
		var vidas_jugador: int = vidas[i] if i < vidas.size() else 0
		var eliminado: bool = eliminados[i] if i < eliminados.size() else false
		_huds[i].actualizar_autopista(
			_cars[i] as RaceVehicle3D,
			vidas_jugador,
			eliminado,
			nivel,
			nombre_equipo,
			clasificacion
		)


func alternar_leyendas() -> void:
	for hud in _huds:
		if is_instance_valid(hud):
			hud.alternar_leyenda()
	call_deferred("_actualizar_posiciones_componentes")


func actualizar_contador_salida(
	paso: int,
	texto_preparacion: String = "¡PREPARADOS!"
) -> void:
	if is_instance_valid(contador_salida):
		contador_salida.actualizar_paso(paso, texto_preparacion)


func observar_arranque_contador(cualquier_jugador_arranco: bool) -> void:
	if is_instance_valid(contador_salida):
		contador_salida.observar_arranque(cualquier_jugador_arranco)


func mostrar_anuncio_global(mensaje: String, persistente: bool = false) -> void:
	if is_instance_valid(avisos):
		avisos.mostrar(mensaje, persistente)
		_actualizar_limites_resultados()


func presentar_resultados(
	texto_titulo: String,
	texto_subtitulo: String,
	color_titulo: Color,
	autos_ordenados: Array,
	vueltas_totales: int,
	puntos_copa: Dictionary
) -> void:
	if not is_instance_valid(resultados):
		push_error("No se pudo mostrar el panel global de resultados 2P.")
		return
	resultados.presentar_resultados(
		texto_titulo,
		texto_subtitulo,
		color_titulo,
		autos_ordenados,
		vueltas_totales,
		puntos_copa
	)
	_actualizar_limites_resultados()


func ocultar_resultados() -> void:
	if is_instance_valid(resultados):
		resultados.ocultar()


func _clear() -> void:
	if is_instance_valid(_vista_fuente):
		if _vista_fuente.size_changed.is_connected(_programar_ajuste_componentes):
			_vista_fuente.size_changed.disconnect(_programar_ajuste_componentes)
	_vista_fuente = null
	for container in _containers:
		if is_instance_valid(container):
			container.queue_free()
	if is_instance_valid(_hud_layer):
		_hud_layer.queue_free()
	if is_instance_valid(_capa_contador):
		_capa_contador.visible = false
		_capa_contador.queue_free()
	if is_instance_valid(_capa_avisos):
		_capa_avisos.visible = false
		_capa_avisos.queue_free()
	if is_instance_valid(_capa_resultados):
		_capa_resultados.visible = false
		_capa_resultados.queue_free()
	_containers.clear()
	_viewports.clear()
	_cameras.clear()
	_huds.clear()
	_hud_layer = null
	_capa_contador = null
	_capa_avisos = null
	_capa_resultados = null
	contador_salida = null
	avisos = null
	resultados = null
	_borde_inferior_paneles_superiores = 0.0


func _crear_componentes_globales() -> void:
	var raiz := get_parent()
	if raiz == null:
		push_error("No se pudieron crear los overlays globales: falta la escena raíz.")
		return

	_capa_contador = CanvasLayer.new()
	_capa_contador.name = "CapaContadorPantallaDividida"
	_capa_contador.layer = CAPA_CONTADOR_2P
	raiz.add_child(_capa_contador)
	contador_salida = ESCENA_CONTADOR_2P.instantiate() as ContadorSalidaPantallaDividida
	if not is_instance_valid(contador_salida):
		push_error("No se pudo cargar el contador global de pantalla dividida.")
		return
	_capa_contador.add_child(contador_salida)

	_capa_avisos = CanvasLayer.new()
	_capa_avisos.name = "CapaAvisosPantallaDividida"
	_capa_avisos.layer = CAPA_AVISOS_2P
	raiz.add_child(_capa_avisos)
	avisos = ESCENA_AVISOS_2P.instantiate() as AvisosPantallaDividida
	if not is_instance_valid(avisos):
		push_error("No se pudo cargar el sistema global de avisos de pantalla dividida.")
		return
	_capa_avisos.add_child(avisos)

	_capa_resultados = CanvasLayer.new()
	_capa_resultados.name = "CapaResultadosPantallaDividida"
	_capa_resultados.layer = CAPA_RESULTADOS_2P
	raiz.add_child(_capa_resultados)
	resultados = ESCENA_RESULTADOS_2P.instantiate() as PanelResultadosPantallaDividida
	if not is_instance_valid(resultados):
		push_error("No se pudo cargar el panel global de resultados 2P.")
		return
	_capa_resultados.add_child(resultados)


func _programar_ajuste_componentes() -> void:
	call_deferred("_actualizar_posiciones_componentes")


func _actualizar_posiciones_componentes() -> void:
	if (
		not enabled
		or not is_instance_valid(contador_salida)
		or not is_instance_valid(avisos)
		or not is_instance_valid(resultados)
	):
		return

	var tamano_vista := get_viewport().get_visible_rect().size
	var borde_inferior_superior := 0.0
	var borde_superior_inferior := INF
	for hud in _huds:
		if not is_instance_valid(hud):
			continue
		for panel in [hud.panel_clasificacion, hud.panel_atajos]:
			if is_instance_valid(panel):
				borde_inferior_superior = maxf(
					borde_inferior_superior,
					panel.get_global_rect().end.y
				)
		if is_instance_valid(hud.panel_estado):
			borde_superior_inferior = minf(
				borde_superior_inferior,
				hud.panel_estado.get_global_rect().position.y
			)

	contador_salida.actualizar_limite_superior(borde_inferior_superior)
	avisos.actualizar_limite_inferior(borde_superior_inferior)
	_borde_inferior_paneles_superiores = borde_inferior_superior
	_actualizar_limites_resultados()


func _actualizar_limites_resultados() -> void:
	if not is_instance_valid(resultados):
		return

	var tamano_vista := get_viewport().get_visible_rect().size
	var borde_superior_banner := tamano_vista.y * 0.58
	if (
		is_instance_valid(avisos)
		and avisos.visible
		and is_instance_valid(avisos.panel)
	):
		borde_superior_banner = avisos.panel.get_global_rect().position.y
	resultados.actualizar_limites(
		_borde_inferior_paneles_superiores,
		borde_superior_banner
	)


func _set_primary_camera_visibility(show_camera: bool) -> void:
	var scene_root := get_parent()
	if scene_root == null:
		return
	var camera := scene_root.get_node_or_null("CameraRig3D")
	if camera is Camera3D:
		camera.visible = show_camera
		if show_camera:
			camera.make_current()
